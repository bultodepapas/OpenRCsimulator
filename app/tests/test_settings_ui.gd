# UI-24: display preferences validation, independent persistence and Settings preview recovery.
# Run: godot --headless --path . --script res://tests/test_settings_ui.gd
extends SceneTree

const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const SettingsScreen := preload("res://ui/settings_screen.gd")
const ScreenTheme := preload("res://ui/ui_theme.gd")
const UiInput := preload("res://ui/ui_input.gd")
const AppRoot := preload("res://app_root.gd")
const PREFS := "user://test_settings_ui_display.cfg"


## UI-24 T10: counts graphics report rebuilds.
class CountingGraphicsSettings extends SettingsScreen:
	var reports := 0
	var policy_reads := 0
	var reflex_reads := 0

	func _sync_reflex_controls() -> Dictionary:
		reflex_reads += 1
		return super._sync_reflex_controls()

	func _automatic_graphics_text() -> String:
		reports += 1
		return super._automatic_graphics_text()

	func _reconstruction_preview_policy(requested: String, capabilities: Dictionary) -> Dictionary:
		policy_reads += 1
		return super._reconstruction_preview_policy(requested, capabilities)


class PendingPreviewSettings extends SettingsScreen:
	var clock_msec := 1000
	var preview_ready := false
	var barrier_token := -1
	var apply_delay_msec := 0
	var preview_delay_msec := 0
	var process_frame_index := 0

	func _init(store: DisplayPreferences) -> void:
		super(store, "en")

	func _trial_now_msec() -> int:
		return clock_msec

	func _trial_process_frame() -> int:
		return process_frame_index

	func _queue_trial_render_barrier(token: int) -> void:
		barrier_token = token

	func _trial_preview_ready() -> bool:
		clock_msec += preview_delay_msec
		return preview_ready


var _failures := 0
var _presentations: Array[Dictionary] = []
var _languages: Array[String] = []
var _routes: Array[String] = []


