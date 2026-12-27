## MP-PUB-02b. Real held FlightSession, synthetic devices and in-memory profiles.
extends SceneTree

const Pilot := preload("res://networking/pilot_readiness.gd")
const ClubFlight := preload("res://networking/club_flight.gd")
const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Profile := preload("res://input/controller_profile.gd")


class FixtureStore extends RefCounted:
	var profile: Dictionary = {}

	func load_all() -> Dictionary:
		return {ok = true}

	func match_profile(_info: Dictionary, _devices: Array) -> Dictionary:
		return profile.duplicate(true)

	func profiles_for_device(_info: Dictionary) -> Array:
		return [{}] # A missing exact match may not fall back to a legacy file.


class LocalPilot extends Pilot:
	var devices: Array = []
	var profiles := FixtureStore.new()
	var focused := true
	var keys := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}

	func _init() -> void:
		focus_probe = func() -> bool: return focused
		keyboard_reader = func() -> Dictionary: return keys

	func _new_controllers() -> Controllers:
		var service := Controllers.new()
		service.enumerate_devices = func() -> Array: return devices
		service.store = profiles
		return service


var _checks := 0
var _failures := 0


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_keyboard()
	_controller("gamepad", "mode2")
	_controller("gamepad", "trigger_absolute")
	_controller("radio", "radio_custom")
	_buttons()
	_raw_switches()
	_keyboard_fallback()
	_unknown_device()
	await _banner()
	print("MP_READINESS %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _banner() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	root.add_child(viewport)
	var overlay := ClubFlight.Overlay.new()
	viewport.add_child(overlay)
	overlay.finish_loading()
	for online in [true, false]:
		overlay.update_traffic(1, online, "Pilot 2 flying", false)
		overlay.update_hint("Press P to fly" if online else "")
		await process_frame
		var bar := overlay._bar.get_global_rect()
		var screen := viewport.get_visible_rect()
		_check("traffic banner centered and visible", screen.encloses(bar)
			and absf(bar.get_center().x - screen.get_center().x) <= 1.0)
		viewport.size = Vector2i(1280, 720)
	viewport.free()


func _stage() -> Flight:
	var flight := Flight.new()
	flight.external_controller_selection = true
	flight.setup(Catalog.entry(Catalog.DEFAULT_ID).data, Catalog.DEFAULT_ID)
	flight.hold("loading")
	flight.reset()
	root.add_child(flight)
	_check("staged Stik", flight.sim.paused and flight.is_flyable())
	return flight


func _keyboard() -> void:
	var flight := _stage()
	var pilot := LocalPilot.new()
	root.add_child(pilot)
	var staged: PackedFloat64Array = flight.sim.inputs.duplicate()
	_check("keyboard leaves launch state unchanged", pilot.configure(flight) and flight.sim.inputs == staged
		and pilot.get_child_count() == 0 and not flight.radio.connected)
	_check("cannot release the loading hold", not pilot.try_resume() and flight.holds.has("loading"))
	flight.hold("admission")
	flight.release("loading")
	_check("cannot release the admission hold", not pilot.try_resume() and flight.holds.has("admission"))
	flight.release("admission")
	flight.input_enabled = false
	_check("disabled local input cannot start the flight", not pilot.try_resume() and flight.sim.paused)
	flight.input_enabled = true
	for axis: String in pilot.keys:
		pilot.keys[axis] = 1.0
		_check("reject held " + axis, not pilot.try_resume() and flight.sim.paused)
		pilot.keys[axis] = 0.0
	pilot.focused = false
	_check("ignore local action outside window", not pilot.try_resume() and flight.sim.paused)
	pilot.focused = true
	_check("explicit focused launch", flight.sim.paused and pilot.try_resume() and not flight.sim.paused
		and pilot.reason.is_empty() and flight.sim.inputs == staged)
	pilot.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_check("window focus loss pauses keyboard flight", flight.sim.paused)
	pilot.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_check("focus return stays paused", flight.sim.paused)
	flight.crash = {"tick": 0}
	_check("cannot continue after crash", not pilot.try_resume() and flight.sim.paused)
	flight.hold("restart")
	flight.reset()
	flight.release("restart")
	_check("fresh restart requires pilot action", flight.crash.is_empty() and flight.sim.paused and pilot.try_resume())
	flight.hold("restart")
	var prior := flight.last_transition()
	flight.start_choice = "invalid"
	flight.reset()
	flight.release("restart")
	_check("refused restart stays held on previous flight", flight.last_transition() == prior
		and not flight.start_error.is_empty() and not pilot.try_resume() and flight.sim.paused)
	flight.hold("restart")
	flight.start_choice = Flight.START_AIRBORNE
	flight.reset()
	flight.release("restart")
	_check("successful retry can resume", flight.sim.paused and pilot.try_resume())
	flight.hold("cancel")
	flight.release("cancel")
	root.remove_child(flight)
	root.add_child(flight)
	_check("retired binding stays retired after reattachment", not pilot.try_resume() and flight.sim.paused)
	pilot.free()
	flight.free()


func _controller(kind: String, preset: String) -> void:
	var flight := _stage()
	var pilot := LocalPilot.new()
	var pad := {id = 7, name = "Trial pad", guid = "trial-7", kind = kind, known = kind == "gamepad"}
	pilot.devices = [pad, {id = 9, name = "Other pad", guid = "trial-9", kind = "gamepad", known = true}]
	pilot.profiles.profile = Profile.defaults(kind, preset)
	var axes := {}
	flight.read_axis = func(_id: int, axis: int) -> float: return axes.get(axis, 0.0)
	flight.read_button = func(_id: int, _button: int) -> bool: return false
	var staged_throttle: float = flight.commands.throttle
	root.add_child(pilot)
	_check(preset + " explicit device only", pilot.configure(flight, 7) and flight.radio.device_id == 7
		and flight.sim.paused and pilot._controllers.registry.selected_device_id("ui") == -1)
	_check(preset + " no profile editing", not flight.start_calibration()
		and not flight.persist_full_controller_profile.call({}).ok)
	flight.release("loading")
	flight.radio.confirmed_gamepad_connection = func(id: int) -> bool: return id == 7
	var throttle: int = pilot.profiles.profile.throttle.axis
	if kind == "radio":
		axes[throttle] = -1.0
		_check("radio requires low throttle event", not pilot.try_resume() and flight.sim.paused)
		flight.radio.on_motion(7, throttle, -1.0)
	for role in ["roll", "pitch", "yaw", "throttle"]:
		var axis: int = pilot.profiles.profile[role].axis
		axes[axis] = 0.8
		_check(preset + " rejects held " + role, not pilot.try_resume() and flight.sim.paused)
		axes[axis] = -1.0 if kind == "radio" and role == "throttle" else 0.0
	_check(preset + " fresh neutral launches", pilot.try_resume() and not flight.sim.paused)
	if preset == "mode2":
		_check("paused polls preserve staged rate throttle", is_equal_approx(flight.commands.throttle, staged_throttle))
	pilot.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(preset + " focus loss revokes readiness", flight.sim.paused and not flight.radio.armed)
	if kind == "radio":
		_check("focus recovery requires new low throttle event", not pilot.try_resume())
		flight.radio.on_motion(7, throttle, -1.0)
	_check(preset + " explicit recovery", pilot.try_resume() and not flight.sim.paused)
	if preset == "mode2":
		flight.hold("pause")
		flight.release("pause")
		pilot.devices[0] = pad.duplicate()
		pilot.devices[0].guid = "replacement"
		_check("resume detects silent device replacement without a disconnect callback",
			not pilot.try_resume() and not flight.radio.connected and flight.sim.paused)
	elif preset == "trigger_absolute":
		flight.hold("pause")
		flight.release("pause")
		axes[throttle] = NAN
		_check("invalid live poll retires device", not pilot.try_resume() and not flight.radio.connected and flight.sim.paused)
		axes[throttle] = 0.0
	else:
		pilot.devices.pop_front()
		pilot._controllers.refresh()
		_check("unplug holds without swapping to another pad", flight.sim.paused and not flight.radio.connected
			and not pilot.try_resume())
		pilot.devices.append(pad)
	pilot._controllers.refresh()
	_check(preset + " handle reuse cannot recover old grant", not pilot.try_resume() and flight.sim.paused)
	_check(preset + " selection requires fresh pilot action", pilot.needs_selection() and not pilot.recovery_devices().is_empty())
	var generation: int = pilot._controllers.registry.connection_generation(7)
	var tick: int = flight.sim.tick
	var state: PackedFloat64Array = flight.sim.state.duplicate()
	_check(preset + " stale selection rejected", not pilot.recover(7, generation - 1) and pilot.needs_selection())
	pilot.focused = false
	_check(preset + " unfocused selection rejected", not pilot.recover(7, generation))
	pilot.focused = true
	flight.hold("menu")
	_check(preset + " selection respects other holds", not pilot.recover(7, generation))
	flight.release("menu")
	_check(preset + " explicit reselection stays paused", pilot.recover(7, generation) and not pilot.needs_selection()
		and flight.radio.connected and flight.radio.device_id == 7 and flight.sim.paused
		and flight.sim.tick == tick and flight.sim.state == state and not flight.persist_full_controller_profile.call({}).ok)
	flight.radio.confirmed_gamepad_connection = func(id: int) -> bool: return id == 7
	axes[throttle] = 0.9
	_check(preset + " new selection rejects high throttle", not pilot.try_resume() and flight.sim.paused)
	axes[throttle] = -1.0 if kind == "radio" else 0.0
	if kind == "radio":
		_check("recovered radio requires new low-throttle evidence", not pilot.try_resume() and flight.sim.paused)
		flight.radio.on_motion(7, throttle, -1.0)
	_check(preset + " recovered pilot must explicitly resume", pilot.try_resume() and not flight.sim.paused)
	_check(preset + " running pilot cannot change input", not pilot.recover(-1, 0) and flight.radio.connected)
	pilot.free()
	flight.free()


func _button(id: int, index: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = id
	event.button_index = index
	event.pressed = pressed
	root.push_input(event)


func _buttons() -> void:
	var flight := _stage()
	var pilot := LocalPilot.new()
	var held := {JOY_BUTTON_START: true}
	flight.read_axis = func(_id: int, _axis: int) -> float: return 0.0
	flight.read_button = func(_id: int, button: int) -> bool: return held.get(button, false)
	pilot.devices = [{id = 7, name = "Flight pad", guid = "trial-7", kind = "gamepad", known = true}]
	pilot.profiles.profile = Profile.defaults()
	var club := ClubFlight.new()
	root.add_child(club)
	club._flight = flight
	club._main = ClubFlight.Main.new()
	club._device = 7
	club._started_at = 0
	var overlay := ClubFlight.Overlay.new()
	club.add_child(overlay)
	club._overlay = overlay
	overlay.resume_requested.connect(club._request_resume)
	overlay.finish_loading()
	club.add_child(pilot)
	club._pilot_input = pilot
	pilot.action_requested.connect(club._controller_action)
	_check("controller buttons bind to flight device", pilot.configure(flight, 7))
	flight.release("loading")
	flight.radio.confirmed_gamepad_connection = func(id: int) -> bool: return id == 7
	_button(7, JOY_BUTTON_START, true)
	_check("held pause across launch is inert", flight.sim.paused)
	held.clear()
	_button(7, JOY_BUTTON_START, false)
	_button(9, JOY_BUTTON_START, true)
	_check("other pad cannot resume", flight.sim.paused)
	_button(7, JOY_BUTTON_START, true)
	_button(7, JOY_BUTTON_START, true)
	_check("fresh pause press resumes once", not flight.sim.paused)
	_button(7, JOY_BUTTON_START, false)
	_button(7, JOY_BUTTON_LEFT_SHOULDER, true)
	_check("hold throttle cut", flight.controller_cut_held and flight.commands.throttle == 0.0)
	_button(7, JOY_BUTTON_LEFT_SHOULDER, false)
	_check("release throttle cut", not flight.controller_cut_held)
	_button(7, JOY_BUTTON_START, true)
	_button(7, JOY_BUTTON_START, false)
	_check("selected pause opens menu", flight.sim.paused and overlay._menu.visible)
	_button(9, JOY_BUTTON_A, true)
	_button(9, JOY_BUTTON_A, false)
	_check("unselected pad cannot activate menu Resume", flight.sim.paused)
	held[JOY_BUTTON_LEFT_SHOULDER] = true
	_button(7, JOY_BUTTON_START, true)
	_button(7, JOY_BUTTON_START, false)
	_check("held cut blocks controller resume", flight.sim.paused)
	held.clear()
	_button(7, JOY_BUTTON_START, true)
	_button(7, JOY_BUTTON_START, false)
	_check("fresh press resumes through neutral gate", not flight.sim.paused and not overlay._menu.visible)
	var generation: int = flight.last_transition().generation
	_button(7, JOY_BUTTON_BACK, true)
	_button(7, JOY_BUTTON_BACK, true)
	_check("restart once and stay held", flight.sim.paused and flight.last_transition().generation == generation + 1)
	_button(7, JOY_BUTTON_BACK, false)
	_button(7, JOY_BUTTON_START, true)
	_button(7, JOY_BUTTON_START, false)
	_check("resume after restart", not flight.sim.paused)
	pilot.devices[0].guid = "different-pad"
	_button(7, JOY_BUTTON_BACK, true)
	_check("replacement cannot restart before next device scan", flight.sim.paused and pilot.needs_selection()
		and flight.last_transition().generation == generation + 1)
	club._main.free()
	club.free()
	flight.free()


func _switch(axis: JoyAxis, value: float, id := 7) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = id
	event.axis = axis
	event.axis_value = value
	root.push_input(event)


func _raw_switches() -> void:
	var flight := _stage()
	var pilot := LocalPilot.new()
	pilot.devices = [{id = 7, name = "Switch radio", guid = "trial-7", kind = "radio"}]
	var profile := Profile.defaults("radio", "radio_custom")
	profile.actions.pause = {type = "axis", axis = JOY_AXIS_TRIGGER_LEFT, sign = 1}
	profile.actions.throttle_cut = {type = "axis", axis = JOY_AXIS_TRIGGER_RIGHT, sign = -1,
		off = 1.0, on = -1.0, invert = true}
	profile.actions.restart_flight = {type = "button", button = JOY_BUTTON_BACK}
	pilot.profiles.profile = profile
	var axes := {2: -1.0, JOY_AXIS_TRIGGER_RIGHT: 1.0}
	flight.read_axis = func(_id: int, axis: int) -> float: return axes.get(axis, 0.0)
	flight.read_button = func(_id: int, _button: int) -> bool: return false
	root.add_child(pilot)
	var actions: Array[String] = []
	pilot.action_requested.connect(func(action: String) -> void: actions.append(action))
	_check("raw switch bindings", pilot.configure(flight, 7))
	flight.release("loading")
	_switch(JOY_AXIS_RIGHT_X, -1.0)
	_switch(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_button(7, JOY_BUTTON_BACK, true)
	_check("switch activation before OFF ignored", actions.is_empty() and not pilot.try_resume())
	_button(7, JOY_BUTTON_BACK, false)
	_switch(JOY_AXIS_TRIGGER_RIGHT, 1.0, 9)
	_check("unselected OFF cannot clear a raw switch", not pilot.try_resume())
	_switch(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check("raw OFF releases resume guard", pilot.try_resume())
	_switch(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_switch(JOY_AXIS_TRIGGER_LEFT, 0.8)
	_switch(JOY_AXIS_TRIGGER_LEFT, 0.6)
	_switch(JOY_AXIS_TRIGGER_LEFT, 0.9)
	_button(7, JOY_BUTTON_BACK, true)
	_check("axis hysteresis and raw button after OFF", actions == ["pause", "restart_flight"])
	_switch(JOY_AXIS_TRIGGER_RIGHT, -1.0)
	_check("learned reversed axis holds cut", flight.controller_cut_held)
	_switch(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check("learned reversed axis releases cut", not flight.controller_cut_held)
	pilot.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	pilot.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_switch(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check("focus return requires new OFF", actions.size() == 2 and flight.sim.paused)
	pilot.free()
	flight.free()


func _keyboard_fallback() -> void:
	var flight := _stage()
	var pilot := LocalPilot.new()
	pilot.devices = [{id = 7, name = "Lost pad", guid = "trial-7", kind = "gamepad", known = true}]
	pilot.profiles.profile = Profile.defaults()
	var club := ClubFlight.new()
	root.add_child(club)
	club.add_child(pilot)
	club._pilot_input = pilot
	club._flight = flight
	club._device = 7
	club._started_at = 0
	var overlay := ClubFlight.Overlay.new()
	club.add_child(overlay)
	club._overlay = overlay
	overlay.input_requested.connect(club._recover_input)
	overlay.resume_requested.connect(club._request_resume)
	overlay.finish_loading()
	_check("select before testing fallback", pilot.configure(flight, 7))
	flight.release("loading")
	pilot.devices.clear()
	pilot._controllers.refresh()
	club._pause()
	_check("loss offers explicit choice without a default", overlay.resume_button.disabled
		and overlay._inputs.selected == 0 and overlay._apply.disabled and overlay._inputs.item_count == 2)
	overlay._inputs.select(1)
	overlay._inputs.item_selected.emit(1)
	overlay._apply.pressed.emit()
	_check("keyboard selection keeps the flight paused", flight.sim.paused and not flight.radio.connected
		and not pilot.needs_selection() and club._device == -1 and not overlay._menu.visible)
	pilot.keys.roll = 1.0
	club._request_resume()
	_check("keyboard fallback checks live keys", flight.sim.paused)
	pilot.keys.roll = 0.0
	club._request_resume()
	_check("keyboard fallback resumes by local action", not flight.sim.paused)
	club.free()
	flight.free()


func _unknown_device() -> void:
	for connected in [false, true]:
		var flight := _stage()
		var pilot := LocalPilot.new()
		if connected:
			pilot.devices = [{id = 7, name = "Unconfigured radio", guid = "no-profile", kind = "radio"}]
		root.add_child(pilot)
		_check("no implicit fallback for absent or unconfigured device", not pilot.configure(flight, 7))
		flight.release("loading")
		_check("failed selection cannot launch", not pilot.try_resume() and flight.sim.paused)
		pilot.free()
		flight.free()
