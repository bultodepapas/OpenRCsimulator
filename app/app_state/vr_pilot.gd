## X-PERC-9. One opt-in flight per process. The runtime owns the tracked pose and
## presentation clock. The ordinary shell still owns input, pause, restart and exit.
extends Node

const VrPause := preload("res://ui/vr_pause.gd")
const Diagnostics := preload("res://app_state/vr_diagnostics.gd")
const FLAG := "--vr-pilot"
const VrExit := preload("res://app_state/vr_exit.gd")
const STOP_TIMEOUT_MS := 3000
const STOP_CAUSES := {
	OpenXRInterface.SESSION_STATE_STOPPING: "session_stopping",
	OpenXRInterface.SESSION_STATE_LOSS_PENDING: "session_loss_pending",
	OpenXRInterface.SESSION_STATE_EXITING: "instance_exiting",
}
# XrSpaceLocationFlags for a fully tracked VIEW relative to the play space.
const ORIENTATION_BITS := 0x01 | 0x04 # VALID | TRACKED
const POSITION_BITS := 0x02 | 0x08

var _xr: OpenXRInterface
var _bridge: RefCounted
var _tracking: RefCounted
var _demo_look: Node
var _last_flags := -1
var _app: Node
var _session: Node
var _view: Node3D
var _device: Dictionary
var _had_menu_role := false
var _ready_reported := false
var _closing := false
var _stopping_seen := false
var _last_reason := ""
var _pending_center := false
var _last_state := -1
var _last_window_focus := false
var _timing: RefCounted
var _timing_end := ""


static func recovery_hint() -> String:
	if not OS.has_feature(preload("res://app_state/build_info.gd").VR_VARIANT):
		return "Launch normally without XR for desktop flight."
	return "Use VR Setup.cmd to configure controls." if OS.has_feature("windows") \
		else "Run ./openrc-vr.sh setup to configure controls."


static func flight_args() -> PackedStringArray:
	return PackedStringArray([FLAG, "--quick-flight", "--start=runway", "--weather=calm",
		"--aircraft=jensen-das-ugly-stik-60", "--landscape=club_field"])


static func argument_error(args: PackedStringArray) -> String:
	var allowed := flight_args()
	for option in args:
		if not allowed.has(option):
			return "Unexpected or repeated option for VR: " + option
		allowed.remove_at(allowed.find(option))
	return "Use --vr-pilot without a value." if allowed.has(FLAG) else ""


func prepare(args: PackedStringArray) -> String:
	var error := argument_error(args)
	if not error.is_empty():
		return error
	_xr = XRServer.find_interface("OpenXR") as OpenXRInterface
	if _xr == null or not _xr.is_initialized() or XRServer.primary_interface != _xr:
		return "OpenXR is unavailable. Check the active runtime and launch with --xr-mode on."
	if RenderingServer.get_current_rendering_method() != "mobile" or RenderingServer.get_current_rendering_driver_name() != "vulkan":
		return "This experiment requires --rendering-method mobile --rendering-driver vulkan."
	if _xr.get_view_count() != 2:
		return "This experiment requires two OpenXR views."
	name = "VRPilot"
	Engine.max_fps = 0
	# Use the existing fallback light for this process. The cloud shade
	# wrapper can generate Forward+ transmittance code on Mobile.
	preload("res://render/world/sky_light.gd").enabled = false
	return ""


func attach(app: Node) -> void:
	process_physics_priority = -2 # Pause before FlightSession samples controls at -1.
	_app = app
	_session = app.flight.session
	_view = app.flight.vr_view
	var registry: RefCounted = app.controllers.registry
	var id: int = registry.selected_device_id("flight")
	_device = registry.device_for_id(id)
	_had_menu_role = id >= 0 and registry.selected_device_id("ui") == id
	if _xr != null:
		_bridge = VrExit.load_bridge()
		if _bridge != null and _bridge.has_method("tracking_flags") and _bridge.has_method("close_tracking"):
			_tracking = _bridge
		else:
			print("VR_PILOT tracking=engine_only position_flags=unavailable")
		_xr.session_visible.connect(_focus_lost)
		_xr.session_synchronized.connect(_focus_lost)
		_xr.session_stopping.connect(_session_stopping)
		_xr.session_loss_pending.connect(_stop.bind("session_loss_pending"))
		_xr.instance_exiting.connect(_stop.bind("instance_exiting"))
		_xr.pose_recentered.connect(_runtime_recentered)
		if OS.has_feature("windows") and OS.is_debug_build() and OS.get_environment("OPENRC_VR_DEMO_LOOK") == "1":
			var demo: GDScript = load("res://app_state/vr_demo_look.gd")
			_demo_look = demo.attach_to(self, _xr.get_system_info())
	_app.open_pause()
	_update_session()


