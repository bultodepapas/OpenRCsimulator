## RCV-33. Owned by a single Drive scene, downstream of final tick acceptance.
extends Node3D

const Transport := preload("res://vehicles/ground/surface_transport.gd")
const Tracks := preload("res://vehicles/ground/surface_tracks.gd")
const Dynamics := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Frames := preload("res://render/frames.gd")
const Effects := preload("res://vehicles/ground/ground_effects.gd")
const Nitro := preload("res://vehicles/ground/monster_car_2_model.gd")
const CORNERS := ["FL", "FR", "RL", "RR"]

var transport: Transport
var tracks: Tracks
var quality := 0
var throw_level := PackedFloat64Array([0, 0, 0, 0])
# Accepted kinematics for the spray pool. The spin axis points left in the solver.
var hubs_world := PackedVector3Array()
var hub_velocities := PackedVector3Array()
var right_axes := PackedVector3Array()
var ground_planes: Array[Plane] = []
var rim_speed := PackedFloat64Array()
var gravity := 9.80665
var sample_valid := false
var throwing := false
var _has_shell := false
var _model: Dictionary
var _vehicle: Node3D
var _road: Callable
var _radius := 0.0
var _load := 0.0
var _belt := false
var _widths := PackedFloat64Array()
var _hubs := PackedVector3Array()
var _receivers: Array[GeometryInstance3D] = []
var _materials: Array[ShaderMaterial] = []
var _shell: ShaderMaterial
var _tires: Array[ShaderMaterial] = []
var _chunks: MultiMeshInstance3D
var _arms: Array[MeshInstance3D] = []
var _anchors: Array[PackedVector3Array] = []
var _last_tick := -1
var _bound := false
var _surfaces := PackedStringArray(["", "", "", ""])
var _points := PackedVector3Array()
var _directions := PackedVector3Array()


func setup(visual: Dictionary, model: Dictionary, road: Callable, field: Node3D, track: Node3D, tier: int) -> void:
	_road = road
	_vehicle = visual.root
	_belt = visual.has("belt_speed_mps")
	_has_shell = visual.nodes.has("Body")
	hubs_world.resize(4)
	hub_velocities.resize(4)
	right_axes.resize(4)
	ground_planes.resize(4)
	rim_speed.resize(4)
	quality = tier
	tracks = Tracks.new()
	add_child(tracks)
	tracks.setup(field, track, quality, _belt)
	_points.resize(4)
	_directions.resize(4)
	_shell = ShaderMaterial.new()
	_shell.shader = load("res://vehicles/ground/surface_coat.gdshader")
	rebind_model(model)
	_shell.set_shader_parameter("detail", quality)
	for part: Variant in visual.get("body_nodes", []):
		_receiver(part, _shell)
	for key: String in ["Body", "Frame", "Bumper_F", "Bumper_R"]:
		_receiver(visual.nodes.get(key), _shell)
	var nitro_parts: Dictionary = visual.get("_mesh_nodes", {})
	_receiver(nitro_parts.get("Chasis_Placa"), _shell)
	for i in 4:
		var wheel := visual.nodes[CORNERS[i] + "_WheelMesh"] as MeshInstance3D
		# The shortest dimension of a tire's local box is its axle width.
		# Rotating that box into chassis space would bake steering into the print.
		var dimensions := wheel.get_aabb().size * wheel.global_basis.get_scale().abs()
		var width := dimensions[dimensions.min_axis_index()]
		_widths.append(visual.belt_width_m if _belt else clampf(width, 0.35 * _radius, 1.4 * _radius))
		var tire := _shell.duplicate() as ShaderMaterial
		tire.set_shader_parameter("wheel", i)
		_tires.append(tire)
		_receiver(wheel, tire)
		if _belt and i < 2:
			var side := "L" if i == 0 else "R"
			for key: String in ["Belt_", "Sprocket_", "Idler_"]:
				_receiver(visual.nodes.get(key + side), tire)
		var arm := visual.nodes.get(CORNERS[i] + "_ArmLower") as MeshInstance3D
		if _belt:
			var station: String = CORNERS[i].right(1) + ("_front" if i < 2 else "_rear")
			arm = visual.nodes.get("Arm_" + station)
		elif not nitro_parts.is_empty():
			arm = nitro_parts.get("Brazo_Inferior_" + Nitro.AXLE_SUFFIXES[i])
			_receiver(nitro_parts.get("Brazo_Superior_" + Nitro.AXLE_SUFFIXES[i]), _shell)
		elif arm == null:
			arm = visual.nodes.get(CORNERS[i] + "_Lower")
		_arms.append(arm)
		_receiver(arm, _shell)
		for suffix: String in ["_ArmUpper", "_Damper", "_ShockA_Body", "_ShockB_Body"]:
			_receiver(visual.nodes.get(CORNERS[i] + suffix), _shell)
	for part: Variant in visual.get("running_gear", []):
		_receiver(part, _shell)
	if quality >= 2:
		_build_chunks()


