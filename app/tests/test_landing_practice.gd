extends SceneTree

const Ui := preload("res://tests/ui_driver.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _check_debrief(app: Node, attempt: RefCounted, east: bool) -> void:
	var label: Label = app.pause_menu.note_label
	var actual: Dictionary = attempt.result
	var evidence: Dictionary = actual.get("pre_contact", {})
	print("Approach evidence ", evidence, " touchdown ", actual.get("touchdown", {}))
	check("the flight retained 60 accepted samples before contact", not evidence.is_empty()
		and evidence.last_tick - evidence.first_tick == 59 and evidence.last_tick < actual.touchdown.tick)
	if not east:
		check("the short approach receives a descent correction from its own pre-contact rate",
			not evidence.is_empty() and label.text.contains("descended at %.1f m/s" % evidence.mean_sink_mps)
			and label.text.contains("reduce the descent earlier"))
	else:
		check("successful approach gets no short-landing advice", not label.text.contains("reduce the descent earlier"))
	if not actual.is_empty() and not actual.touchdown.is_empty():
		check("the flown debrief describes the correct side of the threshold",
			label.text.contains("past the threshold" if east else "short of the threshold"))
	var sign_east := 1.0 if east else -1.0
	for row in [[-34.3, -2.0, "34.3 m short of the threshold", "2.0 m left of the centerline"],
			[6.2, 2.0, "6.2 m past the threshold", "2.0 m right of the centerline"],
			[0.0, 0.0, "at the threshold", "on the centerline"],
			[-0.04, 0.04, "at the threshold", "on the centerline"],
			[0.06, -0.06, "0.1 m past the threshold", "0.1 m left of the centerline"]]:
		var point: Dictionary = attempt.coordinates(15.0 - sign_east * row[1], sign_east * (row[0] - 50.0))
		attempt.result = {outcome = "incident", touchdown = point}
		app._landing_result_ready(attempt.result, app.flight)
		check("runway offsets from the pilot's perspective " + str(row), label.text.contains(row[2])
			and label.text.contains(row[3]) and not label.text.contains("-0.0"))
		if row[0] == -34.3:
			TranslationServer.set_locale("es")
			check("the open debrief follows language changes", label.text.contains("antes del umbral") and label.text.contains("izquierda"))
			TranslationServer.set_locale("en")
	attempt.result = actual
	if not actual.is_empty():
		app._landing_result_ready(actual, app.flight)


func _check_sink_window() -> void:
	var attempt := preload("res://scenarios/landing_attempt.gd").new({}, true)
	for i in 62:
		var down := 9.0 if i < 2 else (1.0 if i < 32 else 2.0)
		attempt._observe_approach({tick = i + 1, velocity_ned = PackedFloat64Array([12.0, 0.0, down])})
	attempt._observe_approach({tick = 63, supported = true, velocity_ned = PackedFloat64Array([12.0, 0.0, -20.0])})
	attempt._observe_approach({tick = 64, velocity_ned = PackedFloat64Array([12.0, 0.0, -2.0])})
	check("pre-contact sink excludes the impact, bounce and older samples",
		attempt._pre_contact == {first_tick = 3, last_tick = 62, mean_sink_mps = 1.5})
	attempt.reset()
	for tick in range(1, 62):
		if tick != 20:
			attempt._observe_approach({tick = tick, velocity_ned = PackedFloat64Array([0.0, 12.0, 2.0])})
	attempt._observe_approach({tick = 62, terminal = true})
	check("retry and a missing tick leave no stale coaching", attempt._pre_contact.is_empty())


func _run() -> void:
	_check_sink_window()
	var ui := Ui.new(self)
	var app: Node = load("res://app_root.tscn").instantiate()
	app.preferences_path = "user://test_landing_practice_%d.cfg" % OS.get_process_id()
	app.statistics_path = app.preferences_path + ".history"
	app.user_args = PackedStringArray()
	root.add_child(app)
	await ui.settle()
	app.set_aircraft("extra-300-electric")
	app.home.set_battery_mode("pack")
	check("source aircraft uses a finite pack", app.home.battery_mode == "pack")
	var preferred: Dictionary = app.preferences.duplicate(true)
	app.home.landing_practice_button.pressed.emit()
	var cancelled := app.home.get_node("LandingBriefing") as ConfirmationDialog
	cancelled.canceled.emit()
	await ui.settle()
	check("cancel returns to the original Home selection", app.flight == null and app.home.selected_id() == preferred.aircraft)
	if app.statistics_service.persistent:
		app.statistics_service.store.writable = false
		app.home.landing_practice_button.pressed.emit()
		app.home.get_node("LandingBriefing").confirmed.emit()
		await ui.settle()
		var refused := app.home.get_node_or_null("LandingBriefing") as ConfirmationDialog
		check("unavailable history keeps the briefing and explains the failure", app.flight == null and refused != null
			and refused.dialog_text.contains("writable"))
		app.statistics_service.store.writable = true
		if refused != null: refused.canceled.emit()
		await ui.settle()
	for direction in ["east", "west"]:
		app.home.landing_practice_button.pressed.emit()
		var briefing := app.home.get_node("LandingBriefing") as ConfirmationDialog
		check("briefing states the objective and active input", briefing.dialog_text.contains("stop") and briefing.dialog_text.contains("Keyboard"))
		if direction == "east": briefing.confirmed.emit()
		else: briefing.custom_action.emit("west")
		await ui.settle()
		check("lesson waits at Ready on Club field", app.flight != null and app.screens.is_top("pause"))
		if app.flight == null or app.pause_menu == null: break
		var session: Node = app.flight.session
		var initial: PackedByteArray = session.sim.state.to_byte_array()
		var controls: PackedByteArray = session.sim.inputs.to_byte_array()
		var attempt: RefCounted = app.flight.landing_attempt
		var initial_view: String = app.flight._rig.view
		check("start is the selected approach at tick zero", session.sim.tick == 0 and app.flight.aircraft_id == Catalog.DEFAULT_ID
			and is_equal_approx(session.sim.state[2], -6.0) and is_equal_approx(session.sim.state[1], -144.0 if direction == "east" else 144.0))
		var threshold: Dictionary = attempt.coordinates(15.0, -50.0 if direction == "east" else 50.0)
		check("entry threshold has zero signed coordinates", threshold.threshold_m == 0.0 and threshold.cross_track_m == 0.0)
		check("classifier uses the installed lesson", app.statistics_service.landing_attempt == attempt)
		app.continue_flight()
		await ui.settle()
		app.open_pause()
		var previous_tick: int = app.statistics_service.detector.last_observed_tick()
		app.flight._rig.set_view("chase" if initial_view != "chase" else "pilot")
		app.restart_flight()
		check("retry reproduces state and controls", session.sim.state.to_byte_array() == initial and session.sim.inputs.to_byte_array() == controls)
		var early: Array = app.statistics_service.data.sessions.back().get("metadata", {}).get("early_landing_attempts", [])
		check("restart retains the early attempt and its last tick", not early.is_empty() and early.back().result.tick == previous_tick
			and early.back().result.outcome == "interrupted" and early.back().setup.direction == direction
			and is_equal_approx(early.back().setup.fuel_mass_kg, 0.149961) and is_equal_approx(early.back().setup.fuel_fill, 0.5))
		check("retry restores the launch camera and waits for release", app.flight._rig.view == initial_view and app.screens.is_top("pause"))
		app.continue_flight()
		var card := preload("res://tests/crosswind_landing_card.gd").new(direction == "east")
		card.fixed_final = direction == "west"
		var flown: Dictionary = preload("res://tests/landing_test_driver.gd").fly(session, app.flight.field,
			direction == "east", 0.0, 0.0, 0.0, 46.0, 6.0, card)
		check("accepted landing episode resolves", not attempt.result.is_empty())
		if not attempt.result.is_empty():
			check("controlled pass succeeds and fixed inputs fail: " + str(attempt.result),
				attempt.result.outcome == "full_stop" if direction == "east" else attempt.result.outcome in ["incident", "crash", "bounce_departure", "uncontrolled_stop"])
			check("landing result persisted with the flight", app.statistics_service.data.records.any(func(row: Dictionary) -> bool:
				return row.get("metadata", {}).get("landing_result", {}) == attempt.result))
			if direction == "west" and not session.prop_strike.is_empty():
				check("propeller strike has an observed cause", attempt.result.get("incident_reason") == "Propeller strike")
			if direction == "east":
				check("independent wheels stop within runway", flown.stop_time_s > 0.0 and flown.min_runway_margin_m >= 0.0)
		await ui.settle()
		app.open_pause()
		_check_debrief(app, attempt, direction == "east")
		if direction == "east":
			app.pause_menu.find_child("FreeFlight", true, false).pressed.emit()
			await ui.settle()
			check("Free flight launches the saved aircraft without a lesson", app.flight != null
				and app.flight.aircraft_id == preferred.aircraft and app.flight.landing_attempt == null)
			app.open_pause()
			app.end_flight()
			await ui.settle()
		else:
			app.change_aircraft()
			await ui.settle()
			check("Hangar focuses the flown lesson aircraft", app.home != null
				and app.home._catalog_buttons[app.home._catalog_ids.find(Catalog.DEFAULT_ID)].has_focus())
		check("ordinary flight choices survive the lesson", app.home != null and app.preferences.aircraft == preferred.aircraft
			and app.preferences.start_choice == preferred.start_choice and app.preferences.weather_config == preferred.weather_config)
	await ui.close_app(app)
	print("Landing practice: %d failed" % failures)
	quit(1 if failures else 0)
