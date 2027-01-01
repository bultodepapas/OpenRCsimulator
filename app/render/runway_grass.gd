## Club's short turf. The five draw windows share two immutable grids. Their origins
## snap to the same world lattice so only transforms and a few uniforms ever move.
extends Node3D

const Atmosphere := preload("res://render/atmosphere.gd")
const Layers := preload("res://scenery/ambient/layers.gd")
const ShadowCore := preload("res://render/shadow_core.gd")
const SHADER := preload("res://render/runway_grass.gdshader")
const STRIP := Rect2(-50.0, -21.0, 100.0, 12.0)
const VERGE := 1.58
const BLADE_AREA := Rect2(-50.0, -21.0 - VERGE, 100.0, 12.0 + 2.0 * VERGE)
const GRID := 48
# Exact binary fractions keep the same roots as adjacent windows snap.
const PITCH := 0.015625
const FOREGROUND_PITCH := 0.0234375
const TRICYCLE_PITCH := 0.01953125
const TAILDRAGGER_PITCH := 0.03125
const CLOSE_GRID := 20
const CLOSE_PITCH := 0.009765625
const DENSE_PIXELS_PER_M := 200.0
const TYRES := [&"tyre_a", &"tyre_b", &"tyre_c"]
const AXLES := [&"axle_a", &"axle_b", &"axle_c"]

var _field: Node3D
var _camera: Camera3D
var _wheels: Array[Node3D] = []
var _sizes: Array[Vector2] = []
var _tyres: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _axles: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _ground: ShaderMaterial
var _material: ShaderMaterial
var _propeller: Node3D
var _radius := 0.0
var _cutting := false
var _balance := 0.0
var _meadow: Node3D
var _access := Rect2()
var _patches: Array[MultiMeshInstance3D] = []
var _windows: Array[Vector4] = []
var _armed := false
var _active := false
var _weight := 0.0


## Both stock builders put the rubber on surface zero, centred on the X axle.
## Read that surface once at opt-in. Whole-mesh bounds would include hub bolts.
static func tyre_size(wheel: Node3D, key: String) -> Vector2:
	var tyre := wheel.get_node_or_null("wheel_" + key + "_tire") as MeshInstance3D
	if tyre == null:
		tyre = wheel.get_node_or_null("nosewheel" if key == "nose" else "gear_" + key) as MeshInstance3D
	if tyre == null or tyre.mesh == null or tyre.mesh.get_surface_count() == 0:
		return Vector2.ZERO
	var surface := RenderingServer.mesh_get_surface(tyre.mesh.get_rid(), 0)
	var bounds: AABB = surface.get("aabb", AABB())
	return Vector2(bounds.size.y * 0.5, bounds.size.x)


static func install(field: Node3D, camera: Camera3D, gear: Dictionary, track: Dictionary = {},
		propeller: Node3D = null, radius := 0.0) -> Node3D:
	if not field.get_meta("surfaces_consolidated", false):
		return null
	var ground: ShaderMaterial
	for mat: ShaderMaterial in field.get_meta("lighting_materials", []):
		if mat.shader == Atmosphere.GROUND_SHADER:
			ground = mat
			break
	if ground == null:
		return null
	var grass := new()
	for key: String in ["left", "right", "nose" if gear.has("nose") else "tail"]:
		var wheel := gear.get(key) as Node3D
		var size := tyre_size(wheel, key) if wheel != null else Vector2.ZERO
		if not size.is_finite() or size.x <= 0.0 or size.y <= 0.0:
			grass.free()
			return null
		grass._wheels.append(wheel)
		grass._sizes.append(size)
	grass.name = "InteractiveRunwayGrass"
	grass._field = field
	grass._camera = camera
	grass._ground = ground
	grass._propeller = propeller
	grass._radius = radius
	# Keep all three wheels in the broad patch and cover the Stik's low
	# propeller. The Extra's third wheel is behind its mains.
	grass._balance = 0.72 if gear.has("nose") else 0.38
	grass._build(TRICYCLE_PITCH if gear.has("nose") else TAILDRAGGER_PITCH)
	if not track.is_empty():
		# The only circuit feature reaching this strip is its access ramp.
		# Cover the whole raised shoulder, including the feathered soil edge.
		var access: Dictionary = track.access
		var shoulder := float(track.shoulder_m)
		var bounds := Vector4(access.east_m, 0.5 * access.width_m + shoulder,
			access.north_min_m - shoulder, access.north_max_m + shoulder)
		grass._access = Rect2(bounds.x - bounds.y, -bounds.w, 2.0 * bounds.y, bounds.w - bounds.z)
		ground.set_shader_parameter(&"runway_access", bounds)
		grass._material.set_shader_parameter(&"runway_access", bounds)
	# Static scenery traversals (especially the incremental sun skyline) must
	# never retain these transient, shader-positioned meshes across a toggle.
	field.add_child(grass, false, Node.INTERNAL_MODE_BACK)
	grass._meadow = field.get_node_or_null("RunwayMeadow") as Node3D
	if grass._meadow != null:
		grass._meadow.visibility_changed.connect(grass._sync_meadow)
		grass._sync_meadow()
	return grass


