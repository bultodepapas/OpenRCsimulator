## Exercise the startup draw and the gallery's favorite through the normal Home routes.
extends SceneTree

const AppRoot := preload("res://app_root.gd")
const Preferences := preload("res://app_state/preferences.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const CORSAIR := "f4u-corsair-250"
const CAR := "monster-car-2"

class HeldResources:
	extends "res://ui/home_preview_resources.gd"

	var delivery := Callable()

	func request_vehicle(_id: String, _paint: String, callback: Callable) -> void:
		delivery = callback

	func cancel_for(_owner: Object, _release_resources := true) -> void:
		delivery = Callable()

	func complete(ok: bool) -> void:
		var callback := delivery
		delivery = Callable()
		if callback.is_valid():
			callback.call(ok)


var _checks := 0
var _failures := 0
var _prefs := "user://test_home_skin_favorites_%s.cfg" % OS.get_process_id()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_clean()
	var ui := UiDriver.new(self)
	var settings := Preferences.DEFAULTS.duplicate(true)
	settings.aircraft = CORSAIR
	settings.check_updates = false
	settings.first_flight_hint_seen = true
	settings.time_of_day = "day"
	settings.random_sky_on_start = false
	_check("create private settings", Preferences.save_to(_prefs, settings) == OK)

	var app := _open_home()
	var first_aircraft_paint: String = app.home.livery_id
	_check("startup shows the selected aircraft paint on the backdrop",
		app.home.aircraft_id == CORSAIR and app.home_scene.requested_livery == first_aircraft_paint)
	app.set_vehicle(CAR)
	var first_car_paint: String = app.home.livery_id
	var car_choices: Array = app.home.livery_choices()
	_check("car offers several paints including its unnamed factory paint",
		car_choices.size() > 1 and car_choices[0].id == "")
	app.set_aircraft(CORSAIR)
	_check("returning to the aircraft keeps this session's draw", app.home.livery_id == first_aircraft_paint)
	var picker: Node = _open_gallery(app)
	var aircraft_choices: Array = app.home.livery_choices()
	_check("Corsair gallery names its factory paint", aircraft_choices.size() > 1 and aircraft_choices[0].id == "midnight")
	picker.buttons[0].pressed.emit()
	var lock := _prefs + Preferences.PreferencesFile.LOCK_SUFFIX
	var owns_lock := DirAccess.make_dir_absolute(lock) == OK
	_check("hold the private settings lock", owns_lock)
	var favorite_generation: int = app.home_scene._preview_generation
	picker.favorite_button.pressed.emit()
	_check("a failed favorite save is actionable inside the gallery", picker._save_retry.is_visible_in_tree()
		and picker._save_retry.text.contains(tr("Retry save")) and app.preferences.paint_favorites[CORSAIR] == "")
	app.close_livery_picker()
	picker = _open_gallery(app)
	await ui.settle()
	_check("reopening the gallery retains the save error", picker._save_retry.is_visible_in_tree())
	if owns_lock:
		DirAccess.remove_absolute(lock)
	picker._save_retry.grab_focus()
	await ui.tap(KEY_ENTER)
	_check("retry writes the favorite without changing the paint or losing focus", not picker._save_retry.visible
		and app.home_scene._preview_generation == favorite_generation and picker.buttons[0].has_focus()
		and Preferences.load_from(_prefs).paint_favorites.get(CORSAIR) == "")
	picker.buttons[1].pressed.emit()
	var tried: String = aircraft_choices[1].id
	_check("trying another paint updates the aircraft", app.home.livery_id == tried and app.home_scene.requested_livery == tried)
	# Take ownership of one uncached request so only its real delivery can fail or finish the retry.
	var resources := HeldResources.new()
	app.add_child(resources)
	var broker: Node = app.home_scene.preview_resources
	app.home_scene.preview_resources = resources
	var missing_index := 2
	while aircraft_choices[missing_index].id == first_aircraft_paint:
		missing_index += 1
	var failed_paint: String = aircraft_choices[missing_index].id
	picker.buttons[missing_index].pressed.emit()
	_check("pending try-on is visible in the open gallery", picker._preview_status.is_visible_in_tree()
		and picker._preview_status.text == "Loading aircraft preview…")
	var generation: int = app.home_scene._preview_generation
	var dispatched: bool = await ui.wait_until(func() -> bool: return resources.delivery.is_valid())
	_check("the selected paint reaches its held loader", dispatched)
	resources.complete(false)
	_check("failed paint exposes a retry on its selected card", picker._preview_status.is_visible_in_tree()
		and picker.buttons[missing_index].accessibility_name.contains(tr("Retry")))
	app.close_livery_picker()
	picker = _open_gallery(app)
	await ui.settle()
	_check("reopened gallery retains the failure and focuses its failed card", picker._retry_current
		and picker.buttons[missing_index].has_focus())
	var before_retry := FileAccess.get_file_as_bytes(_prefs)
	var paint_history := FileAccess.get_file_as_bytes(_prefs + ".last-paint-" + CORSAIR)
	await ui.tap(KEY_ENTER)
	_check("retry restarts only this preview and keeps its focus", app.home_scene._preview_generation == generation + 1
		and app.home_scene.requested_livery == failed_paint and picker.buttons[missing_index].has_focus())
	_check("retry keeps the favorite, preferences and try-on history", app.preferences.paint_favorites[CORSAIR] == ""
		and FileAccess.get_file_as_bytes(_prefs) == before_retry
		and FileAccess.get_file_as_bytes(_prefs + ".last-paint-" + CORSAIR) == paint_history)
	var retried: bool = await ui.wait_until(func() -> bool: return resources.delivery.is_valid())
	_check("retry reaches the loader again", retried)
	resources.complete(true)
	var ready: bool = await ui.wait_until(func() -> bool: return not app.home_scene.preview_pending)
	_check("successful retry clears only the preview error", ready and not picker._retry_current
		and not picker._preview_status.visible and app.home_scene.airplane.get("livery", "") == failed_paint)
	app.home_scene.preview_resources = broker
	picker.buttons[1].pressed.emit() # Immediate Fly must still use the latest accepted paint.
	app.close_livery_picker()
	picker = _open_gallery(app)
	_check("reopening the gallery keeps the last try-on", app.home.livery_id == tried)
	app.close_livery_picker()
	await ui.settle() # Done returns keyboard focus to Home before the player starts the flight.
	app.start_flight()
	_check("the flight uses the paint tried on in Home", app.flight != null and app.flight.livery == tried
		and app.flight._airplane.get("livery", "") == tried)
	if app.flight != null:
		app.flight.recorder.detach()
		app.flight.recorder.recording = false
	await ui.close_app(app)

	app = _open_home()
	_check("aircraft starts in its favorite even after trying another paint", app.home.aircraft_id == CORSAIR and app.home.livery_id == "")
	app.set_vehicle(CAR)
	_check("the unpinned car draws a different paint next session", app.home.livery_id != first_car_paint)
	picker = _open_gallery(app)
	picker.buttons[0].pressed.emit()
	picker.favorite_button.pressed.emit()
	picker.buttons[1].pressed.emit()
	app.close_livery_picker()
	app.set_aircraft(CORSAIR)
	picker = _open_gallery(app)
	picker.favorite_button.pressed.emit() # Remove the factory favorite.
	app.close_livery_picker()
	await ui.close_app(app)

	app = _open_home()
	_check("removing the aircraft favorite resumes rotation", app.home.aircraft_id == CORSAIR and app.home.livery_id != "")
	app.set_vehicle(CAR)
	_check("the car's unnamed factory favorite survives independently", app.home.livery_id == "" and app.home_scene.requested_livery == "")
	await ui.close_app(app)
	_clean()
	print("Home skin favorites checks=%d failures=%d" % [_checks, _failures])
	quit(1 if _failures else 0)


func _open_home() -> Node:
	var app := AppRoot.new()
	app.user_args = PackedStringArray()
	app.preferences_path = _prefs
	root.add_child(app)
	return app


func _open_gallery(app: Node) -> Node:
	app.home.livery_button.pressed.emit()
	return app.screens.get_screen("liveries")


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL " + label)


func _clean() -> void:
	var prefix := _prefs.get_file()
	for entry: String in DirAccess.get_files_at("user://"):
		if entry == prefix or entry.begins_with(prefix + "."):
			DirAccess.remove_absolute("user://".path_join(entry))
