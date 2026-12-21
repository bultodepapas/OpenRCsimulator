# UI-24 integration: Settings opens from Home and Pause, previews remain live until Revert/Keep,
# nested routes restore focus and never release a paused flight. Run headless with --audio-driver Dummy.
extends SceneTree

const UiDriver := preload("res://tests/ui_driver.gd")
const Preferences := preload("res://app_state/preferences.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const AutoCalibration := preload("res://render/auto_calibration.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const PREFS := "user://test_ui_settings_integration.cfg"


class FlagObserver extends Node:
	var refreshes := 0

	func apply_quality() -> void:
		refreshes += 1


class OwnedDisplayPreferences extends DisplayPreferences:
	func _init() -> void:
		super(PREFS + ".display")
		path = Preferences.DEFAULT_PATH + ".display"

	func save(candidate: Dictionary) -> Error:
		var owner_path := path
		path = PREFS + ".display"
		var err := super.save(candidate)
		path = owner_path
		return err

var _failures := 0
var ui: RefCounted
var app: Node


func _initialize() -> void:
	ui = UiDriver.new(self)
	_run()


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _run() -> void:
	TranslationServer.set_locale("en")
	_clean_preferences()
	var preferences: Dictionary = Preferences.DEFAULTS.duplicate(true)
	preferences.first_flight_hint_seen = true
	_check("isolated preferences prepared", Preferences.save_to(PREFS, preferences) == OK)

	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	_check("app opens at Home", app.home != null and app.screens.is_top("home"))
	_check("Home opens without an automatic sound", app.menu_audio.cue_count(&"accept") == 0
		and app.menu_audio.cue_count(&"focus") == 0)

	# Present the exact same numeric value that idle Home already holds on behalf of an unlimited player.
	app._home_idle_cap_experiment = true
	var budget: Node = app.home_scene.get_node("HomeRenderBudget")
	budget.idle_cap_eligible = func() -> bool: return true
	budget._uncapped_limit = 0
	Engine.max_fps = 30
	var display: Dictionary = app.display_preferences.config.duplicate(true)
	display.max_fps = 30
	app._apply_presentation(display)
	budget.wake()
	_check("applying a matching FPS preference transfers ownership to Settings", Engine.max_fps == 30
		and budget._uncapped_limit == -1)
	budget.idle_cap_eligible = Callable()
	app._home_idle_cap_experiment = false
	app._apply_presentation(app.display_preferences.config)

	# Open Settings with a real Enter event on Home's Settings button.
	app.home.settings_button.grab_focus()
	await ui.tap(KEY_ENTER)
	var settings: CanvasLayer = app.screens.get_screen("settings") as CanvasLayer
	await ui.settle()
	_check("Home Settings button opens the Settings screen", settings != null and app.screens.is_top("settings"))
	_check("Home previews the Stik without a flight shell", settings.ray_tracing_activity == "fixed_wing"
		and not settings.ray_tracing_flight_shell)
	var activities := {"extra-300-electric": "fixed_wing", "xcell-60-research": "helicopter",
		"mt8-bisonte": "ground_vehicle", "openrc-fpv5-x1": "multirotor", "rc-blimp-5m": "airship"}
	for id: String in activities:
		app._configure_ray_tracing_preview(settings, id)
		_check("ray tracing preview for " + id, settings.ray_tracing_activity == activities[id]
			and settings.ray_tracing_flight_shell == (id == "extra-300-electric"))
	app._configure_ray_tracing_preview(settings, app.home.selected_id())
	_check("opening Settings emits one open and no automatic press", app.menu_audio.cue_count(&"open") == 1
		and app.menu_audio.cue_count(&"press") == 0)
	settings._category_buttons[2].grab_focus()
	await ui.tap(KEY_ENTER)
	var home_theme_before_volume: Theme = app.home.theme
	var settings_theme_before_volume: Theme = settings._surface.theme
	var flag := FlagObserver.new()
	app.add_child(flag)
	flag.add_to_group("landscape_flags")
	var reconstruction_before: Dictionary = root.get_meta(Reconstruction.CONFIG_META)
	settings._volume_slider.grab_focus()
	await ui.tap(KEY_HOME)
	await ui.settle()
	_check("keyboard volume preview mutes the live service without saving", app.menu_audio.get_volume() == 0.0
		and DisplayPreferences.load_from(PREFS + ".display").menu_volume == DisplayPreferences.DEFAULTS.menu_volume)
	_check("volume preview preserves both existing themes", app.home.theme == home_theme_before_volume
		and settings._surface.theme == settings_theme_before_volume)
	_check("keyboard volume preview skips viewport reconstruction and flag refresh", flag.refreshes == 0
		and is_same(reconstruction_before, root.get_meta(Reconstruction.CONFIG_META)))
	var mixed: Dictionary = settings._draft.duplicate(true)
	mixed.max_fps = 30
	mixed.menu_volume = 0.42
	app._apply_presentation(mixed)
	_check("mixed audio and graphics apply together", flag.refreshes == 1 and Engine.max_fps == 30
		and is_equal_approx(app.menu_audio.get_volume(), 0.42))
	app._apply_presentation(mixed)
	_check("explicit reapply refreshes graphics", flag.refreshes == 2)
	mixed.master_volume = 0.3
	app._apply_presentation(mixed)
	_check("master-only preview skips graphics after a mixed change", flag.refreshes == 2)
	app._apply_presentation(settings._draft)
	flag.free()
	home_theme_before_volume = null
	settings_theme_before_volume = null
	settings._revert_button.grab_focus()
	await ui.tap(KEY_ENTER)
	_check("Revert restores live menu volume", is_equal_approx(app.menu_audio.get_volume(), DisplayPreferences.DEFAULTS.menu_volume))
	_check("reverting previews has cancellation feedback", app.menu_audio.cue_count(&"cancel") == 1)
	# A failed disk transaction must never sound like a successful Keep.
	settings._volume_changed(0.55)
	app.display_preferences.writable = false
	await process_frame
	var rejected_before: int = app.menu_audio.cue_count(&"reject")
	var saved_before: int = app.menu_audio.cue_count(&"saved")
	settings.keep_changes()
	_check("failed Keep sounds an error and leaves the preview unsaved",
		app.menu_audio.cue_count(&"reject") == rejected_before + 1
		and app.menu_audio.cue_count(&"saved") == saved_before and settings._draft != settings._saved)
	app.display_preferences.writable = true
	await process_frame
	settings.keep_changes()
	_check("successful retry sounds saved only after persistence",
		app.menu_audio.cue_count(&"saved") == saved_before + 1
		and is_equal_approx(DisplayPreferences.load_from(PREFS + ".display").menu_volume, 0.55))
	await process_frame
	settings._volume_changed(DisplayPreferences.DEFAULTS.menu_volume)
	settings.keep_changes()
	# AUD-12b: the game volume drives the Master bus live, through the real app presentation path.
	var master_bus: int = AudioServer.get_bus_index(&"Master")
	settings._master_slider.grab_focus()
	await ui.tap(KEY_HOME)
	await ui.settle()
	_check("keyboard game volume preview mutes Master without saving", AudioServer.is_bus_mute(master_bus)
		and DisplayPreferences.load_from(PREFS + ".display").master_volume == DisplayPreferences.DEFAULTS.master_volume)
	settings._revert_button.grab_focus()
	await ui.tap(KEY_ENTER)
	_check("Revert restores the live Master level", not AudioServer.is_bus_mute(master_bus)
		and AudioServer.get_bus_volume_db(master_bus) == 0.0)
	settings._category_buttons[0].grab_focus()
	await ui.tap(KEY_ENTER)

	# Real keyboard selection reaches the advanced tab and modifies the live renderer.
	settings._category_buttons[3].grab_focus()
	await ui.tap(KEY_ENTER)
	settings._fps_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN) # 30 FPS
	await ui.tap(KEY_ENTER)
	_check("advanced FPS selection applies live without saving", Engine.max_fps == 30
		and DisplayPreferences.load_from(PREFS + ".display").max_fps == 0)
	settings._msaa_picker.select(0)
	settings._msaa_picker.item_selected.emit(0)
	_check("MSAA preview changes the flight viewport", root.msaa_3d == Viewport.MSAA_DISABLED)
	settings._revert_button.grab_focus()
	await ui.tap(KEY_ENTER)
	_check("Revert restores live FPS and MSAA", Engine.max_fps == 0 and root.msaa_3d == Viewport.MSAA_4X)
	settings._category_buttons[0].grab_focus()
	await ui.tap(KEY_ENTER)

	# The 125% selector is driven through its real OptionButton popup. Theme font sizes are resolved on the
	# Home and Settings controls after the root applies its presentation signal.
	var home_font_before: int = app.home.fly_button.get_theme_font_size("font_size", "PrimaryButton")
	var settings_font_before: int = settings._close_button.get_theme_font_size("font_size", "Button")
	settings._scale_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN) # 125%
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("125% changes resolved theme font sizes and leaves Settings open",
		app.screens.is_top("settings") and is_equal_approx(UiTheme.text_scale, 1.25)
		and app.home.fly_button.get_theme_font_size("font_size", "PrimaryButton") > home_font_before
		and settings._close_button.get_theme_font_size("font_size", "Button") > settings_font_before,
		"scale=%.2f, Home font=%d->%d, Settings font=%d->%d" % [UiTheme.text_scale, home_font_before,
		app.home.fly_button.get_theme_font_size("font_size", "PrimaryButton"), settings_font_before,
		settings._close_button.get_theme_font_size("font_size", "Button")])
	settings._revert_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("Revert restores the saved font scale and keeps Settings open",
		app.screens.is_top("settings") and is_equal_approx(UiTheme.text_scale, 1.0)
		and app.home.fly_button.get_theme_font_size("font_size", "PrimaryButton") == home_font_before
		and is_equal_approx(DisplayPreferences.load_from(PREFS + ".display").ui_scale, 1.0))

	# Audio/motion changes must not invalidate unrelated visuals, but opacity still does.
	settings._category_buttons[1].grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	var home_theme_before_motion: Theme = app.home.theme
	var settings_theme_before_motion: Theme = settings._surface.theme
	var home_camera: OptionButton = settings._home_camera_picker
	home_camera.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN) # Static
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("Home camera previews without saving, rebuilding Settings or starting a display trial",
		not app._last_presentation.home_camera_motion and DisplayPreferences.load_from(PREFS + ".display").home_camera_motion
		and settings._surface.theme == settings_theme_before_motion and settings._trial_deadline_msec <= 0)
	settings._motion_toggle.button_pressed = true
	await ui.settle()
	_check("motion policy updates without rebuilding Home's theme", UiTheme.reduced_motion
		and app.home.theme == home_theme_before_motion and settings._surface.theme == settings_theme_before_motion)
	settings_theme_before_motion = null
	settings._advanced_glass_toggle.button_pressed = false
	await ui.settle()
	_check("advanced glass toggles live without rebuilding Home's theme", not UiTheme.advanced_glass
		and app.home.theme == home_theme_before_motion)
	settings._opaque_toggle.button_pressed = true
	await ui.settle()
	_check("opacity still replaces themes and updates Home scrims", UiTheme.opaque_panels
		and app.home.theme != home_theme_before_motion
		and is_equal_approx(app.home._rail_scrim.texture.gradient.get_color(0).a, 1.0))
	home_theme_before_motion = null
	settings._revert()
	await ui.settle()
	_check("Revert restores translucent scrims, motion policy and advanced glass", not UiTheme.opaque_panels
		and not UiTheme.reduced_motion and UiTheme.advanced_glass
		and app._last_presentation.home_camera_motion and home_camera.get_selected_metadata() == true
		and is_equal_approx(app.home._rail_scrim.texture.gradient.get_color(0).a, 0.92))

	# Choose Spanish through the live language selector; the root persists it immediately and refreshes open screens.
	settings._category_buttons[1].grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	settings._language_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN) # Español
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("language selection updates the app and the open Settings screen",
		TranslationServer.get_locale() == "es" and app.preferences.language == "es"
		and home_camera.accessibility_name == "Cámara de inicio" and home_camera.get_item_text(0) == "Cinemática"
		and settings._window_picker.get_item_text(0) == "En ventana"
		and settings._close_button.text == "Cerrar"
		and settings._status.text == "Cambios revertidos. Se restauraron los ajustes guardados.",
		"locale=%s, close=%s, status=%s, mode=%s" % [TranslationServer.get_locale(), settings._close_button.text,
		settings._status.text, settings._window_picker.get_item_text(0)])

	_check("Settings offers Chinese as its third language", settings._language_picker.item_count == 9
		and settings._language_picker.get_item_text(2) == "简体中文"
		and settings._language_picker.get_item_metadata(2) == "zh_Hans")
	settings._language_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("Chinese selection refreshes open Settings and persists", TranslationServer.get_locale() == "zh_Hans"
		and Preferences.load_from(PREFS).language == "zh_Hans" and settings._close_button.text == "关闭"
		and app.home.language_button.text == "语言：简体中文")
	_check("Settings offers Brazilian Portuguese fourth", settings._language_picker.get_item_text(3) == "Português (Brasil)"
		and settings._language_picker.get_item_metadata(3) == "pt_BR")
	settings._language_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("Portuguese updates Settings and persists immediately", TranslationServer.get_locale() == "pt_BR"
		and Preferences.load_from(PREFS).language == "pt_BR" and settings._close_button.text == "Fechar"
		and app.home.language_button.text == "Idioma: Português (Brasil)")
	_check("Settings offers German fifth", settings._language_picker.get_item_text(4) == "Deutsch"
		and settings._language_picker.get_item_metadata(4) == "de")
	settings._language_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("German updates Settings and persists immediately", TranslationServer.get_locale() == "de"
		and Preferences.load_from(PREFS).language == "de" and settings._close_button.text == "Schließen"
		and app.home.language_button.text == "Sprache: Deutsch")
	_check("Settings offers French sixth", settings._language_picker.get_item_text(5) == "Français"
		and settings._language_picker.get_item_metadata(5) == "fr")
	settings._language_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("French updates Settings and persists immediately", TranslationServer.get_locale() == "fr"
		and Preferences.load_from(PREFS).language == "fr" and settings._close_button.text == "Fermer"
		and app.home.language_button.text == "Langue : Français")
	_check("Settings offers Italian seventh", settings._language_picker.get_item_text(6) == "Italiano"
		and settings._language_picker.get_item_metadata(6) == "it")
	settings._language_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("Italian updates Settings and persists immediately", TranslationServer.get_locale() == "it"
		and Preferences.load_from(PREFS).language == "it" and settings._close_button.text == "Chiudi"
		and app.home.language_button.text == "Lingua: Italiano")
	_check("Settings offers Russian eighth", settings._language_picker.get_item_text(7) == "Русский"
		and settings._language_picker.get_item_metadata(7) == "ru")
	settings._language_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("Russian updates Settings and persists immediately", TranslationServer.get_locale() == "ru"
		and Preferences.load_from(PREFS).language == "ru" and settings._close_button.text == "Закрыть"
		and app.home.language_button.text == "Язык: Русский")
	_check("Settings offers Japanese ninth", settings._language_picker.get_item_text(8) == "日本語"
		and settings._language_picker.get_item_metadata(8) == "ja")
	settings._language_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_DOWN)
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("Japanese updates Settings and persists immediately", TranslationServer.get_locale() == "ja"
		and Preferences.load_from(PREFS).language == "ja" and settings._close_button.text == "閉じる"
		and app.home.language_button.text == "言語：日本語")
	# Return to Spanish for the existing nested-screen and pause checks.
	settings._language_picker.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.tap(KEY_UP)
	await ui.tap(KEY_UP)
	await ui.tap(KEY_UP)
	await ui.tap(KEY_UP)
	await ui.tap(KEY_UP)
	await ui.tap(KEY_UP)
	await ui.tap(KEY_UP)
	await ui.tap(KEY_ENTER)
	await ui.settle()

	# Controls and Help are nested on the same stack; Esc returns to Settings after either route.
	var controls_button: Button = settings.find_child("Controls", true, false) as Button
	controls_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("Controls opens above Settings", app.screens.is_top("controls") and app.screens.get_screen("settings") == settings)
	await ui.tap(KEY_ESCAPE)
	_check("Esc from Controls returns to Settings", app.screens.is_top("settings")
		and root.gui_get_focus_owner() == controls_button)

	var about_button: Button = settings.find_child("HelpAbout", true, false) as Button
	about_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("Help/About opens above Settings", app.screens.is_top("help") and app.screens.get_screen("settings") == settings)
	await ui.tap(KEY_ESCAPE)
	_check("Esc from Help returns to Settings", app.screens.is_top("settings")
		and root.gui_get_focus_owner() == about_button)

	await ui.tap(KEY_ESCAPE)
	await ui.settle()
	_check("Esc closes Settings, restores Home focus, and keeps language", app.screens.is_top("home")
		and root.gui_get_focus_owner() == app.home.settings_button and TranslationServer.get_locale() == "es")

	# Start a real flight, pause it, then visit Settings and both nested routes. None may release the named menu hold.
	app.home.fly_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	var session: Node = app.flight.session
	var rig: RefCounted = app.flight._rig
	rig.toggle_auto_zoom()
	rig.set_view("chase")
	rig.zoom(1.0)
	var manual_distance: float = rig.chase.zoom
	await ui.tap(KEY_ESCAPE)
	await ui.settle()
	_check("flight opens Pause and holds the session", app.screens.is_top("pause") and session.holds.has("menu")
		and session.sim.paused)
	var held_tick: int = session.sim.tick
	app.pause_menu.settings_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("Pause Settings keeps the flight paused", app.screens.is_top("settings") and session.holds.has("menu")
		and session.sim.paused)

	settings = app.screens.get_screen("settings") as CanvasLayer
	settings._sun_afterimage_toggle.button_pressed = true
	_check("sun afterimage previews on the paused camera",
		rig.camera.get_meta(DisplayPreferences.CameraSettings.SUN_AFTERIMAGE_META, false) and session.sim.tick == held_tick)
	_preview_camera_zoom(settings)
	_check("camera preview overrides the manual flight zoom", rig.auto_zoom and rig.zoom_law == "gentle"
		and rig.chase.zoom == 1.25)
	settings._window_mode_selected(1)
	settings._expire_display_trial()
	_check("expiring a display preview retains both camera edits", rig.auto_zoom and rig.chase.zoom == 1.25)
	settings._camera_chase_picker.item_selected.emit(2) # saved 1.0
	_check("returning one picker to its saved choice restores only its override",
		rig.auto_zoom and rig.chase.zoom == manual_distance)
	_preview_camera_zoom(settings)
	settings._revert()
	_check("Revert restores the default on the paused camera", not settings._sun_afterimage_toggle.button_pressed
		and not rig.camera.get_meta(DisplayPreferences.CameraSettings.SUN_AFTERIMAGE_META, false))
	_check("Revert restores the live zoom overrides", not rig.auto_zoom and rig.zoom_law == "constant"
		and rig.chase.zoom == manual_distance)
	settings._msaa_picker.select(1)
	settings._msaa_picker.item_selected.emit(1)
	settings.keep_changes()
	await ui.settle()
	_check("kept graphics change preserves the paused flight and tick", root.msaa_3d == Viewport.MSAA_2X
		and session.sim.paused and session.sim.tick == held_tick
		and DisplayPreferences.load_from(PREFS + ".display").msaa_3d == 1)
	await _calibration_reset_in_paused_flight(settings, held_tick)
	settings._restore_graphics_defaults()
	settings.keep_changes()
	settings._category_buttons[1].grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	controls_button = settings.find_child("Controls", true, false) as Button
	controls_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	await _wait(0.2)
	_check("nested Controls keeps ticks held", app.screens.is_top("controls") and session.sim.tick == held_tick
		and session.holds.has("menu") and session.sim.paused)
	await ui.tap(KEY_ESCAPE)

	settings = app.screens.get_screen("settings") as CanvasLayer
	about_button = settings.find_child("HelpAbout", true, false) as Button
	about_button.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	await _wait(0.2)
	_check("nested Help keeps ticks held", app.screens.is_top("help") and session.sim.tick == held_tick
		and session.holds.has("menu") and session.sim.paused)
	await ui.tap(KEY_ESCAPE)
	await _language_save_feedback(settings, held_tick)

	_preview_camera_zoom(settings)
	await ui.tap(KEY_ESCAPE) # Settings closes to Pause; it must not resume the flight.
	await ui.settle()
	await _wait(0.2)
	_check("closing Settings returns to Pause without resuming or advancing ticks",
		app.screens.is_top("pause") and session.sim.tick == held_tick and session.holds.has("menu") and session.sim.paused)
	_check("Close restores both overrides after an unrelated Keep", not rig.auto_zoom
		and rig.chase.zoom == manual_distance)
	app.open_settings()
	settings = app.screens.get_screen("settings") as CanvasLayer
	_preview_camera_zoom(settings)
	var active_daylight: String = preload("res://render/high_graphics_profile.gd").daylight
	var field_detail := preload("res://render/field_detail_preferences.gd")
	settings._ground_detail_picker.select(2)
	settings._ground_detail_picker.item_selected.emit(2)
	_check("Ultra ground applies during pause", field_detail.ground_detail() == "ultra")
	settings._daylight_picker.select(2)
	settings._daylight_picker.item_selected.emit(2)
	settings.keep_changes()
	settings._ground_detail_picker.select(0)
	settings._ground_detail_picker.item_selected.emit(0)
	_check("Simple disables the extra ground layers", field_detail.ground_detail() == "simple")
	settings._daylight_picker.select(0)
	settings._daylight_picker.item_selected.emit(0)
	settings._camera_zoom_picker.item_selected.emit(0)
	settings._camera_chase_picker.item_selected.emit(0)
	settings._revert()
	_check("Revert restores saved Ultra ground without advancing physics",
		settings._ground_detail_picker.get_selected_metadata() == "ultra"
		and field_detail.ground_detail() == "ultra"
		and DisplayPreferences.load_from(PREFS + ".display").ground_detail == "ultra"
		and session.sim.paused and session.sim.tick == held_tick)
	_check("daylight persists and reverts without switching the paused renderer",
		settings._daylight_picker.get_selected_metadata() == "bounce"
		and DisplayPreferences.load_from(PREFS + ".display").daylight == "bounce"
		and preload("res://render/high_graphics_profile.gd").daylight == active_daylight
		and session.sim.paused and session.sim.tick == held_tick)
	_check("Keep replaces the live camera checkpoint", rig.auto_zoom and rig.zoom_law == "gentle"
		and rig.chase.zoom == 1.25 and DisplayPreferences.load_from(PREFS + ".display").camera_zoom_law == "gentle")
	settings.close()
	await ui.settle()
	var accepted_before: int = app.menu_audio.cue_count(&"resume")
	var backs_before: int = app.menu_audio.cue_count(&"back")
	app.continue_flight()
	await ui.settle()
	_check("Resume emits its own cue and releases only through the explicit action", app.screens.top() == null
		and not session.sim.paused and app.menu_audio.cue_count(&"resume") == accepted_before + 1
		and app.menu_audio.cue_count(&"back") == backs_before)

	await ui.close_app(app)
	await _review_new_gpu()
	_clean_preferences()
	print("all Settings integration checks passed" if _failures == 0 else "%d Settings integration checks failed" % _failures)
	quit(0 if _failures == 0 else 1)


