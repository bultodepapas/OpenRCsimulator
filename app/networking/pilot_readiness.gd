## MP-PUB-02b. One local input owner per staged trial flight. Only a fresh
## pilot action calls try_resume(). Admission, focus and device events never do.
extends Node

signal devices_changed
signal action_requested(action: String)

const Flight := preload("res://sim/flight_session.gd")
const Controllers := preload("res://input/controller_service.gd")
const Actions := preload("res://input/controller_actions.gd")
const Keyboard := preload("res://input/keyboard.gd")
const FLIGHT_ACTIONS := ["pause", "restart_flight", "throttle_cut", "camera_cycle", "camera_previous",
	"camera_pilot", "camera_chase", "camera_orbit", "camera_zoom_in", "camera_zoom_out", "camera_auto_zoom",
	"view_reset", "trim_left", "trim_right", "trim_up", "trim_down", "trim_yaw_left", "trim_yaw_right",
	"rates_toggle", "overlay_preset"]

var reason := ""
var focus_probe: Callable = func() -> bool: return get_window().has_focus()
var keyboard_reader: Callable = Keyboard.read_raw
var _flight: Flight
var _controllers: Controllers
var _device := -1
var _ready_to_check := false
var _buttons: Dictionary = {}
var _axes: Dictionary = {}
var _bindings: Dictionary = {}
var _pressed: Dictionary = {}
var _capabilities: Dictionary


## Keyboard is the default. An explicit controller ID uses the same profile
## lookup, connection tracking and verified gamepad samples as the local shell.
func configure(flight: Flight, device_id := -1, capabilities: Dictionary = {}) -> bool:
	if _flight != null or not is_inside_tree() or not is_instance_valid(flight) \
			or not flight.is_inside_tree() or not flight.external_controller_selection \
			or flight.external_driver_enabled or not flight.input_enabled or flight.radio.connected \
			or not flight.is_flyable() or not flight.sim.paused or flight.sim.tick != 0 \
			or flight.holds.is_empty() or device_id < -1:
		return _refuse("A staged, held local flight is required.")
	_flight = flight
	_device = device_id
	_capabilities = capabilities
	_flight.tree_exiting.connect(_retire, CONNECT_ONE_SHOT)
	if _device >= 0:
		_controllers = _new_controllers()
		_controllers.allow_automatic_selection = func() -> bool: return false
		add_child(_controllers)
		if not _controllers.select_devices(_device, -1):
			return _refuse("The selected controller is unavailable.")
		var profile := _controllers.profile_for_device(_device)
		if not _controllers.validate_profile_for_session(profile).ok or not profile.get("configured", false):
			return _refuse("Configure the selected controller in Controls before joining.")
		_controllers.attach_session(_flight)
		# The trial has no Controls screen. Suppress calibration and reject
		# both profile save routes, including the direct-flight fallback.
		_flight.controller_connection_generation = Callable()
		_flight.persist_controller_profile = _read_only
		_flight.persist_full_controller_profile = _read_only
		if not _flight.radio.connected or _flight.radio.device_id != _device or not _flight.radio.profile_error.is_empty():
			return _refuse("The selected flight profile was refused.")
		_controllers.continuity_lost.connect(devices_changed.emit)
		_controllers.registry.devices_changed.connect(devices_changed.emit)
		_bind_actions()
	_ready_to_check = true
	reason = ""
	return true


func needs_selection() -> bool:
	return _ready_to_check and _device >= 0 and is_instance_valid(_flight) and _flight._controller_lost


func recovery_devices() -> Array[Dictionary]:
	if not needs_selection():
		return []
	return _controllers.registry.get_devices()


## An explicit paused selection is separate from Resume. A handle may be
## reused while the menu is open, so also check its observed generation.
func recover(device: int, generation: int) -> bool:
	if not needs_selection() or not is_inside_tree() or is_queued_for_deletion() \
			or not _flight.is_inside_tree() or _flight.is_queued_for_deletion() \
			or not _flight.input_enabled or not _flight.external_controller_selection \
			or not _flight.sim.paused or not _flight.holds.is_empty() or _flight._reset_transaction_active \
			or not focus_probe.call():
		return _refuse("Pause and focus the flight before choosing controls.")
	_controllers.refresh()
	if device < -1 or (device == -1 and generation != 0):
		return _refuse("Choose a controller or keyboard.")
	if device >= 0:
		var registry: Controllers.Registry = _controllers.registry
		if generation <= 0 or registry.connection_generation(device) != generation \
				or not registry.device_for_id(device).get("connected", false):
			return _refuse("Controller changed. Choose it again.")
		var profile := _controllers.profile_for_device(device)
		if not profile.get("configured", false) or not _controllers.validate_profile_for_session(profile).ok:
			return _refuse("Configure the controller in Controls first.")
	if not focus_probe.call() or not _controllers.select_devices(device, -1) \
			or _flight._controller_lost or _flight.radio.connected != (device >= 0) \
			or (device >= 0 and _flight.radio.device_id != device):
		return _refuse("Could not select these controls.")
	_device = device
	_bind_actions()
	reason = ""
	return true


