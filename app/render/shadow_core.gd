## One aircraft depth map for real flight. Borrow the silhouette viewport and
## articulated casters, then return them intact on a settings change.
extends RefCounted

const DepthShader := preload("res://render/shadow_core_depth.gdshader")
const ScreenShader := preload("res://render/shadow_core_receiver.gdshader")
const EXTENSION := "res://native/shadow_core/shadow_core.gdextension"
const SIZE := 1024

var _fitter: RefCounted
var _plane: Mesh
var _planar_material: Material
var _msaa: Viewport.MSAA
var _screen: ShaderMaterial
var _size: Vector2i


static func ensure_native() -> bool:
	if not ClassDB.class_exists(&"OpenRCShadowCore") and FileAccess.file_exists(EXTENSION):
		GDExtensionManager.load_extension(EXTENSION)
	return ClassDB.class_exists(&"OpenRCShadowCore") and ClassDB.can_instantiate(&"OpenRCShadowCore")


func _init() -> void:
	if ensure_native():
		_fitter = ClassDB.instantiate(&"OpenRCShadowCore")


func native_fit() -> bool:
	return _fitter != null


func fit(pose: Transform3D, box: AABB, sun: Vector3, pixels := SIZE) -> PackedVector4Array:
	var relative := Transform3D(pose.basis, Vector3.ZERO) * box
	if native_fit():
		return _fitter.call("fit_aircraft", sun, pose.origin, relative, pixels)
	# Source checkouts without the extension still use the same depth passes.
	# A conservative unsnapped sphere replaces the C++ cascade fit.
	var w := -sun.normalized()
	if w.is_zero_approx() or w.y > 0.5:
		return PackedVector4Array()
	var k := w.x / (1.0 - w.y)
	var u := Vector3(1.0 - w.x * k, w.x, -w.z * k).normalized()
	var rows := PackedVector4Array()
	for axis: Vector3 in [u, w.cross(u), w]:
		var row := axis / (relative.size.length() + 0.04)
		rows.append(Vector4(row.x, row.y, row.z, 0.5 - row.dot(relative.get_center())))
	return rows


func _install(projector: Node) -> void:
	var receiver: MeshInstance3D = projector.receiver
	var viewport: SubViewport = projector.viewport
	_plane = receiver.mesh
	_planar_material = receiver.material_override
	_msaa = viewport.msaa_3d
	_size = viewport.size
	viewport.msaa_3d = Viewport.MSAA_DISABLED # averaging encoded depth destroys it
	viewport.size = Vector2i(SIZE, SIZE)
	projector.set_mask_shader(DepthShader)
	_screen = install_screen(receiver)
	_screen.set_shader_parameter("light_map", viewport.get_texture())
	var carrier := projector.get_parent()
	if carrier.has_meta("club_shadow_map"):
		carrier.get_meta("club_shadow_map").bind_aircraft(receiver)


static func install_screen(receiver: MeshInstance3D) -> ShaderMaterial:
	var screen := ShaderMaterial.new()
	screen.shader = ScreenShader
	screen.render_priority = -100
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	receiver.mesh = quad
	receiver.transform = Transform3D.IDENTITY
	receiver.material_override = screen
	receiver.ignore_occlusion_culling = true
	receiver.custom_aabb = AABB(-Vector3.ONE * 50000.0, Vector3.ONE * 100000.0)
	return screen


func restore(projector: Node) -> void:
	if _screen == null:
		return
	var receiver: MeshInstance3D = projector.receiver
	var carrier := projector.get_parent()
	if carrier.has_meta("club_shadow_map"):
		carrier.get_meta("club_shadow_map").bind_aircraft(null)
	receiver.mesh = _plane
	receiver.material_override = _planar_material
	receiver.custom_aabb = AABB()
	receiver.ignore_occlusion_culling = false
	projector.viewport.msaa_3d = _msaa
	projector.viewport.size = _size
	projector.set_mask_shader(projector.MaskShader)
	_screen = null


func update(projector: Node, pose: Transform3D, box: AABB, sun: Vector3, opacity: float) -> bool:
	var rows := fit(pose, box, sun)
	if rows.size() != 3:
		return false
	if _screen == null:
		_install(projector)
	for index in 3:
		var key: StringName = [&"light_u", &"light_v", &"light_z"][index]
		projector._set_mask_parameter(key, rows[index])
		_screen.set_shader_parameter(key, rows[index])
	projector._set_mask_parameter("aircraft_basis", pose.basis)
	_screen.set_shader_parameter("aircraft_origin", pose.origin)
	_screen.set_shader_parameter("opacity", opacity)
	return true