func _review_new_gpu() -> void:
	_clean_preferences()
	app = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray()
	app.preferences_path = PREFS
	root.add_child(app)
	await ui.settle()
	var previous := DisplayPreferences.first_run_defaults
	DisplayPreferences.first_run_defaults = {scene_detail = "low", render_scale = 75}
	app.display_preferences.apply_gpu_defaults(true, "uhd 630")
	DisplayPreferences.first_run_defaults = {}
	app.display_preferences.apply_gpu_defaults(false, "rtx 3090")
	app._refresh_basic_graphics_notice(app.display_preferences.config)
	await ui.settle()
	var review: Button = app.home.gpu_review_button
	_check("Home shows the GPU change before applying it", review.is_visible_in_tree() and app.display_preferences.config.render_scale == 75)
	review.grab_focus()
	await ui.tap(KEY_ENTER)
	var settings: CanvasLayer = app.screens.get_screen("settings")
	_check("Home action opens a reversible preview in Graphics", settings._pages[3].is_visible_in_tree() and settings._draft.render_scale == 100
		and settings._draft.scene_detail == "auto" and DisplayPreferences.new(PREFS + ".display").config.scene_detail == "low")
	settings._draft.menu_volume = 0.45
	settings._trial_deadline_msec = Time.get_ticks_msec() - 1
	settings.keep_changes()
	_check("trial expiry rolls back the entire recommendation and retains unrelated changes", settings._draft.render_scale == 75 and settings._draft.scene_detail == "low"
		and settings._draft.menu_volume == 0.45 and not settings._gpu_review_preview
		and review.visible and DisplayPreferences.new(PREFS + ".display").config.render_scale == 75)
	settings._revert()
	settings.preview_gpu_review()
	settings.keep_changes()
	_check("Keep updates the Home notice and enables Undo", not review.visible and settings._gpu_review_button.text == "Undo GPU settings change")
	settings.preview_gpu_review()
	settings.keep_changes()
	_check("Undo restores saved detail", DisplayPreferences.new(PREFS + ".display").config.scene_detail == "low")
	await ui.close_app(app)
	DisplayPreferences.first_run_defaults = previous


