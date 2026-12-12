## Optimization review row 8 (F47, F46): a staged launch cancelled while it waits for Home scene preparation must
## not build a candidate flight, and an early cancel keeps the Home rebuild the launch had set aside.
## Run: godot --headless --path . --script res://tests/test_flight_loading_cancel_wait.gd
extends SceneTree

const Preferences := preload("res://app_state/preferences.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const PREFS := "user://test_flight_loading_cancel_wait.cfg"
const HELICOPTER := "xcell-60-research"

var _checks := 0
var _failures := 0


class HeldHomeApp extends "res://app_root.gd":
	var hold_home_busy := false
	var hold_activity_route := false
	var waited_in_home_busy := false
	var flight_creations := 0
	var rebuild_queues := 0

	func _home_scene_preparation_busy() -> bool:
		if hold_activity_route:
			return true
		if hold_home_busy and _loading_active:
			waited_in_home_busy = true
			return true
		return super()

	func shutdown_home_flight_preparation() -> void:
		while hold_activity_route:
			await get_tree().process_frame
		await super()

	func _create_flight(aircraft_id: String = "") -> Node:
		flight_creations += 1
		return super(aircraft_id)

	func _queue_home_scene_rebuild() -> void:
		rebuild_queues += 1
		super()


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool, detail: String = "") -> void:
	_checks += 1
	if passed:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _frames(count: int = 4) -> void:
	for _index in count:
		await process_frame


func _wait_until(condition: Callable, max_frames: int = 1800) -> bool:
	for _index in max_frames:
		if condition.call():
			return true
		await process_frame
	return bool(condition.call())


func _clear_test_files() -> void:
	for path: String in [PREFS, PREFS + ".display", PREFS + ".controllers", PREFS + ".legacy_rc"]:
		var absolute := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(absolute):
			DirAccess.remove_absolute(absolute)


