## One camera-gated map for a moving Club cue. Borrow the visible mesh and
## its published uniforms, including mesh swaps, without advancing the wind.
extends RefCounted

const Core := preload("res://render/shadow_core.gd")
const WindShader := preload("res://render/shadow_core_wind.gdshader")
const Sock := preload("res://render/windsock_projected_shadow.gd")
const FLAG_INPUTS := ["cloth_points", "cloth_phase", "cloth_energy"]

var source: Node3D
var viewport: SubViewport
var rows := PackedVector4Array()
var redraw_count := 0
var _cloth: MeshInstance3D
var _hardware: Array[MeshInstance3D] = []
var _copies: Array[MeshInstance3D] = []
var _fabric_material: ShaderMaterial
var _signature: Array = []
var _projector: Node


func bind_flag(flag: MeshInstance3D) -> bool:
	if flag.mesh == null or not flag.material_override is ShaderMaterial or not flag.custom_aabb.has_volume():
		return false
	source = flag
	_cloth = flag
	return true


func bind_sock(projector: Node) -> bool:
	if not projector is Sock:
		return false
	source = projector.source
	_cloth = source.get_node_or_null("Fabric")
	var basket := source.get_node_or_null("Basket") as MeshInstance3D
	var support := source.get_node_or_null("Support") as MeshInstance3D
	if _cloth == null or basket == null or support == null or not source.has_meta("visual_bounds"):
		return false
	_hardware = [basket, support]
	_projector = projector
	return true


func _release() -> bool:
	if viewport != null and viewport.size.x > 2:
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		viewport.size = Vector2i(2, 2)
		_signature.clear()
	return false


func update(parent: Node, camera: Camera3D, fit: Core, sun: Vector3, profile: Dictionary) -> bool:
	if camera == null or not is_instance_valid(source) or not source.is_visible_in_tree() \
			or not is_instance_valid(_cloth) or (_projector != null and _projector.receiver.layers == 0):
		return _release()
	var pose := source.global_transform
	var box: AABB = _cloth.custom_aabb if source == _cloth else source.get_meta("visual_bounds")
	if not Core.relevant(camera, (pose * box).grow(0.05), sun, profile.range_m):
		return _release()
	var material := _cloth.get_active_material(0) as ShaderMaterial
	var inputs := [pose, box, sun, _cloth.mesh, _cloth.is_visible_in_tree()]
	for part in _hardware:
		inputs.append(part.transform)
		inputs.append(part.is_visible_in_tree())
	var parameters := FLAG_INPUTS if source == _cloth else Sock.POSE_UNIFORMS
	var first := inputs.size()
	for parameter: String in parameters:
		inputs.append(material.get_shader_parameter(parameter))
	# No flutter in a deflated sleeve. Keep the same resting tolerance as the planar mask.
	if source != _cloth:
		if float(inputs[first + 2]) <= Sock.FLUTTER_INFLATION_EPSILON:
			inputs[first + 3] = 0.0
		elif float(inputs[first + 3]) < 0.0:
			# Preserve the shader's negative selector, but invalidate on its actual clock.
			inputs.append(Sock.Clock.last_clock)
	if inputs == _signature:
		return true
	var pixels: int = profile.wind
	rows = fit.fit(pose, box, sun, pixels)
	if rows.size() != 3:
		return _release()
	if viewport == null:
		viewport = Core.depth_viewport(parent, pixels)
		_fabric_material = ShaderMaterial.new()
		_fabric_material.shader = WindShader
		_fabric_material.set_shader_parameter("flag", source == _cloth)
		if source != _cloth:
			for parameter: String in Sock.DIMENSION_UNIFORMS:
				_fabric_material.set_shader_parameter(parameter, material.get_shader_parameter(parameter))
		_add_copy(_cloth, _fabric_material)
		for part in _hardware:
			var rigid := ShaderMaterial.new()
			rigid.shader = Core.DepthShader
			rigid.set_shader_parameter("field_geometry", true)
			_add_copy(part, rigid)
	for index in parameters.size():
		_fabric_material.set_shader_parameter(parameters[index], inputs[first + index])
	# The basket already has the visible yaw in its transform. The sleeve's
	# shared deformation shader includes the yaw and the bearing offset.
	var relative := Transform3D(pose.basis, Vector3.ZERO)
	for index in _copies.size():
		var copy := _copies[index]
		var part := _cloth if index == 0 else _hardware[index - 1]
		copy.mesh = part.mesh
		copy.transform = relative if part == source else relative * part.transform
		copy.visible = part.is_visible_in_tree()
		for axis in 3:
			copy.material_override.set_shader_parameter(["light_u", "light_v", "light_z"][axis], rows[axis])
	viewport.size = Vector2i(pixels, pixels)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_signature = inputs
	redraw_count += 1
	return true


func _add_copy(part: MeshInstance3D, material: ShaderMaterial) -> void:
	var copy := MeshInstance3D.new()
	copy.name = part.name
	copy.material_override = material
	copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viewport.add_child(copy)
	_copies.append(copy)