func open_pause() -> void:
	_finish_timing("pause")
	_app.flight.suspend_vr_spotter()
	var menu := VrPause.new()
	menu.configure(_app, _view, _session)
	_app.screens.push("pause", menu)
	menu.refresh()
	menu.continue_button.grab_focus()
	print("VR_PILOT paused tick=", _session.sim.tick)


## Start at the first process boundary after an actual Resume. Never count
## menu time or mix two flights, even on a same-frame restart.
func flight_resumed() -> void:
	print("VR_PILOT resumed tick=", _session.sim.tick, " paused=", _session.sim.paused)
	if not _session.sim.paused and OS.get_environment("OPENRC_VR_TIMING") == "1":
		get_tree().process_frame.connect(_sample_timing)


func _sample_timing() -> void:
	if _session.sim.paused:
		_finish_timing("pause")
		return
	if _timing == null:
		_timing = load("res://app_state/vr_flight_timing.gd").new()
		_timing.start(get_viewport(), _session)
		return
	_timing.sample_frame()
	_timing_end = _timing.sampling_limit()
	if not _timing_end.is_empty():
		get_tree().process_frame.disconnect(_sample_timing)
		_timing.stop(_session)


func _finish_timing(reason: String) -> void:
	if is_inside_tree() and get_tree().process_frame.is_connected(_sample_timing):
		get_tree().process_frame.disconnect(_sample_timing)
	if _timing == null:
		return
	var result: Dictionary = _timing.finish(_session)
	result.ended = reason if _timing_end.is_empty() else _timing_end
	print("VR_PILOT timing ", JSON.stringify(result))
	_timing = null
	_timing_end = ""


func _physics_process(_delta: float) -> void:
	if is_instance_valid(_session) and not _closing:
		_update_session()


func _state() -> int:
	return _xr.get_session_state() if _xr != null and _xr.is_initialized() else OpenXRInterface.SESSION_STATE_LOSS_PENDING


func menu_focused() -> bool:
	return _ready_reported and _last_reason.is_empty() and not _closing


func _update_session() -> void:
	var state := _state()
	var focused := bool(_app.window_focus_probe.call())
	if state != _last_state or focused != _last_window_focus:
		_last_state = state
		_last_window_focus = focused
		print("VR_PILOT focus tick=", _session.sim.tick, " session=", state,
			" window=", focused)
	if STOP_CAUSES.has(state):
		_stop(STOP_CAUSES[state])
		return
	var reason := _blocker(state, focused)
	if not reason.is_empty():
		_hold(reason)
	elif not _ready_reported or not _last_reason.is_empty():
		if not _last_reason.is_empty():
			# Inputs received by the focused window while XR was in an overlay
			# cannot supply fresh evidence for the return to flight.
			_session.controller_focus_lost()
			print("VR_PILOT recovered tick=", _session.sim.tick, " paused=", _session.sim.paused)
		_last_reason = ""
		_session.release("vr_tracking")
		if _app.pause_menu != null:
			_app.pause_menu.place_after_tracking()
		if not _ready_reported:
			_ready_reported = true
			if _xr != null:
				Diagnostics.report(_xr, _view.camera, _session.stage_backend_identity().backend)
				print("VR_PILOT ready tick=", _session.sim.tick)
	if _app.pause_menu != null:
		_app.pause_menu.set_blocker(reason)
	elif _session.sim.paused or not _session.crash.is_empty():
		_app.open_pause()


