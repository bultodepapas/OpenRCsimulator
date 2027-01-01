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
var _strokes: Array[Stroke] = [Stroke.new(), Stroke.new(), Stroke.new(), Stroke.new()]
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


## Interactive turf can be toggled while a Drive stamp map is already live.
func bind_runway_grass(owner_node: Node3D, material: ShaderMaterial) -> void:
	if material in _soil.materials:
		return
	_soil.bind(material)
	if _soil.region.z > 0.0:
		material.set_shader_parameter(&"wheel_marks", _soil.viewport.get_texture())
		material.set_shader_parameter(&"wheel_region", _soil.region)
	owner_node.tree_exiting.connect(_unbind_runway_grass.bind(material), CONNECT_ONE_SHOT)


func _unbind_runway_grass(material: ShaderMaterial) -> void:
	_soil.materials.erase(material)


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


## Preallocate the main canvas during Drive loading. A layer without any
## receiver (including every layer at Off) needs no resources.
func prepare_maps() -> void:
	if _quality > 0 and not _soil.materials.is_empty() and _soil.viewport == null:
		_soil.create(self, _quality, _belt, false)


## Store both ends of the pending sweep. Only the newest accepted interval
## straddles a material boundary. The rest still belongs to the old surface.
class Stroke:
	var surface := ""
	var start := Vector2.ZERO
	var tip := Vector2.ZERO
	var heading := Vector2.ZERO
	var start_phase := 0.0
	var phase := 0.0
	var width := 0.0
	var load_n := 0.0
	var slip := 0.0
	var wet := 0.0
	var mud := 0.0
	var wiped := 0.0
	var last_motion := -INF

	func begin(point: Vector2, angle: float) -> void:
		start = point
		start_phase = angle
		wiped = 0.0
		slip = 0.0


func separate(i: int) -> void:
	var stroke := _strokes[i]
	if not stroke.surface.is_empty():
		_flush(stroke)
		stroke.surface = ""


## The final input is the mass transferred this tick in full-tread units.
## Direct visual fixtures can still specify a pigment fraction instead.
func stamp(i: int, point: Vector3, forward: Vector3, width: float, load_n: float,
		slip: float, mud: float, wet: float, surface: String, phase_rad: float, wiped := -1.0) -> void:
	var layer := _deck if surface == "bridge_deck" else _soil
	if _quality == 0 or layer.materials.is_empty() or load_n <= 0.0 or width <= 0.0 \
			or surface.is_empty() or not point.is_finite() or not forward.is_finite() \
			or not is_finite(phase_rad + slip + mud + wet + load_n + width + wiped):
		separate(i)
		return
	var tip := Vector2(point.x, point.z)
	var heading := Vector2(forward.x, forward.z).normalized()
	if heading.is_zero_approx():
		separate(i)
		return
	var stroke := _strokes[i]
	if stroke.tip.distance_squared_to(tip) >= 0.25 or (stroke.surface == "bridge_deck") != (surface == "bridge_deck"):
		separate(i)
	if stroke.surface.is_empty():
		stroke.begin(tip, phase_rad)
		stroke.last_motion = _elapsed
	else:
		# A short pivot can cut across untouched turf before the next 28 mm
		# stamp. Split turns of at least 60 degrees without normalizing twice.
		var incoming := stroke.tip - stroke.start
		var outgoing := tip - stroke.tip
		var length2 := incoming.length_squared()
		var step2 := outgoing.length_squared()
		var turn := stroke.phase - stroke.start_phase
		if step2 > 1e-10 or absf(phase_rad - stroke.phase) > 0.0002:
			stroke.last_motion = _elapsed
		var along := incoming.dot(outgoing)
		var corner := step2 > 1e-10 and (along < 0.0 or along * along <= 0.25 * length2 * step2)
		# Finish a short trailing section once when the vehicle stops. Otherwise
		# restarting seconds later paints the old approach with a fresh age.
		var stopped := _elapsed - stroke.last_motion >= 0.1
		if (length2 >= 0.003 * 0.003 and (stopped or corner)) \
				or (stroke.slip > 0.15 and absf(turn) > 0.05 and turn * (phase_rad - stroke.phase) < 0.0):
			_flush(stroke)
			stroke.begin(stroke.tip, stroke.phase)
	if not stroke.surface.is_empty() and stroke.surface != surface:
		# Approximate the crossing halfway between consecutive hub samples.
		# Split both phase and this tick's transfer, even for short sweeps.
		stroke.tip = stroke.tip.lerp(tip, 0.5)
		stroke.phase = lerpf(stroke.phase, phase_rad, 0.5)
		if wiped >= 0.0:
			wiped *= 0.5
			stroke.wiped += wiped
		_flush(stroke)
		stroke.begin(stroke.tip, stroke.phase)
	stroke.surface = surface
	stroke.heading = heading
	stroke.tip = tip
	stroke.phase = phase_rad
	stroke.width = width
	stroke.load_n = load_n
	stroke.slip = maxf(stroke.slip, absf(slip))
	stroke.mud = mud
	stroke.wet = wet
	stroke.wiped = stroke.wiped + wiped if wiped >= 0.0 else -1.0
	if stroke.start.distance_squared_to(tip) >= 0.028 * 0.028 \
			or (stroke.slip > 0.15 and absf(phase_rad - stroke.start_phase) > 0.45):
		_flush(stroke)
		stroke.begin(tip, phase_rad)


