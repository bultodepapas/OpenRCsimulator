# TOD-08b: pause-only lighting edits, flight isolation, persistence and direct-route preference safety.
# Run: godot --headless --path . --audio-driver Dummy --script res://tests/test_ui_time_of_day_pause.gd
extends SceneTree

const Preferences := preload("res://app_state/preferences.gd")
const TimeOfDay := preload("res://environment/time_of_day_config.gd")
const UiDriver := preload("res://tests/ui_driver.gd")

const PREFS: String = "user://test_ui_time_of_day_pause.cfg"
const DIRECT_PREFS: String = "user://test_ui_time_of_day_pause_direct.cfg"
const SENTINEL: String = "leave direct-route preferences untouched\n"

var _failures: int = 0
var ui: RefCounted


class QuitProbe extends "res://app_root.gd":
	var quit_requested := false

	func _request_app_quit() -> void:
		quit_requested = true


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	ui = UiDriver.new(self)
	await _run()


func _run() -> void:
	TranslationServer.set_locale("en")
	_remove_prefs(PREFS)
	_remove_prefs(DIRECT_PREFS)
	await _interactive_pause_edit()
	await _direct_route_never_touches_preferences()
	_remove_prefs(PREFS)
	_remove_prefs(DIRECT_PREFS)
	print("all TOD-08b pause UI checks passed" if _failures == 0 else "%d TOD-08b pause UI checks failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _interactive_pause_edit() -> void:
	# This suite exercises the legacy/TOD paused editor, distinct from the flowing field-world Home preset.
	var fixture := Preferences.DEFAULTS.duplicate(true)
	fixture.time_of_day = "day"
	# A random opening sky can be the electrical storm, which already lights the aircraft by day and leaves no fit to test.
	fixture.random_sky_on_start = false
	_check("write the explicit fixed-day editor fixture", Preferences.save_to(PREFS, fixture) == OK)
	var app: Node = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	_check("interactive route starts on Home", app.home != null and app.has_home)
	await ui.tap(KEY_ENTER)
	await create_timer(0.25).timeout
	var flight: Node = app.flight
	var session: Node = flight.session
	app.open_pause()
	await ui.settle()
	var initial_state: PackedFloat64Array = session.sim.state.duplicate()
	var initial_commands: Dictionary = session.commands.duplicate(true)
	var initial_tick: int = session.sim.tick
	_check("pause menu offers a Sky and lighting action", app.pause_menu.time_of_day_button.name == "TimeOfDay"
		and app.pause_menu.time_of_day_button.text == "Time of day & sky"
		and app.pause_menu.time_of_day_button.is_visible_in_tree())
	await ui.tap(KEY_DOWN)
	_check("Down reaches Restart", ui.focus_name() == "Restart", ui.focus_name())
	await ui.tap(KEY_DOWN)
	_check("keyboard reaches Sky and lighting", ui.focus_name() == "TimeOfDay", ui.focus_name())
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("time editor opens over the still-paused flight", app.time_of_day_dialog != null
		and app.pause_menu != null and session.sim.paused and ui.focus_name() == "LightingMode", ui.focus_name())

	var dialog: CanvasLayer = app.time_of_day_dialog
	_check("interactive clock describes saved choices and stays in flight",
		dialog.description_label.text.contains("future flights") and not dialog.home_time_button.visible)
	var controls: VBoxContainer = dialog.get("controls") as VBoxContainer
	var field_picker: OptionButton = controls.find_child("FieldLighting", true, false) as OptionButton
	var activation_picker: OptionButton = controls.find_child("FieldActivation", true, false) as OptionButton
	var campfire_picker: OptionButton = controls.find_child("Campfire", true, false) as OptionButton
	_check("paused conditions expose profile, activation and a separate campfire toggle",
		field_picker != null and field_picker.item_count == 3 and field_picker.selected == 0
		and activation_picker != null and activation_picker.item_count == 3 and activation_picker.selected == 0
		and campfire_picker != null and campfire_picker.item_count == 2 and campfire_picker.selected == 0)
	var mode_picker: OptionButton = controls.find_child("LightingMode", true, false) as OptionButton
	var mode_popup: PopupMenu = mode_picker.get_popup()
	var initial_preset_picker: OptionButton = controls.find_child("TimePreset", true, false) as OptionButton
	_check("option popups use native windows only when supported",
		mode_popup.force_native == DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS)
		and initial_preset_picker.get_popup().force_native == DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS))
	var time_input: LineEdit = controls.find_child("ExactTime", true, false) as LineEdit
	var advanced_toggle: CheckButton = controls.find_child("AdvancedLocation", true, false) as CheckButton
	var apply_button: Button = dialog.get("apply_button") as Button
	var error_label: Label = dialog.get("error_label") as Label
	var focus_before_radio: String = ui.focus_name()
	await ui.joy_axis(JOY_AXIS_LEFT_X, 1.0)
	_check("radio axes cannot move focus in the pause editor", ui.focus_name() == focus_before_radio,
		"before=%s after=%s" % [focus_before_radio, ui.focus_name()])
	await _assert_modal_bounds(dialog, "en", Vector2i(800, 600))
	await _assert_modal_bounds(dialog, "es", Vector2i(800, 600))
	await _assert_modal_bounds(dialog, "en", Vector2i(1280, 720))
	await _assert_modal_bounds(dialog, "es", Vector2i(1280, 720))
	_check("Spanish modal title and actions are translated", (dialog.get("title_label") as Label).text == "Hora del día y cielo"
		and apply_button.text == "Aplicar" and (dialog.get("cancel_button") as Button).text == "Cancelar")
	TranslationServer.set_locale("en")
	root.size = Vector2i(800, 600)
	await ui.settle()
	mode_picker.select(1)
	mode_picker.item_selected.emit(1)
	advanced_toggle.grab_focus()
	await ui.tap(KEY_SPACE)
	var location_input: LineEdit = controls.find_child("LocationName", true, false) as LineEdit
	location_input.grab_focus()
	await ui.settle()
	var editor_scroll: ScrollContainer = dialog.find_child("TimeOfDayScroll", true, false) as ScrollContainer
	_check("keyboard focus scrolls the advanced location field into view at 800×600",
		editor_scroll.get_global_rect().encloses(location_input.get_global_rect()) and editor_scroll.scroll_vertical > 0,
		"scroll=%d field=%s" % [editor_scroll.scroll_vertical, str(location_input.get_global_rect())])
	root.size = Vector2i(1280, 720)
	await ui.settle()

	var night_draft: Dictionary = _select_night(controls)
	apply_button.pressed.emit()
	_check("first night Apply remains cancellable without publishing any changes",
		dialog.preparing_lighting and apply_button.disabled and not dialog.cancel_button.disabled
		and flight._night_kit == null and session.sim.tick == initial_tick)
	_check("night geometry starts on the shared worker",
		await ui.wait_until(func() -> bool: return app._home_preview_geometry.busy()))
	await ui.tap(KEY_ESCAPE)
	_check("cancelled light job drains", await ui.wait_until(func() -> bool: return not app._home_preview_geometry.busy()))
	_check("Esc cancels without resuming or changing lighting", app.time_of_day_dialog == null
		and app.pause_menu != null and session.sim.paused and session.sim.tick == initial_tick
		and session.sim.state == initial_state and flight.lighting_config == TimeOfDay.defaults()
		and _timeline_event_count(flight) == 0 and night_draft.mode == "astronomical" and flight._night_kit == null)
	_check("Cancel restores focus to the pause action", ui.focus_name() == "TimeOfDay", ui.focus_name())

	await ui.tap(KEY_ENTER)
	await ui.settle()
	dialog = app.time_of_day_dialog
	controls = dialog.get("controls") as VBoxContainer
	mode_picker = controls.find_child("LightingMode", true, false) as OptionButton
	time_input = controls.find_child("ExactTime", true, false) as LineEdit
	apply_button = dialog.get("apply_button") as Button
	error_label = dialog.get("error_label") as Label
	mode_picker.select(1)
	mode_picker.item_selected.emit(1)
	time_input.text = "25:00"
	apply_button.grab_focus()
	await ui.tap(KEY_ENTER)
	_check("invalid local time leaves the editor open with an error", app.time_of_day_dialog != null
		and error_label.visible and session.sim.paused and session.sim.state == initial_state)
	app.call("_on_time_of_day_applied", {"invalid": true})
	_check("flight staging errors also keep the modal open", app.time_of_day_dialog != null and error_label.visible
		and session.sim.paused and flight.lighting_config == TimeOfDay.defaults()
		and session.sim.state == initial_state and session.commands == initial_commands)
	await ui.tap(KEY_ESCAPE)
	_check("Esc after an error still only cancels the draft", app.time_of_day_dialog == null
		and app.pause_menu != null and session.sim.paused and session.sim.tick == initial_tick)

	await ui.tap(KEY_ENTER)
	await ui.settle()
	dialog = app.time_of_day_dialog
	controls = dialog.get("controls") as VBoxContainer
	field_picker = controls.find_child("FieldLighting", true, false) as OptionButton
	activation_picker = controls.find_child("FieldActivation", true, false) as OptionButton
	campfire_picker = controls.find_child("Campfire", true, false) as OptionButton
	var preset_picker: OptionButton = controls.find_child("TimePreset", true, false) as OptionButton
	var preset_popup: PopupMenu = preset_picker.get_popup()
	_check("preset popup route starts on the lighting control", ui.focus_name() == "LightingMode", ui.focus_name())
	await ui.tap(KEY_TAB)
	_check("Tab reaches the time preset", ui.focus_name() == "TimePreset", ui.focus_name())
	await ui.tap(KEY_ENTER)
	_check("Enter opens the time preset list", preset_popup.visible)
	await ui.tap(KEY_ESCAPE)
	_check("Esc closes the preset list and keeps the editor paused", not preset_popup.visible
		and app.time_of_day_dialog == dialog and session.sim.paused)
	await ui.tap(KEY_ESCAPE)
	await ui.settle()
	_check("a second Esc cancels the editor but keeps Pause open", app.time_of_day_dialog == null
		and app.pause_menu != null and session.sim.paused)
	await ui.tap(KEY_ENTER)
	await ui.settle()
	dialog = app.time_of_day_dialog
	controls = dialog.get("controls") as VBoxContainer
	preset_picker = controls.find_child("TimePreset", true, false) as OptionButton
	field_picker = controls.find_child("FieldLighting", true, false) as OptionButton
	activation_picker = controls.find_child("FieldActivation", true, false) as OptionButton
	campfire_picker = controls.find_child("Campfire", true, false) as OptionButton
	preset_popup = preset_picker.get_popup()
	await ui.tap(KEY_TAB)
	await ui.tap(KEY_ENTER)
	for down_index: int in 5:
		await ui.tap(KEY_DOWN)
	_check("Down keys navigate the open preset list", preset_popup.visible)
	await ui.tap(KEY_ENTER)
	await ui.settle()
	var night_result: Dictionary = controls.call("read_draft")
	night_draft = night_result.config.duplicate(true) if night_result.get("ok", false) else {}
	_check("Enter applies the selected preset to the draft", night_result.get("ok", false)
		and night_draft.mode == "astronomical" and preset_picker.selected == 5, str(night_result))
	field_picker = controls.find_child("FieldLighting", true, false) as OptionButton
	campfire_picker = controls.find_child("Campfire", true, false) as OptionButton
	field_picker.select(1)
	activation_picker.select(1)
	campfire_picker.select(1)
	controls.moon_picker.select(2)
	for tab_index: int in 16:
		await ui.tap(KEY_TAB)
		if ui.focus_name() == "Apply":
			break
	_check("preset mode change refreshes the keyboard focus chain", ui.focus_name() == "Apply", ui.focus_name())
	apply_button = dialog.get("apply_button") as Button
	var previous_jobs: int = app._home_preview_geometry.completed_jobs
	await ui.tap(KEY_ENTER)
	_check("first night Apply completes one geometry fit",
		await ui.wait_until(func() -> bool: return app.time_of_day_dialog == null)
		and app._home_preview_geometry.completed_jobs == previous_jobs + 1 and is_instance_valid(flight._night_kit))
	await ui.settle()
	_check("valid Apply changes lighting and leaves the pause menu held", app.time_of_day_dialog == null
		and app.pause_menu != null and session.sim.paused and session.holds.has("menu")
		and flight.lighting_config == night_draft
		and _timeline_event_count(flight) == 1)
	_check("Apply preserves tick, state and live controls", session.sim.tick == initial_tick
		and session.sim.state == initial_state and session.commands == initial_commands)
	_check("paused Apply updates both visual options without changing the session",
		flight.night_options == {"field_lighting": "airfield", "campfire": true, "field_activation": "on"}
		and session.sim.tick == initial_tick and session.sim.state == initial_state
		and session.commands == initial_commands)
	_check("interactive Apply saves the configured start light", Preferences.load_from(PREFS).lighting_config == night_draft,
		str(Preferences.load_from(PREFS).lighting_config))
	_check("Moon shares the complete visual preference transaction", Preferences.load_from(PREFS).moon_config.moon == "off")
	_check("interactive Apply persists field lighting and campfire choices",
		Preferences.load_from(PREFS).night_field_lighting == "airfield"
		and Preferences.load_from(PREFS).night_campfire == true
		and Preferences.load_from(PREFS).night_field_activation == "on")
	_check("Apply returns focus to Time of day", ui.focus_name() == "TimeOfDay", ui.focus_name())

	app.restart_flight()
	_check("Restart reuses the applied start lighting", app.pause_menu == null and not session.sim.paused
		and session.sim.tick == 0 and flight.lighting_config == night_draft
		and _timeline_event_count(flight) == 0)
	_check("Restart reuses the saved night presentation choices",
		flight.night_options == {"field_lighting": "airfield", "campfire": true, "field_activation": "on"})
	app.open_pause()
	await ui.settle()
	app.end_flight()
	await ui.settle()
	_check("End flight returns Home with the accepted selection", app.flight == null and app.home != null
		and app.home.lighting_config == night_draft and app.home_scene.lighting_config == night_draft
		and Preferences.load_from(PREFS).lighting_config == night_draft)
	await ui.close_app(app)


