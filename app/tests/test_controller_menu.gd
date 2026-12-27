extends SceneTree
const UiDriver := preload("res://tests/ui_driver.gd")
const Screen := preload("res://ui/screen.gd")
const RcInput := preload("res://input/rc_input.gd")
const PREFS := "user://test_controller_menu.cfg"
var failures := 0
var checks := 0
var app: Node
var ui: RefCounted

func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)

func button(index: JoyButton, device := 15) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = device
		event.button_index = index
		event.pressed = pressed
		Input.parse_input_event(event)
	await ui.settle()


func observe_flight_switches_off(device := 15) -> void:
	# Synthetic devices have no real polling; supply the OFF observations that
	# a changed assignment needs. Native mapped pads also have trusted live polls.
	for index: JoyButton in [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_BACK, JOY_BUTTON_Y,
		JOY_BUTTON_START, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER,
		JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X,
		JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		var event := InputEventJoypadButton.new()
		event.device = device
		event.button_index = index
		event.pressed = false
		app._input(event)

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	for suffix in ["", ".controllers", ".controllers.rollback", ".legacy_rc"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS + suffix))
	ui = UiDriver.new(self)
	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	var observed: Array = [{"id": 15, "name": "Synthetic Xbox", "guid": "synthetic-xbox", "vendor_id": 1118, "product_id": 765, "known": true}]
	app.controllers.enumerate_devices = func() -> Array: return observed
	app.controllers.refresh()
	check("one pad defaults to flight and menus without opening settings", app.controllers.registry.selected_device_id("flight") == 15 and app.controllers.registry.selected_device_id("ui") == 15 and app.screens.is_top("home"))
	app.home.fly_button.grab_focus()
	await button(JOY_BUTTON_A)
	await create_timer(0.25).timeout
	check("first A on Fly keeps recovery visible for an unverified synthetic pad", app.flight != null and app.pause_menu != null and app.flight.session.radio.device_id == 15 and not app.flight.session.radio.armed and app.flight.session.sim.paused)
	check("automatic launch creates no saved controller profile", app.controllers.store.load_all().profiles.is_empty())
	app.pause_menu.end_button.grab_focus() # UI-40a: Return to Home is always visible
	await button(JOY_BUTTON_A)
	check("automatic-controller flight can return Home", app.flight == null and app.screens.is_top("home"))
	observed.append({"id": 14, "name": "Fake EdgeTX", "kind": "radio", "known": true})
	app.controllers.refresh()
	check("Home automatically selects radio flight and gamepad menus", app.controllers.registry.selected_device_id("flight") == 14 and app.controllers.registry.selected_device_id("ui") == 15)
	await button(JOY_BUTTON_A, 14)
	check("radio cannot activate menus", app.screens.is_top("home") and app.flight == null and app.controllers.registry.selected_device_id("ui") == 15)
	app.home.controls_button.grab_focus()
	await button(JOY_BUTTON_A)
	check("automatically selected gamepad opens focused Controls", app.screens.is_top("controls") and app.flight == null)
	var setup: Node = app.screens.top()
	setup.flight_device_picker.grab_focus()
	await button(JOY_BUTTON_A)
	await button(JOY_BUTTON_DPAD_DOWN) # automatic radio 14 -> gamepad 15
	await button(JOY_BUTTON_A)
	check("native gamepad events choose flight controller", setup.selected_flight_device_id() == 15)
	check("choosing a controller waits for Save", app.controllers.registry.selected_device_id("flight") == 14)
	setup.save_button.grab_focus()
	await button(JOY_BUTTON_A)
	check("one Save stores and activates the selected controller", app.controllers.registry.selected_device_id("flight") == 15 and app.controllers.store.load_all().profiles.size() == 1)
	observe_flight_switches_off()
	check("Save returns to Home without launching and restores focus", app.screens.is_top("home") and app.flight == null and root.gui_get_focus_owner() == app.home.controls_button)
	check("Home launch displays selected controller glyph", app.home.fly_button.icon != null)
	root.size = Vector2i(1920, 1080)
	await ui.settle()
	app.home.fly_button.grab_focus()
	await button(JOY_BUTTON_DPAD_UP)
	await button(JOY_BUTTON_DPAD_RIGHT)
	await button(JOY_BUTTON_DPAD_DOWN)
	await button(JOY_BUTTON_DPAD_DOWN)
	check("the menu pad reaches Time of day from Fly", app.home.time_button.has_focus())
	await button(JOY_BUTTON_B)
	check("Back from field setup selects Fly without starting", app.home.fly_button.has_focus() and app.flight == null)
	await button(JOY_BUTTON_DPAD_UP)
	await button(JOY_BUTTON_DPAD_UP)
	check("the menu pad reaches Change aircraft from Fly", ui.focus_name() == "ChangeAircraft")
	await button(JOY_BUTTON_A)
	check("Accept opens Hangar from the flight card", app.home.is_hangar_shown())
	await button(JOY_BUTTON_B)
	check("Back from Hangar selects Fly without starting", app.home._pages[0].visible
		and app.home.fly_button.has_focus() and app.flight == null)
	await button(JOY_BUTTON_A)
	await create_timer(0.25).timeout
	check("unverified controller launch retains its recovery menu", app.flight != null and app.pause_menu != null and app.flight.session.sim.paused)
	check("Pause continue displays selected controller glyph", app.pause_menu.continue_button.icon != null)
	var session: Node = app.flight.session
	var hint: Node = app.flight.get_node_or_null("FirstFlightHint")
	check("the first-flight gamepad card waits for active flying", hint != null and hint.input_kind == "gamepad" and not hint.visible)
	check("paused initial flight shows declared resume power", app.pause_menu.controller_value_label.visible and app.pause_menu.controller_value_label.text.contains("%.0f%%" % (session._pending_controller_start * 100.0)))
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		await ui.joy_axis(axis, 0.0)
	await create_timer(0.25).timeout
	check("mapped axis evidence arms selected pad while menu holds flight", session.radio.armed and session.sim.paused)
	app.pause_menu.continue_button.grab_focus()
	await button(JOY_BUTTON_A)
	check("A Continue resumes only after arming", app.pause_menu == null and not session.sim.paused)
	check("gamepad hint shows the installed mappings", hint.visible and hint.find_children("*", "Label", true, false).size() == 3)
	hint.finish()
	check("dismissing the gamepad card leaves the keyboard tutorial available", app.preferences.first_flight_hints == {"airplane/gamepad": true})
	observe_flight_switches_off() # aircraft capabilities make its rate binding live at flight admission
	var old_view: String = app.flight._rig.view
	await button(JOY_BUTTON_Y, 14)
	check("other controller cannot change camera", app.flight._rig.view == old_view)
	await button(JOY_BUTTON_Y)
	check("selected controller changes camera", app.flight._rig.view != old_view)
	check("gamepad flight starts with sport rates", session.effective_rate_profile() == "sport")
	await button(JOY_BUTTON_LEFT_STICK, 14)
	check("another controller cannot switch rates", session.effective_rate_profile() == "sport")
	await button(JOY_BUTTON_LEFT_STICK)
	check("native L3 event selects high without opening calibration", session.effective_rate_profile() == "full" and session.calibration == null and app.screens.top() == null)
	await button(JOY_BUTTON_LEFT_STICK)
	check("second L3 press selects low rates", session.effective_rate_profile() == "normal")
	await button(JOY_BUTTON_LEFT_STICK)
	check("third L3 press restores medium rates", session.effective_rate_profile() == "sport")
	# CR-32: the accident card is a menu context even though it is outside ScreenStack.
	var accident: Node = app.flight._accident_report
	accident.show_assessment({complete = false, outcome = "inspection", currency = "USD",
		known_subtotal_minor = 539, total_minor = null, lines = [], unresolved = ["inspection required"]}, true)
	await ui.settle()
	var accident_trim: float = session.trims.roll
	await button(JOY_BUTTON_DPAD_RIGHT) # UI-40b: Restart -> Inspect
	await button(JOY_BUTTON_DPAD_RIGHT) # -> breakdown
	check("accident navigation does not trim the aircraft", session.trims.roll == accident_trim and root.gui_get_focus_owner() == accident._details_button)
	await button(JOY_BUTTON_A)
	check("selected menu pad opens the accident breakdown", accident._details_scroll.visible)
	observed.append({"id": 16, "name": "Separate menu gamepad", "guid": "menu-pad", "known": true})
	app.controllers.refresh()
	app.controllers.registry.select_device("ui", 16)
	session.radio.confirmed_gamepad_connection = func(id: int) -> bool: return id == 15
	await button(JOY_BUTTON_BACK)
	check("flight View resumes from accident with a separate menu pad", app.pause_menu == null and not session.sim.paused and session.crash.is_empty() and not accident.wants_controller_menu())
	app.controllers.registry.select_device("ui", 15)
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		await ui.joy_axis(axis, 0.0)
	await create_timer(0.25).timeout
	var held_restart := InputEventJoypadButton.new()
	held_restart.device = 15
	held_restart.button_index = JOY_BUTTON_BACK
	held_restart.pressed = true
	var tick_before_restart: int = session.sim.tick
	app._input(held_restart)
	check("controller button restart resets and resumes without Continue", tick_before_restart > 0 and session.sim.tick == 0 and app.pause_menu == null and not session.sim.paused)
	await create_timer(0.1).timeout
	var restart_tick: int = session.sim.tick
	app._input(held_restart)
	check("holding restart cannot reset the resumed flight again", app.pause_menu == null and session.sim.tick == restart_tick and restart_tick > 0)
	held_restart.pressed = false
	app._input(held_restart)
	var real_recorder: RefCounted = app.flight.recorder
	var failing_recorder := FailingRecorder.new()
	app.flight.recorder = failing_recorder
	var tick_before_refused: int = session.sim.tick
	held_restart.pressed = true
	app._input(held_restart)
	await ui.settle() # trace recovery publishes its dialog after the prior native window releases
	check("controller restart honors the recording recovery guard", failing_recorder.stop_calls == 1 \
		and app._trace_recovery_dialog != null and app._exit_request_active and session.sim.tick == tick_before_refused)
	app._on_trace_recovery_action(&"stay")
	await ui.settle()
	check("Stay after immediate restart leaves a focused paused action", app.screens.is_top("pause")
		and session.sim.paused and Screen.can_focus(root.gui_get_focus_owner()))
	app.flight.recorder = real_recorder
	app.continue_flight()
	await ui.settle()
	held_restart.pressed = false
	app._input(held_restart)
	await button(JOY_BUTTON_START)
	check("Menu opens Pause", app.pause_menu != null and session.sim.paused)
	var trim: float = session.trims.roll
	await button(JOY_BUTTON_DPAD_RIGHT)
	check("menu D-pad cannot trim aircraft", session.trims.roll == trim)
	check("Radio & controls is a visible This-flight action",
		app.pause_menu != null and app.pause_menu.essentials_container.is_visible_in_tree()
		and app.pause_menu.controls_button.is_visible_in_tree() and session.sim.paused)
	check("Pause exposes tuning for the loaded airplane", app.pause_menu.rate_button.is_visible_in_tree()
		and session.rate_tuning.aircraft_id == session.aircraft.model.id)
	app.pause_menu.rate_button.grab_focus()
	await button(JOY_BUTTON_A)
	var editor: Control = app.pause_menu.rate_editor
	check("A opens the current D/R level", editor != null and editor.level == "sport" and session.sim.paused)
	if editor != null:
		editor.fields.roll_slider.grab_focus()
		var before: float = editor.fields.roll.value
		await button(JOY_BUTTON_DPAD_LEFT)
		check("D-pad adjusts the travel draft", editor.fields.roll.value < before and session.trims.roll == trim)
		await button(JOY_BUTTON_B)
		check("Back cancels the editor and keeps the flight paused", app.pause_menu != null
			and app.pause_menu.rate_editor == null and session.sim.paused and app.pause_menu.rate_button.has_focus())
	app.pause_menu.restart_button.grab_focus()
	var controls_reachable := false
	for step in 8:
		if ui.focus_name() == "ControllerSettings":
			controls_reachable = true
			break
		await button(JOY_BUTTON_DPAD_DOWN)
	check("Radio & controls is reachable with the D-pad", controls_reachable)
	await button(JOY_BUTTON_A)
	check("Controls is reachable from Pause", app.screens.is_top("controls"))
	setup = app.screens.top()
	check("setup shows the same automatic dual-rate binding as flight", setup._action_bindings.rates_toggle.get("button", -1) == JOY_BUTTON_LEFT_STICK and session.effective_rate_profile() == "sport")
	check("gamepad cannot enter radio calibration", not setup.calibrate_button.visible)
	setup.flight_device_picker.grab_focus()
	await button(JOY_BUTTON_A)
	await button(JOY_BUTTON_DPAD_UP) # gamepad 15 -> radio 14
	await button(JOY_BUTTON_A)
	check("draft radio exposes calibration without an Apply step", session.radio.profile.kind == "gamepad" and setup.calibrate_button.visible and not setup.calibrate_button.disabled)
	setup.calibrate_button.grab_focus()
	var early_refusal := [false]
	var on_wizard_opened := func(_surface: Control, id: String, _feedback: bool) -> void:
		if id != "radio_calibration":
			return
		var wizard: Node = app.screens.top()
		# A synthetic device has no hardware poll. Supply stable neutral readings,
		# but still let the real surface sample once per process frame.
		wizard.read_axis = func(_device: int, _axis: int) -> float: return 0.0
		wizard.advance()
		early_refusal[0] = wizard._wizard.step == 0 and not wizard._wizard.error.is_empty()
	app.screens.surface_opened.connect(on_wizard_opened)
	await button(JOY_BUTTON_A)
	app.screens.surface_opened.disconnect(on_wizard_opened)
	check("new radio calibration stays in the draft without replacing the flight controller", session.radio.profile.kind == "gamepad" and session.calibration == null and app.screens.is_top("radio_calibration") and session.sim.paused)
	check("wizard refuses confirmation before independent samples", early_refusal[0])
	var radio_wizard: Node = app.screens.top()
	check("calibration opens with Next focused", root.gui_get_focus_owner() == radio_wizard.next_button)
	var stable_samples: bool = await ui.wait_until(func() -> bool:
		if not is_instance_valid(radio_wizard) or not app.screens.is_top("radio_calibration"):
			return false
		for axis: int in RcInput.AXES:
			if not radio_wizard._wizard.stable_axis(axis).get("ok", false):
				return false
		return true)
	check("wizard receives the required stable neutral samples", stable_samples)
	await button(JOY_BUTTON_A)
	check("selected menu pad advances the draft radio wizard", app.screens.is_top("radio_calibration") and app.screens.top()._wizard.step == 1)
	await button(JOY_BUTTON_B)
	check("wizard cancel restores the uncommitted Controls draft", session.calibration == null and session.radio.profile.kind == "gamepad" and app.screens.is_top("controls") and session.sim.paused)
	setup.request_close()
	# UI-15-UX-02b: the changed draft (radio selected) asks first; Discard closes like before.
	check("closing a changed draft asks before discarding", setup.unsaved_dialog != null and setup.unsaved_dialog.visible and app.screens.is_top("controls"))
	setup._unsaved_discard_button.pressed.emit()
	check("closing the draft restores Pause without resuming", app.screens.is_top("pause") and session.sim.paused)
	app.pause_menu.end_button.grab_focus() # UI-40a: Return to Home is always visible
	await button(JOY_BUTTON_A)
	check("gamepad can end flight and return Home", app.flight == null and app.screens.is_top("home"))
	await _test_helicopter_flow()
	await ui.close_app(app)
	for suffix in ["", ".controllers", ".controllers.rollback", ".legacy_rc"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS + suffix))
	print("Controller menu: %d/%d checks passed" % [checks - failures, checks])
	quit(1 if failures else 0)