func _flush(stroke: Stroke) -> void:
	var start := stroke.start
	var travel := stroke.tip - start
	var length_m := travel.length()
	var spin := stroke.phase - stroke.start_phase
	var heading := stroke.heading
	var width := stroke.width
	if length_m < 0.012 and stroke.slip > 0.15 and absf(spin) > 0.05:
		# Positive rolling spin wipes backwards at the bottom of a stationary tire.
		travel = -heading * signf(spin) * width * 0.55
		start = stroke.tip - travel * 0.5
		length_m = travel.length()
	elif length_m < 0.0001:
		return
	var grass := stroke.surface in ["grass", "mown", "rough", "runway"]
	var soil := stroke.surface in ["rc_dirt", "dirt", "mud", "gravel"]
	var shear := smoothstep(0.08, 1.5, stroke.slip)
	var pressure := clampf(stroke.load_n / (6.0 + stroke.load_n), 0.0, 1.0)
	if not grass and not soil:
		pressure *= shear
	var axis := travel / length_m
	var lateral := Vector2(-heading.y, heading.x)
	# A broadside slide has a finite contact length even at 90 degrees.
	var projected := maxf(0.58, absf(axis.dot(heading)))
	var mud := stroke.mud
	if stroke.wiped >= 0.0:
		# Estimate the optical area covered by one full tread as 22 width².
		# Match the 4.5% wipe per radius on dry ground for width near radius.
		var area := width * projected * length_m
		mud = stroke.wiped * 22.0 * width * width / area
	if maxf(pressure, maxf(mud, stroke.wet)) < 0.01:
		return
	var across := Vector2(-axis.y, axis.x) * width * projected
	var tilt := lateral.dot(axis) * signf(heading.dot(axis)) * width
	across += axis * clampf(tilt, -length_m * 0.5, length_m * 0.5)
	# Neve uses 12 shoe pitches per sprocket turn. Estimate 18 tire blocks.
	var cycles := (12.0 if _belt else 18.0) / TAU
	var transform := Transform2D(across, travel + axis * 0.004, start + travel * 0.5)
	var data := Color(_elapsed, fposmod(stroke.start_phase * cycles, 1.0), spin * cycles, clampf(mud, 0.0, 1.0))
	var substrate := 1.0 if grass else (0.5 if soil else 0.0)
	var response := Color(pressure, clampf(stroke.wet, 0.0, 1.0), shear, substrate)
	var layer := _deck if stroke.surface == "bridge_deck" else _soil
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


func advance(elapsed_sim_s: float) -> void:
	if _quality > 0 and elapsed_sim_s > 0.0 and is_finite(elapsed_sim_s):
		_elapsed += elapsed_sim_s


func draw(elapsed_sim_s: float) -> void:
	if _quality == 0:
		return
	advance(elapsed_sim_s)
	_soil.refresh(_elapsed)
	_deck.refresh(_elapsed)


