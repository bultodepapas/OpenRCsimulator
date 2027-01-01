## Club's short turf. The local draw windows share immutable grids. Their origins
## snap to the same world lattice so only transforms and a few uniforms ever move.
extends Node3D

const Detail := preload("res://render/field_detail_preferences.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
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
const APRON_PITCH := 0.0390625
const TRICYCLE_PITCH := 0.01953125
const TAILDRAGGER_PITCH := 0.03125
const CLOSE_GRID := 20
const CLOSE_PITCH := 0.009765625
const DENSE_PIXELS_PER_M := 200.0
const TYRES := [&"tyre_a", &"tyre_b", &"tyre_c", &"tyre_d"]
const AXLES := [&"axle_a", &"axle_b", &"axle_c", &"axle_d"]

var _field: Node3D
var _camera: Camera3D
var _wheels: Array[Node3D] = []
var _hub_offsets: Array[Vector3] = []
var _spin_axes: Array[int] = []
var _poses: Array[Transform3D] = []
var _launch := Rect2()
var _pad := Rect2()
var _rolling := false
var _belts := false
var _sizes: Array[Vector2] = []
var _tyres: Array[Vector4] = []
var _axles: Array[Vector4] = []
var _ground: ShaderMaterial
var _material: ShaderMaterial
var _propeller: Node3D
var _radius := 0.0
var _cutting := false
var _balance := 0.0
var _meadow: Node3D
var _access := Rect2()
var _broad: MultiMesh
var _sparse: MultiMesh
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
	var grass := new()
	for key: String in ["left", "right", "nose" if gear.has("nose") else "tail"]:
		var wheel := gear.get(key) as Node3D
		var size := tyre_size(wheel, key) if wheel != null else Vector2.ZERO
		if not size.is_finite() or size.x <= 0.0 or size.y <= 0.0:
			grass.free()
			return null
		grass._wheels.append(wheel)
		grass._sizes.append(size)
	grass._propeller = propeller
	grass._radius = radius
	grass._balance = 0.72 if gear.has("nose") else 0.38
	return _attach(grass, field, camera, track, TRICYCLE_PITCH if gear.has("nose") else TAILDRAGGER_PITCH)


## Use the posed mesh bounds. A nitro wheel's authored pivot and spin axis
## differ from the truck's, and steering and axle articulation are already drawn.
static func install_drive(field: Node3D, camera: Camera3D, track: Dictionary, visual: Dictionary, radius: float) -> Node3D:
	var nodes: Dictionary = visual.nodes
	var belts := visual.has("belt_speed_mps")
	var width := float(visual.get("belt_width_m", 0.0))
	var span := float(visual.get("rocker_span_m", 0.0))
	if belts:
		# The drivetrain's pitch radius is smaller than the roller-to-tread distance.
		radius = float(visual.get("contact_radius_m", 0.0))
		if not is_finite(width) or width <= 0.0 or not is_finite(span) or span <= 0.0:
			return null
	if not is_finite(radius) or radius <= 0.0:
		return null
	var grass := new()
	grass._rolling = true
	grass._belts = belts
	for corner: String in ["FL", "FR", "RL", "RR"]:
		var wheel := nodes.get(corner + "_WheelMesh") as MeshInstance3D
		if wheel == null or wheel.mesh == null:
			grass.free()
			return null
		grass._wheels.append(wheel)
		if belts:
			# WheelMesh is the articulated rocker. Anchor each end at its outer roller.
			grass._sizes.append(Vector2(radius, width))
			grass._hub_offsets.append(Vector3.FORWARD * span * (0.5 if corner.begins_with("F") else -0.5))
			grass._spin_axes.append(0)
			continue
		var box := wheel.get_aabb()
		var dimensions := box.size * wheel.global_basis.get_scale().abs()
		var axis := dimensions.min_axis_index()
		if not dimensions.is_finite() or dimensions[axis] <= 0.0:
			grass.free()
			return null
		grass._sizes.append(Vector2(radius, clampf(dimensions[axis], 0.35 * radius, 1.4 * radius)))
		grass._hub_offsets.append(box.get_center())
		grass._spin_axes.append(axis)
	return _attach(grass, field, camera, track, TAILDRAGGER_PITCH)


## The two Club courses share an east-facing start. Bound the mown apron
## inside the launch blocks, short of the arch and clear of the painted pad.
static func install_rotor(field: Node3D, camera: Camera3D, track: Dictionary, pad := Rect2()) -> Node3D:
	var grass := new()
	if pad.has_area():
		grass._pad = pad
		grass._launch = Rect2(pad.get_center() - Vector2(1.6, 1.65), Vector2(7.6, 3.3))
	return _attach(grass, field, camera, track, TRICYCLE_PITCH)


static func _attach(grass: Node3D, field: Node3D, camera: Camera3D, track: Dictionary, pitch: float) -> Node3D:
	if not field.get_meta("surfaces_consolidated", false):
		grass.free()
		return null
	var ground: ShaderMaterial
	for mat: ShaderMaterial in field.get_meta("lighting_materials", []):
		if mat.shader == Atmosphere.GROUND_SHADER:
			ground = mat
			break
	if ground == null:
		grass.free()
		return null
	grass.name = "InteractiveRunwayGrass"
	grass._field = field
	grass._camera = camera
	grass._ground = ground
	grass._build(pitch)
	grass.add_to_group(Detail.GRASS_LAYERS)
	grass.set_grass_level(Detail.grass_level)
	var launch: Rect2 = grass._launch
	if launch.has_area():
		grass._material.set_shader_parameter(&"launch_bounds", Vector4(launch.position.x, launch.position.y, launch.end.x, launch.end.y))
		var pad: Rect2 = grass._pad
		grass._material.set_shader_parameter(&"launch_pad", Vector4(pad.get_center().x, pad.get_center().y, pad.size.x * 0.5, pad.size.y * 0.5))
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


static func _grid(mesh: ArrayMesh, side: int, pitch: float, prefix: MultiMesh = null) -> MultiMesh:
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
	# Opposite parities first give Medium a checkerboard instead of stripes.
	for rank: int in [0, 3, 1, 2]:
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
	if prefix != null:
		# Keep the same lattice and INSTANCE_IDs at both densities. Build
		# the first rank once from CPU data before discarding the buffer.
		prefix.transform_format = batch.transform_format
		prefix.mesh = mesh
		prefix.custom_aabb = batch.custom_aabb
		prefix.instance_count = batch.instance_count >> 2
		prefix.buffer = data.slice(0, prefix.instance_count * 12)
	return batch


func _build(aircraft_pitch: float) -> void:
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"dense_ppm", DENSE_PIXELS_PER_M)
	var mesh := _tuft()
	_sparse = MultiMesh.new()
	_broad = _grid(mesh, GRID, PITCH, _sparse)
	var close := _grid(mesh, CLOSE_GRID, CLOSE_PITCH) if not _wheels.is_empty() else null
	_poses.resize(_wheels.size())
	_tyres.resize(_wheels.size())
	_axles.resize(_wheels.size())
	_material.set_shader_parameter(&"wheel_count", _wheels.size())
	_material.set_shader_parameter(&"belt_contact", _belts)
	_material.set_shader_parameter(&"sparse_count", _sparse.instance_count)
	var names := ["Vehicle", "Foreground", "FrontLeft", "FrontRight", "RearLeft", "RearRight"] if _rolling \
		else ["Aircraft", "Foreground", "Left", "Right", "Steering"]
	for i in 2 + _wheels.size():
		var patch := MultiMeshInstance3D.new()
		patch.name = names[i]
		patch.visible = false
		patch.multimesh = _broad if i < 2 else close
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


