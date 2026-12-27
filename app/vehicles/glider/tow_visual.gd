## SG-10. One accepted pair drives the stock tug, cable and pilot framing.
extends RefCounted

const Builder := preload("res://render/airplane.gd")
const Camera := preload("res://render/pilot_camera.gd")
const Frames := preload("res://render/frames.gd")
const Spec := preload("res://spec.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")
const TUGS := {
	"turbo_lumber_evolution": "turbo-lumber-evolution",
	"stik_electric_6s": "stik-electric-6s",
}
const SEGMENTS := 24

var error := ""
var plane: Node3D
var _root: Node3D
var _view := {}
var _cg := Vector3.ZERO
var _span := 0.0
var _position := Vector3.ZERO
var _phase := 0.0
var _time := 0.0
var _released_at := -1.0
var _cable: MeshInstance3D
var _mesh := ImmediateMesh.new()


func build(world: Node3D, aircraft_id: String, model: Dictionary) -> bool:
	dispose()
	error = ""
	if not TUGS.has(aircraft_id):
		error = "Unknown tow aircraft " + aircraft_id
		return false
	var id: String = TUGS[aircraft_id]
	_view = Builder.build(id, model.propulsion.diameter)
	if _view.is_empty():
		error = "Tug visual unavailable for " + id
		return false
	var datum := Builder.datum(id)
	_cg = Frames.cg_in_model_frame(model.cg_le, datum.x, datum.y)
	_span = model.reference.b
	plane = _view.root
	# Preserve the stock root name even when both models are named airplane.
	_root = Node3D.new()
	_root.name = "Aerotow"
	world.add_child(_root)
	_root.add_child(plane)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cable = MeshInstance3D.new()
	_cable.name = "Towline"
	_cable.mesh = _mesh
	_cable.material_override = material
	_cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(_cable)
	return true


func dispose() -> void:
	if is_instance_valid(_root): _root.free()
	_root = null
	plane = null
	_cable = null
	_mesh.clear_surfaces()
	_view = {}
	_phase = 0.0
	_time = 0.0
	_released_at = -1.0


func update(tug_body: PackedFloat64Array, line: Dictionary, rpm: float, surfaces_deg: Dictionary, time_s: float) -> void:
	_position = Frames.ned_to_render([tug_body[0], tug_body[1], tug_body[2]])
	plane.transform = Frames.root_transform(Frames.quat_to_render(tug_body.slice(6, 10)), _position, _cg)
	if time_s < _time:
		_phase = 0.0
		_released_at = -1.0
	var elapsed := maxf(0.0, time_s - _time)
	_phase = fposmod(_phase + TAU * rpm * elapsed / 60.0, TAU)
	_time = time_s
	_view.propeller.rotation.z = _phase * float(_view.get("propeller_spin_sign", 1.0))
	Builder.apply_surfaces(_view, Surfaces.hinge_rotations_from_surfaces(surfaces_deg))
	_cable.visible = line.attached
	if not line.attached:
		if _released_at < 0.0: _released_at = time_s
		return
	_released_at = -1.0
	_draw_line(Frames.ned_to_render(Array(line.a)), Frames.ned_to_render(Array(line.b)), line.length_m, line.tension)


func _draw_line(a: Vector3, b: Vector3, length_m: float, tension: float) -> void:
	_mesh.clear_surfaces()
	var separation := a.distance_to(b)
	if separation < 0.001: return
	# The parabolic small-sag approximation is a visual cue only. The physics
	# and clearance checks use the actual hooks and admitted length.
	var sag := 0.0 if tension > 0.0 else sqrt(0.375 * separation * maxf(0.0, length_m - separation))
	var direction := (a - b) / separation
	var side := direction.cross(Vector3.UP).normalized()
	if side.is_zero_approx(): side = Vector3.RIGHT
	var down := direction.cross(side)
	_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in SEGMENTS + 1:
		var t := float(i) / SEGMENTS
		_mesh.surface_set_color(Color("fc6724") if i % 4 == 0 else Color("ffe59b"))
		_mesh.surface_add_vertex(b.lerp(a, t) + down * (4.0 * sag * t * (1.0 - t)))
	_mesh.surface_end()
	# Short fluorescent streamer trailing from the line just ahead of the nose.
	var fraction := minf(0.5, 0.52 / separation)
	var tie := b.lerp(a, fraction) + down * (4.0 * sag * fraction * (1.0 - fraction))
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 9:
		var t := float(i) / 8.0
		var edge := tie - direction * (0.28 * t) + down * (0.09 * t)
		edge += side * (0.035 * t * sin(11.0 * t - 32.0 * _time))
		_mesh.surface_set_color(Color("fff8dd") if i in [2, 3] else Color("ff4207"))
		_mesh.surface_add_vertex(edge)
		_mesh.surface_add_vertex(edge + down * (0.09 * (1.0 - 0.7 * t)))
	_mesh.surface_end()
	# Mark the two eyes on the removable connector at their physical endpoints.
	_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for hook: Vector3 in [a, b]:
		_mesh.surface_set_color(Color("ff5609"))
		for i in 10:
			for j in 2:
				var angle := TAU * (i + j) / 10.0
				_mesh.surface_add_vertex(hook + (direction * cos(angle) + down * sin(angle)) * 0.022)
	_mesh.surface_end()


## Keep the pilot at the field station. On release, ease the aim and zoom back
## to the solo glider on the same clock as the aircraft.
func aim(camera: Camera3D, glider_pos: Vector3, glider_transform: Transform3D, inspect: bool, span: float) -> void:
	var weight := 1.0 if _released_at < 0.0 else 1.0 - smoothstep(0.0, 0.85, _time - _released_at)
	if inspect:
		# Three-quarter chase view. Keep the horizon level and look along
		# the line, then return to the glider heading after separation.
		var forward := -glider_transform.basis.z
		var along := forward.lerp((_position - glider_pos).normalized(), weight)
		along.y = 0
		if along.length_squared() < 0.0001: along = Vector3.FORWARD
		along = along.normalized()
		var right := along.cross(Vector3.UP)
		camera.position = glider_pos + (right * 1.25 + Vector3.UP * 0.85 - along * 2.35) * span
		camera.look_at(glider_pos + along * span * (0.5 + 1.35 * weight), Vector3.UP)
		Camera.set_fov_if_changed(camera, 39.0)
		return
	var target := glider_pos.lerp(_position, 0.5 * weight)
	Camera.aim(camera, target, glider_transform, false, span, Spec.CAMERA.fov_deg, false)
	# A stock 30 px solo target hides the cable and wing attitude in a turn.
	var solo := Camera.auto_fov(span, camera.position.distance_to(target), 120.0, 1080.0, Spec.CAMERA.fov_deg, 1.25)
	if weight <= 0.0:
		Camera.set_fov_if_changed(camera, solo)
		return
	var size := camera.get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	var radius := 0.6 * maxf(span, _span)
	var tangent := 0.0
	for point: Vector3 in [glider_pos, _position]:
		var p := camera.to_local(point)
		var extent := maxf(absf(p.y) + radius, (absf(p.x) + radius) / maxf(aspect, 0.1))
		tangent = maxf(tangent, extent / maxf(0.1, -p.z - radius))
	var pair_fov := minf(100.0, rad_to_deg(2.0 * atan(1.2 * tangent)))
	Camera.set_fov_if_changed(camera, lerpf(solo, maxf(solo, pair_fov), weight))
