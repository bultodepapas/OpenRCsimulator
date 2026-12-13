## TPD-05. The device button uses the real shell, Main and accepted flight ticks.
extends SceneTree

const Actions := preload("res://input/controller_actions.gd")
const Profile := preload("res://input/controller_profile.gd")
const Routing := preload("res://tests/test_controller_edge_continuity.gd")
const Screen := preload("res://ui/screen.gd")
const Helicopter := preload("res://helicopter_main.gd")
const Main := preload("res://main.gd")
const Session := preload("res://accessories/parachute/toy_parachute_session.gd")
const Drop := preload("res://accessories/parachute/toy_parachute_flight.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const EQUIPPED := {"toy_release": true}
const BUTTON := {"type": "button", "button": 20}
var checks := 0
var failures := 0


class GamepadFixture extends Routing.FixtureService:
	func _confirmed_gamepad_connection(id: int, expected: int, generation: int) -> bool:
		return id == 8 and expected == id and registry.connection_generation(id) == generation


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)


func _profiles() -> void:
	var definition := Actions.action_definition("toy_release")
	_check("flight press only", definition.context == "flight" and definition.mode == "press")
	for profile: Dictionary in [Profile.defaults(), Profile.defaults("radio", "edgetx_airplane"),
			Profile.defaults("joystick", "radio_custom")]:
		_check("no automatic release on " + profile.kind, Actions.flight_bindings(profile, EQUIPPED).toy_release.type == "unbound")
		profile.actions["toy_release"] = BUTTON
		_check("explicit assignment survives a profile round trip on " + profile.kind,
			Profile.upgrade_legacy(profile).get("actions", {}).get("toy_release") == BUTTON)
		_check("only active with a bay on " + profile.kind, Actions.flight_bindings(profile, {}).toy_release.type == "unbound" \
			and Actions.flight_bindings(profile, EQUIPPED).toy_release == BUTTON)
	var pad := Profile.defaults()
	pad.actions["toy_release"] = {"type": "button", "button": JOY_BUTTON_RIGHT_SHOULDER}
	var report := Actions.validate_profile_bindings(pad, EQUIPPED)
	_check("inherited equipment requires explicit replacement", not report.ok and report.issues.size() == 1 \
		and report.issues[0].paths.has("actions.smoke_toggle") and report.issues[0].paths.has("actions.toy_release"))
	pad.actions["smoke_toggle"] = {"type": "unbound"}
	_check("deliberate clear frees the button without taking helicopter mode", Profile.validate(pad).ok \
		and Actions.flight_bindings(pad, Actions.HELICOPTER_CAPABILITIES).helicopter_mode == pad.actions.toy_release)
	var baseline := pad.duplicate(true)
	baseline.actions.erase("toy_release")
	_check("helicopter help retains its automatic shoulder button",
		Helicopter.controller_help(pad, {}) == Helicopter.controller_help(baseline, {}))
	pad.actions["toy_release"] = {"type": "button", "button": JOY_BUTTON_A}
	pad.actions["flaps_cycle"] = {"type": "unbound"}
	var shared := Actions.flight_bindings(pad, EQUIPPED)
	var face := _button(true)
	face.button_index = JOY_BUTTON_A
	_check("gamepad A still accepts in menus and releases in flight", Profile.validate(pad).ok \
		and Actions.resolve_event(face, shared, 7, "menu") == PackedStringArray(["accept"]) \
		and Actions.resolve_event(face, shared, 7, "flight") == PackedStringArray(["toy_release"]))
	var radio := Profile.defaults("radio", "edgetx_airplane")
	for bad: Dictionary in [{"type": "key", "physical_keycode": KEY_P},
			{"type": "axis", "axis": 6, "sign": 1}, Profile.EDGETX_FPV_RESTART]:
		radio.actions["toy_release"] = bad
		_check("reject unsupported or occupied control " + str(bad), not Profile.validate(radio).ok)
	radio.actions["toy_release"] = BUTTON
	radio.aux["gear"] = {"type": "switch", "buttons": [19, 20, 21], "invert": false}
	_check("inactive switch positions remain reserved", not Profile.validate(radio).ok)
	radio.aux.gear.buttons = [17, 18, 19]
	_check("independent AUX remains valid", Profile.validate(radio).ok)


func _button(pressed: bool, device := 7) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = BUTTON.button
	event.device = device
	event.pressed = pressed
	return event


