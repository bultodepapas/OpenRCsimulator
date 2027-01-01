## RCV-33. Render-only sweeps. One bounded world-space stamp history feeds the
## existing ground, dirt and grass materials. The upper road gets its own map.
extends Node3D

const GrassAdapter := preload("res://scenery/imported_grass_material.gd")
const GROUND := "res://render/ground.gdshader"
const BLADES := "res://render/near_grass.gdshader"
const CLUMPS := "res://scenery/imported_grass.gdshader"
const MEADOW := "res://scenery/imported_vegetation_wind.gdshader"

var _soil := StampMap.new()
var _deck := StampMap.new()
var _static_grass: Node3D
var _replacements: Array[Dictionary] = []
var _ends: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _surfaces := PackedStringArray(["", "", "", ""])
var _angles := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
var _elapsed := 0.0
var _belt := false
var _quality := 0
var _last_splat := -INF


func setup(field_root: Node3D, track_root: Node3D, quality: int, belt := false) -> void:
	_quality = clampi(quality, 0, 3)
	if _quality == 0:
		return
	_belt = belt
	if field_root != null:
		for material: Variant in field_root.get_meta("lighting_materials", []):
			if material is ShaderMaterial and material.shader != null \
					and material.shader.resource_path in [GROUND, BLADES]:
				_soil.bind(material)
		_bind_grass(field_root.get_node_or_null("NearGrass"))
		_bind_grass(field_root.get_node_or_null("RunwayMeadow"))
	if track_root != null:
		_bind_grass(track_root.get_node_or_null("TrackVegetation"))
		for child: Node in track_root.get_children():
			if child is not MeshInstance3D or child.mesh == null:
				continue
			var material := (child as MeshInstance3D).get_active_material(0) as ShaderMaterial
			if material == null or material.shader == null:
				continue
			match material.shader.resource_path:
				"res://vehicles/ground/track_bridge.gdshader":
					_deck.bind(material)
				GROUND, "res://vehicles/ground/course_surface.gdshader":
					_soil.bind(material)


## Active quality changes rerasterize the same world-space instances without
## reading back the GPU map. Off is handled by removing this presenter.
func set_quality(tier: int) -> void:
	if tier == _quality or tier < 1 or tier > 3:
		return
	_quality = tier
	_soil.set_detail(tier, false)
	_deck.set_detail(tier, true)


func _bind_grass(grass: Node3D) -> void:
	if grass == null:
		return
	# The ordinary imported clumps have static shared materials. Use the same
	# validated private copies as enhanced grass but leave ambient sway off.
	if grass.get_meta("imported", false) and not grass.has_meta("grass_wind") and grass.get_child_count() > 0:
		for child: Node in grass.get_children():
			if child is MultiMeshInstance3D:
				_replacements.append({batch = child, mesh = child.multimesh.mesh, margin = child.extra_cull_margin})
		if GrassAdapter.apply(grass):
			_static_grass = grass
		else:
			_replacements.clear()
	for child: Node in grass.get_children():
		if child is not MultiMeshInstance3D or child.multimesh == null:
			continue
		var mesh := child.multimesh.mesh as Mesh
		if mesh == null:
			continue
		for index in mesh.get_surface_count():
			var material := mesh.surface_get_material(index) as ShaderMaterial
			if material == null or material.shader == null:
				continue
			var path := material.shader.resource_path
			if path == CLUMPS or (path == MEADOW and material.get_shader_parameter("meadow_grass") == true):
				if grass == _static_grass:
					material.set_shader_parameter("wind_strength", 0.0)
				_soil.bind(material)


func separate(i: int) -> void:
	_surfaces[i] = ""


