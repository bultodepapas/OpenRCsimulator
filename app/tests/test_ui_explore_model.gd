# XPL-03 / MGS-16: Home's "Explore This Model" and "Variants" actions. The Mega Stick shows Explore This Model in the
# paint row; pressing it opens the explorer over Home with its airframe and engine packs, and Escape returns to Home.
# Aircraft without exploration packs or variants show neither action.
# Run: godot --headless --path . --script res://tests/test_ui_explore_model.gd
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const UiDriver := preload("res://tests/ui_driver.gd")

const PREFS := "user://test_ui_explore_model_settings.cfg"
const STIK := "jensen-das-ugly-stik-60"
const MEGA := "mega-stick"

var _failures := 0
var ui: RefCounted


class HeldResources:
	extends Node
	var delivery := Callable()
	func request_vehicle(_id: String, _paint: String, callback: Callable) -> void:
		delivery = callback
	func cancel_for(_owner: Object, _release := true) -> void: pass


# Observe the real Fly route up to its factory without entering flight.
class LaunchProbe:
	extends "res://app_root.gd"
	var requested_id := ""
	func _create_flight(aircraft_id: String = "") -> Node:
		requested_id = aircraft_id
		return null


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	ui = UiDriver.new(self)
	_run()


func _press(button: Button) -> void:
	button.grab_focus()
	await ui.tap(KEY_SPACE)


func _check_row(home: Control, id: String, row_id: String) -> void:
	var roster := Roster.ids()
	var position := "%d / %d" % [roster.find(row_id) + 1, roster.size()]
	var row: Button = home._catalog_buttons[home._catalog_ids.find(row_id)]
	_check(id + " keeps its own title and the correct roster position", home.selected_id() == id
		and home.aircraft_name_label.text == home.tr(Roster.short_name(id))
		and home.aircraft_count_label.text == position, home.aircraft_count_label.text)
	_check(id + " marks the correct Vehicles row", home._pressed_catalog_row == row and row.button_pressed)


func _variants(app: Node) -> void:
	var home: Control = app.home
	var scene: Node3D = app.home_scene
	_check("base preview ready", await ui.wait_until(func() -> bool: return scene.preview_state() == "ready"))
	await _press(home.variants_button)
	_check("opens shape gallery", app.screens.is_top("variants"))
	if not app.screens.is_top("variants"): return
	var picker: CanvasLayer = app.screens.top()
	var family := Catalog.variants(MEGA)
	_check("all shape cards present", picker.buttons.size() == family.size())
	if picker.buttons.size() != family.size(): return
	picker.buttons[2].gui_input.emit(InputEventMouseMotion.new())
	_check("hover prioritizes the indicated shape", picker.preview_variant() == family[2])
	picker.buttons[1].grab_focus()
	var cursor := {}
	var rng_state: int = app._home_paints._rng.state
	var target: Dictionary = app._focused_variant_target(cursor, MEGA, picker.preview_variant())
	_check("focus warms only one family scene", app._home_stream_visible() and target.get("vehicle") == family[1]
		and target.get("part") == &"scene" and app._focused_variant_target(cursor, MEGA, family[1]).is_empty()
		and app._focused_variant_target({}, MEGA, STIK).is_empty())
	_check("focus leaves selection and paint history untouched", home.selected_id() == MEGA
		and not app._home_paints._current.has(family[1]) and app._home_paints._rng.state == rng_state)
	# Hold the first miss so loading and failure can be observed without a timer race.
	var broker: Node = scene.preview_resources
	var held := HeldResources.new()
	app.add_child(held)
	scene.preview_resources = held
	await _press(picker.buttons[1])
	var waiting: bool = await ui.wait_until(func() -> bool: return held.delivery.is_valid())
	scene.preview_resources = broker
	_check("pending variant has visible feedback", waiting and picker._preview_status.is_visible_in_tree())
	if not waiting: return
	var pending_text: String = picker._preview_status.text
	held.delivery.call(false)
	_check("failure keeps the previous image and the new intent", scene.airplane.aircraft_id == MEGA
		and home.selected_id() == family[1] and scene.preview_state() == "failed"
		and picker._preview_status.is_visible_in_tree() and picker._preview_status.text != pending_text)
	await ui.tap(KEY_ESCAPE)
	await _press(home.fly_button)
	_check("Fly never uses the previous image on preview failure", app.requested_id == family[1], app.requested_id)
	await _press(home.variants_button)
	_check("reopens the failed selection", app.screens.is_top("variants"))
	if not app.screens.is_top("variants"): return
	picker = app.screens.top()
	_check("the failed card offers retry after reopening", picker._preview_status.is_visible_in_tree()
		and picker.buttons[1].accessibility_name.ends_with(home.tr("Retry")))
	# Retry the same card, then include the base and end on a variant for the restart.
	for index: int in [1, 0] + range(2, family.size()):
		var card: Button = picker.buttons[index]
		var id := family[index]
		await _press(card)
		var ready: bool = await ui.wait_until(func() -> bool: return scene.preview_state() != "loading")
		_check(id + " shows the selected shape", ready and scene.preview_state() == "ready"
			and scene.airplane.aircraft_id == id and app.preferences.aircraft == id
			and card.theme_type_variation == &"PrimaryButton" and not picker._preview_status.visible)
		_check_row(home, id, MEGA)
	await ui.tap(KEY_ESCAPE)
	home.open_aircraft_catalog()
	await ui.settle()
	_check("reopening Vehicles focuses the family row", home._pressed_catalog_row != null
		and home._pressed_catalog_row.has_focus())
	_check_row(home, family[-1], MEGA)


func _restart() -> void:
	var app := LaunchProbe.new()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	var home: Control = app.home
	var id := Catalog.variants(MEGA)[-1]
	_check_row(home, id, MEGA)
	await _press(home.fly_button)
	_check("Fly requests the restored variant", app.requested_id == id, app.requested_id)
	await _press(home.next_button)
	_check("next from variant steps from family", home.selected_id() == Roster.step(MEGA, 1))
	app.set_aircraft(id)
	await _press(home.previous_button)
	_check("previous from variant steps from family", home.selected_id() == Roster.step(MEGA, -1))
	app.set_vehicle("openrc-fpv5-x1")
	_check_row(home, "openrc-fpv5-x1", "openrc-fpv5-x1")
	await ui.close_app(app)


func _run() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	_check("the Mega Stick offers an airframe and an engine pack", Catalog.exploration_sources(MEGA).size() == 2)
	_check("the Stik has no exploration pack", Catalog.exploration_sources(STIK).is_empty())
	_check("variant helpers preserve the base ID", Catalog.variant_base(MEGA) == MEGA)
	var app := LaunchProbe.new()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	root.size = Vector2i(1920, 1080)
	await ui.settle()
	var home: Control = app.home
	_check_row(home, STIK, STIK)
	_check("Home opens on the Stik without the explore action", home.aircraft_id == STIK and not home.explore_button.visible)
	_check("set_aircraft accepts the Mega Stick", app.set_aircraft(MEGA))
	await ui.settle()
	_check("the Mega Stick shows Explore This Model", home.explore_button.is_visible_in_tree()
		and home.explore_button.text.begins_with("Explore This Model"), home.explore_button.text)
	_check("the Mega Stick offers shape variants", home.variants_button.is_visible_in_tree())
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
	await _variants(app)
	await ui.close_app(app)
	await _restart()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	print("UI explore model: %d failed" % _failures)
	quit(1 if _failures > 0 else 0)