func _initialize() -> void:
	await _run()
	print("all Settings checks passed" if _failures == 0 else "%d Settings checks failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _run() -> void:
	_clean()
	var test_viewport := SubViewport.new()
	test_viewport.size = Vector2i(1920, 1080) # reference logical canvas used at native 1080p and fullscreen 4K
	test_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(test_viewport)
	await process_frame
	var store := DisplayPreferences.new(PREFS)
	_check("fresh display settings use validated defaults", store.config == DisplayPreferences.DEFAULTS and store.writable)
	var legacy := DisplayPreferences.DEFAULTS.duplicate(true)
	legacy.erase("menu_volume")
	_check("legacy display settings receive the default menu volume", DisplayPreferences.validate(legacy).ok
		and DisplayPreferences.validate(legacy).config.menu_volume == DisplayPreferences.DEFAULTS.menu_volume)
	for invalid_volume: Variant in [-0.1, 1.1, NAN, INF, "quiet"]:
		var invalid_audio := DisplayPreferences.DEFAULTS.duplicate(true)
		invalid_audio.menu_volume = invalid_volume
		_check("invalid menu volume rejected: %s" % str(invalid_volume), not DisplayPreferences.validate(invalid_audio).ok)
		var invalid_master := DisplayPreferences.DEFAULTS.duplicate(true)
		invalid_master.master_volume = invalid_volume
		_check("invalid game volume rejected: %s" % str(invalid_volume), not DisplayPreferences.validate(invalid_master).ok)
	var legacy_master := DisplayPreferences.DEFAULTS.duplicate(true)
	legacy_master.erase("master_volume")
	legacy_master.erase("menu_volume")
	_check("older display settings receive the full game volume", DisplayPreferences.validate(legacy_master).ok
		and DisplayPreferences.validate(legacy_master).config.master_volume == 1.0)

	var candidate := DisplayPreferences.DEFAULTS.duplicate(true)
	candidate.window_mode = "borderless"
	candidate.ui_scale = 1.75
	candidate.opaque_panels = true
	_check("valid range and window mode accepted", DisplayPreferences.validate(candidate).ok)
	var malformed := candidate.duplicate(true)
	malformed.ui_scale = 0.99
	_check("scale below 100% rejected", not DisplayPreferences.validate(malformed).ok)
	malformed = candidate.duplicate(true)
	malformed.ui_scale = 2.05
	_check("scale outside the 5% steps rejected", not DisplayPreferences.validate(malformed).ok)
	malformed = candidate.duplicate(true)
	malformed.window_mode = "exclusive"
	_check("unknown window mode rejected", not DisplayPreferences.validate(malformed).ok)
	malformed = candidate.duplicate(true)
	malformed.reduced_motion = "yes"
	_check("wrong accessibility value type rejected", not DisplayPreferences.validate(malformed).ok)
	_check("invalid settings cannot be saved", DisplayPreferences.save_to(PREFS, malformed) == ERR_INVALID_DATA
		and not FileAccess.file_exists(PREFS))

	_check("valid settings save", store.save(candidate) == OK)
	var reloaded := DisplayPreferences.load_from(PREFS)
	_check("display preferences round-trip", reloaded.window_mode == "borderless"
		and is_equal_approx(reloaded.ui_scale, 1.75) and reloaded.opaque_panels and not reloaded.reduced_motion)
	var relaunched_store := DisplayPreferences.new(PREFS)
	_check("new store instance reloads saved values", relaunched_store.config.window_mode == "borderless"
		and is_equal_approx(relaunched_store.config.ui_scale, 1.75))
	var newer_contents := "[meta]\nschema=99\n[display]\nwindow_mode=\"windowed\"\n"
	_write(newer_contents)
	var newer := DisplayPreferences.load_from(PREFS)
	_check("newer settings file is read-only", not newer.writable and newer.window_mode == "windowed")
	_check("newer settings are never overwritten", DisplayPreferences.save_to(PREFS, candidate) == ERR_FILE_NO_PERMISSION
		and FileAccess.get_file_as_string(PREFS) == newer_contents)
	_clean()
	_write("not a valid ConfigFile")
	var broken := DisplayPreferences.load_from(PREFS)
	_check("unreadable settings are preserved for recovery", broken.window_mode == "windowed"
		and FileAccess.file_exists(PREFS + ".bad") and not FileAccess.file_exists(PREFS))
	_clean()
	store = DisplayPreferences.new(PREFS)

	var default_settings := CountingGraphicsSettings.new(store, "en")
	test_viewport.add_child(default_settings)
	await process_frame
	await process_frame
	_check_resolution_controls(default_settings, test_viewport)
	_check("default 1080p/4K Settings Display page fits without scrolling",
		not default_settings._scroll.get_v_scroll_bar().visible,
		"scrollbar=%s viewport=%s surface=%s page=%s panel=%s" % [
		str(default_settings._scroll.get_v_scroll_bar().visible), str(test_viewport.size),
		str(default_settings._surface.size),
		str(default_settings._scroll.get_child(0).size), str(default_settings._layout_panel.size)])
	_check("default Settings workspace is bounded on a wide viewport",
		default_settings._layout_panel.size.x <= 800.0)
	for category: int in SettingsScreen.CATEGORIES.size(): # CAM-17 added Camera
		default_settings._show_category(category)
		await process_frame
		await process_frame
		_check("default Settings category %d fits without scrolling" % category,
			not default_settings._scroll.get_v_scroll_bar().visible,
			"surface=%s body=%s page=%s" % [default_settings._surface.size, default_settings._scroll.size, default_settings._pages[category].size])
	UiInput.set_gamepad(15)
	default_settings._category_buttons[0].grab_focus()
	await _tap_joy(test_viewport, JOY_BUTTON_A, 15)
	await _tap_joy(test_viewport, JOY_BUTTON_DPAD_DOWN, 15)
	_check("D-pad enters the selected Display page from its tab",
		default_settings._pages[0].is_ancestor_of(test_viewport.gui_get_focus_owner()))
	UiInput.isolate_joypads()
	default_settings._show_category(3)
	await process_frame
	await process_frame
	var graphics_defaults := default_settings.find_child("GraphicsDefaults", true, false) as Button
	var graphics_area := default_settings._scroll.get_global_rect()
	_check("1080p Graphics exposes flag animation and actions without clipping",
		default_settings._flag_animation_picker.is_visible_in_tree() and graphics_defaults.is_visible_in_tree()
		and graphics_area.encloses(default_settings._flag_animation_picker.get_global_rect())
		and graphics_area.encloses(graphics_defaults.get_global_rect()),
		"area=%s flag=%s defaults=%s" % [graphics_area, default_settings._flag_animation_picker.get_global_rect(), graphics_defaults.get_global_rect()])
	test_viewport.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	_check("720p Graphics scrolls with its footer inside the viewport",
		default_settings._scroll.get_v_scroll_bar().visible
		and Rect2(Vector2.ZERO, Vector2(test_viewport.size)).encloses(default_settings._keep_button.get_global_rect()))
	default_settings._flag_animation_picker.grab_focus()
	await process_frame
	await process_frame
	await process_frame
	_check("720p focus reveals the flag animation control",
		test_viewport.gui_get_focus_owner() == default_settings._flag_animation_picker
		and default_settings._scroll.get_global_rect().encloses(default_settings._flag_animation_picker.get_global_rect()))
	await _tap_key(test_viewport, KEY_TAB)
	var next_graphics_focus := test_viewport.gui_get_focus_owner()
	_check("720p keyboard navigation keeps the next Graphics control visible", next_graphics_focus != null
		and next_graphics_focus != default_settings._flag_animation_picker
		and default_settings._scroll.get_global_rect().grow(1.0).encloses(next_graphics_focus.get_global_rect()))
	UiInput.set_gamepad(15)
	default_settings._flag_animation_picker.grab_focus()
	await _tap_joy(test_viewport, JOY_BUTTON_DPAD_DOWN, 15)
	var pad_graphics_focus := test_viewport.gui_get_focus_owner()
	_check("720p gamepad navigation keeps the next Graphics control visible", pad_graphics_focus != null
		and pad_graphics_focus != default_settings._flag_animation_picker
		and default_settings._scroll.get_global_rect().grow(1.0).encloses(pad_graphics_focus.get_global_rect()))
	UiInput.isolate_joypads()
	graphics_defaults.grab_focus()
	await process_frame
	await process_frame
	await process_frame
	_check("720p focus reaches the Graphics actions", test_viewport.gui_get_focus_owner() == graphics_defaults
		and default_settings._scroll.get_global_rect().grow(1.0).encloses(graphics_defaults.get_global_rect()),
		"focus=%s area=%s defaults=%s scroll=%d" % [test_viewport.gui_get_focus_owner(), default_settings._scroll.get_global_rect(), graphics_defaults.get_global_rect(), default_settings._scroll.scroll_vertical])
	test_viewport.size = Vector2i(1920, 1080)
	await process_frame
	await process_frame
	default_settings._volume_changed(0.0)
	_check("muted preview disables Test sound", default_settings._test_sound_button.disabled
		and default_settings._volume_value.text == tr("Muted"))
	default_settings.keep_changes()
	_check("Keep persists menu mute", DisplayPreferences.load_from(PREFS).menu_volume == 0.0)
	default_settings._volume_changed(0.75)
	default_settings._revert()
	_check("Revert restores the kept volume and slider", default_settings._draft.menu_volume == 0.0
		and default_settings._volume_slider.value == 0.0 and default_settings._test_sound_button.disabled)
	default_settings._volume_changed(0.75)
	default_settings.close()
	_check("Close restores the kept volume", default_settings._draft.menu_volume == 0.0
		and DisplayPreferences.load_from(PREFS).menu_volume == 0.0)
	# AUD-12b: game volume follows the same preview, Keep, Revert and Close contract.
	_presentations.clear()
	default_settings.presentation_changed.connect(_capture_presentation)
	default_settings._master_volume_changed(0.5)
	_check("game volume previews through the presentation signal", not _presentations.is_empty()
		and float(_presentations.back().master_volume) == 0.5 and default_settings._master_value.text == "50%")
	default_settings.keep_changes()
	_check("Keep persists the game volume", DisplayPreferences.load_from(PREFS).master_volume == 0.5)
	default_settings._master_volume_changed(0.0)
	_check("zero game volume reads Muted", default_settings._master_value.text == tr("Muted"))
	default_settings._revert()
	_check("Revert restores the kept game volume and slider", default_settings._draft.master_volume == 0.5
		and default_settings._master_slider.value == 0.5)
	default_settings._master_volume_changed(0.2)
	default_settings.close()
	_check("Close restores the kept game volume", float(_presentations.back().master_volume) == 0.5
		and DisplayPreferences.load_from(PREFS).master_volume == 0.5)
	var master_bus: int = AudioServer.get_bus_index(&"Master")
	AppRoot.apply_master_volume(0.5)
	var half_db: float = AudioServer.get_bus_volume_db(master_bus)
	var half_muted: bool = AudioServer.is_bus_mute(master_bus)
	AppRoot.apply_master_volume(0.0)
	var zero_muted: bool = AudioServer.is_bus_mute(master_bus)
	AppRoot.apply_master_volume(1.0)
	_check("game volume drives the Master bus: 50 % = -6.02 dB, 0 mutes, 100 % restores 0 dB",
		absf(half_db - linear_to_db(0.5)) < 1e-4 and not half_muted and zero_muted
		and AudioServer.get_bus_volume_db(master_bus) == 0.0 and not AudioServer.is_bus_mute(master_bus))
	test_viewport.size_2d_override = Vector2i(960, 540)
	test_viewport.size_2d_override_stretch = true
	default_settings._show_category(0)
	var reports: int = default_settings.reports
	var reflex_reads: int = default_settings.reflex_reads
	default_settings._process(0.5)
	_check("Display skips the hidden Graphics report and Reflex poll", default_settings.reports == reports
		and default_settings.reflex_reads == reflex_reads)
	default_settings._show_category(3)
	_check("opening Graphics refreshes the report at once", default_settings.reports > reports)
	reports = default_settings.reports
	var summary_policy_reads := default_settings.policy_reads
	default_settings._process(0.5)
	_check("collapsed Graphics refreshes the summary without reading the diagnostic policy",
		default_settings.reports == reports + 1 and default_settings.policy_reads == summary_policy_reads
		and default_settings.reflex_reads == reflex_reads
		and default_settings._graphics_summary.text.contains("Graphics mode:")
		and not default_settings._graphics_summary.tooltip_text.is_empty())
	default_settings._surface.set_active(false)
	reports = default_settings.reports
	default_settings._process(0.5)
	_check("covered Graphics skips the report", default_settings.reports == reports)
	default_settings._surface.set_active(true)
	_check("revealing Graphics refreshes the report", default_settings.reports > reports)
	default_settings._shadow_group_button.button_pressed = true
	_check("opening Details immediately shows viewport pixels rather than logical canvas units",
		default_settings.policy_reads > summary_policy_reads and test_viewport.get_visible_rect().size == Vector2(960, 540)
		and default_settings._graphics_info.text.contains("Estimated 3D input: 1920 × 1080 → Output: 1920 × 1080"))
	_check("opening Details immediately refreshes Reflex", default_settings.reflex_reads > reflex_reads)
	reflex_reads = default_settings.reflex_reads
	default_settings._process(0.5)
	_check("visible Details polls Reflex once per update", default_settings.reflex_reads == reflex_reads + 1)
	test_viewport.size_2d_override = Vector2i.ZERO
	test_viewport.size_2d_override_stretch = false
	default_settings.queue_free()
	await process_frame

	ScreenTheme.text_scale = 2.0
	var settings := SettingsScreen.new(store, "en")
	settings.presentation_changed.connect(_capture_presentation)
	settings.language_changed.connect(_capture_language)
	settings.route_requested.connect(_capture_route)
	_check("Close receives initial keyboard focus", settings._close_button.focus_mode == Control.FOCUS_ALL)
	var all_rows_stack := true
	for row: BoxContainer in settings._rows:
		all_rows_stack = all_rows_stack and row.vertical
	_check("200% text stacks settings rows", all_rows_stack and not settings._rows.is_empty())
	test_viewport.add_child(settings)
	await process_frame
	await process_frame
	var panel_rect := settings._layout_panel.get_global_rect()
	_check("200% Settings scrolls only its body and pins title and Keep/Revert",
		settings._scroll.get_v_scroll_bar().visible
		and panel_rect.encloses(settings._close_button.get_global_rect())
		and panel_rect.encloses(settings._keep_button.get_global_rect())
		and panel_rect.encloses(settings._revert_button.get_global_rect()),
		"scrollbar=%s panel=%s close=%s keep=%s revert=%s" % [str(settings._scroll.get_v_scroll_bar().visible),
		str(panel_rect), str(settings._close_button.get_global_rect()), str(settings._keep_button.get_global_rect()),
		str(settings._revert_button.get_global_rect())])
	test_viewport.size = Vector2i(1280, 720)
	settings._rc_track_picker.grab_focus()
	for frame in 4:
		await process_frame
	var display_area := Rect2(Vector2.ZERO, Vector2(test_viewport.size))
	_check("720p at 200% keeps RC circuit and the footer visible with the full description",
		settings._scroll.get_global_rect().encloses(settings._rc_track_picker.get_global_rect())
		and display_area.encloses(settings._keep_button.get_global_rect())
		and display_area.encloses(settings._close_button.get_global_rect())
		and settings._status.text == settings._rc_track_picker.tooltip_text
		and not settings._status.text.is_empty())
	await _tap_key(test_viewport, KEY_PAGEDOWN)
	_check("Page Down reads the description without leaving RC circuit",
		settings._status_scroll.scroll_vertical > 0 and settings._rc_track_picker.has_focus())
	UiInput.set_gamepad(15)
	await _tap_joy(test_viewport, JOY_BUTTON_LEFT_SHOULDER, 14)
	_check("an unselected gamepad cannot scroll Settings help", settings._status_scroll.scroll_vertical > 0)
	await _tap_joy(test_viewport, JOY_BUTTON_LEFT_SHOULDER, 15)
	_check("the selected gamepad can return to the start of the description",
		settings._status_scroll.scroll_vertical == 0 and settings._rc_track_picker.has_focus())
	settings._show_category(1)
	settings._telemetry_notice_button.grab_focus()
	await process_frame
	await process_frame
	await _tap_joy(test_viewport, JOY_BUTTON_DPAD_LEFT, 15)
	_check("the pad can reach the adjacent telemetry preview at 720p and 200%",
		settings._telemetry_preview_button.has_focus())
	settings._show_category(3)
	settings._runway_meadow_picker.grab_focus()
	await process_frame
	await process_frame
	await _tap_joy(test_viewport, JOY_BUTTON_DPAD_DOWN, 15)
	_check("Down from Meadow reaches Details with wrapped actions", settings._shadow_group_button.has_focus())
	await _tap_joy(test_viewport, JOY_BUTTON_DPAD_UP, 15)
	_check("Up from Details returns to Meadow", settings._runway_meadow_picker.has_focus())
	await _tap_key(test_viewport, KEY_TAB)
	_check("Tab enters Details from Meadow", settings._shadow_group_button.has_focus())
	await _tap_joy(test_viewport, JOY_BUTTON_A, 15)
	var detail_focus := test_viewport.gui_get_focus_owner()
	_check("opening Details reveals its first focused selector at 720p and 200%",
		detail_focus == settings._reflex_picker
		and settings._scroll.get_global_rect().encloses(detail_focus.get_global_rect()),
		"focus=%s body=%s" % [detail_focus, settings._scroll.get_global_rect()])
	await _tap_joy(test_viewport, JOY_BUTTON_DPAD_UP, 15)
	_check("Up returns to the open Details toggle", settings._shadow_group_button.has_focus())
	await _tap_joy(test_viewport, JOY_BUTTON_A, 15)
	_check("collapsing Details keeps the toggle visible", not settings._shadow_group.visible
		and settings._shadow_group_button.has_focus()
		and settings._scroll.get_global_rect().encloses(settings._shadow_group_button.get_global_rect()))
	UiInput.isolate_joypads()
	test_viewport.size = Vector2i(1920, 1080)
	settings._show_category(1)
	await process_frame
	settings._language_picker.grab_focus()
	await process_frame
	await process_frame
	_check("200% focus scrolls the complete language selector into view", settings._scroll.get_global_rect().encloses(settings._language_picker.get_global_rect()))
	settings._show_category(0)
	settings._window_mode_selected(1)
	_check("window change starts a 15-second trial", settings._trial_deadline_msec - Time.get_ticks_msec() > 14500
		and settings._trial_deadline_msec - Time.get_ticks_msec() <= 15000)
	settings._trial_deadline_msec = Time.get_ticks_msec() - 1
	settings._process(0.0)
	_check("expired preview emits the saved display configuration", not _presentations.is_empty()
		and _presentations.back() == store.config)
	_check("expired preview does not persist the tested window mode", DisplayPreferences.load_from(PREFS).window_mode == "windowed")

	settings._fps_picker.select(2)
	settings._fps_picker.item_selected.emit(2) # 60 FPS
	var deadline: int = settings._trial_deadline_msec
	_check("FPS preview starts recovery without saving", settings._draft.max_fps == 60
		and deadline > Time.get_ticks_msec() and DisplayPreferences.load_from(PREFS).max_fps == 0)
	settings._msaa_picker.select(3)
	settings._msaa_picker.item_selected.emit(3)
	settings._window_mode_selected(1)
	settings._window_mode_selected(0)
	_check("returning window mode cannot cancel an outstanding graphics recovery", settings._trial_deadline_msec == deadline)
	settings._trial_deadline_msec = Time.get_ticks_msec() - 1
	settings._process(0.0)
	_check("timeout restores FPS and antialiasing together", settings._draft.max_fps == 0
		and settings._draft.msaa_3d == 2 and _presentations.back() == store.config)
	# GFX-IGPU-01: the 3D render scale sits on the Display page and previews under the same recovery timer.
	var render_scale_picker: OptionButton = settings.find_child("RenderScale", true, false) as OptionButton
	_check("render scale picker offers every supported scale on the Display page", render_scale_picker != null
		and render_scale_picker.item_count == DisplayPreferences.RENDER_SCALES.size()
		and settings._pages[0].is_ancestor_of(render_scale_picker)
		and render_scale_picker.get_item_text(0) == tr("Native") + " (100%)")
	var scale_index := DisplayPreferences.RENDER_SCALES.find(75)
	render_scale_picker.select(scale_index)
	render_scale_picker.item_selected.emit(scale_index)
	_check("render scale preview starts recovery without saving", settings._draft.render_scale == 75
		and settings._trial_deadline_msec > Time.get_ticks_msec() and DisplayPreferences.load_from(PREFS).render_scale == 100)
	settings._trial_deadline_msec = Time.get_ticks_msec() - 1
	settings._process(0.0)
	_check("timeout restores the saved render scale", settings._draft.render_scale == 100)
	settings._resolution_picker.select(1)
	settings._resolution_picker.item_selected.emit(1)
	_check("resolution preview has recovery", settings._trial_deadline_msec > Time.get_ticks_msec())
	settings.close()
	_check("closing a resolution preview restores automatic sizing", settings._draft.window_resolution == "auto")

	settings._language_selected(1)
	_check("language applies immediately through the host signal", _languages == ["es"])
	settings._notification(NOTIFICATION_TRANSLATION_CHANGED)
	_check("locale refresh rebuilds status and window picker labels", settings._window_picker.get_item_text(0) == tr("Windowed")
		and settings._status.text != "")
	var controls: Button = settings.find_child("Controls", true, false) as Button
	var about: Button = settings.find_child("HelpAbout", true, false) as Button
	controls.pressed.emit()
	about.pressed.emit()
	_check("Controls and Help/About expose host routes", _routes == ["controls", "about"])

	# Focus recovery follows the same viewport event path used by keyboard/gamepad players.
	settings._show_category(2)
	settings._volume_slider.grab_focus()
	await _tap_key(test_viewport, KEY_RIGHT)
	_check("real Right input changes the focused menu volume", settings._draft.menu_volume > settings._saved.menu_volume)
	settings._keep_button.grab_focus()
	await _tap_key(test_viewport, KEY_ENTER)
	_check("Keep via Enter moves focus to Close when Keep disables itself",
		settings._keep_button.disabled and test_viewport.gui_get_focus_owner() == settings._close_button)
	await _tap_key(test_viewport, KEY_UP)
	var focus_after_keep := test_viewport.gui_get_focus_owner()
	_check("Up after Keep continues navigating from an enabled control",
		focus_after_keep != null and focus_after_keep != settings._keep_button and focus_after_keep != settings._revert_button)
	settings._volume_slider.grab_focus()
	await _tap_key(test_viewport, KEY_RIGHT)
	settings._revert_button.grab_focus()
	await _tap_key(test_viewport, KEY_ENTER)
	_check("Revert via Enter moves focus to Close when Revert disables itself",
		settings._revert_button.disabled and test_viewport.gui_get_focus_owner() == settings._close_button
		and settings._draft.menu_volume == settings._saved.menu_volume)
	settings._test_sound_button.grab_focus()
	settings._volume_changed(0.0)
	_check("muting a focused Test sound button moves focus to Game volume",
		settings._test_sound_button.disabled and test_viewport.gui_get_focus_owner() == settings._volume_slider)
	settings._revert()

	settings._show_category(2)
	settings._category_buttons[2].grab_focus()
	test_viewport.size = Vector2i(1920, 580)
	await process_frame
	await process_frame
	_check("compact category swap preserves Sound and moves tab focus to its picker",
		settings._category_picker.visible and settings._category_picker.selected == 2
		and settings._pages[2].visible and test_viewport.gui_get_focus_owner() == settings._category_picker)
	test_viewport.size = Vector2i(1920, 1080)
	await process_frame
	await process_frame
	_check("wide category swap restores Sound tab focus and selection",
		settings._categories.visible and settings._category_picker.selected == 2
		and settings._pages[2].visible and test_viewport.gui_get_focus_owner() == settings._category_buttons[2])

	var help_layer := CanvasLayer.new()
	var help_button := Button.new()
	help_button.name = "NestedHelpFocus"
	help_layer.add_child(help_button)
	test_viewport.add_child(help_layer)
	settings._show_category(0)
	settings._window_mode_selected(1)
	settings._surface.set_active(false)
	help_button.grab_focus()
	settings._trial_deadline_msec = Time.get_ticks_msec() - 1
	await process_frame
	await process_frame
	_check("display timeout under nested Help reverts without taking its focus",
		not settings._surface.is_visible_in_tree() and test_viewport.gui_get_focus_owner() == help_button
		and settings._draft.window_mode == settings._saved.window_mode)
	help_layer.queue_free()
	settings._surface.set_active(true)
	await process_frame

	settings._scale_selected(4)
	settings.keep_changes()
	_check("Keep persists accessibility and scale changes", is_equal_approx(DisplayPreferences.load_from(PREFS).ui_scale, 2.0))
	settings._opaque_toggled(true)
	settings._window_mode_selected(1)
	settings.close()
	_check("Back/close restores the last kept display configuration", _presentations.back() == store.config
		and DisplayPreferences.load_from(PREFS).window_mode == "windowed"
		and not DisplayPreferences.load_from(PREFS).opaque_panels)
	settings.queue_free()
	await _display_trial_recovery(store, test_viewport)
	await _temporal_preview_recovery(store, test_viewport)
	await _keep_at_display_deadline(test_viewport)
	_clean()
	var stale := SettingsScreen.new(DisplayPreferences.new(PREFS), "en")
	test_viewport.add_child(stale)
	await process_frame
	var other := DisplayPreferences.new(PREFS)
	_check("another session saves a different text scale", other.save(other.config.merged({"ui_scale": 1.25}, true)) == OK)
	stale._draft.master_volume = 0.35
	stale.keep_changes()
	_check("conflict keeps the draft, explains reload and preserves the accepted scale",
		stale._has_pending_changes() and stale._draft.master_volume == 0.35
		and stale._status.text.contains(stale.tr(SettingsScreen.PROFILE_CONFLICT))
		and DisplayPreferences.load_from(PREFS).ui_scale == 1.25)
	stale.set_language_save_outcome(ERR_ALREADY_IN_USE)
	_check("language conflict avoids offering a stale retry", not stale._language_retry.visible
		and stale._language_status.text == stale.tr(SettingsScreen.PROFILE_CONFLICT))
	test_viewport.queue_free()
	await process_frame
	ScreenTheme.text_scale = 1.0
	_clean()


func _check_resolution_controls(settings: SettingsScreen, viewport: SubViewport) -> void:
	var original := settings._draft.duplicate(true)
	var picker := settings._dynamic_resolution_picker
	if not SettingsScreen.FlightDynamicResolution.supports(viewport):
		_check("stock settings expose the regular dynamic resolution label",
			picker.accessibility_name == settings.tr("Dynamic resolution"))
	var target := DisplayPreferences.DYNAMIC_RESOLUTION_FPS_VALUES.find(60)
	var low := DisplayPreferences.DYNAMIC_RESOLUTION_FPS_VALUES.find(30)
	var off := DisplayPreferences.DYNAMIC_RESOLUTION_FPS_VALUES.find(0)
	var previous := DisplayPreferences.first_run_defaults
	DisplayPreferences.first_run_defaults = {dynamic_resolution_fps = 30, render_scale = 75}
	var help := settings._dynamic_resolution_help
	settings._draft.dynamic_resolution_fps = 0
	settings._draft.render_scale = 100
	settings._draft.max_fps = 0
	settings._update_resolution_targets(viewport, "", true, 60.0)
	_check("a recommendation never changes a player's fixed scale", picker.get_item_metadata(low) == 30
		and picker.get_item_text(low) == settings.tr("%d FPS (recommended)") % 30
		and picker.get_item_text(off) == settings.tr("Off (fixed scale)")
		and help.text.contains("100%") and settings._draft.dynamic_resolution_fps == 0)
	_check("Automatic describes its own target and ceiling independently of the draft",
		settings._automatic_graphics_text().contains(settings.tr("Automatic targets %d FPS with a maximum 3D scale of %d%%. Change this in Display.") % [30, 75]))
	settings._draft.max_fps = 20
	settings._update_resolution_targets(viewport, "", true, 60.0)
	_check("a blocked recommendation explains the lowest available target even with Off selected",
		picker.disabled and help.text == picker.get_item_tooltip(low) and help.text.contains("30")
		and not picker.get_item_text(low).contains(settings.tr("%d FPS (recommended)") % 30))
	settings._draft.max_fps = 0
	settings._draft.dynamic_resolution_fps = 30
	settings._draft.render_scale = 75
	settings._update_resolution_targets(viewport, "", true, 60.0)
	_check("flight help shows the target and ceiling without a mouse", help.visible and help.text.contains("75%")
		and help.text.contains("30 FPS") and help.text.contains("60 FPS") and picker.accessibility_description == help.text)
	DisplayPreferences.first_run_defaults = previous
	settings._draft.dynamic_resolution_fps = 60
	settings._draft.render_scale = 75
	settings._draft.max_fps = 30
	settings._update_resolution_targets(viewport, "", true, 120.0)
	_check("a low cap blocks 60 FPS but preserves Off", picker.is_item_disabled(target)
		and not picker.disabled and not picker.is_item_disabled(off) and picker.tooltip_text.contains("60"))
	settings._draft.max_fps = 0
	settings._draft.vsync_mode = "enabled"
	settings._update_resolution_targets(viewport, "", true, 50.0)
	_check("known VSync refresh blocks a higher target", picker.is_item_disabled(target)
		and help.text == picker.get_item_tooltip(target))
	for reason: String in ["no_measured_gain", "trial_timeout", "trial_interrupted"]:
		viewport.set_meta(SettingsScreen.FlightDynamicResolution.Policy.LAST_STATUS_META,
			{target_fps = 60, saved_ceiling = 0.75, source = "rendered_frame_interval", reason = reason})
		settings._update_resolution_targets(viewport, "", true, 59.94)
		var message: String = settings._resolution_result_text(reason)
		_check("suspended controller explains " + reason, not picker.is_item_disabled(target)
			and not message.is_empty() and picker.tooltip_text.contains(message))
		settings._draft.render_scale = 85
		settings._update_resolution_targets(viewport, "", true, 59.94)
		_check("a different ceiling clears " + reason, not picker.tooltip_text.contains(message))
		settings._draft.render_scale = 75
	settings._update_resolution_targets(viewport, "Unsupported", true, 60.0)
	_check("an unsupported saved option can always be disabled", not picker.disabled and not picker.is_item_disabled(off)
		and help.text == "Unsupported")
	viewport.remove_meta(SettingsScreen.FlightDynamicResolution.Policy.LAST_STATUS_META)
	settings._draft = original
	settings._sync_reconstruction_controls()


func _keep_at_display_deadline(viewport: SubViewport) -> void:
	for offset: int in [-1, 0, 1]:
		var store := DisplayPreferences.new(PREFS)
		_check("seed windowed display settings", store.save(DisplayPreferences.DEFAULTS) == OK)
		var settings := PendingPreviewSettings.new(store)
		viewport.add_child(settings)
		settings._master_volume_changed(0.45)
		settings._window_mode_selected(1)
		# Input can arrive before the first process callback after a stall.
		settings.clock_msec = settings._trial_deadline_msec + offset
		settings._keep_button.pressed.emit()
		var saved := DisplayPreferences.load_from(PREFS)
		if offset < 0:
			_check("Keep just before expiry saves both changes", saved.window_mode == "borderless"
				and saved.master_volume == 0.45 and settings._status_state == "saved")
		else:
			_check("Keep at deadline %+d ms restores display without saving audio" % offset,
				saved.window_mode == "windowed" and saved.master_volume == 1.0
				and settings._draft.window_mode == "windowed" and settings._draft.master_volume == 0.45
				and settings._trial_deadline_msec == 0 and settings._status_state == "expired"
				and not settings._keep_button.disabled)
			settings._keep_button.pressed.emit()
			saved = DisplayPreferences.load_from(PREFS)
			_check("a later Keep saves only the retained volume", saved.window_mode == "windowed"
				and saved.master_volume == 0.45)
		settings.queue_free()
		await process_frame


func _display_trial_recovery(store: DisplayPreferences, viewport: SubViewport) -> void:
	var settings := SettingsScreen.new(store, "en")
	viewport.add_child(settings)
	await process_frame
	var saved := store.config.duplicate(true)
	settings._master_volume_changed(0.4)
	settings._opaque_toggled(true)
	settings._window_mode_selected(1)
	var deadline: int = settings._trial_deadline_msec
	store.writable = false
	settings.keep_changes()
	var error_text: String = tr("Could not save settings (error %d).") % ERR_FILE_NO_PERMISSION
	_check("failed display Keep shows its save error", settings._status.text.contains(error_text))
	settings._process(0.0)
	await process_frame
	_check("countdown frames retain save error and safety deadline", settings._status.text.contains(error_text)
		and settings._status.text.contains(tr("Keep the display test within %d seconds.") % settings._trial_remaining_seconds)
		and settings._trial_deadline_msec == deadline)
	settings._scale_selected(2)
	settings._fps_picker.select(2)
	settings._fps_picker.item_selected.emit(2)
	_check("further display tests retain the first safety deadline", settings._trial_deadline_msec == deadline)
	settings._trial_deadline_msec = Time.get_ticks_msec() - 1
	settings._process(0.0)
	_check("expiry restores only declared display keys", settings._draft.window_mode == saved.window_mode
		and settings._draft.max_fps == saved.max_fps and settings._draft.master_volume == 0.4
		and settings._draft.opaque_panels and settings._draft.ui_scale == 1.5
		and not settings._keep_button.disabled and store.config == saved)
	_check("expiry explains restored display and retains the save error", settings._status.text.contains(error_text)
		and settings._status.text.contains(tr("Display settings restored. Your other changes are still unsaved.")))
	store.writable = true
	settings.keep_changes()
	settings._process(0.0)
	_check("retry saves retained drafts and clears stale error", not settings._status.text.contains(error_text)
		and settings._draft == settings._saved and store.config.master_volume == 0.4 and store.config.opaque_panels)
	settings._master_volume_changed(0.2)
	settings._window_mode_selected(1)
	settings._revert()
	_check("explicit Revert still discards the whole draft", settings._draft == settings._saved
		and settings._trial_deadline_msec == 0)
	settings.queue_free()
	await process_frame


func _select_temporal(settings: PendingPreviewSettings) -> void:
	for index in settings._reconstruction_picker.item_count:
		if settings._reconstruction_picker.get_item_metadata(index) == "metalfx_temporal_quality":
			settings._reconstruction_picker.item_selected.emit(index)
			return
	_check("Temporal quality is present in the picker", false)


func _deliver_trial_draw(settings: PendingPreviewSettings, token: int) -> void:
	var callback: Callable = settings._trial_draw_callback
	if callback.is_valid() and RenderingServer.frame_post_draw.is_connected(callback):
		RenderingServer.frame_post_draw.disconnect(callback)
	settings._trial_frame_drawn(token)


func _temporal_preview_recovery(store: DisplayPreferences, viewport: SubViewport) -> void:
	var rid := viewport.get_viewport_rid()
	var policy := {"requested": "metalfx_temporal_quality", "provider": "metalfx_temporal",
		"fallback": false, "scaling_3d_mode": 7, "scale": 2.0 / 3.0}
	var scope := {"rid": rid, "provider": "metalfx_temporal", "mode": 7, "generation": 4}
	var status := {"render_buffers_available": true, "requested_mode": 7, "configured_mode": 7,
		"generation": 4, "provider": "temporal", "allocation": "created", "submission": "enqueued"}
	_check("matching Temporal draw receipt can start confirmation", SettingsScreen._trial_receipt_ready(
		"metalfx_temporal_quality", rid, 7, 2.0 / 3.0, policy, scope, status, {}))
	for invalid: String in ["fallback", "scale", "scope", "generation", "buffers", "mode", "provider", "allocation", "submission", "failure"]:
		var bad_policy := policy.duplicate(true)
		var bad_scope := scope.duplicate(true)
		var bad_status := status.duplicate(true)
		var failure := {}
		match invalid:
			"fallback": bad_policy.fallback = true
			"scale": bad_policy.scale = 0.5
			"scope": bad_scope.rid = RID()
			"generation": bad_status.generation = 3
			"buffers": bad_status.render_buffers_available = false
			"mode": bad_status.configured_mode = 0
			"provider": bad_status.provider = "none"
			"allocation": bad_status.allocation = "factory_failed"
			"submission": bad_status.submission = "not_attempted"
			"failure": failure = {"provider": "metalfx_temporal", "reason": "backend_failed"}
		_check("Temporal confirmation rejects " + invalid, not SettingsScreen._trial_receipt_ready(
			"metalfx_temporal_quality", rid, 7, 2.0 / 3.0, bad_policy, bad_scope, bad_status, failure))

	var settings := PendingPreviewSettings.new(store)
	viewport.add_child(settings)
	await process_frame
	var saved := store.config.duplicate(true)
	settings._volume_changed(0.37)
	settings.presentation_changed.connect(func(_config: Dictionary) -> void:
		settings.clock_msec += settings.apply_delay_msec)
	settings.apply_delay_msec = 298000
	settings._keep_button.grab_focus()
	var first_edit := settings.clock_msec
	_select_temporal(settings)
	var token := settings._trial_draw_token
	_check("cold Temporal apply keeps an unsaved pending preview", settings._trial_waiting_for_draw \
		and settings._trial_first_deadline_msec == first_edit + 15000 \
		and settings._trial_deadline_msec == settings.clock_msec + 15000 \
		and settings._keep_button.disabled and not settings._revert_button.disabled \
		and settings.barrier_token == token and settings._draft.reconstruction == "metalfx_temporal_quality")
	_check("disabled pending Keep returns focus to Revert", viewport.gui_get_focus_owner() == settings._revert_button)
	settings.keep_changes()
	_check("pending preview cannot be kept before a draw", store.config == saved and settings._trial_waiting_for_draw)
	settings.preview_ready = true
	settings._trial_frame_drawn(token)
	_check("a pre-barrier draw cannot start confirmation", settings._trial_waiting_for_draw and settings._keep_button.disabled)
	settings.preview_ready = false
	settings._trial_render_barrier_passed(token)
	_check("post-change barrier arms one draw callback", settings._trial_barrier_seen \
		and RenderingServer.frame_post_draw.is_connected(settings._trial_draw_callback))
	_deliver_trial_draw(settings, token)
	_check("unready renderer stays pending", settings._trial_waiting_for_draw and settings._keep_button.disabled)
	settings.preview_ready = true
	settings.clock_msec += 1000
	_deliver_trial_draw(settings, token)
	_check("ordered ready draw starts a full confirmation interval", not settings._trial_waiting_for_draw \
		and settings._trial_deadline_msec == settings.clock_msec + 15000 and not settings._keep_button.disabled)
	settings.clock_msec = settings._trial_deadline_msec + 1
	settings._process(0.0)
	_check("confirmation expiry restores only display keys", settings._draft.reconstruction == saved.reconstruction \
		and is_equal_approx(settings._draft.menu_volume, 0.37) and store.config == saved)
	settings._trial_frame_drawn(token)
	_check("stale draw cannot restart an expired trial", settings._trial_deadline_msec == 0)

	settings.apply_delay_msec = 0
	settings.preview_ready = false
	_select_temporal(settings)
	settings.clock_msec = settings._trial_deadline_msec - 100
	settings._process(0.0) # the main loop remained responsive near the deadline
	settings.clock_msec = settings._trial_deadline_msec + 1
	settings._process(0.0)
	settings.process_frame_index += 1
	settings._process(0.0)
	await process_frame
	_check("responsive no-draw watchdog restores the display preview", not settings._trial_waiting_for_draw \
		and settings._draft.reconstruction == saved.reconstruction and is_equal_approx(settings._draft.menu_volume, 0.37))

	_select_temporal(settings)
	token = settings._trial_draw_token
	settings.clock_msec = settings._trial_deadline_msec + 1
	settings._process(0.0) # observe expiry after a simulated main-loop block
	settings._trial_render_barrier_passed(token)
	var renewed: int = settings._trial_deadline_msec
	settings._expire_waiting_trial(token)
	_check("late ordered barrier gets one bounded draw opportunity", settings._trial_waiting_for_draw \
		and renewed == settings.clock_msec + 15000 and not settings._trial_main_stall_observed)
	settings._trial_render_barrier_passed(token)
	_check("duplicate barrier cannot extend the watchdog", settings._trial_deadline_msec == renewed)
	settings.preview_ready = true
	_deliver_trial_draw(settings, token)
	settings._revert()

	_select_temporal(settings)
	token = settings._trial_draw_token
	settings.clock_msec = settings._trial_deadline_msec - 100
	settings._process(0.0)
	settings.clock_msec = settings._trial_deadline_msec + 1
	settings._process(0.0)
	settings._trial_render_barrier_passed(token)
	_check("a responsive late barrier cannot extend the no-draw watchdog", not settings._trial_waiting_for_draw \
		and settings._draft.reconstruction == saved.reconstruction)

	_select_temporal(settings)
	token = settings._trial_draw_token
	settings._trial_render_barrier_passed(token)
	settings.clock_msec = settings._trial_deadline_msec - 100
	settings._process(0.0)
	settings.clock_msec = settings._trial_deadline_msec + 1
	settings.preview_ready = true
	_deliver_trial_draw(settings, token)
	_check("a responsive late draw cannot extend the no-draw watchdog", not settings._trial_waiting_for_draw \
		and settings._draft.reconstruction == saved.reconstruction)

	_select_temporal(settings)
	token = settings._trial_draw_token
	settings._trial_render_barrier_passed(token)
	settings.clock_msec = settings._trial_deadline_msec - 100
	settings._process(0.0)
	settings.clock_msec = settings._trial_deadline_msec - 50
	settings.preview_delay_msec = 100
	_deliver_trial_draw(settings, token)
	settings.preview_delay_msec = 0
	_check("receipt crossing a responsive deadline still rolls back", not settings._trial_waiting_for_draw \
		and settings._draft.reconstruction == saved.reconstruction)

	_select_temporal(settings)
	token = settings._trial_draw_token
	settings._trial_render_barrier_passed(token)
	settings.clock_msec = settings._trial_deadline_msec + 1
	settings._process(0.0) # first main-loop turn after a blocked render sync
	settings.process_frame_index += 1
	settings.preview_ready = true
	call_deferred("_deliver_trial_draw", settings, token) # draw receipt already queued
	settings._process(0.0) # expiry queues behind that receipt
	await process_frame
	_check("completed draw wins after the blocked render turn", not settings._trial_waiting_for_draw \
		and settings._draft.reconstruction == "metalfx_temporal_quality" \
		and settings._trial_deadline_msec == settings.clock_msec + 15000)
	settings._revert()

	_select_temporal(settings)
	token = settings._trial_draw_token
	var first_deadline: int = settings._trial_first_deadline_msec
	settings._window_mode_selected(1)
	_check("mixed window edit retains the first deadline", not settings._trial_waiting_for_draw \
		and settings._trial_deadline_msec == first_deadline)
	settings._trial_render_barrier_passed(token)
	_check("stale barrier cannot extend a mixed trial", settings._trial_deadline_msec == first_deadline)
	settings._revert()
	settings._fps_picker.item_selected.emit(2)
	first_deadline = settings._trial_deadline_msec
	_select_temporal(settings)
	_check("existing graphics trial keeps its deadline", not settings._trial_waiting_for_draw \
		and settings._trial_deadline_msec == first_deadline)
	settings._revert()
	_select_temporal(settings)
	token = settings._trial_draw_token
	settings.close()
	settings._trial_frame_drawn(token)
	_check("Close cancels pending and stale callbacks", not settings._trial_waiting_for_draw \
		and settings._trial_deadline_msec == 0 and settings._draft == settings._saved)
	settings.queue_free()
	var disposed := SettingsScreen.new(store, "en")
	viewport.add_child(disposed)
	disposed._queue_trial_render_barrier(1)
	disposed.free() # deferred continuation must tolerate a freed target
	await process_frame
	await process_frame


func _write(contents: String) -> void:
	var file := FileAccess.open(PREFS, FileAccess.WRITE)
	file.store_string(contents)
	file.close()


func _clean() -> void:
	for candidate in [PREFS, PREFS + ".bad"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))


func _tap_key(viewport: Viewport, code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		viewport.push_input(event)
	await process_frame
	await process_frame


func _tap_joy(viewport: Viewport, button: JoyButton, device: int) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = device
		event.button_index = button
		event.pressed = pressed
		viewport.push_input(event)
	await process_frame
	await process_frame
	await process_frame


func _capture_presentation(config: Dictionary) -> void:
	_presentations.append(config.duplicate(true))


func _capture_language(language: String) -> void:
	_languages.append(language)


func _capture_route(route: String, _from: Control) -> void:
	_routes.append(route)


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])