## GroundScene supplies successive accepted station positions and unwrapped
## wheel angles. Coalesce sub-pixel moves. No segment crosses a contact gap.
func stamp(i: int, point: Vector3, forward: Vector3, width: float, load_n: float,
		slip: float, mud: float, wet: float, surface: String, phase_rad: float) -> void:
	var layer := _deck if surface == "bridge_deck" else _soil
	if _quality == 0 or layer.materials.is_empty() or load_n <= 0.0 or width <= 0.0 \
			or surface.is_empty() or not point.is_finite() or not forward.is_finite() \
			or not is_finite(phase_rad + slip + mud + wet + load_n + width):
		separate(i)
		return
	var end := Vector2(point.x, point.z)
	var start := _ends[i]
	var travel := end - start
	var phase := _angles[i]
	var spin := phase_rad - phase
	# Same-height shoulders can change material between consecutive samples.
	# Only a contact break, a teleport or a separate deck ends a sweep.
	var join := not _surfaces[i].is_empty() and travel.length_squared() < 0.25 \
			and (_surfaces[i] == "bridge_deck") == (surface == "bridge_deck")
	var heading := Vector2(forward.x, forward.z).normalized()
	var digging := absf(slip) > 0.15 and absf(spin) > 0.45
	var length_m := travel.length()
	if join and length_m < 0.028 and not digging:
		return
	_surfaces[i] = surface
	_angles[i] = phase_rad
	_ends[i] = end
	if not join or heading.is_zero_approx():
		return
	var grass := surface in ["grass", "mown", "rough", "runway"]
	var soil := surface in ["rc_dirt", "dirt", "mud", "gravel"]
	var shear := smoothstep(0.08, 1.5, absf(slip))
	var pressure := clampf(load_n / (6.0 + load_n), 0.0, 1.0)
	if not grass and not soil:
		# Dry rolling on a hard deck leaves no rubber streak.
		pressure *= shear
	if maxf(pressure, maxf(mud, wet)) < 0.01:
		return
	if length_m < 0.012:
		# Stationary wheelspin churns a footprint instead of tracing a line.
		travel = heading * width * 0.55
		start = end - travel * 0.5
		length_m = travel.length()
	var axis := travel / length_m
	var lateral := Vector2(-heading.y, heading.x)
	# A broadside slide has a finite contact length even at 90 degrees.
	var projected := maxf(0.58, absf(axis.dot(heading)))
	var across := Vector2(-axis.y, axis.x) * width * projected
	var tilt := lateral.dot(axis) * signf(heading.dot(axis)) * width
	across += axis * clampf(tilt, -length_m * 0.5, length_m * 0.5)
	# Neve uses 12 shoe pitches per sprocket turn. Estimate 18 tire blocks.
	var cycles := (12.0 if _belt else 18.0) / TAU
	var transform := Transform2D(across, travel + axis * 0.004, start + travel * 0.5)
	var data := Color(_elapsed, fposmod(phase * cycles, 1.0), spin * cycles, clampf(mud, 0.0, 1.0))
	# Response alpha classifies the patch independently of mud carried onto it.
	var substrate := 1.0 if grass else (0.5 if soil else 0.0)
	var response := Color(pressure, clampf(wet, 0.0, 1.0), shear, substrate)
	if layer.viewport == null:
		layer.create(self, _quality, _belt, layer == _deck)
	layer.push(transform, data, response)


# Reserve most of the bounded history for the tire path. Secondary splashes
# share the ground atlas but never move its focus or connect two wheel strokes.
func can_splatter() -> bool:
	return _quality >= 2 and _soil.writes > 0 and _elapsed - _last_splat >= (0.08 if _quality == 2 else 0.04)


func splatter(point: Vector3, velocity: Vector3, radius: float) -> void:
	if not can_splatter():
		return
	var tangent := Vector2(velocity.x, velocity.z)
	var speed := tangent.length()
	var axis := tangent / speed if speed > 0.001 else Vector2.RIGHT
	var width := clampf(radius * 4.5, 0.018, 0.085)
	var length_m := width * (1.0 + minf(1.6, speed / maxf(0.5, absf(velocity.y))))
	var center := Vector2(point.x, point.z) + axis * length_m * 0.18
	var stamp_xf := Transform2D(Vector2(-axis.y, axis.x) * width, axis * length_m, center)
	_soil.push(stamp_xf, Color(_elapsed, -1.0, 0.0, 0.84), Color.WHITE, false)
	_last_splat = _elapsed


func draw(elapsed_sim_s: float) -> void:
	if _quality == 0:
		return
	if elapsed_sim_s > 0.0 and is_finite(elapsed_sim_s):
		_elapsed += elapsed_sim_s
	_soil.refresh(_elapsed)
	_deck.refresh(_elapsed)


func clear() -> void:
	for i in 4:
		separate(i)
	_elapsed = 0.0
	_last_splat = -INF
	_soil.erase()
	_deck.erase()