## Keep the session's primary axes and AUX readers. Profile validation
## excludes both from these action mappings. Raw switches must first send
## an OFF event after selection or focus recovery, just as in AppRoot.
func _bind_actions() -> void:
	_buttons.clear()
	_axes.clear()
	_pressed.clear()
	_bindings.clear()
	if _device < 0:
		return
	var raw: bool = _flight.radio.profile.kind != "gamepad"
	var bindings := Actions.effective_bindings(_flight.radio.profile, _capabilities)
	for action: String in FLIGHT_ACTIONS:
		var binding: Dictionary = bindings[action]
		match binding.type:
			"button":
				_buttons[binding.button] = action
			"axis":
				if not _axes.has(binding.axis):
					_axes[binding.axis] = []
				_axes[binding.axis].append(action)
			_:
				continue
		_bindings[action] = binding
		_pressed[action] = raw or _held(binding)


func _held(binding: Dictionary) -> bool:
	if binding.type == "button":
		return _flight.read_button.call(_device, binding.button)
	var event := InputEventJoypadMotion.new()
	event.device = _device
	event.axis = binding.axis as JoyAxis
	event.axis_value = _flight.read_axis.call(_device, binding.axis)
	return not is_finite(event.axis_value) or Actions.matches_binding(binding, event, _device, true)


func _input(event: InputEvent) -> void:
	if not _ready_to_check or _device < 0 or event.device != _device \
			or not _flight.radio.connected or _flight.radio.device_id != _device:
		return
	if event is InputEventJoypadButton and _buttons.has(event.button_index):
		get_viewport().set_input_as_handled()
		_action_edge(_buttons[event.button_index], event.pressed)
	elif event is InputEventJoypadMotion and _axes.has(event.axis) and is_finite(event.axis_value):
		get_viewport().set_input_as_handled()
		for action: String in _axes[event.axis]:
			_action_edge(action, Actions.matches_binding(_bindings[action], event, _device, _pressed[action]))


func _action_edge(action: String, pressed: bool) -> void:
	var previous: bool = _pressed[action]
	_pressed[action] = pressed
	if not pressed:
		if action == "throttle_cut":
			_flight.set_controller_cut(false)
		return
	if previous or not _flight.holds.is_empty() or not _flight.input_enabled or not focus_probe.call():
		return
	# A different device may have taken this handle since the last scan.
	# Verify continuity before dispatch, including cut and restart.
	_controllers.refresh()
	if _controllers.registry.selected_device_id("flight") != _device or not _flight.radio.connected \
			or _flight.radio.device_id != _device or _flight._controller_lost:
		return
	if action == "throttle_cut":
		if not _flight.sim.paused:
			_flight.set_controller_cut(true)
	elif action == "pause" or action == "restart_flight" or not _flight.sim.paused:
		action_requested.emit(action)


func try_resume() -> bool:
	if not _ready_to_check or not is_inside_tree() or is_queued_for_deletion() \
			or not is_instance_valid(_flight) or not _flight.is_inside_tree() or _flight.is_queued_for_deletion() \
			or not _flight.input_enabled or not _flight.external_controller_selection:
		return _refuse("This flight is no longer available.")
	if not _flight.sim.paused or not _flight.holds.is_empty() or _flight._reset_transaction_active:
		return _refuse("Wait for other flight holds to end.")
	if not _flight.crash.is_empty() or not _flight.start_error.is_empty() or not _flight.is_flyable() \
			or _flight.last_transition().get("kind") != Flight.TRANSITION_START:
		return _refuse("Restart the airplane before continuing.")
	if not focus_probe.call():
		return _refuse("Return to the flight window before continuing.")
	if _device < 0:
		if _flight.radio.connected or not Keyboard.held_axes(keyboard_reader.call()).is_empty():
			return _refuse("Release the flight keys before continuing.")
	else:
		# Also catch a missed disconnect or a reused handle since the last
		# periodic registry refresh. Poll without integrating rate throttle.
		_controllers.refresh()
		if _controllers.registry.selected_device_id("flight") != _device or not _flight.radio.connected \
				or _flight.radio.device_id != _device or not _flight._poll_controller(false):
			return _refuse("Controller lost. Choose controls in the pause menu.")
		if not _flight.radio.start_controls_neutral():
			return _refuse("Center the sticks and lower any absolute throttle before continuing.")
		for action: String in ["throttle_cut", "restart_flight"]:
			if _bindings.has(action) and (_pressed[action] or _held(_bindings[action])):
				return _refuse("Release throttle cut and restart before continuing.")
		_flight.set_controller_cut(false)
	if not _flight.can_resume() or not focus_probe.call():
		return _refuse("The local flight is not ready to continue.")
	_flight.resume()
	if _flight.sim.paused:
		return _refuse("The local session refused to resume.")
	reason = ""
	return true


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT] \
			and _ready_to_check and is_instance_valid(_flight):
		_flight.controller_focus_lost()
		_flight.hold("mp_focus")
		_flight.release("mp_focus") # Stay paused until a new local action.
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN] \
			and _ready_to_check and _device >= 0 and _flight.radio.connected:
		_bind_actions()


func _retire() -> void:
	_ready_to_check = false
	if is_instance_valid(_controllers):
		_controllers.attach_session(null)


func _exit_tree() -> void:
	_retire()


func _new_controllers() -> Controllers:
	return Controllers.new()


func _read_only(_profile: Dictionary) -> Dictionary:
	return {ok = false, error = "Configure the controller outside the trial."}


func _refuse(message: String) -> bool:
	reason = message
	return false