func _sync_meadow() -> void:
	_material.set_shader_parameter(&"meadow_accents", _meadow.is_visible_in_tree())


## Two jointed leaves and four short, single-triangle shoots share a crown.
## Each vertex encodes side, distance along the leaf and leaf index.
static func _tuft() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for leaf in 2:
		for row in 3:
			for side in [-1.0, 1.0]:
				surface.add_vertex(Vector3(side, row * 0.5, leaf))
		for section in 2:
			for index in [0, 1, 2, 2, 1, 3]:
				surface.add_index(leaf * 6 + section * 2 + index)
	for shoot in 4:
		surface.add_vertex(Vector3(-1.0, 0.0, shoot + 2))
		surface.add_vertex(Vector3(1.0, 0.0, shoot + 2))
		surface.add_vertex(Vector3(0.0, 1.0, shoot + 2))
		for index in 3:
			surface.add_index(12 + shoot * 3 + index)
	return surface.commit()


static func _grid(mesh: ArrayMesh, side: int, pitch: float) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	var extent := side * pitch * 0.5
	# Include the root jitter, spread and a fully bent 96 mm tip before XZ scaling.
	var reach := extent + 1.16 * pitch + 0.10
	batch.custom_aabb = AABB(Vector3(-reach, 0, -reach), Vector3(reach * 2.0, 0.10, reach * 2.0))
	var data := PackedFloat32Array()
	data.resize(12 * side * side)
	var i := 0
	# Four mirrored, equal-size lattices. The first is a complete sparse LOD.
	for rank in 4:
		for z in range(rank >> 1, side, 2):
			for x in range(rank & 1, side, 2):
				var p := Vector2(x + 0.5, z + 0.5) - Vector2.ONE * (side * 0.5)
				# Lower bound on border() in pitches after a one-pitch snap
				# and 0.58 of jitter. Even the widest random fringe cannot reach these corners.
				var r := (p.abs() - Vector2.ONE * 1.58).max(Vector2.ZERO)
				if lerpf(maxf(r.x, r.y), r.length(), 0.65) >= 0.93 * side * 0.5:
					continue
				data[i] = 1.0
				data[i + 5] = 1.0
				data[i + 10] = 1.0
				data[i + 3] = p.x * pitch
				data[i + 11] = p.y * pitch
				i += 12
	data.resize(i)
	batch.instance_count = i / 12
	batch.buffer = data
	return batch


func _build(aircraft_pitch: float) -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"dense_ppm", DENSE_PIXELS_PER_M)
	var mesh := _tuft()
	var broad := _grid(mesh, GRID, PITCH)
	var close := _grid(mesh, CLOSE_GRID, CLOSE_PITCH)
	_material.set_shader_parameter(&"sparse_count", broad.instance_count >> 2)
	for i in 5:
		var patch := MultiMeshInstance3D.new()
		patch.name = ["Aircraft", "Foreground", "Left", "Right", "Steering"][i]
		patch.visible = false
		patch.multimesh = broad if i < 2 else close
		# Spread the foreground over more of the image with the same immutable grid.
		if i < 2:
			var spacing := (aircraft_pitch if i == 0 else FOREGROUND_PITCH) / PITCH
			patch.scale = Vector3(spacing, 1.0, spacing)
		patch.material_override = _material
		patch.layers = Layers.PRIMARY
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(patch)
		patch.set_instance_shader_parameter(&"foreground", i == 1)
		patch.set_instance_shader_parameter(&"wheel_detail", i >= 2)
		_patches.append(patch)
		_windows.append(Vector4.ZERO)


func _exit_tree() -> void:
	sleep()
	_ground.set_shader_parameter(&"runway_access", Vector4.ZERO)


