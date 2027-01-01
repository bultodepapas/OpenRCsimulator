## One aircraft depth map for real flight. Borrow the silhouette viewport and
## articulated casters, then return them intact on a settings change.
extends RefCounted

const DepthShader := preload("res://render/shadow_core_depth.gdshader")
const ScreenShader := preload("res://render/shadow_core_receiver.gdshader")
const EXTENSION := "res://native/shadow_core/shadow_core.gdextension"
const SIZE := 1024

var rows := PackedVector4Array()
var _fitter: RefCounted
var _plane: Mesh
var _planar_material: Material
var _msaa: Viewport.MSAA
var _screen: ShaderMaterial
var _size: Vector2i
var _opacity := -1.0
var _profile: Dictionary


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
	var result := PackedVector4Array()
	for axis: Vector3 in [u, w.cross(u), w]:
		var row := axis / (relative.size.length() + 0.04)
		result.append(Vector4(row.x, row.y, row.z, 0.5 - row.dot(relative.get_center())))
	return result


# Sweep the whole caster along the light. Each frustum plane restricts the
# same travel interval. Empty corners of the enclosing AABB cannot cast.
static func relevant(camera: Camera3D, bounds: AABB, sun: Vector3, range_m: float) -> bool:
	if camera == null or sun.y < 0.001:
		return true
	if has_secondary_view(camera):
		return true
	var ray := -sun.normalized()
	var offset := camera.get_camera_transform().origin - bounds.get_center()
	# Clip the ray against the receiver range enlarged by the caster radius.
	# Opaque receivers can also lie below the field datum.
	var radius := range_m + bounds.size.length() * 0.5
	var along := offset.dot(ray)
	var chord_squared := radius * radius - (offset - ray * along).length_squared()
	if chord_squared < 0.0:
		return false
	var half_chord := sqrt(chord_squared)
	var first := maxf(0.0, along - half_chord)
	var last := along + half_chord
	return first <= last and intersects_view(camera, bounds, ray, first, last)


static func has_secondary_view(camera: Camera3D) -> bool:
	# The lake reflection has an independent frustum and shares layer 1.
	return camera.get_tree().has_group(&"secondary_shadow_views")


# A zero ray tests just the actual planar receiver (including its blur border).
static func intersects_view(camera: Camera3D, box: AABB, ray := Vector3.ZERO,
		first := 0.0, last := 0.0) -> bool:
	return intersects_frustum(camera.get_frustum(), box, ray, first, last)


static func intersects_frustum(planes: Array[Plane], box: AABB, ray := Vector3.ZERO,
		first := 0.0, last := 0.0) -> bool:
	var center := box.get_center()
	var half := box.size * 0.5
	for plane in planes:
		var outside := plane.distance_to(center) - plane.normal.abs().dot(half) - 0.002
		var slope := plane.normal.dot(ray)
		if slope < 0.0:
			first = maxf(first, -outside / slope)
		elif slope > 0.0:
			last = minf(last, -outside / slope)
		elif outside > 0.0:
			return false
		if first > last:
			return false
	return true


static func configure_screen(screen: ShaderMaterial, profile: Dictionary) -> void:
	screen.set_shader_parameter("range_m", profile.range_m)
	screen.set_shader_parameter("soft_field", profile.soft)


func _install(projector: Node) -> void:
	var receiver: MeshInstance3D = projector.receiver
	var viewport: SubViewport = projector.viewport
	_plane = receiver.mesh
	_planar_material = receiver.material_override
	_msaa = viewport.msaa_3d
	_size = viewport.size
	viewport.msaa_3d = Viewport.MSAA_DISABLED # averaging encoded depth destroys it
	projector.set_mask_shader(DepthShader)
	_screen = install_screen(receiver)
	_screen.set_shader_parameter("light_map", viewport.get_texture())
	var carrier := projector.get_parent()
	if carrier.has_meta("club_shadow_map"):
		carrier.get_meta("club_shadow_map").bind_aircraft(receiver)


static func depth_viewport(parent: Node, pixels: int) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(pixels, pixels)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(viewport)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 180.0
	camera.position = Vector3(0, 50, 34)
	camera.rotation_degrees.x = -90.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	viewport.add_child(camera)
	return viewport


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


func update_receiver(profile: Dictionary, opacity: float) -> void:
	if _profile != profile:
		configure_screen(_screen, profile)
		_profile = profile
	if _opacity != opacity:
		_screen.set_shader_parameter("opacity", opacity)
		_opacity = opacity


func update(projector: Node, pose: Transform3D, box: AABB, sun: Vector3, opacity: float) -> bool:
	var profile: Dictionary = projector.core_profile
	var pixels: int = profile.player
	rows = fit(pose, box, sun, pixels)
	if rows.size() != 3:
		return false
	if _screen == null:
		_install(projector)
	if projector.viewport.size.x != pixels:
		projector.viewport.size = Vector2i(pixels, pixels)
	update_receiver(profile, opacity)
	for index in 3:
		var key: StringName = [&"light_u", &"light_v", &"light_z"][index]
		projector._set_mask_parameter(key, rows[index])
		_screen.set_shader_parameter(key, rows[index])
	projector._set_mask_parameter("aircraft_basis", pose.basis)
	_screen.set_shader_parameter("aircraft_origin", pose.origin)
	return true