func clear() -> void:
	for stroke in _strokes:
		stroke.surface = ""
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
## tracks. Draw the shared ring in two ranges so newer crossings stay on top.
## Evict one stamp per write and fade stamps approaching the wrap point.
class StampMap:
	const CAPACITY := 1024
	# End of lay, end of water film, start of fading, end of stain (seconds).
	const STAGES := Vector4(6.0, 10.0, 20.0, 30.0)
	var materials: Array[ShaderMaterial] = []
	var viewport: SubViewport
	var stamps: MultiMesh
	var previous: MultiMeshInstance2D
	var recent: MultiMeshInstance2D
	var writes := 0
	var span := 0.0
	var focus := Vector2.ZERO
	var region := Vector4.ZERO
	var last_stamp := -INF
	var last_draw := -INF
	var settling_until := -INF
	var stain_times := PackedFloat32Array()
	var oldest_stain := 0
	var retire_at := -INF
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
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		stamps = MultiMesh.new()
		stamps.transform_format = MultiMesh.TRANSFORM_2D
		stamps.use_custom_data = true
		stamps.use_colors = true
		stamps.mesh = quad
		stamps.instance_count = CAPACITY
		stain_times.resize(CAPACITY)
		stamps.visible_instance_count = 0
		previous = _add_range(belt, true)
		previous.visible = false
		recent = _add_range(belt, false)
		set_detail(quality, deck)
		owner.add_child(viewport)

	func _add_range(belt: bool, older: bool) -> MultiMeshInstance2D:
		var painter := ShaderMaterial.new()
		painter.shader = load("res://vehicles/ground/tread_stamp.gdshader")
		painter.set_shader_parameter("belt", belt)
		painter.set_shader_parameter("older", older)
		painter.set_shader_parameter("capacity", CAPACITY)
		painter.set_shader_parameter("stages", STAGES)
		var batch := MultiMeshInstance2D.new()
		batch.multimesh = stamps
		batch.material = painter
		viewport.add_child(batch)
		return batch

	func set_detail(tier: int, deck: bool) -> void:
		if viewport == null:
			return
		var size_px := 256 << tier
		if deck:
			size_px = mini(size_px, 1024)
		viewport.size = Vector2i(size_px, size_px)
		span = 8.0 if deck else 4.0 + 4.0 * tier
		for batch: MultiMeshInstance2D in [previous, recent]:
			batch.material.set_shader_parameter("tread_detail", 0.33 * tier)
		dirty = true

	func push(xf: Transform2D, data: Color, response: Color, follow := true) -> void:
		var slot := writes % CAPACITY
		stamps.set_instance_transform_2d(slot, xf)
		stamps.set_instance_custom_data(slot, data)
		stamps.set_instance_color(slot, response)
		if writes < CAPACITY:
			stamps.visible_instance_count = slot + 1
		if follow:
			focus = xf.origin
		writes += 1
		last_stamp = data.r
		# Track conservative deadlines in O(1), without inspecting the GPU ring.
		# A short dry roll can retire as soon as the blades stand again. Keep
		# scrubs, substrate relief and secondary clods for the full stain life.
		var turf := response.a == 1.0 and data.g >= 0.0
		if turf:
			settling_until = maxf(settling_until, last_stamp + STAGES.x)
		if response.g > 0.0 and data.g >= 0.0:
			settling_until = maxf(settling_until, last_stamp + STAGES.y)
		var lasting := not turf or data.a > 0.0 or response.b > 0.5
		stain_times[slot] = last_stamp if lasting else -INF
		if lasting:
			retire_at = last_stamp + STAGES.w
		retire_at = maxf(retire_at, settling_until)
		dirty = true

	func erase() -> void:
		if viewport == null:
			return
		stamps.visible_instance_count = 0
		previous.visible = false
		for mat in materials:
			if mat.get_shader_parameter("wheel_marks") == viewport.get_texture():
				mat.set_shader_parameter("wheel_region", Vector4.ZERO)
				mat.set_shader_parameter("wheel_marks", null)
		region = Vector4.ZERO
		writes = 0
		dirty = false
		last_draw = -INF
		last_stamp = -INF
		settling_until = -INF
		oldest_stain = 0
		retire_at = -INF

	# Only visit a skipped slot once, after motion and recovery have stopped.
	# Use the rendered age so a time jump cannot freeze an expired stain into
	# the texture while a younger one is still waiting to fade.
	func _waiting_for_fade(elapsed: float) -> bool:
		oldest_stain = maxi(oldest_stain, writes - CAPACITY)
		while oldest_stain < writes:
			var born := stain_times[oldest_stain % CAPACITY]
			if born + STAGES.w > last_draw:
				return elapsed < born + STAGES.z
			oldest_stain += 1
		erase()
		return true

	func refresh(elapsed: float) -> void:
		if writes == 0:
			return
		if elapsed >= retire_at:
			erase()
			return
		if not dirty:
			if last_draw >= settling_until and _waiting_for_fade(elapsed):
				return
			if elapsed - last_draw < 0.1:
				return
			# Aging alone changes neither the world projection nor ring order.
			_redraw(elapsed)
			return
		var scale := float(viewport.size.x) / span
		# Keep more of the path behind the car. Recentre only when focus
		# leaves the middle 40% of the map, in exact texel increments.
		var center := focus
		if region.z > 0.0:
			var old_center := Vector2(region.x, region.y) + (0.5 / region.z) * Vector2.ONE
			var margin := 0.20 * span * Vector2.ONE
			center = old_center.clamp(focus - margin, focus + margin)
		var origin := center.snapped((span / 64.0) * Vector2.ONE) - 0.5 * span * Vector2.ONE
		var next := Vector4(origin.x, origin.y, 1.0 / span, 1.0 / scale)
		if region != next:
			region = next
			viewport.canvas_transform = Transform2D(Vector2.RIGHT * scale, Vector2.DOWN * scale, -origin * scale)
			for mat in materials:
				mat.set_shader_parameter("wheel_marks", viewport.get_texture())
				mat.set_shader_parameter("wheel_region", region)
		var split := (writes - 1) % CAPACITY + 1
		previous.visible = writes > CAPACITY and split < CAPACITY
		if previous.visible:
			previous.material.set_shader_parameter("split", split)
		recent.material.set_shader_parameter("split", split)
		_redraw(elapsed)

	func _redraw(elapsed: float) -> void:
		if previous.visible:
			previous.material.set_shader_parameter("elapsed", elapsed)
		recent.material.set_shader_parameter("elapsed", elapsed)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		last_draw = elapsed
		dirty = false