func _test_helicopter_flow() -> void:
	app.controllers.select_devices(15, 15)
	observe_flight_switches_off()
	app.set_aircraft("xcell-60-research")
	app.home.start_choice = "runway"
	app.open_controls()
	var setup: Node = app.screens.top()
	check("Home helicopter settings show its automatic arm binding", setup._action_bindings.helicopter_arm.get("button", -1) == JOY_BUTTON_A)
	setup._apply_preset("trigger_absolute")
	check("Home saves the fixed-wing trigger profile before a helicopter launch", setup._save_profile())
	await ui.settle()
	app.start_flight()
	await ui.settle() # the shared shell opens initial Pause on a deferred call
	check("helicopter starts through the shared shell", app.flight != null and app.pause_menu != null)
	if app.flight == null or app.pause_menu == null: return
	var session: Node = app.flight.session
	app.continue_flight()
	await ui.settle()
	check("rejected helicopter profile holds tick zero and explains how to recover", app.screens.is_top("pause") \
		and session._controller_lost and session.sim.paused and session.sim.tick == 0 \
		and app.pause_menu.controller_recovery_button.has_focus() and "collective" in app.pause_menu.status_label.text)
	if not app.screens.is_top("pause"): return
	var flight_bindings: Dictionary = app._controller_bindings(15, true)
	check("rejected pad has no flight buttons while its menu role still accepts", flight_bindings.helicopter_arm.type == "unbound" \
		and flight_bindings.helicopter_mode.type == "unbound" and flight_bindings.helicopter_trainer.type == "unbound" \
		and flight_bindings.helicopter_hold.type == "unbound" and app._controller_bindings(15).accept.type == "button")
	await button(JOY_BUTTON_A)
	check("recovery action opens Controls with the same pad", app.screens.is_top("controls"))
	if not app.screens.is_top("controls"): return
	setup = app.screens.top()
	setup._apply_preset("mode2")
	check("compatible profile saves back to Pause", setup._save_profile() and app.screens.is_top("pause") \
		and session.sim.tick == 0 and session.sim.paused and session.radio.connected and not session._controller_lost)
	observe_flight_switches_off() # synthetic OFF evidence for the new activity bindings
	session.set_physics_process(false)
	session.sim.set_physics_process(false)
	session.read_axis = func(_device: int, _axis: int) -> float: return 0.0
	session.read_button = func(_device: int, _button: int) -> bool: return false
	session.radio.confirmed_gamepad_connection = func(id: int) -> bool: return id == 15
	session._physics_process(1.0 / 240.0)
	await ui.settle()
	app.pause_menu.continue_button.grab_focus()
	await button(JOY_BUTTON_A)
	check("helicopter Continue does not also arm the motor", app.pause_menu == null and not session.power.armed and session.zero_drive_hold)
	await button(JOY_BUTTON_A, 16)
	check("another pad cannot arm the helicopter", not session.power.armed)
	await button(JOY_BUTTON_A)
	check("new A press arms helicopter in hold", session.power.armed and session.zero_drive_hold)
	await button(JOY_BUTTON_B)
	check("B explicitly releases hold for spool-up", not session.zero_drive_hold)
	var cut := InputEventJoypadButton.new()
	cut.device = 15
	cut.button_index = JOY_BUTTON_LEFT_SHOULDER
	cut.pressed = true
	Input.parse_input_event(cut)
	await button(JOY_BUTTON_B)
	check("LB held dominates B hold-release", session.zero_drive_hold)
	cut.pressed = false
	Input.parse_input_event(cut)
	check("LB release leaves rotor hold latched", session.zero_drive_hold)
	await button(JOY_BUTTON_B)
	check("B works again after releasing cut", not session.zero_drive_hold)
	var trainer: bool = session.trainer_enabled
	await button(JOY_BUTTON_LEFT_STICK)
	check("L3 changes trainer without opening calibration", session.trainer_enabled != trainer and session.calibration == null)
	await button(JOY_BUTTON_BACK)
	check("View resets helicopter to stopped disarmed pad and explicit Continue", app.pause_menu != null and session.sim.paused and not session.power.armed and session.zero_drive_hold and session.sim.continuous[0] == 0.0)
	app.open_controls()
	setup = app.screens.top()
	check("Pause helicopter settings retain aircraft context", setup._action_bindings.helicopter_hold.get("button", -1) == JOY_BUTTON_B and setup._action_bindings.flaps_cycle.type == "unbound")
	setup.request_close()
	app.end_flight()


class FailingRecorder extends RefCounted:
	var recording := true
	var stop_calls := 0
	var note := ""
	func stop(_path := "") -> Error:
		stop_calls += 1
		recording = false
		note = "trace save failed: error %d" % ERR_CANT_CREATE
		return ERR_CANT_CREATE