func _run() -> void:
	TranslationServer.set_locale("en")
	_clear_test_files()
	var preferences: Dictionary = Preferences.DEFAULTS.duplicate(true)
	preferences.first_flight_hint_seen = true
	preferences.start_choice = FlightSession.START_RUNWAY
	_check("isolated test preferences save", Preferences.save_to(PREFS, preferences) == OK)
	var app := HeldHomeApp.new()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	app.flight_loading_enabled = true
	app.window_focus_probe = func() -> bool: return true
	root.add_child(app)
	await _frames(8)
	if app.controllers != null:
		app.controllers.select_devices(-1, -1)
	var original_home: Control = app.home

	# Cancel while the rotorcraft launch waits for Home scene preparation: no candidate may be built.
	_check("the research helicopter is selectable", app.set_aircraft(HELICOPTER))
	app.hold_home_busy = true
	app.start_flight()
	# After its first checkpoint the rotorcraft route detaches Home and has no await before this wait, so a detached
	# Home with loading still active means the launch is inside the wait (_process also polls the busy flag).
	var waiting := await _wait_until(func() -> bool:
		return not app._loading_active or (app.home_scene != null and not app.home_scene.is_inside_tree()), 600)
	await _frames(3)
	_check("the helicopter launch reaches the Home preparation wait", waiting and app._loading_active
		and app.home_scene != null and not app.home_scene.is_inside_tree() and app._loading_phase == "Preparing resources"
		and app.flight_creations == 0)
	app.cancel_flight_loading()
	await _frames(3)
	app.hold_home_busy = false
	var finished := await _wait_until(func() -> bool: return not app._loading_active, 600)
	await _frames(4)
	_check("a cancel during the wait builds no candidate flight", finished and app.flight_creations == 0
		and app.flight == null, "creations=%d" % app.flight_creations)
	_check("the cancelled launch returns to the same usable Home", app.home == original_home
		and app.screens.is_top("home") and app.home_scene != null and app.home_scene.is_inside_tree()
		and app.screens.get_screen("loading") == null and app.last_flight_loading.get("status", "") == "cancelled")

	# An early cancel keeps the Home rebuild that the launch set aside.
	await _frames(4)
	app.rebuild_queues = 0
	app._home_rebuild_source = weakref(app.home_scene)
	app._home_rebuild_queued = true
	app.start_flight()
	_check("starting the launch sets the queued Home rebuild aside", app._loading_active
		and not app._home_rebuild_queued and app._loading_restore_home_rebuild)
	app.cancel_flight_loading()
	var early_finished := await _wait_until(func() -> bool: return not app._loading_active, 600)
	await _frames(6)
	_check("an early cancel queues the set-aside Home rebuild again", early_finished and app.rebuild_queues == 1
		and app.flight_creations == 0, "queues=%d creations=%d" % [app.rebuild_queues, app.flight_creations])
	_check("the restored rebuild is applied and the flag is cleared", not app._home_rebuild_queued
		and not app._loading_restore_home_rebuild and app.screens.is_top("home"))

	await _check_activity_handoffs(app, original_home)

	app.queue_free()
	await _frames(4)
	_clear_test_files()
	print("Flight loading cancel wait: %d checks, %d failed" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_activity_handoffs(app: HeldHomeApp, surface: Control) -> void:
	const CAR := "monster-car-2"
	const QUAD := "openrc-fpv5-x1"
	var paint: String = app.VehicleRoster.skin_choices(CAR)[1].id
	for vehicle: String in [CAR, QUAD]:
		for round_trip: bool in [false, true]:
			_check("select activity before drain " + vehicle, app.set_vehicle(vehicle))
			app.set_livery("")
			var expected_vehicle := vehicle
			var expected_paint: String = surface.livery_id
			app.hold_activity_route = true
			surface.fly_button.pressed.emit()
			_check("activity waits for preparation " + vehicle, app._home_preparation_route_pending)
			if vehicle == CAR:
				app.set_livery(paint)
				_check("paint change is visible during Drive handoff", surface.livery_id == paint)
				if round_trip:
					app.set_livery(expected_paint)
				else:
					expected_paint = paint
			else:
				_check("aircraft selection succeeds during FPV handoff", app.set_aircraft(HELICOPTER))
				if round_trip:
					app.set_vehicle(QUAD)
				else:
					expected_vehicle = HELICOPTER
					expected_paint = surface.livery_id
			app.hold_activity_route = false
			await _frames(3)
			_check("%s edit cancels %s (round trip %s)" % [vehicle, "Drive" if vehicle == CAR else "FPV", round_trip],
				not app._home_preparation_route_pending and app.ground_vehicle == null and app.home == surface
				and app.screens.is_top("home") and surface.selected_id() == expected_vehicle and surface.livery_id == expected_paint)
			if app.home != surface:
				return

	app.set_vehicle(CAR)
	app.set_livery(paint)
	var original_field: String = app.landscape_id
	app.hold_activity_route = true
	surface.fly_button.pressed.emit()
	_check("field changes and returns during Drive handoff", app._home_preparation_route_pending
		and app.set_landscape("green_paradise") and app.set_landscape(original_field))
	app.hold_activity_route = false
	await _frames(3)
	_check("restoring the original field does not revive the pending Drive", app.ground_vehicle == null
		and app.home == surface and app.screens.is_top("home") and app.landscape_id == original_field)
	if app.home != surface:
		return

	app.hold_activity_route = true
	surface.fly_button.pressed.emit()
	_check("unchanged Drive waits for preparation", app._home_preparation_route_pending and app.ground_vehicle == null)
	app.hold_activity_route = false
	await _frames(3)
	var activity := app.ground_vehicle
	_check("unchanged Drive starts the approved car and paint", is_instance_valid(activity)
		and activity.vehicle_id == CAR and activity.vehicle_skin == paint and not app._home_preparation_route_pending)
