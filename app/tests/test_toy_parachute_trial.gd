## TPD-14c/d. A load reaches the flight: from Home, and from Workshop trials of a retractable and a scaled airplane. The
## freeze part alone runs with --part=freeze.
extends SceneTree

const App := preload("res://app_root.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Prefs := preload("res://app_state/preferences.gd")
const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const Choices := preload("res://ui/toy_load_choices.gd")
const Store := preload("res://app_state/toy_load_store.gd")
const Trial := preload("res://workshop/trial.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const CORSAIR := "f4u-corsair-250"
const PREF_PATH := "user://test_toy_parachute_trial.cfg"
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _freeze() -> void:
	var payload := {base_id = Catalog.DEFAULT_ID, base_bytes = FileAccess.get_file_as_bytes(Catalog.entry(Catalog.DEFAULT_ID).data),
		recipe = {scale = 1.25}}
	var plain := Trial.freeze(payload)
	var selection := {count = 4, batch = true}
	payload.toy_parachutes = selection
	var equipped := Trial.freeze(payload)
	selection.count = 1
	_check("trial freezes a detached load", equipped.get("toy_parachutes") == {count = 4, batch = true},
		str(equipped.get("errors")))
	_check("load has no effect on aircraft identity", plain.ok and equipped.ok and plain.identity == equipped.identity \
		and plain.presentation_identity == equipped.presentation_identity and not plain.has("toy_parachutes"))
	for invalid in [null, {}, {count = 0, batch = false}, {count = 13, batch = true}, {count = 2.5, batch = false},
			{count = 2, batch = 1}, {count = 2, batch = true, hatch = true}]:
		payload.toy_parachutes = invalid
		_check("malformed load refused", not Trial.freeze(payload).ok, str(invalid))
	var colors := Loadout.default_slots(4)
	colors[2] = {"size": "small", "primary": "ff6031", "secondary": "feffaa"}
	payload.toy_parachutes = {count = 4, batch = false, lights = "off", slots = colors}
	var custom := Trial.freeze(payload)
	colors[2].primary = "001122"
	_check("nested choices are detached and cannot affect the aircraft", custom.ok and custom.identity == plain.identity \
		and custom.toy_parachutes.slots[2].primary == "ff6031" and custom.toy_parachutes.lights == "off")
	for invalid: Variant in [null, [], "x", colors.slice(0, 3), [1, 2, 3, 4]]:
		payload.toy_parachutes.slots = invalid
		_check("reject missing, extra or malformed slots", not Trial.freeze(payload).ok)
	payload.toy_parachutes.slots = colors
	for field in [{"primary": "#ffeeaa"}, {"primary": "11223300"}, {"secondary": "red"}, {"primary": "gg1122"},
			{"size": "SMALL"}, {"size": 0.35}, {"path": "res://example"}, {"primary": null}]:
		var candidate: Dictionary = payload.duplicate(true)
		candidate.toy_parachutes.slots[0].merge(field, true)
		_check("refuse invalid fabric, size or unexpected keys", not Trial.freeze(candidate).ok, str(field))
	for invalid: Variant in [null, false, "never", 1]:
		payload.toy_parachutes.lights = invalid
		_check("reject unknown lighting policy", not Trial.freeze(payload).ok)
	payload.toy_parachutes.lights = "on"
	for key: String in ["beacon", "blink"]:
		for id: String in Loadout.SHARED[key]:
			payload.toy_parachutes[key] = id
			_check("%s %s flies" % [key, id], Trial.freeze(payload).ok)
		for invalid: Variant in [null, 1, "disco"]:
			payload.toy_parachutes[key] = invalid
			_check("reject an unknown " + key, not Trial.freeze(payload).ok)
		payload.toy_parachutes.erase(key)
	payload.toy_parachutes = selection
	payload.toy_parachutes = Choices.with_option(Choices.default_load(), "realism", true)
	_check("Realism travels with the load", Trial.freeze(payload).get("toy_parachutes") == payload.toy_parachutes)
	payload.recipe.scale = 0.5
	_check("undersized configuration cannot bypass the UI", not Trial.freeze(payload).ok)
	for id: String in Catalog.ids():
		if Catalog.is_player_selectable(id) and not Choices.Mount.resolve(id).is_empty():
			var trial := Trial.freeze({base_id = id, base_bytes = FileAccess.get_file_as_bytes(Catalog.data_for(id)), recipe = {},
				toy_parachutes = Choices.default_load()})
			_check(id + " trial takes the load", trial.ok and trial.toy_parachutes == Choices.default_load(), str(trial.get("errors")))


func _run() -> void:
	_freeze()
	if not OS.get_cmdline_user_args().has("--part=freeze"):
		await _launches()
	print("Toy parachute trial: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _launches() -> void:
	root.size = Vector2i(1920, 1080)
	var ui := UiDriver.new(self)
	var prefs := Prefs.DEFAULTS.duplicate(true)
	prefs.first_flight_hint_seen = true
	prefs.check_updates = false
	prefs.start_choice = "airborne"
	_sweep() # a run that was stopped halfway leaves its toy loads
	_check("isolated preferences", Prefs.save_to(PREF_PATH, prefs) == OK)
	var before := FileAccess.get_file_as_bytes(PREF_PATH)
	var app := App.new()
	app.user_args = PackedStringArray()
	app.preferences_path = PREF_PATH
	app.home_flight_prefetch_mode = "off"
	app.window_focus_probe = func() -> bool: return true
	root.add_child(app)
	await ui.settle()
	_check("tests never open the pilot's own loads", app.toy_loads.path == PREF_PATH + ".toy_loads.json")
	var card: Control = app.home.parachutes
	card.row.pressed.emit()
	_check("a new load leaves the preferences alone", FileAccess.get_file_as_bytes(PREF_PATH) == before)
	await _fly_home(app, ui, Choices.default_load())
	app.home.parachutes.remove()
	await _fly_home(app, ui, {})
	app.toy_loads.put(Store.aircraft_key(CORSAIR), Choices.with_count(Choices.default_load(), 2))
	app.home.toy_workshop_requested.emit(app.home.parachutes.row)
	await ui.settle()
	_check("the card opens the Workshop on Flight setup", app.screens.is_top("workshop") and app.screens.top()._active_page == "setup")
	if app.screens.is_top("workshop"):
		var editor: Node = app.screens.top()
		editor.set_aircraft(CORSAIR, true)
		_check("the Workshop shows Home's load", editor._parachutes.trial_config().get("count") == 2)
		await _fly_trial(app, editor, ui, CORSAIR, 1.0)
		await _fly_trial(app, editor, ui, Catalog.DEFAULT_ID, 1.25)
	await ui.close_app(app)
	_sweep()
	_check("no settings files stay behind", not Array(DirAccess.get_files_at("user://")).any(func(file: String) -> bool:
		return file.begins_with(PREF_PATH.get_file())))


## The app names every companion file after the preferences file.
func _sweep() -> void:
	for file: String in DirAccess.get_files_at("user://"):
		if file.begins_with(PREF_PATH.get_file()):
			DirAccess.remove_absolute("user://" + file)


func _wait_flight(app: Node) -> Node:
	var deadline := Time.get_ticks_msec() + 100000
	while (app.flight == null or app._loading_active or not app.flight.startup_complete) and Time.get_ticks_msec() < deadline:
		await process_frame
	return app.flight


func _fly_home(app: Node, ui: UiDriver, toys: Dictionary) -> void:
	app.home.fly_button.pressed.emit()
	var flight := await _wait_flight(app)
	_check("Home's load reaches the flight", flight != null and flight.toy_load == toys
		and (flight._toy_drop != null) == not toys.is_empty(), flight._note if flight != null else "")
	app.open_pause()
	app.end_flight()
	await ui.settle()
	_check("back on Home", app.flight == null and app.screens.is_top("home"))


func _fly_trial(app: Node, editor: Node, ui: UiDriver, id: String, scale: float) -> void:
	editor.set_aircraft(id, true)
	if scale != 1.0:
		editor.set_recipe({scale = scale})
	editor.find_child("ToyParachutesEnabled", true, false).button_pressed = true
	editor.find_child("ToyParachuteBatch", true, false).button_pressed = true
	var toys: Dictionary = editor._parachutes.trial_config()
	editor.find_child("ToyParachuteHatch", true, false).button_pressed = true
	var preview: Node3D = editor._preview._airplane_root.get_node_or_null("ToyPod")
	_check("fitted preview", preview != null)
	var seat := preview.transform if preview != null else Transform3D()
	var fly := editor.find_child("TestFly", true, false) as Button
	fly.grab_focus()
	await ui.tap(KEY_ENTER)
	var flight := await _wait_flight(app)
	_check("Test fly launches equipped " + id, flight != null and flight.aircraft_id == id and flight._toy_drop != null
		and flight.toy_load == toys, editor._status_label.text)
	if flight == null:
		return
	var pod := flight._airplane.root.get_node_or_null("ToyPod") as Node3D
	_check("same seat and size as the preview", pod != null and pod.transform.is_equal_approx(seat)
		and flight.workshop_trial.scale == scale)
	app.open_pause()
	app.end_flight()
	await ui.settle()
	_check("the same editor keeps its load", app.flight == null and app.screens.top() == editor
		and editor._parachutes.trial_config() == toys)