func _run() -> void:
	_profiles()
	var field := FieldLoader.load_from()
	var session := Session.new()
	session.process_mode = Node.PROCESS_MODE_DISABLED
	session.input_enabled = false
	session.external_controller_selection = true
	session.setup("res://data/aircraft/jensen_ugly_stik_60.json", Drop.STIK)
	_check("Club field", field.ok and session.set_field(field.field))
	session.start_choice = Session.START_AIRBORNE
	root.add_child(session)
	session.reset()
	var main := Main.new()
	main.session = session
	var service := GamepadFixture.new()
	service.flight_profile = Profile.defaults("radio", "radio_custom")
	service.flight_profile.actions["toy_release"] = BUTTON
	var devices := [{id = 7, known = false, name = "Test radio"}, {id = 8, known = true, name = "Test pad"}]
	service.registry.update_devices(devices)
	service.registry.select_device("flight", 7)
	service.registry.select_device("ui", 8)
	session.radio.connect_device(7, service.registry.device_for_id(7), service.flight_profile)
	var shell := Routing.RoutingShell.new()
	shell.controllers = service
	shell.flight = main
	root.add_child(shell)
	_check("ordinary flight refuses a saved button", not main.controller_capabilities().toy_release \
		and shell._controller_bindings(7, true).toy_release.type == "unbound" and not main.controller_action("toy_release"))
	var drop := Drop.new()
	var installed := drop.install(session, PackedFloat64Array([0.35, 0.55]), false, "off")
	_check("install two rolls", installed)
	if installed:
		main._toy_drop = drop
		_check("bay advertises release", main.controller_capabilities().toy_release)
		shell._input(_button(false, 8))
		shell._input(_button(true))
		session.sim.step()
		_check("first radio ON lacks its own OFF", not drop.model.busy)
		shell._input(_button(false))
		var menu := Screen.new()
		_check("open menu", shell.screens.push("pause", menu, null, false))
		shell._input(_button(true))
		shell.screens.pop(false, false)
		menu.free()
		shell._input(_button(true))
		session.sim.step()
		_check("menu hold cannot cross into flight", not drop.model.busy)
		shell._input(_button(false))
		shell._input(_button(true))
		shell._input(_button(false))
		main.discard_toy_press()
		session.sim.step()
		_check("device change discards an unconsumed press", not drop.model.busy)
		shell._input(_button(true))
		shell._input(_button(false))
		_check("quick press waits for a tick", not drop.model.busy)
		session.sim.step()
		_check("quick press opens exactly once", drop.model.next_due == session.sim.tick + 48)
		shell._input(_button(true))
		for tick: int in 110:
			session.sim.step()
		shell._input(_button(true))
		session.sim.step()
		_check("busy press and repeated hold do not queue another roll", session.sim.fault_reason.is_empty() \
			and not drop.model.busy and drop.model.remaining == 1)
		shell._input(_button(false))
		service.registry.disconnect_device(7)
		service.registry.update_devices(devices)
		service.registry.select_device("flight", 7)
		shell._input(_button(true))
		session.sim.step()
		_check("reused device ID requires fresh OFF", not drop.model.busy)
		shell._input(_button(false))
		shell._clear_controller_actions()
		shell._input(_button(true))
		session.sim.step()
		_check("focus reset requires fresh OFF", not drop.model.busy)
		shell._input(_button(false))
		shell._input(_button(true))
		session.sim.step()
		_check("matching release rearms the next press", drop.model.next_due == session.sim.tick + 48)
		session.reset()
		service.ui_profile.actions["toy_release"] = BUTTON
		service.registry.select_device("flight", 8)
		session.radio.connect_device(8, service.registry.device_for_id(8), service.ui_profile)
		session.read_axis = func(_id: int, _axis: int) -> float: return 0.0
		session.read_button = func(_id: int, _button: int) -> bool: return false
		for channel: String in ["roll", "pitch", "yaw", "throttle"]:
			session.radio.on_motion(8, session.radio.profile[channel].axis, 0.0)
		for sample in 50:
			session._poll_controller(false)
		shell._prime_toy_button()
		session.resume()
		_check("gamepad neutral permits flight after restart", session.radio.armed and not session.sim.paused)
		_check("trusted neutral is observed before the first gamepad event",
			shell._controller_action_identities.toy_release.device == 8 and not shell._controller_action_require_off.has("8:toy_release"))
		shell._input(_button(true, 8))
		session.sim.step()
		_check("first gamepad press after a quiet launch works", drop.model.next_due == session.sim.tick + 48)
	shell.flight = null
	shell.free()
	service.free()
	main.free()
	session.free()
	print("Toy parachute controls: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
