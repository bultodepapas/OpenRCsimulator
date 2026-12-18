## Shared render-only liquid tank. The hull and the water mesh share an orthonormal
## pond frame, with XZ tangent to the free surface and Y against gravity.
extends RefCounted

const WATER := preload("res://assets/vehicle-paints/rc-blimp-5m/pond_surface.gdshader")
const DETAIL := preload("res://render/scene_detail.gd")
# Plane heights in metres at local up.z = -1 ... 1 in 1/32 increments.
# Invert the integrated circular segments of the 33-station hull profile
# at the level-rest fill of 0.145 m. Axisymmetry removes roll from the table.
const COOLANT_LEVELS := [
	1.023965, 0.991947, 0.960544, 0.929206, 0.897904, 0.866635, 0.835404, 0.804215,
	0.773068, 0.741969, 0.710925, 0.679949, 0.649051, 0.618244, 0.587547, 0.556989,
	0.526598, 0.496403, 0.466447, 0.436777, 0.40745, 0.378561, 0.35022, 0.322574,
	0.295794, 0.270093, 0.245728, 0.222977, 0.202176, 0.18366, 0.167754, 0.154774,
	0.145, 0.138612, 0.135518, 0.134805, 0.135868, 0.138574, 0.142788, 0.148352,
	0.155068, 0.16278, 0.171333, 0.180562, 0.19036, 0.200622, 0.211255, 0.222187,
	0.233358, 0.244725, 0.256257, 0.267932, 0.279732, 0.291643, 0.30365, 0.315744,
	0.327911, 0.340145, 0.352437, 0.364781, 0.377166, 0.389585, 0.402035, 0.41452,
	0.427451,
]
var _reactor: bool
var _previous_pitch := 0.0
var _last_frame := Basis.IDENTITY
var _last_flow := Vector3.ZERO
var _glass_id := 0
var velocity := Vector3.ZERO
var _root: Node3D
var _surface: ShaderMaterial
var _last_tick := -1
var _previous := Vector3.ZERO
var _tilt := Vector3.ZERO
var _rate := Vector3.ZERO


func _init(model: Node3D, reactor := false) -> void:
	_root = model.get_parent()
	_reactor = reactor
	var fine := DETAIL.level() != "low"
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.06, 5.16)
	if reactor:
		# Small ripples use analytical shading normals. Keep the denser
		# pond grid for the larger waves that carry the floating props.
		plane.subdivide_width = 9 if fine else 5
		plane.subdivide_depth = 63 if fine else 39
	else:
		plane.subdivide_width = 12 if fine else 6
		plane.subdivide_depth = 96 if fine else 48
	_surface = ShaderMaterial.new()
	_surface.shader = WATER
	_surface.render_priority = 3
	_surface.set_shader_parameter("fine_detail", fine)
	_surface.set_shader_parameter("reactor", reactor)
	plane.material = _surface
	var water := _mesh(model, plane, "Coolant" if reactor else "Water")
	# Rotation happens in the vertex shader, including steep banks.
	water.custom_aabb = AABB(Vector3(-0.55,-0.55,-2.58), Vector3(1.1,1.1,5.16))


func _mesh(parent: Node3D, mesh: Mesh, title: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _fallback(tick: int) -> Vector3:
	var steps := tick - _last_tick
	if steps == 0:
		return _tilt
	if _last_tick < 0 or steps < 0 or steps > 60:
		_rate = Vector3.ZERO
		_tilt = Vector3.ZERO
	else:
		var drive := (velocity - _previous) * (240.0 / (9.81 * steps))
		drive.y = 0
		drive = drive.limit_length(0.24)
		for i in steps:
			_rate += ((drive - _tilt)*36.0 - _rate*4.8)/240.0
			_tilt += _rate/240.0
	_previous = velocity
	_last_tick = tick
	return _tilt


static func _coolant_level(normal_z: float) -> float:
	var station := clampf((normal_z + 1.0)*32.0, 0.0, 64.0)
	var i := mini(int(station), 63)
	return lerpf(COOLANT_LEVELS[i], COOLANT_LEVELS[i+1], station-i)


# Portable equivalent of OpenRCPaintMotion::coolant. A given instance
# uses only one liquid model, so both can use the same history storage.
func _coolant_fallback(axis: Vector3, tick: int) -> Vector4:
	var steps := tick - _last_tick
	if steps == 0:
		return Vector4(_tilt.x, _tilt.z, _rate.x, _rate.z)
	if _last_tick < 0 or steps < 0 or steps > 60:
		_tilt = Vector3.ZERO
		_rate = Vector3.ZERO
	else:
		var a := (velocity - _previous) * (240.0 / steps)
		var gravity := clampf(9.81 + a.y, 3.0, 18.0)
		a.y = 0
		var drive := (a / gravity).limit_length(0.36)
		var longitudinal := Vector3(axis.x, 0, axis.z)
		var carry := longitudinal * (0.32 * (axis.y - _previous_pitch) / steps)
		for i in steps:
			var error := drive - _tilt
			var correction := _rate * 2.6 - error * 31.0
			_rate += (error * 34.0 - _rate * 4.0 + longitudinal * longitudinal.dot(correction)) / 240.0
			_tilt = (_tilt + _rate / 240.0 - carry).limit_length(0.48)
	_previous = velocity
	_previous_pitch = axis.y
	_last_tick = tick
	return Vector4(_tilt.x, _tilt.z, _rate.x, _rate.z)


func update(glass: ShaderMaterial, tick: int, driver: RefCounted) -> void:
	var tilt: Vector3
	var current := Vector3.ZERO
	var inverse := _root.basis.inverse()
	if _reactor:
		var axis := _root.basis.z
		var state: Vector4 = driver.coolant(velocity, axis, tick) if driver != null and driver.has_method("coolant") else _coolant_fallback(axis, tick)
		tilt = Vector3(state.x, 0, state.y)
		current = inverse * Vector3(state.z, 0, state.w)
	else:
		tilt = driver.slosh(velocity, tick) if driver != null and driver.has_method("slosh") else _fallback(tick)
	var up := inverse * (Vector3.UP + tilt).normalized()
	var across := up.cross(Vector3.BACK)
	if across.length_squared() < 0.0001:
		across = Vector3.RIGHT
	across = across.normalized()
	var frame := Basis(across, up, across.cross(up))
	# Preview and steady flight often only advance the wave phase.
	# Workshop can swap glass even at a frozen tick. Initialize its copy.
	var id := glass.get_instance_id()
	var replaced := _glass_id != id
	if replaced or frame != _last_frame:
		glass.set_shader_parameter(&"pond_basis",frame)
		_surface.set_shader_parameter(&"pond_basis",frame)
		_last_frame = frame
	if _reactor:
		var flow := Vector3(current.dot(frame.x), current.dot(frame.z), _coolant_level(up.z))
		if replaced or flow != _last_flow:
			glass.set_shader_parameter(&"coolant_flow", flow)
			_surface.set_shader_parameter(&"coolant_flow", flow)
			_last_flow = flow
	_glass_id = id
	_pose(glass.get_shader_parameter("motion"),frame)


func _pose(m: Vector4, frame: Basis) -> void:
	_surface.set_shader_parameter(&"motion", m)