func sleep() -> void:
	_armed = false
	_hide_patches()
	_set_weight(0.0)


func _set_weight(value: float) -> void:
	if _weight != value:
		_weight = value
		_ground.set_shader_parameter(&"runway_response", value)
		_material.set_shader_parameter(&"height_weight", value)


func _hide_patches() -> void:
	if not _active:
		return
	_active = false
	_stop_cutting()
	for patch in _patches:
		patch.visible = false
	if is_instance_valid(_field):
		_field.get_meta("lighting_materials").erase(_material)


## Only inspect the draw windows at report time. Visibility alone cannot prove pixel coverage.
func snapshot() -> Dictionary:
	var tufts := 0
	var batches := 0
	for patch in _patches:
		if patch.is_visible_in_tree():
			batches += 1
			var count := patch.multimesh.visible_instance_count
			tufts += count if count >= 0 else patch.multimesh.instance_count
	return {armed = _armed, height_weight = _weight, visible_batches = batches, visible_tufts = tufts}


## The displayed contact set already includes the signed normal clearances in metres.
static func clearance(compressions: PackedFloat64Array) -> float:
	if compressions.size() != 3:
		return INF
	var h := INF
	for compression in compressions:
		if not is_finite(compression):
			return INF
		h = minf(h, -compression)
	return maxf(h, 0.0)


func _stop_cutting() -> void:
	if _cutting:
		_cutting = false
		_material.set_shader_parameter(&"prop_disc", Vector4.ZERO)


func _present_propeller(rpm: float) -> void:
	# Both supported props have two blades. Below half a revolution per
	# 240 Hz step a full disc would clip untouched sectors. Keep wash only.
	if not is_finite(rpm) or rpm < 7200.0 or not is_instance_valid(_propeller) \
			or not _propeller.is_inside_tree() or not _propeller.is_visible_in_tree():
		_stop_cutting()
		return
	var shaft := _propeller.global_transform
	var hub := shaft.origin
	var axis := shaft.basis.z.normalized()
	var low := hub.y - _radius * sqrt(maxf(0.0, 1.0 - axis.y * axis.y))
	# Reject a ground strike and skip the common case of a clear prop on
	# the mown strip. Allow for tilt and a 3 mm visual blade half-thickness.
	var mown := absf(hub.z - STRIP.get_center().y) + _radius + 0.13 < STRIP.size.y * 0.5
	if not shaft.is_finite() or axis.is_zero_approx() or not is_finite(_radius) or _radius <= 0.0 \
			or low <= 0.0 or low > (0.051 if mown else 0.101):
		_stop_cutting()
		return
	_cutting = true
	_material.set_shader_parameter(&"prop_disc", Vector4(hub.x, hub.y, hub.z, _radius))
	_material.set_shader_parameter(&"prop_axis", axis)


func present(compressions: PackedFloat64Array, rpm := 0.0) -> void:
	var h := clearance(compressions)
	if h >= 1.0 or not is_instance_valid(_camera) or not _camera.is_current():
		sleep()
		return
	if h >= 0.9:
		_hide_patches()
		_set_weight(0.0)
		return
	for wheel in _wheels:
		if not is_instance_valid(wheel) or not wheel.is_inside_tree() or not wheel.global_transform.is_finite():
			sleep()
			return
	var mains := (_wheels[0].global_position + _wheels[1].global_position) * 0.5
	var centre := Vector2(mains.x, mains.z)
	# Covers the installed gear, hub offset and the full 13-radius slipstream on both models.
	if not STRIP.grow(3.5).has_point(centre):
		sleep()
		return
	_armed = true
	_set_weight(1.0 - smoothstep(0.45, 0.90, h))
	var eye := _camera.global_position
	var viewport := _camera.get_viewport()
	var projection := _camera.get_camera_projection()
	var focal := 0.5 * viewport.get_visible_rect().size.y * viewport.scaling_3d_scale * absf(projection.y.y)
	var foreground := _foreground(eye, _camera.global_basis, projection)
	var steering := _wheels[2].global_position
	var planes := _camera.get_frustum()
	var aircraft := _place(0, centre.lerp(Vector2(steering.x, steering.z), _balance), eye, focal, planes)
	var front := _place(1, foreground, eye, focal, planes)
	if aircraft or front:
		var nearest := minf(eye.distance_to(_patches[0].position) - GRID * PITCH * _patches[0].scale.x * 0.72 if aircraft else INF,
			eye.distance_to(_patches[1].position) - GRID * FOREGROUND_PITCH * 0.72 if front else INF)
		var batch := _patches[0].multimesh
		var dense := nearest < focal / DENSE_PIXELS_PER_M
		var count := batch.instance_count if dense else batch.instance_count >> 2
		if batch.visible_instance_count != count:
			batch.visible_instance_count = count
	var detail := false
	for i in _wheels.size():
		var pos := _wheels[i].global_position
		if _place(2 + i, Vector2(pos.x, pos.z), eye, focal, planes):
			detail = true
	if not (aircraft or front or detail):
		_hide_patches()
		return
	if not _active:
		Atmosphere.update_ground_material(_material, _field.get_meta("lighting_snapshot", {}))
		_field.get_meta("lighting_materials").append(_material)
		_active = true
	_present_propeller(rpm)
	# Steering and suspension can move independently. A spinning wheel
	# usually keeps its axle, and a paused inspection keeps both values.
	for i in _wheels.size():
		var wheel := _wheels[i].global_transform
		var axis := wheel.basis.x.normalized()
		var tyre := Vector4(wheel.origin.x, wheel.origin.y, wheel.origin.z, _sizes[i].x)
		var axle := Vector4(axis.x, axis.y, axis.z, _sizes[i].y * 0.5)
		if _tyres[i] != tyre:
			_tyres[i] = tyre
			_material.set_shader_parameter(TYRES[i], tyre)
		if _axles[i] != axle:
			_axles[i] = axle
			_material.set_shader_parameter(AXLES[i], axle)