func _direct_route_never_touches_preferences() -> void:
	var file: FileAccess = FileAccess.open(DIRECT_PREFS, FileAccess.WRITE)
	_check("direct-route sentinel fixture opens", file != null)
	if file != null:
		file.store_string(SENTINEL)
		file.close()
	var app := QuitProbe.new()
	app.user_args = PackedStringArray(["--quick-flight"])
	app.preferences_path = DIRECT_PREFS
	root.add_child(app)
	await ui.settle()
	app.open_pause()
	await ui.settle()
	app.open_time_of_day()
	await ui.settle()
	var dialog: CanvasLayer = app.time_of_day_dialog
	var controls: VBoxContainer = dialog.get("controls") as VBoxContainer
	var noon: Dictionary = _select_preset(controls, 3)
	_check("direct launch describes a session edit and offers no Home departure",
		dialog.description_label.text.contains("only this flight") and not dialog.home_time_button.visible)
	controls.moon_picker.select(2)
	var apply_button: Button = dialog.get("apply_button") as Button
	apply_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("direct CLI route applies lighting without Home", not app.has_home and app.time_of_day_dialog == null
		and app.pause_menu != null and app.flight.lighting_config == noon and app.flight.session.sim.paused)
	_check("direct route starts from club lighting and campfire-off defaults",
		app.flight.night_options == Preferences.NIGHT_DEFAULTS)
	_check("direct route does not read or write the preference file", _read_text(DIRECT_PREFS) == SENTINEL
		and not FileAccess.file_exists(DIRECT_PREFS + ".bad"), _read_text(DIRECT_PREFS))
	app.open_time_of_day()
	var pending := app.time_of_day_dialog
	_select_night(pending.controls)
	pending.apply_button.pressed.emit()
	_check("direct route starts the night job", await ui.wait_until(func() -> bool: return app._home_preview_geometry.busy()))
	app.quit_app()
	_check("quit retires a pending fit without committing the draft",
		await ui.wait_until(func() -> bool: return app.quit_requested)
		and app.flight.lighting_config == noon and app.flight._night_kit == null)
	await ui.close_app(app)