func _blocker(state: int, focused: bool) -> String:
	if state != OpenXRInterface.SESSION_STATE_FOCUSED:
		return "Waiting for headset focus"
	if not focused:
		return "Return to the OpenRC window"
	if _tracking != null:
		var flags: int = _tracking.tracking_flags()
		if flags != _last_flags:
			print("VR_PILOT location tick=", _session.sim.tick, " flags=", flags)
			_last_flags = flags
		if flags < 0:
			return "Waiting for a headset pose"
		if (flags & ORIENTATION_BITS) != ORIENTATION_BITS:
			return "Waiting for headset orientation"
		if (flags & POSITION_BITS) != POSITION_BITS:
			return "Waiting for headset position"
	if not _view.tracking_ready():
		return "Waiting for tracking in Stage or Local space"
	if _pending_center:
		if not _view.uses_local_space() and not _view.recenter():
			return "Look ahead to recenter"
		_pending_center = false
		if _app.pause_menu != null:
			_app.pause_menu.place_after_tracking()
	return ""


func _runtime_recentered() -> void:
	_pending_center = true


func _focus_lost() -> void:
	if not _closing:
		_hold("Waiting for headset focus")


func _hold(reason: String) -> void:
	if _last_reason == reason:
		return
	if _demo_look != null:
		_demo_look.cancel()
	_last_reason = reason
	if not _session.holds.has("vr_tracking"):
		_session.hold("vr_tracking")
		_session.controller_focus_lost()
		_app._clear_controller_actions()
	print("VR_PILOT hold tick=", _session.sim.tick, " reason=", reason)
	_app.open_pause()


func _stop(cause := "session_stopping") -> void:
	if _closing:
		return
	_closing = true
	_session.hold("vr_stopping")
	_finish_timing("stop")
	_close_tracking()
	printerr("VR_PILOT stopped: ", cause, ". ", recovery_hint())
	_app.quit_app.call_deferred()


func _session_stopping() -> void:
	_stopping_seen = true
	_stop()


func _exit_bridge() -> RefCounted:
	return _bridge


func _close_tracking() -> void:
	if _tracking != null:
		_tracking.close_tracking()
		_tracking = null


func _exit_tree() -> void:
	if _timing != null:
		_timing.disconnect_timing()
		_timing = null
	_close_tracking()


func _session_running() -> bool:
	return _xr != null and _xr.is_initialized() and OpenXRAPIExtension.new().is_running()


## Godot owns xrEndSession and calls it after emitting session_stopping.
## Keep polling events while the XR viewport is alive. Never block a normal
## desktop quit or send a second request on a runtime-initiated shutdown.
func request_stop() -> void:
	if _closing or not is_instance_valid(_session):
		return
	_closing = true
	_session.hold("vr_stopping")
	_finish_timing("quit")
	_close_tracking()
	if not _session_running():
		return
	var bridge := _exit_bridge()
	if bridge == null:
		print("VR_PILOT exit=engine_teardown reason=helper_unavailable")
		return
	var result: int = bridge.request_exit()
	print("VR_PILOT request_exit result=", result)
	if result != 0:
		return
	var deadline := Time.get_ticks_msec() + STOP_TIMEOUT_MS
	while _session_running() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	print("VR_PILOT exit stopping_seen=", _stopping_seen, " running=", _session_running())


## Selection remains an explicit act after unplug. Only rebind the same,
## unambiguous profile. A fresh neutral sample and a second Resume are required.
func _recover_controller() -> bool:
	if _device.is_empty() or _device.ambiguous or _device.guid.is_empty():
		return false
	var service: Node = _app.controllers
	var registry: RefCounted = service.registry
	for device: Dictionary in registry.get_devices():
		if device.connected and not device.ambiguous and registry._same_identity(_device, device):
			var ui_id: int = device.id if _had_menu_role else registry.selected_device_id("ui")
			return service.select_devices(device.id, ui_id)
	return false


## Recheck at dispatch. A key or radio event can arrive between physics polls.
func can_operate() -> bool:
	return menu_focused() and _blocker(_state(), _app.window_focus_probe.call()).is_empty()


func can_continue() -> bool:
	if not can_operate():
		return false
	if not _session.crash.is_empty():
		_app.pause_menu.restart_button.grab_focus()
		return false
	if _session._controller_lost:
		if _recover_controller():
			_app.pause_menu.set_note("Controller reconnected. Check controls before resuming.")
		else:
			_app.pause_menu.set_note("Reconnect the original controller or quit to set up controls.")
		return false
	if _session.radio.connected and (_session.sim.tick == 0 or _session.radio.recovery_center_required):
		_session._poll_controller(false)
		if not _session.radio.start_controls_neutral():
			_app.pause_menu.set_note(_app.pause_menu.status_text(_session))
			return false
	return true
