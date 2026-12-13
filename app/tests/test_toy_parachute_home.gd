## TPD-05. The player entry is a one-flight preset. Leave Home selections untouched.
extends SceneTree

const App := preload("res://app_root.gd")
const Preferences := preload("res://app_state/preferences.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const PREFS := "user://test_toy_parachute_home.cfg"
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, condition: bool) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var ui := UiDriver.new(self)
	var prefs: Dictionary = Preferences.DEFAULTS.duplicate(true)
	prefs.check_updates = false
	prefs.first_flight_hint_seen = true
	prefs.aircraft = "gp-extra-300s-60"
	prefs.start_choice = "runway"
	_check("isolated settings", Preferences.save_to(PREFS, prefs) == OK)
	var app := App.new()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	app.home_flight_prefetch_mode = "off"
	app.flight_loading_enabled = true
	app.window_focus_probe = func() -> bool: return true
	root.add_child(app)
	await ui.settle()
	_check("starts on Home", app.screens.is_top("home"))
	if app.home != null:
		var prior: String = app.preferences.aircraft
		app.home._select_page(2)
		await ui.settle()
		app.home.toy_flight_button.grab_focus()
		await ui.settle()
		_check("Practice exposes a keyboard target", ui.focus_name() == "ToyParachutes")
		await ui.tap(KEY_ENTER)
		var deadline := Time.get_ticks_msec() + 90000
		while app._loading_active and Time.get_ticks_msec() < deadline:
			await process_frame
		var flight: Node = app.flight
		_check("stock solo preset starts", flight != null and flight.startup_error.is_empty() \
			and flight._toy_drop != null and flight.aircraft_id == "jensen-das-ugly-stik-60" \
			and flight.landscape_id == "club_field" and flight.start_choice == "airborne" \
			and not app._flight_companions_available)
		_check("keeps Home selections", app.preferences.aircraft == prior and app.preferences.start_choice == "runway")
		if flight != null and flight._toy_drop != null:
			var sim: Node = flight.session.sim
			flight.process_mode = Node.PROCESS_MODE_DISABLED
			_check("three packed and visible", flight._toy_drop.model.remaining == 3 \
				and flight._airplane.root.has_node("ToyPod") and flight.has_node("ToyDrops"))
			var event := InputEventKey.new()
			event.physical_keycode = KEY_I
			event.pressed = true
			flight._unhandled_input(event)
			for tick: int in 245:
				sim.step()
				if not sim.fault_reason.is_empty():
					break
			var drop: RefCounted = flight._toy_drop
			drop.present(0.5, 1.0, 1.0, true)
			var frame: Dictionary = drop.model.snapshot()
			_check("single press opens one", frame.remaining == 2 and frame.slots[0].phase == "open" \
				and not frame.busy and sim.fault_reason.is_empty())
			_check("visible canopy follows the accepted sample", drop._view._toys[0].body.visible \
				and drop._view._toys[0].body.position.distance_to(drop._current.slots[0].position) < 0.1 \
				and drop._view._toys[0].lens.emission_enabled and drop._label.text.contains("2/3"))
	await ui.close_app(app)
	for suffix: String in ["", ".display", ".controllers", ".legacy_rc"]:
		var path := ProjectSettings.globalize_path(PREFS + suffix)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("Toy parachute Home: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