## A garage experiment can replace mass, gravity and the centre of gravity.
## The installed rig stays the same. Recompute its datum and normalization.
func rebind_model(model: Dictionary) -> void:
	_model = model
	_radius = model.tire_radius_m
	gravity = model.gravity_m_per_s2
	_load = maxf(0.01, (model.sprung_mass_kg * 0.25 + model.unsprung_mass_kg) * gravity)
	if transport == null:
		transport = Transport.new(model, _has_shell)
	else:
		transport.configure(model, _has_shell)
	_hubs.resize(4)
	for i in 4:
		_hubs[i] = Vector3(model.corner_y_m[i] + model.get("cg_right_from_datum_m", 0.0),
			-model.wheel_center_rest_below_chassis_datum_m,
			-model.corner_x_m[i] - model.get("cg_forward_from_datum_m", 0.0))
	_shell.set_shader_parameter("hubs", _hubs)
	_shell.set_shader_parameter("radius_m", _radius)
	for tire in _tires:
		tire.set_shader_parameter("radius_m", _radius)


func _receiver(part: Variant, material: ShaderMaterial) -> void:
	if part is GeometryInstance3D and not _receivers.has(part) and part.material_overlay == null:
		_receivers.append(part)
		_materials.append(material)


func _bind(on: bool) -> void:
	if on == _bound:
		return
	for i in _receivers.size():
		var part := _receivers[i]
		if not is_instance_valid(part):
			continue
		if on and part.material_overlay == null:
			part.material_overlay = _materials[i]
		elif not on and part.material_overlay == _materials[i]:
			part.material_overlay = null
	_bound = on


func _exit_tree() -> void:
	_bind(false)


func set_quality(level: int) -> void:
	quality = level
	_shell.set_shader_parameter("detail", level)
	for material in _tires:
		material.set_shader_parameter("detail", level)
	tracks.set_quality(level)
	if _chunks != null:
		_chunks.free()
		_chunks = null
	if level >= 2:
		_build_chunks()


func clean() -> void:
	transport.stocks.fill(0.0)
	interrupt()
	_bind(false)
	if _chunks != null:
		_chunks.multimesh.visible_instance_count = 0


func interrupt() -> void:
	throw_level.fill(0)
	sample_valid = false
	throwing = false
	_last_tick = -1
	for i in 4:
		tracks.separate(i)


func reset() -> void:
	clean()
	tracks.clear()


static func _axes(v: PackedFloat64Array) -> Vector3:
	return Vector3(v[1], -v[2], -v[0])


