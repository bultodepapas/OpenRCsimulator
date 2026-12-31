## X-PERC-9.4c. One aircraft-only feed on a fixed physical screen. Both eyes
## see the same texture from their own projections. Never steer the XR camera.
extends "magnifier.gd"

const Shadow := preload("res://render/shadow.gd")
# Distances on the physical screen. The wider return margin keeps a small
# lean or tracking jitter from repeatedly restarting the feed at an edge.
const HIDE_MARGIN_M := 0.015
const RETURN_MARGIN_M := 0.060
const OFFSET := Vector3(0.58, -0.42, -1.65)
const SIDE_M := 0.42
const RESOLUTION := 256

var screen := MeshInstance3D.new()
var _occluded := false
var _bounds := AABB()
var _sun: DirectionalLight3D
var _added_sun_layer := false


func _init(station: Transform3D, sun: DirectionalLight3D) -> void:
	name = "VRSpotter"
	mode = "on"
	_sun = sun
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * SIDE_M
	screen.mesh = quad
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	screen.layers = 1 # Never draw the screen into its own camera.
	screen.transform = station * Transform3D(Basis.looking_at(OFFSET), OFFSET)
	add_child(screen)


func _ready() -> void:
	_create_feed(self)
	_viewport.size = Vector2i.ONE * RESOLUTION
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = _viewport.get_texture()
	screen.material_override = material


func update(main_camera: Camera3D, target: Vector3, span: float, root: Node, active: bool) -> void:
	if root != _tagged or not active:
		_occluded = false
	if root != _tagged and root is Node3D:
		_bounds = Shadow.model_bounds(root)
	if active:
		_occluded = not root is Node3D or not _clear_for_both_eyes(main_camera, root)
	super.update(main_camera, target, span, root, active and not _occluded)


func _clear_for_both_eyes(head: Camera3D, model: Node3D) -> bool:
	var local := screen.global_transform.affine_inverse()
	var actor := local * model.global_transform
	var center := actor * _bounds.get_center()
	var radius := 0.5 * (_bounds.size * actor.basis.get_scale()).length()
	var eyes := local * head.global_transform
	var edge := SIDE_M * 0.5 + (RETURN_MARGIN_M if _occluded else HIDE_MARGIN_M)
	if not center.is_finite() or not is_finite(radius) or radius <= 0.0:
		return false
	if head is XRCamera3D:
		var xr := XRServer.primary_interface as OpenXRInterface
		if xr == null or not xr.is_initialized():
			return false
		var offsets := xr.get_camera_offsets(&"head")
		return offsets.size() == 2 and _clear(eyes * offsets[0].origin, center, radius, edge) \
			and _clear(eyes * offsets[1].origin, center, radius, edge)
	# The headset-free camera has no runtime offsets. Match the 64 mm simulator.
	return _clear(eyes * (Vector3.LEFT * 0.032), center, radius, edge) \
		and _clear(eyes * (Vector3.RIGHT * 0.032), center, radius, edge)


## Screen coordinates, with the eye on the positive Z side. Each edge and
## the eye define a plane. The bounding sphere must lie wholly outside one
## of those four planes, or entirely on the pilot's side of the screen.
static func _clear(eye: Vector3, center: Vector3, radius: float, edge: float) -> bool:
	if not eye.is_finite() or eye.z <= 0.0:
		return false
	if center.z > radius:
		return true
	var depth := eye.z - center.z
	if depth <= radius:
		return false
	for axis in 2:
		var projected := eye.z * center[axis] - eye[axis] * center.z
		var gap := absf(projected) - edge * depth
		var slope := eye[axis] - signf(projected) * edge
		if gap > 0.0 and gap * gap > radius * radius * (eye.z * eye.z + slope * slope):
			return true
	return false


func _layout(_main_camera: Camera3D) -> void:
	# The station stays fixed even when the pilot leans or looks away.
	pass


func _set_visible(on: bool) -> void:
	super._set_visible(on)
	screen.visible = on
	if is_instance_valid(_sun):
		if on and (_sun.layers & LAYER) == 0:
			_sun.layers |= LAYER
			_added_sun_layer = true
		elif not on and _added_sun_layer:
			_sun.layers &= ~LAYER
			_added_sun_layer = false


func _exit_tree() -> void:
	_set_visible(false)
	super._exit_tree()