## Both grids keep the same roots and material across live quality changes.
## The distant prefix already contains just the first quarter.
func set_grass_level(level: String) -> void:
	var divisor := 4 if level == "low" else (2 if level == "medium" else 1)
	_broad.visible_instance_count = _broad.instance_count / divisor
	if _patches.size() > 2:
		var close := _patches[2].multimesh
		close.visible_instance_count = close.instance_count / divisor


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
	_present(clearance(compressions), Vector3.ZERO, rpm)


func present_rotor(position: Vector3, rest_height: float) -> void:
	_present(maxf(0.0, position.y - rest_height), position, 0.0)


func present_skids(position: Vector3, body: Basis, skids: Dictionary) -> void:
	if position.y > 1.0 + float(skids.reach_m):
		sleep()
		return
	var feet: PackedFloat64Array = skids.points_body_frd_m
	var lowest := INF
	for i in range(0, feet.size(), 3):
		var offset := body * Vector3(feet[i + 1], -feet[i + 2], -feet[i])
		lowest = minf(lowest, position.y + offset.y)
	_present(maxf(0.0, lowest), position, 0.0)


func present_drive(position: Vector3) -> void:
	# Reject distant vehicles before touching even the four wheel transforms.
	if not BLADE_AREA.grow(1.0).has_point(Vector2(position.x, position.z)):
		sleep()
		return
	_present(0.0, position, 0.0)