func _language_save_feedback(settings: CanvasLayer, held_tick: int) -> void:
	var original := FileAccess.get_file_as_bytes(PREFS)
	var cfg := ConfigFile.new()
	cfg.load(PREFS)
	cfg.set_value("meta", "schema", 99)
	cfg.save(PREFS)
	app.preferences = Preferences.load_from(PREFS)
	var protected_bytes := FileAccess.get_file_as_bytes(PREFS)
	for index: int in [0, 1]:
		settings._language_picker.select(index)
		settings._language_picker.item_selected.emit(index)
	await ui.settle()
	_check("protected language save reports the session outcome on the active paused Settings in Spanish",
		app.screens.is_top("settings") and TranslationServer.get_locale() == "es"
		and settings._language_status.is_visible_in_tree()
		and settings._language_status.text.begins_with("El idioma se aplicó a esta sesión")
		and settings._language_retry.disabled and FileAccess.get_file_as_bytes(PREFS) == protected_bytes)
	var restored := FileAccess.open(PREFS, FileAccess.WRITE)
	restored.store_buffer(original)
	restored.close()
	app.preferences = Preferences.load_from(PREFS)
	var blocked_path := PREFS + ".blocked"
	var blocker := FileAccess.open(blocked_path, FileAccess.WRITE)
	blocker.store_string("unwritable parent fixture")
	blocker.close()
	app.preferences_path = blocked_path + "/settings.cfg"
	for index: int in [0, 1]:
		settings._language_picker.select(index)
		settings._language_picker.item_selected.emit(index)
	await ui.settle()
	_check("unwritable language save offers Retry and preserves the file", settings._language_status.is_visible_in_tree()
		and settings._language_status.text.contains("carpeta de configuración") and not settings._language_retry.disabled
		and FileAccess.get_file_as_bytes(PREFS) == original)
	app.preferences_path = PREFS
	settings._language_retry.grab_focus()
	await ui.tap(KEY_ENTER)
	await ui.settle()
	_check("successful language Retry clears its stale error without releasing Pause", not settings._language_status.visible
		and not settings._language_retry.visible and Preferences.load_from(PREFS).language == "es"
		and app.flight.session.sim.paused and app.flight.session.sim.tick == held_tick)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked_path))


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _calibration_reset_in_paused_flight(settings: CanvasLayer, held_tick: int) -> void:
	AutoCalibration.calibration_path = PREFS + ".calibration"
	var adapter := "NVIDIA GeForce RTX 3090"
	SceneDetail.adapter_override = PackedStringArray([adapter, "NVIDIA"])
	var method := RenderingServer.get_current_rendering_method()
	AutoCalibration.save_result({"adapter": adapter, "method": method, "complete": true, "level": "high",
		"scene_offset": -1, "pixels": root.size.x * root.size.y})
	SceneDetail.calibration = AutoCalibration.load_result(adapter, method)
	var store := OwnedDisplayPreferences.new()
	app.display_preferences = store
	settings.display_preferences = store
	settings._draft.lens_effects = "auto"
	settings._restore_graphics_defaults()
	await ui.settle()
	_check("Restore preview still reflects accepted calibration before Keep", root.mesh_lod_threshold == 2.0
		and app._lens_tier_applied == "medium" and app.flight._lens.settings.quality == "medium")
	var flags := get_nodes_in_group("landscape_flags")
	_check("paused flight has live flags to verify", not flags.is_empty())
	var policy: Variant = root.get_meta(Reconstruction.POLICY_META, {})
	var display := [root.scaling_3d_mode, root.scaling_3d_scale, root.msaa_3d, root.size, root.position]
	var identity: String = app.flight.session.rc_track_identity()
	settings.keep_changes()
	await ui.settle()
	var flags_high := true
	for flag: Node in flags:
		flags_high = flags_high and int(flag._profile.grid_x) == 32
	_check("kept reset refreshes live LOD, lens and flags together", SceneDetail.calibration.is_empty()
		and root.mesh_lod_threshold == 1.0 and app._lens_tier_applied == "high"
		and app.flight._lens.settings.quality == "high" and flags_high)
	_check("reset preserves reconstruction policy ownership and display configuration", is_same(policy, root.get_meta(Reconstruction.POLICY_META, {}))
		and display == [root.scaling_3d_mode, root.scaling_3d_scale, root.msaa_3d, root.size, root.position])
	_check("reset preserves the paused tick and installed circuit identity", app.flight.session.sim.paused
		and app.flight.session.sim.tick == held_tick and app.flight.session.rc_track_identity() == identity)
	store.path = PREFS + ".display"
	AutoCalibration.calibration_path = AutoCalibration.CALIBRATION_PATH
	SceneDetail.adapter_override = PackedStringArray()
	app._apply_presentation(settings._draft)


func _clean_preferences() -> void:
	for path in [PREFS, PREFS + ".bad", PREFS + ".display", PREFS + ".display.bad", PREFS + ".calibration"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _preview_camera_zoom(settings: CanvasLayer) -> void:
	settings._camera_zoom_picker.item_selected.emit(3) # Gentle
	settings._camera_chase_picker.item_selected.emit(3) # 1.25
