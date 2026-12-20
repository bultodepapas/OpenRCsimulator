# UI-02/UI-03: the pause menu over the real flight, with real key events (tests/ui_driver.gd), and End flight back
# to Home. Headless with --audio-driver Dummy, which mixes in real time, so the bus peak meter tells sound from silence.
# Run: godot --headless --path . --audio-driver Dummy --script res://tests/test_ui_pause.gd
extends SceneTree

const UiDriver := preload("res://tests/ui_driver.gd")
const RcCalibration := preload("res://input/rc_calibration.gd")
const ScreenTheme := preload("res://ui/ui_theme.gd")
const Store := preload("res://workshop/store.gd")
const PREFS := "user://test_ui_pause_settings.cfg"

class TransformObserver extends Node3D:
	var notifications := 0

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED:
			notifications += 1


var _failures := 0
var ui: RefCounted
var app: Node


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	ui = UiDriver.new(self)
	await _run_pause_layout_checks()
	await _run_trial_identity_layout_checks()
	await _run()


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _key_down(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func _peak_db() -> float:
	return maxf(AudioServer.get_bus_peak_volume_left_db(0, 0), AudioServer.get_bus_peak_volume_right_db(0, 0))


## The live scene must retain shaft phase through the float32 Node3D boundary even after long flights.
func _test_propeller_phase(main: Node) -> void:
	var sim: Node = main.session.sim
	var propeller: Node3D = main._airplane.propeller
	var saved_phase: float = main._prop_angle
	var saved_rpm: float = sim.aux[0]
	var saved_rotation: Vector3 = propeller.rotation
	var had_sign: bool = main._airplane.has("propeller_spin_sign")
	var saved_sign: Variant = main._airplane.get("propeller_spin_sign")
	var was_paused: bool = sim.paused
	var cases: Array[Dictionary] = [
		{label = "long flight", start = 4194304.125, rpm = 0.0, dt = 0.0},
		{label = "forward wrap", start = TAU - 0.1, rpm = 60.0, dt = 0.05},
		{label = "reverse wrap", start = 0.1, rpm = -60.0, dt = 0.05},
	]
	for sign_value: float in [1.0, -1.0]:
		main._airplane["propeller_spin_sign"] = sign_value
		for sample: Dictionary in cases:
			main._prop_angle = float(sample.start)
			sim.aux[0] = float(sample.rpm)
			main._process(float(sample.dt))
			var expected: float = fposmod(float(sample.start) + TAU * float(sample.rpm) / 60.0 * float(sample.dt), TAU)
			var actual: float = propeller.rotation.z
			_check("propeller %s, spin sign %+.0f keeps a bounded phase" % [sample.label, sign_value],
				main._prop_angle >= 0.0 and main._prop_angle < TAU
				and absf(main._prop_angle - expected) < 1e-9,
				"phase=%.9f expected=%.9f" % [main._prop_angle, expected])
			_check("propeller %s, spin sign %+.0f renders the expected phase" % [sample.label, sign_value],
				absf(sin(actual) - sin(expected * sign_value)) < 1e-5
				and absf(cos(actual) - cos(expected * sign_value)) < 1e-5,
				"rendered=%.9f expected=%.9f" % [actual, expected * sign_value])
	sim.set_paused(true)
	var paused_phase: float = main._prop_angle
	var paused_rotation: Vector3 = propeller.rotation
	sim.aux[0] = 60.0
	main._process(0.05)
	_check("manual pause freezes bounded propeller phase and real node rotation",
		main._prop_angle == paused_phase and propeller.rotation.is_equal_approx(paused_rotation))
	sim.aux[0] = saved_rpm
	main._prop_angle = saved_phase
	propeller.rotation = saved_rotation
	if had_sign:
		main._airplane["propeller_spin_sign"] = saved_sign
	else:
		main._airplane.erase("propeller_spin_sign")
	sim.set_paused(was_paused)


func _test_held_linkages(main: Node) -> void:
	var controls: Dictionary = main._airplane.controls
	var hinge: Node3D = controls.mechanisms.elevator.hinge
	var previous_angle := hinge.rotation.x
	# Each linkage solve publishes a fresh closure report. Keep the reference to count redundant solves.
	var previous_report: Dictionary = controls.errors
	for frame in 12:
		main._process(1.0 / 60.0)
	_check("stationary paused Stik reuses its linkage solution", is_same(previous_report, controls.errors))
	var sim: Node = main.session.sim
	var pitch_servo: int = main.session.AUX_SERVO + 1
	var saved_pitch: float = sim.aux[pitch_servo]
	sim.aux[pitch_servo] = -0.5 if saved_pitch >= 0.0 else 0.5
	main._process(1.0 / 60.0)
	_check("a changed servo at the same paused tick moves the elevator and resolves its linkage",
		not is_same(previous_report, controls.errors) and not is_equal_approx(previous_angle, hinge.rotation.x))
	sim.aux[pitch_servo] = saved_pitch
	main._process(1.0 / 60.0)
	_check("restoring the servo restores the displayed elevator", is_equal_approx(previous_angle, hinge.rotation.x))
	var throttle_hinge: Node3D = controls.mechanisms.throttle.hinge
	var throttle_angle := throttle_hinge.rotation.x
	var saved_throttle: float = sim.inputs[3]
	sim.inputs[3] = 0.0 if saved_throttle > 0.5 else 1.0
	main._process(1.0 / 60.0)
	_check("a throttle-only change during Pause moves the carburettor linkage",
		not is_equal_approx(throttle_angle, throttle_hinge.rotation.x))
	sim.inputs[3] = saved_throttle
	main._process(1.0 / 60.0)
	_check("restoring throttle restores the carburettor lever", is_equal_approx(throttle_angle, throttle_hinge.rotation.x))


func _test_held_airframe(main: Node) -> void:
	var observer := TransformObserver.new()
	observer.set_notify_transform(true)
	main._airplane.root.add_child(observer)
	for frame in 2:
		await process_frame
	var initial := observer.notifications
	for frame in 8:
		await process_frame
	_check("the stationary paused airframe leaves descendant transforms alone", observer.notifications == initial)
	var original: Transform3D = main._airplane.root.transform
	main._airplane.root.position += Vector3(0.25, 0.5, 0.75)
	for frame in 2:
		await process_frame
	_check("Pause corrects a displaced airframe on the next presentation",
		main._airplane.root.transform == original and observer.notifications > initial)
	observer.free()


func _run() -> void:
	TranslationServer.set_locale("en")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	root.size = Vector2i(1920, 1080)
	await ui.settle()
	await ui.tap(KEY_ENTER) # Fly
	await _wait(0.4)
	var main: Node = app.flight
	var session: Node = main.session
	_check("flying with engine sound", not session.sim.paused and _peak_db() > -100.0, "%.1f dB" % _peak_db())
	_test_propeller_phase(main)

	# --- UI-02: Esc opens the pause menu and freezes everything, including the large Spanish text case.
	var default_presentation: Dictionary = app.display_preferences.config.duplicate(true)
	var large_spanish_presentation: Dictionary = default_presentation.duplicate(true)
	large_spanish_presentation.ui_scale = 2.0
	TranslationServer.set_locale("es")
	app._apply_presentation(large_spanish_presentation)
	await ui.settle()
	await ui.tap(KEY_ESCAPE)
	await ui.settle()
	_check("200% Spanish opens Pause with Continue focused",
		ui.focus_name() == "Continue", ui.focus_name())
	TranslationServer.set_locale("en")
	app._apply_presentation(default_presentation)
	await ui.settle()
	_check("Esc opens the pause menu, focus on Continue", app.pause_menu != null and ui.focus_name() == "Continue", ui.focus_name())
	# DT-MAC-04n-R1: the real flight requests native physics, so Pause names the evaluator that actually runs.
	_check("Pause names this flight's physics evaluator", app.pause_menu.physics_label.visible
		and app.pause_menu.physics_label.text.begins_with("Physics: ")
		and app.pause_menu.physics_label.text == app.pause_menu.physics_backend_text(session),
		app.pause_menu.physics_label.text)
	_check("secondary Pause actions use the quiet treatment",
		app.pause_menu.restart_button.theme_type_variation == "QuietButton"
		and app.pause_menu.settings_button.theme_type_variation == "QuietButton"
		and app.pause_menu.help_button.theme_type_variation == "QuietButton")
	_check("quiet Pause rows are left-aligned while Continue stays centered",
		app.pause_menu.restart_button.alignment == HORIZONTAL_ALIGNMENT_LEFT
		and app.pause_menu.settings_button.alignment == HORIZONTAL_ALIGNMENT_LEFT
		and app.pause_menu.help_button.alignment == HORIZONTAL_ALIGNMENT_LEFT
		and app.pause_menu.continue_button.alignment == HORIZONTAL_ALIGNMENT_CENTER)
	_check("the session is held and paused", session.holds.has("menu") and session.sim.paused)
	_test_held_linkages(main)
	await _test_held_airframe(main)
	var tick: int = session.sim.tick
	var prop: float = main._prop_angle
	await _wait(0.5)
	_check("simulation frozen (tick %d)" % tick, session.sim.tick == tick)
	_check("propeller frozen", main._prop_angle == prop)
	var soundscape: Node = main._soundscape_audio.soundscape
	var glow_player: AudioStreamPlayer3D = soundscape.glow_player
	_check("engine sound paused and silent (%.1f dB)" % _peak_db(),
		soundscape.gain <= 0.000001 and (glow_player == null or glow_player.stream_paused)
		and _peak_db() <= -150.0,
		"gain=%.6f glow_paused=%s" % [soundscape.gain, glow_player == null or glow_player.stream_paused])
	var commands: Dictionary = session.commands.duplicate()
	await ui.tap(KEY_DOWN)
	_check("Down navigates the menu -> Restart", ui.focus_name() == "Restart", ui.focus_name())
	await ui.tap(KEY_UP)
	_check("navigation keys never reach the flight commands", session.commands == commands)
	await ui.tap(KEY_T)
	await ui.tap(KEY_P)
	_check("T and P do nothing behind the menu", session.sim.tick == tick and session.sim.paused and not main.recorder.recording)
	_check("Pause shows Resume with Esc and Restart with R", app.pause_menu.continue_button.find_child("KeyHint", false, false) != null
		and app.pause_menu.restart_button.find_child("KeyHint", false, false) != null)

	var menu: CanvasLayer = app.pause_menu
	var scroll: ScrollContainer = menu.find_child("PauseScroll", true, false)
	_check("Pause offers More options and keeps the essentials and exits visible",
		menu.is_short_layout() == (root.get_visible_rect().size.y < 1000.0)
		and menu.more_button.visible and not menu.next_flight_container.visible)
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = size
		await ui.settle()
		for action: Button in [menu.continue_button, menu.time_of_day_button, menu.controls_button,
				menu.change_aircraft_button, menu.end_button, menu.quit_button]:
			_check("%s fits on the first screen of Pause at %s" % [action.name, size],
				action.is_visible_in_tree() and scroll.get_global_rect().encloses(action.get_global_rect()),
				str([scroll.get_global_rect(), action.get_global_rect()]))
	app.pause_menu.set_more_options_open(true)
	await ui.settle()
	_check("This flight, the application row and the exits are all visible",
		app.pause_menu.session_options_container.is_visible_in_tree() and app.pause_menu.workshop_button.is_visible_in_tree()
		and app.pause_menu.settings_button.is_visible_in_tree() and app.pause_menu.end_button.is_visible_in_tree()
		and app.pause_menu.quit_button.is_visible_in_tree())
	_check("the exits come last, after the application row", app.pause_menu.exit_options_container.get_index()
		> app.pause_menu.tools_row.get_index())
	_check("expanded options do not advertise Esc to resume", not menu.continue_button.get_node("KeyHint").visible)
	await ui.tap(KEY_ESCAPE)
	_check("Back folds More options before resuming", app.pause_menu != null and menu.more_button.has_focus()
		and menu.continue_button.get_node("KeyHint").visible and not menu.next_flight_container.visible
		and menu.session_options_container.visible == (not menu.is_short_layout()) and session.sim.paused)
	var held_linkage_report: Dictionary = main._airplane.controls.errors
	await ui.tap(KEY_ESCAPE)
	_check("Esc: back to the flight", app.pause_menu == null and session.holds.is_empty() and not session.sim.paused)
	_check("Continue presents the live linkage again", not is_same(held_linkage_report, main._airplane.controls.errors))
	await _wait(0.4)
	_check("flying again: ticks, sound", session.sim.tick > tick and soundscape.gain > 0.0
		and (glow_player == null or not glow_player.stream_paused) and _peak_db() > -100.0,
		"%.1f dB" % _peak_db())

	# --- Keys held while the menu closes stay masked until released.
	app.open_pause()
	await ui.settle()
	_key_down(KEY_RIGHT, true)
	await ui.settle()
	app.continue_flight()
	await _wait(0.4)
	_check("a key held through Continue does not fly", session.raw.roll == 0.0 and absf(session.commands.roll) < 1e-9, str(session.raw))
	_key_down(KEY_RIGHT, false)
	await ui.settle()
	_key_down(KEY_RIGHT, true)
	await _wait(0.3)
	_check("pressed again after release, it flies", session.raw.roll == 1.0 and session.commands.roll > 0.5, str(session.raw))
	_key_down(KEY_RIGHT, false)
	await _wait(0.3)

	# --- CR-22a: Continue returns to the persistent wreck; Restart recovers flight.
	var near: PackedFloat64Array = session.sim.state
	near[2] = 0.1
	session.sim.state = near
	session.sim.previous = near
	await _wait(0.2)
	_check("crash shown", not session.crash.is_empty())
	app.open_pause()
	await ui.settle()
	_check("menu explains the crash", "Crashed" in app.pause_menu.status_label.text, app.pause_menu.status_label.text)
	var left: int = session.crash.get("ticks_left", -1)
	await _wait(1.0)
	_check("crash countdown frozen under the menu (%d ticks left)" % left, session.crash.get("ticks_left", -1) == left)
	app.continue_flight()
	_check("Continue does not fly through the crash", app.pause_menu == null and session.sim.paused and not session.crash.is_empty())
	await _wait(1.8)
	_check("wreck persists after Continue until explicit restart", not session.crash.is_empty() and session.sim.paused)
	app.open_pause()
	await ui.settle()
	var restarts_before: int = app.menu_audio.cue_count(&"restart")
	var resumes_before: int = app.menu_audio.cue_count(&"resume")
	app.restart_flight()
	await ui.settle()
	_check("menu Restart clears the wreck and resumes flight", session.crash.is_empty() and not session.sim.paused and app.pause_menu == null)
	_check("Restart has one dedicated cue without a duplicate Resume",
		app.menu_audio.cue_count(&"restart") == restarts_before + 1
		and app.menu_audio.cue_count(&"resume") == resumes_before)

	# --- Losing focus pauses (simulation.gd) and shows the menu.
	# The real path (research 24): SceneTree releases held keys, then propagates to every node.
	notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	notification(NOTIFICATION_APPLICATION_FOCUS_IN) # coming back never resumes by itself
	await ui.settle()
	_check("focus lost -> paused with the menu open", app.pause_menu != null and session.sim.paused)
	await ui.tap(KEY_ENTER) # Continue
	_check("Enter on Continue resumes", app.pause_menu == null and not session.sim.paused)

	# --- Esc during the radio calibration leaves the wizard and shows Pause with the result (UI-31, UI-30 PS-1):
	# the former second Esc press left a frozen flight without a menu in between.
	session.calibration = RcCalibration.new()
	await ui.tap(KEY_ESCAPE)
	_check("Esc in the calibration wizard cancels it and opens Pause", session.calibration == null and app.pause_menu != null
		and session.sim.paused)
	app.continue_flight()
	await ui.settle()

	# --- A flight that cannot fly: Continue disabled and explained; Restart recovers.
	session.sim.fault_reason = "test fault"
	session.pause_reason = "simulation fault: test fault"
	app.open_pause()
	await ui.settle()
	var pm: CanvasLayer = app.pause_menu
	_check("fault: Continue disabled, focus on Restart, reason shown", pm.continue_button.disabled and ui.focus_name() == "Restart"
		and pm.status_label.text.begins_with("This flight cannot continue"), pm.status_label.text)
	app.continue_flight()
	_check("fault: Continue refused, menu stays", app.pause_menu != null and session.sim.paused)
	await ui.tap(KEY_ENTER) # Restart (focused)
	await _wait(0.3)
	_check("Restart: a fresh trimmed flight", app.pause_menu == null and not session.sim.paused and session.sim.fault_reason == ""
		and session.sim.time() < 0.5, "t=%.2f" % session.sim.time())

	# A rejected runway restart must keep the same menu and frozen flight, including on keyboard.
	app.open_pause()
	var held_menu: Node = app.pause_menu
	var runway_field: Dictionary = session._runway_field
	session._runway_field = {}
	var rejected_state := var_to_bytes([session.sim.state, session.sim.aux, session.sim.continuous, session.sim.tick])
	var rejected_before: int = app.menu_audio.cue_count(&"reject")
	restarts_before = app.menu_audio.cue_count(&"restart")
	app.restart_flight()
	await _wait(0.1)
	_check("rejected restart keeps its menu, hold and explanation", app.pause_menu == held_menu
		and session.holds.has("menu") and session.sim.paused and "Could not restart" in held_menu.note_label.text)
	_check("rejected restart preserves the frozen flight", rejected_state == var_to_bytes(
		[session.sim.state, session.sim.aux, session.sim.continuous, session.sim.tick]))
	_check("rejected restart sounds error without claiming success",
		app.menu_audio.cue_count(&"reject") == rejected_before + 1
		and app.menu_audio.cue_count(&"restart") == restarts_before)
	session._runway_field = runway_field
	app.restart_flight()
	_check("retry after rejected restart resumes keyboard flight", app.pause_menu == null and not session.sim.paused
		and session.start_error.is_empty())

	for cycle in 3:
		await ui.tap(KEY_ESCAPE)
		_check("keyboard cycle %d pauses again" % cycle, app.pause_menu != null and session.sim.paused)
		app.restart_flight()
		await _wait(0.05)
		_check("keyboard cycle %d restarts and advances" % cycle, app.pause_menu == null and session.holds.is_empty()
			and not session.sim.paused and session.sim.tick > 0 and session.engine_running)
		_check("keyboard cycle %d stays at runway idle without throttle input" % cycle,
			session.commands.throttle == 0.0 and session.sim.inputs[3] == 0.0)
	await ui.tap(KEY_R)
	_check("keyboard R shares the successful restart flow", app.pause_menu == null and not session.sim.paused
		and session.start_error.is_empty())

	# --- UI-03: End flight saves an active trace, then shows Home.
	var recorder: RefCounted = main.recorder # outlives the flight scene, which End frees
	recorder.start(session.trace_meta())
	await _wait(0.3)
	app.open_pause()
	await ui.settle()
	app.pause_menu.set_more_options_open(true)
	await ui.settle()
	var traversed_session_options: Array[String] = []
	for i in 12:
		if ui.focus_name() == app.pause_menu.failure_settings_button.name:
			break
		await ui.tap(KEY_DOWN)
		traversed_session_options.append(ui.focus_name())
	_check("failure settings are reachable by keyboard",
		ui.focus_name() == app.pause_menu.failure_settings_button.name, str(traversed_session_options))
	var traversed_pause_controls: Array[String] = []
	for i in 12:
		if ui.focus_name() == "End":
			break
		await ui.tap(KEY_DOWN)
		traversed_pause_controls.append(ui.focus_name())
	_check("End flight reachable by keyboard on the primary pause list", ui.focus_name() == "End", str(traversed_pause_controls))
	await ui.tap(KEY_ENTER)
	var note: String = recorder.note
	var path := note.get_slice("trace saved: ", 1).get_slice(" (", 0)
	_check("End flight saved the trace", note.begins_with("trace saved") and FileAccess.file_exists(path), note)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	await ui.settle()
	_check("back on Home, flight freed", app.flight == null and app.home != null and app.home_scene != null and _count(root, "FlightSession") == 0)
	_check("focus on Fly again", ui.focus_name() == "Fly", ui.focus_name())

	# --- A failed manual trace remains an explicit decision until Stay, Retry, or Discard.
	await ui.tap(KEY_ENTER) # Fly
	await _wait(0.2)
	var failed_recorder := FakeRecorder.new()
	app.flight.recorder = failed_recorder
	app.open_pause()
	await ui.settle()
	rejected_before = app.menu_audio.cue_count(&"reject")
	var exits_before: int = app.menu_audio.cue_count(&"exit")
	app.end_flight()
	await ui.settle()
	var recovery := app.get("_trace_recovery_dialog") as ConfirmationDialog
	_check("failed trace save sounds error before any exit",
		app.menu_audio.cue_count(&"reject") == rejected_before + 1
		and app.menu_audio.cue_count(&"exit") == exits_before)
	var recovery_message := recovery.find_child("TraceRecoveryMessage", true, false) as Label if recovery != null else null
	_check("failed save opens explicit recovery with Stay as the safe default",
		recovery != null and recovery.visible and recovery.get_ok_button().text == "Stay"
		and recovery_message != null and "was not saved" in recovery_message.text
		and failed_recorder.stop_calls == 1,
		recovery_message.text if recovery_message != null else "no recovery dialog message")
	_check("failed-save decision keeps the current flight held", app.flight != null
		and app.flight.session.holds.has("exit_guard"))
	if recovery != null:
		recovery.confirmed.emit() # Stay cancels this End request without resolving the trace.
	await ui.settle()
	_check("Stay cancels the departure audibly", app.menu_audio.cue_count(&"cancel") > 0
		and app.menu_audio.cue_count(&"exit") == exits_before)
	_check("Stay keeps the failed trace pending and the flight in place", app.flight != null
		and failed_recorder.stop_calls == 1
		and app._trace_recovery.pending_count() == 1)
	app.end_flight()
	await ui.settle()
	recovery = app.get("_trace_recovery_dialog") as ConfirmationDialog
	_check("a later End reoffers recovery without stopping or discarding implicitly",
		recovery != null and recovery.visible and failed_recorder.stop_calls == 1
		and app._trace_recovery.pending_count() == 1)
	if recovery != null:
		recovery.custom_action.emit("discard")
	await ui.settle()
	_check("only explicit Discard trace and continue ends the flight", app.flight == null
		and app.home != null and failed_recorder.stop_calls == 1
		and app._trace_recovery.pending_count() == 0)
	_check("resolved End flight emits exactly one departure", app.menu_audio.cue_count(&"exit") == exits_before + 1)

	# Statistics has a separate save decision after trace recovery. A failed Retry
	# must release the old native exclusive window before presenting its replacement.
	var statistics_retries := [0]
	app._statistics_save_failed(func() -> void:
		statistics_retries[0] += 1
		app._statistics_save_failed(func() -> void: statistics_retries[0] += 1))
	await ui.settle()
	var statistics_dialog: ConfirmationDialog = app._statistics_save_dialog
	_check("statistics save decision focuses Cancel", statistics_dialog.get_cancel_button().has_focus())
	statistics_dialog.confirmed.emit()
	await ui.settle()
	statistics_dialog = app._statistics_save_dialog
	_check("failed statistics retry safely replaces the exclusive dialog", statistics_retries[0] == 1
		and is_instance_valid(statistics_dialog) and statistics_dialog.visible
		and statistics_dialog.get_cancel_button().has_focus())
	statistics_dialog.canceled.emit()
	await ui.settle()
	_check("statistics cancellation leaves Home available", app.home != null and statistics_retries[0] == 1)

	# --- Five Home -> Fly -> End cycles leave nothing behind.
	var counts := []
	for i in 5:
		await ui.settle()
		await ui.settle()
		counts.append(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		await ui.tap(KEY_ENTER)
		await _wait(0.2)
		app.open_pause()
		await ui.settle()
		app.end_flight()
	await ui.settle()
	await ui.settle()
	counts.append(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_check("5 cycles: same node count on Home every time %s" % str(counts), counts.min() == counts.max())
	_check("5 cycles: no session, engine sound or pause menu left", _count(root, "FlightSession") == 0
		and root.find_children("engine_sound", "", true, false).is_empty() and root.find_children("PauseMenu", "", true, false).is_empty())

	await ui.close_app(app)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	print("all UI pause checks passed" if _failures == 0 else "%d failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _run_pause_layout_checks() -> void:
	var saved_text_scale := ScreenTheme.text_scale
	ScreenTheme.text_scale = 1.0
	for reference_size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var layout_viewport := SubViewport.new()
		layout_viewport.size = reference_size
		layout_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(layout_viewport)
		var session := PauseLayoutSession.new()
		layout_viewport.add_child(session)
		var pause := load("res://ui/pause_menu.gd").new() as CanvasLayer
		layout_viewport.add_child(pause)
		pause.show_for(session)
		await process_frame
		await process_frame
		var scroll: ScrollContainer = pause.find_child("PauseScroll", true, false) as ScrollContainer
		var panel_rect: Rect2 = scroll.get_parent().get_global_rect()
		_check("default Pause fits %s without a scrollbar" % str(reference_size),
			not scroll.get_v_scroll_bar().visible,
			"screen=%s panel=%s scroll=%s" % [str(layout_viewport.size),
			str(panel_rect), str(scroll.get_global_rect())])
		_check("100% Pause rail stays at its base width",
			is_equal_approx(panel_rect.size.x, float(pause.WIDTH)), str(panel_rect))
		_check("default Resume stays inside the pause panel",
			scroll.get_global_rect().encloses(pause.continue_button.get_global_rect()))
		pause.queue_free()
		session.queue_free()
		layout_viewport.queue_free()
		await process_frame

	var teardown_parent := Node.new()
	root.add_child(teardown_parent)
	var teardown_session := PauseLayoutSession.new()
	teardown_parent.add_child(teardown_session)
	var teardown_pause := load("res://ui/pause_menu.gd").new() as CanvasLayer
	teardown_parent.add_child(teardown_pause)
	teardown_pause.show_for(teardown_session)
	var pending_focus := Callable(teardown_pause, "_focus_primary")
	teardown_pause.queue_free()
	await process_frame
	_check("pending Pause focus is disconnected when teardown frees the menu",
		not is_instance_valid(teardown_pause) and not process_frame.is_connected(pending_focus))
	teardown_session.queue_free()
	teardown_parent.queue_free()
	await process_frame

	var scale_viewport := SubViewport.new()
	scale_viewport.size = Vector2i(1920, 1080)
	scale_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(scale_viewport)
	var scale_parent := Node.new()
	scale_viewport.add_child(scale_parent)
	var scale_session := PauseLayoutSession.new()
	scale_parent.add_child(scale_session)
	var scale_pause := load("res://ui/pause_menu.gd").new() as CanvasLayer
	scale_parent.add_child(scale_pause)
	scale_pause.show_for(scale_session)
	await process_frame
	var scale_panel: PanelContainer = scale_pause.find_children("*", "PanelContainer", true, false)[0] as PanelContainer
	var scale_screen := scale_pause.get_node("Screen") as Control
	_check("live Pause starts with its base rail width at 100%",
		is_equal_approx(scale_panel.custom_minimum_size.x, 432.0), str(scale_panel.custom_minimum_size))
	ScreenTheme.text_scale = 2.0
	scale_screen.theme = ScreenTheme.build()
	await process_frame
	_check("live theme change expands the Pause rail at 200%",
		scale_panel.custom_minimum_size.x > 432.0 and scale_panel.custom_minimum_size.x <= 864.0,
		str(scale_panel.custom_minimum_size))
	ScreenTheme.text_scale = 1.0
	scale_screen.theme = ScreenTheme.build()
	await process_frame
	_check("live theme revert restores the base Pause rail at 100%",
		is_equal_approx(scale_panel.custom_minimum_size.x, 432.0), str(scale_panel.custom_minimum_size))
	scale_pause.queue_free()
	scale_session.queue_free()
	scale_parent.queue_free()
	scale_viewport.queue_free()
	await process_frame

	ScreenTheme.text_scale = 2.0
	TranslationServer.set_locale("es")
	var enlarged_viewport := SubViewport.new()
	enlarged_viewport.size = Vector2i(1920, 1080)
	enlarged_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(enlarged_viewport)
	var delayed_session := PauseLayoutSession.new()
	delayed_session.pause_reason = "radio disconnected"
	enlarged_viewport.add_child(delayed_session)
	var enlarged_pause := load("res://ui/pause_menu.gd").new() as CanvasLayer
	enlarged_viewport.add_child(enlarged_pause)
	enlarged_pause.show_for(delayed_session)
	enlarged_pause.set_identity("Workshop trial · Aircraft · Field")
	enlarged_pause.set_trial_identity({state = "modified", name = "Draft", saved_name = "Trainer", revision = 4})
	_check("Pause displays the frozen draft and its saved ancestor", enlarged_pause.identity_label.text.contains("Draft")
		and enlarged_pause.identity_label.text.contains("Trainer") and enlarged_pause.identity_label.text.contains("4"))
	enlarged_pause.set_trial_identity({})
	_check("clearing trial identity preserves only aircraft and field", enlarged_pause.identity_label.text == "Workshop trial · Aircraft · Field")
	enlarged_pause.set_identity("")
	await process_frame
	await process_frame
	var enlarged_scroll: ScrollContainer = enlarged_pause.find_child("PauseScroll", true, false) as ScrollContainer
	var enlarged_panel_rect: Rect2 = enlarged_scroll.get_parent().get_global_rect()
	_check("200% Pause rail widens while staying within the viewport bound",
		enlarged_panel_rect.size.x >= 700.0 and enlarged_panel_rect.size.x <= 1920.0 * 0.45
		and enlarged_panel_rect.end.x <= 1920.0,
		str(enlarged_panel_rect))
	var continue_button: Button = enlarged_pause.continue_button
	continue_button.text = "Continuar" # SceneTree translation is bypassed in this detached viewport fixture.
	var button_style: StyleBox = continue_button.get_theme_stylebox("normal")
	var text_font: Font = continue_button.get_theme_font("font")
	var text_width: float = text_font.get_string_size(
		continue_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, continue_button.get_theme_font_size("font_size")
	).x
	var available_text_width: float = continue_button.size.x - button_style.get_content_margin(SIDE_LEFT) - button_style.get_content_margin(SIDE_RIGHT)
	_check("Spanish Continue stays on one line at 200% text",
		continue_button.text == "Continuar" and continue_button.autowrap_mode == TextServer.AUTOWRAP_WORD
		and text_width <= available_text_width,
		"text=%s width=%.1f available=%.1f mode=%d" % [continue_button.text, text_width, available_text_width,
		continue_button.autowrap_mode])
	var enlarged_column: VBoxContainer = enlarged_scroll.get_child(0) as VBoxContainer
	var pause_header: Control = enlarged_column.get_child(0) as Control
	enlarged_scroll.ensure_control_visible(continue_button)
	await process_frame
	var scroll_rect: Rect2 = enlarged_scroll.get_global_rect()
	var header_rect: Rect2 = pause_header.get_global_rect()
	var continue_rect: Rect2 = continue_button.get_global_rect()
	_check("200% Pause keeps its header and Continue visible together",
		scroll_rect.encloses(header_rect) and scroll_rect.encloses(continue_rect),
		"scroll=%s header=%s continue=%s scroll_y=%d max=%d" % [str(scroll_rect), str(header_rect),
		str(continue_rect), enlarged_scroll.scroll_vertical, enlarged_scroll.get_v_scroll_bar().max_value])
	_check("200% Continue remains enabled and keyboard-focusable",
		not continue_button.disabled and continue_button.focus_mode != Control.FOCUS_NONE)
	_check("200% exits are visible and Quit remains operable",
		enlarged_pause.exit_options_container.visible and enlarged_pause.quit_button.visible
		and not enlarged_pause.quit_button.disabled
		and enlarged_pause.quit_button.focus_mode != Control.FOCUS_NONE)
	enlarged_pause.set_identity("Workshop trial · Aircraft · Field")
	enlarged_pause.set_trial_identity({state = "modified", name = "Weekend Trainer", saved_name = "Weekend Trainer", revision = 4})
	await process_frame
	await process_frame
	enlarged_scroll.ensure_control_visible(continue_button)
	await process_frame
	_check("200% trial identity wraps within the rail and Resume remains reachable",
		enlarged_pause.identity_label.autowrap_mode != TextServer.AUTOWRAP_OFF
		and enlarged_pause.identity_label.size.x <= enlarged_scroll.size.x
		and enlarged_scroll.get_global_rect().encloses(continue_button.get_global_rect()))
	enlarged_pause.queue_free()
	delayed_session.queue_free()
	enlarged_viewport.queue_free()
	await process_frame
	TranslationServer.set_locale("en")
	ScreenTheme.text_scale = saved_text_scale


func _run_trial_identity_layout_checks() -> void:
	var saved_text_scale := ScreenTheme.text_scale
	for locale: String in ["en", "de"]:
		for text_scale: float in [1.0, 2.0]:
			TranslationServer.set_locale(locale)
			ScreenTheme.text_scale = text_scale
			var viewport := SubViewport.new()
			viewport.size = Vector2i(1920, 1080)
			viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			root.add_child(viewport)
			var session := PauseLayoutSession.new()
			viewport.add_child(session)
			var pause := load("res://ui/pause_menu.gd").new(true, true) as CanvasLayer
			viewport.add_child(pause)
			pause.show_for(session)
			pause.set_identity("Workshop trial · Aircraft · Field")
			var draft_name := "W".repeat(Store.MAX_NAME_LENGTH)
			var saved_name := "M".repeat(Store.MAX_NAME_LENGTH)
			pause.set_trial_identity({state = "modified", name = draft_name, saved_name = saved_name, revision = 999})
			pause.active_alerts_button.visible = true
			await process_frame
			await process_frame
			var scroll: ScrollContainer = pause.find_child("PauseScroll", true, false)
			var prefix := "1080p trial identity %s %.0f%%" % [locale, text_scale * 100.0]
			_check(prefix + " retains both maximum-length names", pause.identity_label.text.contains(draft_name)
				and pause.identity_label.text.contains(saved_name))
			if locale == "de":
				_check(prefix + " uses German text", pause.identity_label.text.contains("Ungespeicherter Entwurf im Test:"))
			else:
				TranslationServer.set_locale("de")
				await process_frame
				_check(prefix + " updates after a live language change", pause.identity_label.text.contains("Ungespeicherter Entwurf im Test:"))
				TranslationServer.set_locale("en")
				await process_frame
			scroll.scroll_vertical = 0
			await process_frame
			var top_visible: bool = pause.identity_label.get_global_rect().position.y >= scroll.get_global_rect().position.y \
				and pause.identity_label.get_global_rect().position.y < scroll.get_global_rect().end.y
			# For a label taller than the viewport, ensure_control_visible cannot fit
			# both ends at once. A user can scroll to the remaining lines.
			scroll.scroll_vertical += maxi(0, ceili(pause.identity_label.get_global_rect().end.y - scroll.get_global_rect().end.y))
			await process_frame
			var bottom_visible: bool = pause.identity_label.get_global_rect().end.y <= scroll.get_global_rect().end.y \
				and pause.identity_label.get_global_rect().end.y > scroll.get_global_rect().position.y
			_check(prefix + " top and bottom are reachable by scrolling", top_visible and bottom_visible,
				"scroll=%s label=%s" % [str(scroll.get_global_rect()), str(pause.identity_label.get_global_rect())])
			scroll.ensure_control_visible(pause.continue_button)
			await process_frame
			_check(prefix + " keeps Resume reachable", scroll.get_global_rect().encloses(pause.continue_button.get_global_rect())
				and not pause.continue_button.disabled)
			scroll.ensure_control_visible(pause.active_alerts_button)
			await process_frame
			_check(prefix + " keeps active alerts reachable", scroll.get_global_rect().encloses(pause.active_alerts_button.get_global_rect()))
			viewport.queue_free()
			await process_frame
	TranslationServer.set_locale("en")
	ScreenTheme.text_scale = saved_text_scale


static func _count(n: Node, script_name: String) -> int:
	var count := 0
	for c in n.find_children("*", "Node", true, false):
		var s: Script = c.get_script()
		if s != null and s.resource_path.get_file().get_basename() == script_name.to_snake_case():
			count += 1
	return count


## Stands in for the recorder when the disk refuses the trace.
class FakeRecorder extends RefCounted:
	var recording := true
	var stop_calls := 0
	var note := ""

	func stop(_path := "") -> Error:
		stop_calls += 1
		recording = false
		note = "trace save failed: error %d" % ERR_CANT_CREATE
		return ERR_CANT_CREATE

	func detach() -> void:
		recording = false

	func seconds() -> float:
		return 0.0


class PauseLayoutSession extends Node:
	var pause_reason := ""
	var external_controller_selection := false
	var crash: Dictionary = {}

	func is_flyable() -> bool:
		return true