func _hub(i: int) -> Vector3:
	return _poses[i].origin


func _present(h: float, position: Vector3, rpm: float) -> void:
	if not position.is_finite() or not is_finite(h) or h >= 1.0 or not is_instance_valid(_camera) or not _camera.is_current():
		sleep()
		return
	if _rolling:
		h = INF
	for i in _wheels.size():
		var wheel := _wheels[i]
		if not is_instance_valid(wheel) or not wheel.is_inside_tree():
			sleep()
			return
		var pose := wheel.global_transform
		if not pose.is_finite():
			sleep()
			return
		if _rolling:
			pose.origin = pose * _hub_offsets[i]
			h = minf(h, pose.origin.y - _sizes[i].x)
		_poses[i] = pose
	if h >= 1.0:
		sleep()
		return
	if h >= 0.9:
		_hide_patches()
		_set_weight(0.0)
		return
	var centre := Vector2(position.x, position.z)
	if _wheels.size() == 3:
		var mains := (_hub(0) + _hub(1)) * 0.5
		var steering := _hub(2)
		centre = Vector2(mains.x, mains.z).lerp(Vector2(steering.x, steering.z), _balance)
	var launching := _launch.has_area() and _launch.grow(0.8).has_point(centre)
	if not launching and not STRIP.grow(3.5).has_point(centre):
		sleep()
		return
	_armed = true
	_set_weight(1.0 - smoothstep(0.45, 0.90, h))
	var eye := _camera.global_position
	var viewport := _camera.get_viewport()
	var projection := _camera.get_camera_projection()
	var focal := _focal_pixels(viewport, projection)
	var foreground := _foreground(eye, _camera.global_basis, projection)
	if _launch.has_area():
		# Spend the same number of tufts across more of the wide FPV lens.
		var spacing := (APRON_PITCH if launching else FOREGROUND_PITCH) / PITCH
		if _patches[1].scale.x != spacing:
			_patches[1].scale = Vector3(spacing, 1.0, spacing)
	if launching:
		# A tilted FPV lens looks above the horizon. Cover the edge of the
		# pad in its actual heading, without changing the lens or the aircraft.
		var look := -_camera.global_basis.z
		var toward := Vector2(look.x, look.z).normalized()
		var lens := Vector2(eye.x, eye.z)
		var ahead := clampf(eye.y, 0.32, 1.2)
		var distance := lens.distance_to(_pad.get_center())
		var rim := _pad.get_center() + toward * 1.28
		foreground = rim.lerp(lens + toward * ahead, smoothstep(0.12, 1.3, distance))
	var planes := _camera.get_frustum()
	var aircraft := _place(0, centre, eye, focal, planes)
	var front := _place(1, foreground, eye, focal, planes)
	var detail := false
	for i in _wheels.size():
		var pos := _hub(i)
		if _place(2 + i, Vector2(pos.x, pos.z), eye, focal, planes):
			detail = true
	if not (aircraft or front or detail):
		_hide_patches()
		return
	if not _active:
		Atmosphere.update_ground_material(_material, _field.get_meta("lighting_snapshot", {}))
		_field.get_meta("lighting_materials").append(_material)
		_active = true
	if _wheels.size() == 3:
		_present_propeller(rpm)
	# Steering and suspension can move independently. A spinning wheel
	# usually keeps its axle, and a paused inspection keeps both values.
	for i in _wheels.size():
		var wheel := _poses[i]
		var axis := wheel.basis[_spin_axes[i] if _rolling else 0].normalized()
		var tyre := Vector4(wheel.origin.x, wheel.origin.y, wheel.origin.z, _sizes[i].x)
		var axle := Vector4(axis.x, axis.y, axis.z, _sizes[i].y * 0.5)
		if _tyres[i] != tyre:
			_tyres[i] = tyre
			_material.set_shader_parameter(TYRES[i], tyre)
		if _axles[i] != axle:
			_axles[i] = axle
			_material.set_shader_parameter(AXLES[i], axle)


