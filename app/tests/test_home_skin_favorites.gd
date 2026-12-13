## Exercise the startup draw and the gallery's favorite through the normal Home routes.
extends SceneTree

const AppRoot := preload("res://app_root.gd")
const Preferences := preload("res://app_state/preferences.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const CORSAIR := "f4u-corsair-250"
const CAR := "monster-car-2"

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
	picker.favorite_button.pressed.emit()
	picker.buttons[1].pressed.emit()
	var tried: String = aircraft_choices[1].id
	_check("trying another paint updates the aircraft", app.home.livery_id == tried and app.home_scene.requested_livery == tried)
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
