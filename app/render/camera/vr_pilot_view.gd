## X-PERC-9. The station is fixed at the accepted runway bearing for the whole flight.
## Godot owns the two projections and every live camera transform, including while paused.
extends Node3D

const Frames := preload("res://render/frames.gd")
const Spec := preload("res://spec.gd")

var camera: Camera3D
var _simulated: bool
var _simulated_space: int
var _simulated_pose := Transform3D.IDENTITY
var _simulated_tracked := false
var _simulated_offset := Transform3D.IDENTITY
var _centered := false
var _previous_scale := 1.0
var _previous_picking := false
var _previous_listener: AudioListener3D


func _init(pilot: Dictionary, start: Vector3, simulated := false,
		simulated_space := XRInterface.XR_PLAY_AREA_STAGE) -> void:
	name = "VRPilotView"
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_simulated = simulated
	_simulated_space = simulated_space
	var eye := Frames.ned_to_render([pilot.north, pilot.east, float(pilot.down) - float(pilot.eye_height)])
	var bearing := start - eye
	bearing.y = 0.0
	transform = Transform3D(Basis.looking_at(bearing) if not bearing.is_zero_approx() else Basis.IDENTITY, eye)
	var origin: Node3D = self
	if _simulated:
		camera = Camera3D.new()
	else:
		origin = XROrigin3D.new()
		origin.name = "XROrigin3D"
		add_child(origin)
		camera = XRCamera3D.new()
	camera.name = "PilotCamera"
	camera.near = Spec.CAMERA.near
	camera.far = Spec.CAMERA.far
	camera.process_mode = Node.PROCESS_MODE_ALWAYS
	origin.add_child(camera)


func _ready() -> void:
	if not _simulated:
		_previous_scale = XRServer.world_scale
		XRServer.world_scale = 1.0
		(camera.get_parent() as XROrigin3D).current = true
		_previous_picking = get_viewport().physics_object_picking
		get_viewport().physics_object_picking = false # Godot cannot pick a mono ray in stereo.
		get_viewport().use_xr = true
	camera.make_current()
	# A dedicated listener overrides Godot's default camera listener.
	_previous_listener = get_viewport().get_audio_listener_3d()
	if _previous_listener != null:
		var listener := AudioListener3D.new()
		camera.add_child(listener)
		listener.make_current()


func _exit_tree() -> void:
	if is_instance_valid(_previous_listener) and _previous_listener.is_inside_tree():
		_previous_listener.make_current()
	if not _simulated:
		get_viewport().use_xr = false
		get_viewport().physics_object_picking = _previous_picking
		if _centered:
			XRServer.clear_reference_frame()
		XRServer.world_scale = _previous_scale


func _space() -> int:
	if _simulated:
		return _simulated_space
	var interface := XRServer.primary_interface
	if interface == null or not interface.is_initialized():
		return XRInterface.XR_PLAY_AREA_UNKNOWN
	return interface.xr_play_area_mode


func uses_local_space() -> bool:
	return _space() == XRInterface.XR_PLAY_AREA_SITTING


func _head_pose() -> XRPose:
	var head := XRServer.get_tracker((camera as XRCamera3D).tracker) as XRPositionalTracker
	return head.get_pose(&"default") if head != null else null


func panel_head() -> Transform3D:
	# Centering changes the reference frame immediately. XRCamera3D can still
	# hold the previous eye height until the next tracker notification.
	if not _simulated:
		var pose := _head_pose()
		if pose != null and pose.has_tracking_data and pose.transform.is_finite():
			return camera.get_parent_node_3d().global_transform * pose.get_adjusted_transform()
	return camera.global_transform


func _tracked() -> bool:
	if _simulated:
		return _simulated_tracked
	var pose := _head_pose()
	return pose != null and pose.has_tracking_data and pose.transform.is_finite() \
		and pose.tracking_confidence == XRPose.XR_TRACKING_CONFIDENCE_HIGH


func tracking_ready() -> bool:
	if not _tracked():
		return false
	match _space():
		XRInterface.XR_PLAY_AREA_STAGE:
			return _centered or recenter()
		XRInterface.XR_PLAY_AREA_SITTING:
			# Local space has its own reference eye and runtime recenter action.
			return true
	return false


func recenter() -> bool:
	if _space() != XRInterface.XR_PLAY_AREA_STAGE or not _tracked():
		return false
	var pose := _simulated_pose if _simulated else XRServer.get_hmd_transform()
	var bearing := -pose.basis.z
	bearing.y = 0.0
	if not pose.is_finite() or bearing.length_squared() < 0.000001:
		return false # No heading for a straight overhead look.
	if _simulated:
		_simulated_offset = Transform3D(Basis.looking_at(bearing), pose.origin).inverse()
		camera.transform = _simulated_offset * pose
	else:
		# The pinned engine can sample the previous render reference when
		# centering again on the render thread. Clear both copies first or
		# a second recenter adds the physical eye height back to the station.
		if XRServer.get_reference_frame() != Transform3D.IDENTITY:
			XRServer.clear_reference_frame()
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, false)
	_centered = true
	return true


## Inject raw, uncentered tracker data in tests only. Never replace a live head pose.
func set_simulated_pose(pose: Transform3D, tracked: bool = true) -> void:
	if not _simulated:
		return
	_simulated_tracked = tracked and pose.is_finite()
	if _simulated_tracked:
		_simulated_pose = pose
		camera.transform = _simulated_offset * pose
