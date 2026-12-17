# XPL-03 / MGS-16: Home's "Explore This Model" and "Variants" actions. The Mega Stick shows Explore This Model in the
# paint row; pressing it opens the explorer over Home with its airframe and engine packs, and Escape returns to Home.
# Aircraft without exploration packs or variants show neither action.
# Run: godot --headless --path . --script res://tests/test_ui_explore_model.gd
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const UiDriver := preload("res://tests/ui_driver.gd")

const PREFS := "user://test_ui_explore_model_settings.cfg"
const STIK := "jensen-das-ugly-stik-60"
const MEGA := "mega-stick"

var _failures := 0
var ui: RefCounted


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	ui = UiDriver.new(self)
	_run()


func _run() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	_check("the Mega Stick offers an airframe and an engine pack", Catalog.exploration_sources(MEGA).size() == 2)
	_check("the Stik has no exploration pack", Catalog.exploration_sources(STIK).is_empty())
	_check("variant helpers resolve a base without variants", Catalog.variant_base(MEGA) == MEGA)
	var app: Node = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	root.size = Vector2i(1920, 1080)
	await ui.settle()
	var home: Control = app.home
	_check("Home opens on the Stik without the explore action", home.aircraft_id == STIK and not home.explore_button.visible)
	_check("set_aircraft accepts the Mega Stick", app.set_aircraft(MEGA))
	await ui.settle()
	_check("the Mega Stick shows Explore This Model", home.explore_button.is_visible_in_tree()
		and home.explore_button.text.begins_with("Explore This Model"), home.explore_button.text)
	_check("variants stay hidden while the airframe has none", home.variants_button.visible == (Catalog.variants(MEGA).size() > 1))
	home.explore_button.pressed.emit()
	await ui.settle()
	_check("pressing it opens the explorer screen", app.screens.is_top("explorer"))
	var explorer: CanvasLayer = app.screens.top()
	for i in 600:
		if not explorer.parts.is_empty() and explorer._pending_path.is_empty():
			break
		await process_frame
	_check("the explorer loads the airframe pack first", explorer.pack.get("id", "") == "mega-stick"
		and explorer.parts.size() == explorer.pack.parts.size(), str(explorer.pack.get("id", "")))
	_check("the scene behind stops rendering", app.get_viewport().disable_3d)
	await ui.tap(KEY_ESCAPE)
	await ui.settle()
	_check("Escape returns to Home", app.screens.is_top("home") and not app.get_viewport().disable_3d)
	_check("focus returns to the explore action", home.explore_button.has_focus(), str(root.gui_get_focus_owner()))
	await ui.close_app(app)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	print("UI explore model: %d failed" % _failures)
	quit(1 if _failures > 0 else 0)
