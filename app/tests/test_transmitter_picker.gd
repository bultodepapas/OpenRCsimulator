# HUD-16/17: open the shortcut with O2 hidden, switch pages with a pad and test motion in the held flight.
extends SceneTree

const UiDriver := preload("res://tests/ui_driver.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const Preferences := preload("res://app_state/preferences.gd")
const Settings := preload("res://render/overlays/overlay_settings.gd")
const PREFS := "user://test_transmitter_picker.cfg"

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ui := UiDriver.new(self)
	for suffix in ["", ".display", ".controllers", ".controllers.rollback", ".legacy_rc"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS + suffix))
	var app: Node = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	root.size = Vector2i(1920, 1080)
	app.controllers.enumerate_devices = func() -> Array:
		return [{"id": UiDriver.FAKE_DEVICE, "name": "Synthetic Xbox", "guid": "synthetic-hud",
			"vendor_id": 1118, "product_id": 765, "known": true}]
	app.controllers.refresh()
	app.home.fly_button.grab_focus()
	await ui.joy_button(JOY_BUTTON_A)
	var started: bool = await ui.wait_until(func() -> bool: return app.flight != null and app.flight.get("_overlays") != null)
	_check("Home flight has the overlay manager", started)
	if started:
		if app.pause_menu == null:
			await ui.tap(KEY_ESCAPE)
		if _check("flight opens Pause", app.pause_menu != null):
			await _exercise(app, ui)
	await ui.close_app(app)
	print("Transmitter picker: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _exercise(app: Node, ui: RefCounted) -> void:
	var manager: CanvasLayer = app.flight.get("_overlays")
	manager.set_overlay_visible("transmitter", false)
	var pause: CanvasLayer = app.pause_menu
	pause.radio_appearance_button.grab_focus()
	await ui.tap(KEY_ENTER)
	if not _check("shortcut opens the ordinary Flight overlays dialog", app.screens.is_top("overlays")):
		return
	var dialog: CanvasLayer = app.screens.top()
	var opened: bool = await ui.wait_until(func() -> bool:
		return is_instance_valid(dialog.radio_preview) and dialog.radio_preview.active_texture != null)
	if not _check("hidden transmitter has an independent, textured preview", opened and not manager.frames.transmitter.visible):
		return
	_check("native model picker owns initial focus", dialog.radio_picker.has_focus())
	_check("all choices have thumbnails", Settings.RADIO_MODELS.all(func(id: String) -> bool:
		return dialog.radio_picker.get_item_icon(Settings.RADIO_MODELS.find(id)) != null))
	var held_time: float = app.flight.session.sim.time()
	var commands: Dictionary = app.flight.session.commands.duplicate(true)
	var live_layout: Array = manager.frames.transmitter._layout.duplicate()
	var saved_mode: int = manager.settings.stick_mode
	dialog.radio_page_picker.grab_focus()
	await ui.joy_button(JOY_BUTTON_A)
	await ui.joy_button(JOY_BUTTON_DPAD_DOWN)
	await ui.joy_button(JOY_BUTTON_A)
	_check("gamepad selects Flight page", manager.settings.get("radio_page") == "flight")
	_check("preview has a readable screen summary", not str(dialog.radio_preview.screen_summary()).is_empty()
		and dialog.find_child("RadioScreenReading", true, false).text == dialog.radio_preview.screen_summary())

	var prior_motion := UiTheme.reduced_motion
	UiTheme.reduced_motion = true
	dialog.radio_test_button.grab_focus()
	await ui.settle()
	var button_center: Vector2 = dialog.radio_test_button.get_global_rect().get_center()
	var mouse := InputEventMouseMotion.new()
	mouse.position = button_center
	Input.parse_input_event(mouse)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = button_center
		click.pressed = pressed
		Input.parse_input_event(click)
	await ui.settle()
	_check("pointer starts the isolated motion test", dialog.radio_test_button.text == tr("Next position"))
	await ui.tap(KEY_ENTER)
	var demo_pose: Array = dialog.radio_preview._layout.duplicate()
	await ui.settle()
	_check("reduced motion steps once and holds the test position", dialog.radio_test_button.text == tr("Next position")
		and demo_pose == dialog.radio_preview._layout and demo_pose != live_layout)
	_check("preview does not change the live sticks", live_layout == manager.frames.transmitter._layout)
	dialog.radio_picker.grab_focus()
	await ui.joy_button(JOY_BUTTON_A)
	await ui.joy_button(JOY_BUTTON_DPAD_DOWN)
	await ui.joy_button(JOY_BUTTON_DPAD_DOWN)
	await ui.joy_button(JOY_BUTTON_A)
	var chosen: bool = await ui.wait_until(func() -> bool: return manager.settings.radio_model == "radiomaster_pocket")
	_check("selecting a model during the hidden-panel demo restores the flight preview", chosen
		and dialog.radio_test_button.text == tr("Test motion") and dialog.radio_preview.radio_model == "radiomaster_pocket")
	UiTheme.reduced_motion = prior_motion
	_check("face selection retains the panel visibility, stick mode and held flight", not manager.frames.transmitter.visible
		and manager.settings.stick_mode == saved_mode and app.flight.session.sim.time() == held_time
		and app.flight.session.commands == commands)
	var persisted: Dictionary = Preferences.load_from(PREFS).hud
	_check("accepted appearance and page reach Home preferences", persisted.radio_model == "radiomaster_pocket"
		and persisted.get("radio_page") == "flight" and "transmitter" not in persisted.visible)

	# Two selections in one frame exercise the native picker's callback before the first load finishes.
	for id: String in ["jeti_ds24_ii", "radiolink_t16d"]:
		var index: int = Settings.RADIO_MODELS.find(id)
		dialog.radio_picker.select(index)
		dialog.radio_picker.item_selected.emit(index)
	var settled: bool = await ui.wait_until(func() -> bool: return manager.settings.radio_model == "radiolink_t16d")
	_check("the latest choice owns the picture, selection and saved ID", settled
		and dialog.radio_preview.radio_model == "radiolink_t16d"
		and Settings.RADIO_MODELS[dialog.radio_picker.selected] == "radiolink_t16d"
		and Preferences.load_from(PREFS).hud.radio_model == "radiolink_t16d")
	# Hold one completion at the loader boundary so even a warm texture cache exercises teardown.
	var late_model := "jeti_ds24_ii"
	var late_index: int = Settings.RADIO_MODELS.find(late_model)
	var late_texture := load(Settings.RadioFaces.texture_path(late_model)) as Texture2D
	for leave_dialog: bool in [false, true]:
		manager._radio_loading = late_model
		dialog.radio_picker.select(late_index)
		dialog.radio_picker.item_selected.emit(late_index)
		_check("candidate is still pending when leaving the picker", dialog.radio_test_button.disabled
			and manager.settings.radio_model == "radiolink_t16d")
		if leave_dialog:
			await ui.tap(KEY_ESCAPE)
		else:
			dialog.tab_bar.current_tab = 0
		manager._on_radio_loaded(late_model, late_texture)
		_check("late load drains after %s and preserves the accepted face" % ("Back" if leave_dialog else "changing tabs"),
			manager._radio_loading.is_empty() and manager.frames.transmitter.radio_model == "radiolink_t16d"
			and manager.settings.radio_model == "radiolink_t16d" and Preferences.load_from(PREFS).hud.radio_model == "radiolink_t16d")
		if not leave_dialog:
			dialog.tab_bar.current_tab = dialog.OTHER_TAB
			_check("returning to the radio tab restores the accepted row and preview",
				Settings.RADIO_MODELS[dialog.radio_picker.selected] == "radiolink_t16d"
				and dialog.radio_preview.radio_model == "radiolink_t16d" and not dialog.radio_test_button.disabled)
	_check("Back restores shortcut focus and releases the hidden preview", app.screens.is_top("pause")
		and pause.radio_appearance_button.has_focus() and not manager.needs_radio_controls())


func _check(label: String, passed: bool) -> bool:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)
	return passed