## Compare like units with VIEWPORT_SIZE in the vertex shader. A 4K window
## can still have a logical 1080-line UI canvas.
static func _focal_pixels(viewport: Viewport, projection: Projection) -> float:
	var output := Reconstruction.viewport_output_size(viewport)
	if output.y <= 0:
		output = Vector2i(viewport.get_visible_rect().size)
	var pixels := Reconstruction.nominal_input_size(output, viewport.scaling_3d_scale)
	return 0.5 * pixels.y * absf(projection.y.y)


## At line-up the central ray meets the verge far down the strip. Use the
## nearest part of that edge inside the horizontal view, leaving a margin.
static func _foreground(eye: Vector3, basis: Basis, projection: Projection) -> Vector2:
	var look := -basis.z
	var edge := clampf(eye.z, STRIP.position.y, STRIP.end.y)
	var dz := edge - eye.z
	# Blend the lower-screen target into the pilot's strip-edge target
	# over a window width. Roots stay anchored as the window crosses the lip.
	var span := GRID * FOREGROUND_PITCH
	var edge_weight := smoothstep(VERGE - 0.5 * span, VERGE + 0.5 * span, absf(dz))
	var low_ray := look - basis.y * (0.65 / maxf(absf(projection.y.y), 0.001))
	var reach := span * 0.32
	if low_ray.y < -0.001 and eye.y > 0.0:
		reach = maxf(reach, -eye.y / low_ray.y)
	var near_ground := Vector2(eye.x, eye.z) + Vector2(low_ray.x, low_ray.z) * reach
	if edge_weight == 0.0:
		return near_ground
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
	return near_ground.lerp(Vector2(eye.x + near_x, edge), edge_weight) if is_finite(near_x) else near_ground


func _place(index: int, focus: Vector2, eye: Vector3, focal: float, planes: Array[Plane]) -> bool:
	var patch := _patches[index]
	var close := index >= 2
	var pitch := CLOSE_PITCH if close else PITCH * patch.scale.x
	var extent := pitch * (CLOSE_GRID if close else GRID) * 0.5
	# A two-row snap keeps all four density ranks anchored to the same world points.
	var stride := 2.0 * pitch
	var at := Vector3(snappedf(focus.x, stride), 0, snappedf(focus.y, stride))
	# The shader computes pixels/metre at the lattice centre, before jitter.
	# Bound all centres by the outer half-cell on each axis. Unlike a sphere,
	# this keeps the full vertical separation for a camera above the grid.
	var outer := extent - 0.5 * pitch
	var dx := maxf(0.0, absf(eye.x - at.x) - outer)
	var dz := maxf(0.0, absf(eye.z - at.z) - outer)
	var nearest_sq := dx * dx + dz * dz + eye.y * eye.y
	# Round the cutoff outwards to cover differences in GPU view transforms.
	var limit := focal * 0.003 / (0.42 if close else 0.2) + 0.001
	# border() fades out before the extent. No root can survive inside a
	# fully covered window. Leave partial overlaps to the per-tuft mask.
	var apron := _launch.has_area() and _launch.grow(extent).has_point(focus)
	if nearest_sq > limit * limit or (not apron and not BLADE_AREA.grow(extent).has_point(focus)) \
			or (apron and _pad.encloses(Rect2(focus, Vector2.ZERO).grow(extent))) \
			or (_access.size.x > 0.0 and _access.encloses(Rect2(focus, Vector2.ZERO).grow(extent))) \
			or not ShadowCore.intersects_frustum(planes, Transform3D(patch.basis, at) * patch.multimesh.custom_aabb):
		patch.visible = false
		return false
	if not close:
		# One near window must not force the other to submit all four ranks.
		var dense := focal / DENSE_PIXELS_PER_M + 0.001
		var grid := _broad if nearest_sq < dense * dense else _sparse
		if patch.multimesh != grid:
			patch.multimesh = grid
	if patch.position != at:
		patch.position = at
	var window := Vector4(focus.x, focus.y, pitch, extent)
	if _windows[index] != window:
		_windows[index] = window
		patch.set_instance_shader_parameter(&"window", window)
	patch.visible = true
	return true