func _exit_tree() -> void:
	clear()
	for previous: Dictionary in _replacements:
		if is_instance_valid(previous.batch):
			previous.batch.multimesh.mesh = previous.mesh
			previous.batch.extra_cull_margin = previous.margin
			previous.batch.remove_meta("grass_wind_max_displacement_m")
	if is_instance_valid(_static_grass):
		_static_grass.remove_meta("grass_wind")
	_replacements.clear()


## The GPU redraws a bounded number of stamped sections into a moving map.
## Coordinates are in world metres, so snapping and replay never shift old
## tracks. Rotate blocks to keep newer crossings above earlier impressions.
class StampMap:
	const BLOCKS := 4
	const LIFE := 30.0
	var materials: Array[ShaderMaterial] = []
	var viewport: SubViewport
	var painter: ShaderMaterial
	var batches: Array[MultiMeshInstance2D] = []
	var block := 0
	const CAPACITY := 256
	var writes := 0
	var span := 0.0
	var focus := Vector2.ZERO
	var region := Vector4.ZERO
	var last_stamp := -INF
	var last_draw := -INF
	var dirty := false

	func bind(material: ShaderMaterial) -> void:
		if material not in materials:
			materials.append(material)

	func create(owner: Node3D, quality: int, belt: bool, deck: bool) -> void:
		viewport = SubViewport.new()
		viewport.disable_3d = true
		viewport.transparent_bg = true
		viewport.gui_disable_input = true
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		painter = ShaderMaterial.new()
		painter.shader = load("res://vehicles/ground/tread_stamp.gdshader")
		painter.set_shader_parameter("belt", belt)
		set_detail(quality, deck)
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		for j in BLOCKS:
			var batch := MultiMeshInstance2D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_2D
			mm.use_custom_data = true
			mm.use_colors = true
			mm.mesh = quad
			mm.instance_count = CAPACITY
			mm.visible_instance_count = 0
			batch.multimesh = mm
			batch.material = painter
			batches.append(batch)
			viewport.add_child(batch)
		owner.add_child(viewport)

	func set_detail(tier: int, deck: bool) -> void:
		if viewport == null:
			return
		var size_px := 256 << tier
		if deck:
			size_px = mini(size_px, 1024)
		viewport.size = Vector2i(size_px, size_px)
		span = 8.0 if deck else 4.0 + 4.0 * tier
		painter.set_shader_parameter("tread_detail", 0.33 * tier)
		dirty = true

	func push(xf: Transform2D, data: Color, response: Color, follow := true) -> void:
		var slot := writes % CAPACITY
		if slot == 0:
			block = floori(float(writes) / CAPACITY) % BLOCKS
			viewport.move_child(batches[block], -1)
		var mm := batches[block].multimesh
		mm.set_instance_transform_2d(slot, xf)
		mm.set_instance_custom_data(slot, data)
		mm.set_instance_color(slot, response)
		mm.visible_instance_count = slot + 1
		if follow:
			focus = xf.origin
		writes += 1
		last_stamp = data.r
		dirty = true

	func erase() -> void:
		if viewport == null:
			return
		for batch in batches:
			batch.multimesh.visible_instance_count = 0
		for mat in materials:
			if mat.get_shader_parameter("wheel_marks") == viewport.get_texture():
				mat.set_shader_parameter("wheel_region", Vector4.ZERO)
				mat.set_shader_parameter("wheel_marks", null)
		region = Vector4.ZERO
		writes = 0
		dirty = false
		last_draw = -INF
		last_stamp = -INF

	func refresh(elapsed: float) -> void:
		if writes == 0:
			return
		if elapsed - last_stamp >= LIFE:
			erase()
			return
		if not dirty and elapsed - last_draw < 0.1:
			return
		var scale := float(viewport.size.x) / span
		var origin := focus.round() - 0.5 * span * Vector2.ONE
		var next := Vector4(origin.x, origin.y, 1.0 / span, 1.0 / scale)
		if region != next:
			region = next
			viewport.canvas_transform = Transform2D(Vector2.RIGHT * scale, Vector2.DOWN * scale, -origin * scale)
			for mat in materials:
				mat.set_shader_parameter("wheel_marks", viewport.get_texture())
				mat.set_shader_parameter("wheel_region", region)
		painter.set_shader_parameter("elapsed", elapsed)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		last_draw = elapsed
		dirty = false