func _assert_modal_bounds(dialog: CanvasLayer, locale: String, size: Vector2i) -> void:
	TranslationServer.set_locale(locale)
	root.size = size
	await ui.settle()
	var panel: PanelContainer = dialog.find_child("TimeOfDayPanel", true, false) as PanelContainer
	var rect: Rect2 = panel.get_global_rect()
	var viewport_rect: Rect2 = root.get_visible_rect()
	var fits: bool = viewport_rect.grow(1.0).encloses(rect)
	_check("%s modal fits the logical viewport at %d×%d output" % [locale, size.x, size.y], fits,
		"panel=%s logical_viewport=%s" % [str(rect), str(viewport_rect)])


func _select_night(controls: VBoxContainer) -> Dictionary:
	return _select_preset(controls, 5)


func _select_preset(controls: VBoxContainer, preset_index: int) -> Dictionary:
	var mode_picker: OptionButton = controls.find_child("LightingMode", true, false) as OptionButton
	mode_picker.select(1)
	mode_picker.item_selected.emit(1)
	controls.call("_on_preset_selected", preset_index)
	var result: Dictionary = controls.call("read_draft")
	_check("time preset produces a valid draft", result.get("ok", false), str(result))
	return result.config.duplicate(true) if result.get("ok", false) else {}


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text: String = file.get_as_text()
	file.close()
	return text


func _timeline_event_count(flight: Node) -> int:
	var timeline: Dictionary = flight.get("_visual_timeline")
	var events: Array = timeline.get("events", [])
	return events.size()


func _remove_prefs(path: String) -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".bad"))