func accept(tick: int, state: PackedFloat64Array, telemetry: Dictionary) -> void:
	tracks.advance(Transport.DT)
	if tick != _last_tick + 1:
		interrupt()
	var geometry := Dynamics._corner_geometry(state, _model, state[Dynamics.STEER],
		state[Dynamics.STEER_RATE], 0.0, Dynamics.CornerDetail.WATER)
	if not geometry.ok:
		interrupt()
		return
	var pose := Transform3D(Frames.quat_to_render(state.slice(6, 10)), Vector3(state[1], -state[2], -state[0]))
	var env: Dictionary = telemetry.environment
	for i in 4:
		var hub: Vector3 = pose * _axes(geometry.hub_position_body[i])
		var axle := pose.basis * _axes(geometry.spin_axis_body[i])
		hubs_world[i] = hub
		right_axes[i] = -axle
		rim_speed[i] = state[Dynamics.WHEEL_SPIN + i] * _radius
		var normal := Vector3.UP
		var support := float(telemetry.wheel_load_n[i])
		var immersion := float(env.wheel_submersion[i])
		var mud := float(env.wheel_mud[i])
		var dust := 0.0
		_surfaces[i] = ""
		if support > 0.0 and telemetry.wheel_in_contact[i] != 0:
			# The visual road has the immutable course but no scenery collision queries.
			var road: Dictionary = _road.call(-hub.z, hub.x)
			for box: Dictionary in road.get("walls", []):
				if box.get("driveable", false) and Dynamics._above_deck(state, _model, box, geometry):
					road = Dynamics.deck_surface(road, box, -hub.z, hub.x)
			_surfaces[i] = road.get("surface_id", "")
			mud = maxf(mud, float(road.get("mud_fraction", 0.0)))
			if _surfaces[i] == "bridge_deck":
				immersion = 0.0
				mud = 0.0
			dust = Effects._surface_dust_factor(_surfaces[i])
			normal = _axes(road.normal_ned)
			_points[i] = hub - normal * ((hub.y - float(road.height_m)) * normal.y)
			ground_planes[i] = Plane(normal, _points[i])
		else:
			support = 0
			mud = 0.0
			ground_planes[i] = Plane(Vector3.UP, hub.y - _radius)
		_directions[i] = axle.cross(normal).normalized()
		var velocity := pose.basis * _axes(geometry.hub_speed_body[i])
		hub_velocities[i] = velocity
		var ratio := clampf(state[13 + i] / maxf(0.001, _model.travel_bump_m), 0, 1)
		transport.set_wheel(i, _radius, state[21 + i], velocity.dot(_directions[i]),
			telemetry.wheel_slip_speed_m_per_s[i], support / _load, mud, dust, immersion, ratio)
	if not transport.step():
		interrupt()
		return
	_last_tick = tick
	sample_valid = true
	throwing = false
	for i in 4:
		var b := i * Transport.STRIDE
		var thrown := transport.stocks[b + Transport.THROWN]
		throw_level[i] = clampf(thrown * 145.0, 0.0, 1.0)
		throwing = throwing or throw_level[i] >= 0.001
		if _surfaces[i].is_empty():
			tracks.separate(i)
		else:
			tracks.stamp(i, _points[i], _directions[i], _widths[i], telemetry.wheel_load_n[i],
				telemetry.wheel_slip_speed_m_per_s[i], transport.stocks[b], transport.stocks[b + Transport.FILM],
				_surfaces[i], state[Dynamics.WHEEL_ANGLE + i], transport.stocks[b + Transport.WIPED])


func land(point: Vector3, velocity: Vector3, radius: float) -> void:
	if radius < 0.09 * _radius or not tracks.can_splatter():
		return
	var road: Dictionary = _road.call(-point.z, point.x)
	# The launch tangent is local. Reject hits across a break in slope,
	# a second road layer or open water.
	if not road.get("in_bounds", true) or float(road.get("water_depth_m", 0.0)) > 0.0 \
			or absf(point.y - float(road.height_m)) > 0.5 * _radius:
		return
	for box: Dictionary in road.get("walls", []):
		if box.get("driveable", false):
			return
	tracks.splatter(point, velocity, radius)