## At line-up the central ray meets the verge far down the strip. Use the
## nearest part of that edge inside the horizontal view, leaving a margin.
static func _foreground(eye: Vector3, basis: Basis, projection: Projection) -> Vector2:
	var look := -basis.z
	var edge := clampf(eye.z, STRIP.position.y, STRIP.end.y)
	var dz := edge - eye.z
	if absf(dz) < VERGE:
		# The ground directly under a chase camera is usually outside the frame.
		# Aim at the lower fifth of the screen and keep a little reach at tyre height.
		var ray := look - basis.y * (0.65 / maxf(absf(projection.y.y), 0.001))
		var reach := GRID * FOREGROUND_PITCH * 0.32
		if ray.y < -0.001 and eye.y > 0.0:
			reach = maxf(reach, -eye.y / ray.y)
		return Vector2(eye.x, eye.z) + Vector2(ray.x, ray.z) * reach
	var across := basis.x * (0.8 / maxf(absf(projection.x.x), 0.001))
	var near_x := INF
	for ray: Vector3 in [look - across, look, look + across]:
		if ray.z * dz <= 0.001:
			continue
		var dx := ray.x * dz / ray.z
		if (look - across).x * (look + across).x <= 0.0 and look.z * dz > 0.0:
			dx = 0.0
		if absf(dx) < absf(near_x):
			near_x = dx
	return Vector2(eye.x + near_x, edge) if is_finite(near_x) else Vector2(eye.x, eye.z)


func _place(index: int, focus: Vector2, eye: Vector3, focal: float, planes: Array[Plane]) -> bool:
	var patch := _patches[index]
	var close := index >= 2
	var pitch := CLOSE_PITCH if close else PITCH * patch.scale.x
	var extent := pitch * (CLOSE_GRID if close else GRID) * 0.5
	# A two-row snap keeps all four density ranks anchored to the same world points.
	var stride := 2.0 * pitch
	var at := Vector3(snappedf(focus.x, stride), 0, snappedf(focus.y, stride))
	var distance := maxf(0.01, eye.distance_to(at) - extent * 1.42)
	var limit := 0.003 / (0.42 if close else 0.2)
	# border() fades out before the extent. No root can survive inside a
	# fully covered window. Leave partial overlaps to the per-tuft mask.
	if distance > focal * limit or not BLADE_AREA.grow(extent).has_point(focus) \
			or (_access.size.x > 0.0 and _access.encloses(Rect2(focus, Vector2.ZERO).grow(extent))) \
			or not ShadowCore.intersects_frustum(planes, Transform3D(patch.basis, at) * patch.multimesh.custom_aabb):
		patch.visible = false
		return false
	if patch.position != at:
		patch.position = at
	var window := Vector4(focus.x, focus.y, pitch, extent)
	if _windows[index] != window:
		_windows[index] = window
		patch.set_instance_shader_parameter(&"window", window)
	patch.visible = true
	return true