func draw(_dt: float) -> void:
	tracks.draw(0.0)
	var layers := PackedVector4Array()
	var covered := false
	var dust := Vector4.ZERO
	var reverse := Vector4.ZERO
	for i in 4:
		var b := i * Transport.STRIDE
		var s := transport.stocks
		var coat := Vector4(s[b], s[b + 1], s[b + 2], s[b + 3])
		dust[i] = s[b + Transport.FINE_DUST]
		reverse[i] = s[b + Transport.REVERSE_PANEL]
		layers.append(coat)
		covered = covered or dust[i] > 0.001 or coat.length_squared() > 0.000001
	_bind(covered)
	if not covered:
		if _chunks != null:
			_chunks.multimesh.visible_instance_count = 0
		return
	_shell.set_shader_parameter("vehicle_from_world", _vehicle.global_transform.affine_inverse())
	_shell.set_shader_parameter("reverse_panel", reverse)
	_shell.set_shader_parameter("stores", layers)
	_shell.set_shader_parameter("fine_dust", dust)
	for material in _tires:
		material.set_shader_parameter("stores", layers)
		material.set_shader_parameter("fine_dust", dust)
	if _chunks != null:
		_draw_chunks(layers)

# Cache actual vertices on the moving lower arm. Sample only on first entry
# to Medium or High. Missing geometry leaves the part with surface coating only.

func _arm_anchors(i: int) -> PackedVector3Array:
	var arm := _arms[i]
	var sites := PackedVector3Array()
	if arm == null or arm.mesh == null or arm.mesh.get_surface_count() == 0:
		return sites
	var points: PackedVector3Array = arm.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if points.is_empty():
		return sites
	var local := arm.global_transform.affine_inverse() * _vehicle.global_transform
	var side := signf(_hubs[i].x)
	var stride := maxi(1, points.size() >> 9)
	for j in 16:
		var target := _hubs[i] + _radius * Vector3(-side * (0.18 + 0.14 * (j % 4)), 0.06,
			0.67 * sin(2.4 * j))
		target.x -= side * _widths[i] * 0.5
		var query := local * target
		var best := points[0]
		for k in range(0, points.size(), stride):
			if points[k].distance_squared_to(query) < best.distance_squared_to(query):
				best = points[k]
		if not sites.has(best):
			sites.append(best)
	return sites


func _build_chunks() -> void:
	if _anchors.is_empty():
		for i in 4:
			_anchors.append(_arm_anchors(i))
	_chunks = MultiMeshInstance3D.new()
	_chunks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	var lump := SphereMesh.new()
	lump.radius = 1
	lump.height = 2
	lump.radial_segments = 7
	lump.rings = 4
	batch.mesh = lump
	batch.instance_count = 16 if quality == 2 else 64
	batch.visible_instance_count = 0
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.roughness = 0.76
	_chunks.multimesh = batch
	_chunks.material_override = finish
	add_child(_chunks)


func _draw_chunks(layers: PackedVector4Array) -> void:
	_chunks.global_transform = _vehicle.global_transform
	var batch := _chunks.multimesh
	var count := 0
	for i in 4:
		var fill := clampf((layers[i].y - 0.035) * 1.8, 0.0, 1.0)
		if fill <= 0.0 or _anchors[i].is_empty() or not _arms[i].is_visible_in_tree():
			continue
		var arm := _vehicle.global_transform.affine_inverse() * _arms[i].global_transform
		var slots := mini(_anchors[i].size(), batch.instance_count >> 2)
		for j in ceili(fill * slots):
			var offset := arm * _anchors[i][j]
			var size := _radius * clampf(fill * slots - j, 0, 1)
			var shape := Basis(Vector3.RIGHT, 1.7 * j).scaled(Vector3(0.12, 0.14, 0.19) * size)
			batch.set_instance_transform(count, Transform3D(arm.basis.orthonormalized() * shape, offset))
			batch.set_instance_color(count, Color("825534").lerp(Color("432815"), layers[i].w))
			count += 1
	batch.visible_instance_count = count
