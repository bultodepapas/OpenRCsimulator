# UI-24: application settings with reversible display previews. The root applies presentation_changed through
# its shared scale/theme helpers; language is handed to the existing player-preferences owner immediately.
extends CanvasLayer

const Screen := preload("res://ui/screen.gd")
const TelemetryScreen := preload("res://ui/telemetry_screen.gd")
const UiInput := preload("res://ui/ui_input.gd")
const Widgets := preload("res://ui/widgets.gd")
const ScreenTheme := preload("res://ui/ui_theme.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const Preferences := preload("res://app_state/preferences.gd")
const AutoCalibration := preload("res://render/auto_calibration.gd")
const CameraSettings := preload("res://render/camera/camera_settings.gd")
const PilotCamera := preload("res://render/pilot_camera.gd")
## CAM-06b/28 pilot-view aid combinations offered by one picker.
const CAMERA_AIDS: Array[String] = ["off", "horizon", "overhead", "both"]
## Settings pages, in tab order. CAM-17 added Camera.
const CATEGORIES: Array[String] = ["Display", "Interface", "Sound", "Graphics", "Camera", "Lighting"]
const LensSettings := preload("res://render/lens/lens_settings.gd")
## LENS-01 rows at the end of the Lighting page: node name, preference key, choices, caption. "Glasses in pilot
## view" (lens_glasses) stays a display.cfg / --lens-glasses preference: the page has no room for a seventh row at 1080p.
const LENS_ROWS := [
	["LensEffects", "lens_effects", LensSettings.QUALITIES, "Lens effects"],
	["ImpactEffects", "impact_effects", LensSettings.IMPACT_STYLES, "Impact effects"],
	["ImpactColor", "impact_colour", LensSettings.IMPACT_COLOURS, "Impact color"],
	["LensRain", "lens_rain", LensSettings.SWITCHES, "Rain on the lens"],
	["LensGrime", "lens_grime", LensSettings.SWITCHES, "Lens grime and damage"],
	["LensClearCentre", "lens_clear_centre", LensSettings.SWITCHES, "Keep the screen center clear"],
]
const SceneLightPolicy := preload("res://render/lighting/scene_light_policy.gd")
const HighGraphics := preload("res://render/high_graphics_profile.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const FlightDynamicResolution := preload("res://render/flight_dynamic_resolution.gd")
const FlightCompatibilityResolution := preload("res://render/flight_compatibility_resolution.gd")
const NvidiaReflex := preload("res://render/nvidia_reflex.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const AutoGraphicsReport := preload("res://render/auto_graphics_report.gd")
const RcTrackOption := preload("res://scenery/rc_track_option.gd")
const RC_TRACK_TOOLTIP := "The RC car dirt circuit north of the runway, with its jumps, banked turns and barriers. It is physical: wheels roll over its relief and the airframe can hit it. Automatic turns it on regardless of graphics settings or hardware. Applies at the next flight."
const ShadowSettings := preload("res://render/shadow_settings.gd")
const SHADOW_CORE_INFO := "Experimental. Low favors speed. Medium adds companions. High and Ultra add nearby grass. Select Sun for aircraft self-shadowing."
const NATIVE_SHADOW_LIMITATION := "Native shadow coverage is experimental; some objects do not cast shadows."
## SA-01: Projected suppresses native maps, so it cannot give aircraft self-shadowing.
const PROJECTED_SHADOW_LIMITATION := "Projected shadows are ground cues only: aircraft do not shade themselves, and roofs and other raised surfaces do not receive them."
## VQ-RT-F4: the experimental ray-traced aircraft shadow (docs/plans/optional-ray-tracing.md §4.6).
const RayTracingSettings := preload("res://render/ray_tracing/settings.gd")
const PROFILE_CONFLICT := "Settings changed in another session. Restart the simulator and reapply your changes."
const RayTracingSession := preload("res://render/ray_tracing/flight_session.gd")
const RayTracingAdmission := preload("res://render/ray_tracing/admission.gd")
const RAY_TRACING_TOOLTIP := "Experimental. On graphics cards that support ray tracing, Aircraft shadows mode traces the aircraft's sun shadow. Full also traces the field, vegetation, night lights, ambient shading and reflections, but it needs the ray-tracing build and otherwise traces only the aircraft shadow. Automatic graphics never turns it on. Changes apply at the next flight. With the ray-tracing build, Full shows shadows and reflections on the aircraft, workbench and tools when you return to the main menu."
const RAY_TRACING_QUALITY_TOOLTIP := "Higher quality traces more rays for smoother shadow edges and uses more GPU time."
const RAY_TRACING_UNTESTED := "This graphics card has not been tested with ray tracing; it may not work."

signal closed
signal presentation_changed(config: Dictionary)
signal presentation_committed
signal presentation_reverted
signal calibration_reset(config: Dictionary)
signal language_changed(language: String)
signal touch_mode_changed(mode: int)
signal route_requested(route: String, from: Control)
signal sound_preview_requested
signal feedback_requested(cue: StringName)
signal graphics_restart_requested(profile: String)
## DT-UPD-04a: the Updates rows on the Interface page; saved at once by AppRoot, like the language. `channel`
## "" keeps following the running build until the player picks a channel.
signal update_preferences_changed(check_automatically: bool, channel: String)
signal update_check_requested
## TELEM-03: the telemetry switch on the Interface page (a deliberate, telemetry-specific choice); AppRoot owns it.
signal telemetry_choice_changed(enabled: bool)
## "notice" or "preview": AppRoot opens the telemetry notice or the exact pending data.
signal telemetry_info_requested(kind: String)

const DISPLAY_TEST_SECONDS := 15
const Languages := preload("res://i18n/languages.gd")
const UpdateCheck := preload("res://app_state/update_check.gd")
const InterfaceFont := preload("res://i18n/fonts.gd")
const SCALE_CHOICES: Array[int] = [100, 125, 150, 175, 200]
const DISPLAY_TRIAL_KEYS: Array[String] = ["window_mode", "window_resolution", "max_fps", "vsync_mode", "msaa_3d",
	"reconstruction", "render_scale", "dynamic_resolution_fps", "fsr2_sharpness", "nvidia_reflex"]

var display_preferences: DisplayPreferences
var window_close_managed := false # AppRoot owns save/recovery decisions before closing this route.
var _surface: Control
var _saved: Dictionary
var _draft: Dictionary
var _calibration_reset_pending := false
var _calibration_reset_display_committed := false
var _language := "en"
var _trial_deadline_msec := 0
var _trial_baseline: Dictionary = {}
var _trial_remaining_seconds := 0
var _trial_first_deadline_msec := 0
var _trial_waiting_for_draw := false
var _trial_barrier_seen := false
var _trial_draw_token := 0
var _trial_draw_callback := Callable()
var _trial_expiry_queued := false
var _trial_expired_process_frame := -1
var _trial_last_process_msec := -1
var _trial_main_stall_observed := false
var _trial_viewport_id := 0
var _trial_viewport_rid := RID()
var _trial_reconstruction := ""
var _trial_viewport_mode := -1
var _trial_viewport_scale := 0.0
var _save_error: int = OK
var _status_state := "instructions"
var _status_value := 0
var _layout_panel: PanelContainer
var _layout_center: CenterContainer
var _layout_shell: VBoxContainer
var _scroll: ScrollContainer
var _destinations: BoxContainer
var _close_button: Button
var _rows: Array[BoxContainer] = []
var _localized_controls: Array[Dictionary] = []
var _localized_tooltips: Array[Dictionary] = []
var _window_picker: OptionButton
var _resolution_picker: OptionButton
var _fps_picker: OptionButton
var _vsync_picker: OptionButton
var _msaa_picker: OptionButton
## GFX-IGPU-01: 3D render scale for Native reconstruction; available in every renderer.
var _render_scale_picker: OptionButton
var _dynamic_resolution_picker: OptionButton
var _dynamic_resolution_caption: Label
var _dynamic_resolution_help: Label
var _reconstruction_picker: OptionButton
var _reflex_picker: OptionButton
var _reflex_poll_seconds := 0.0
var _reconstruction_failure_key := ""
var _fsr2_sharpness_slider: HSlider
var _fsr2_sharpness_value: Label
var _fsr2_sharpness_dragging := false
var _scene_lights_picker: OptionButton
var _scene_lights_caption: Label
var _scene_detail_picker: OptionButton
var _aircraft_detail_picker: OptionButton
var _daylight_picker: OptionButton
var _skin_quality_picker: OptionButton
var _flag_animation_picker: OptionButton
## LENS-01: one OptionButton per lens preference, by DisplayPreferences key.
var _lens_pickers: Dictionary = {}
var _mountain_rainbow_toggle: CheckButton
var _interactive_grass_picker: OptionButton
var _morning_mist_picker: OptionButton
var _night_vision_picker: OptionButton
var _parked_enabled_toggle: CheckButton
var _parked_detail_picker: OptionButton
var _balloon_model_picker: OptionButton
var _birds_picker: OptionButton
var _runway_meadow_picker: OptionButton
var _tree_detail_picker: OptionButton
var _ground_detail_picker: OptionButton
var _vehicle_dirt_picker: OptionButton
var _rc_track_picker: OptionButton
var _shadow_group_button: Button
var _shadow_group: VBoxContainer
var _shadow_quality_picker: OptionButton
var _shadow_technique_picker: OptionButton
var _shadow_cue_picker: OptionButton
var _shadow_distance_picker: OptionButton
var _shadow_softness_picker: OptionButton
var _shadow_cloud_picker: OptionButton
var _shadow_info: Label
var _ray_tracing_picker: OptionButton
var _ray_tracing_quality_picker: OptionButton
var _ray_tracing_info: Label
var _ray_tracing_outcome := {}
var _ray_tracing_watch_latch := false
var _ray_tracing_blocked := false
var _lighting_quality_picker: OptionButton
var _lighting_vfx_toggle: CheckButton
var _lighting_flashes_toggle: CheckButton
var _camera_view_picker: OptionButton
var _camera_fov_picker: OptionButton
var _camera_chase_picker: OptionButton
var _camera_sensitivity_picker: OptionButton
var _camera_zoom_picker: OptionButton
var _camera_aids_picker: OptionButton
var _camera_magnifier_picker: OptionButton
var _sun_afterimage_toggle: CheckButton
var _camera_invert_toggle: CheckButton
var _graphics_info: Label
## UI-40f: the one-line graphics summary shown on the page; the full diagnostic text lives under Details.
var _graphics_summary: Label
## UI-40e: the focused option's explanation (its tooltip), shown in the status line for keyboard and gamepad users.
var _focus_description := ""
var _graphics_restart_button: Button
var _scale_picker: OptionButton
var _opaque_toggle: CheckButton
var _motion_toggle: CheckButton
var _home_camera_picker: OptionButton
var _advanced_glass_toggle: CheckButton
var _language_picker: OptionButton
var _category_buttons: Array[Button] = []
var _categories: GridContainer
var _category_picker: OptionButton
var _pages: Array[VBoxContainer] = []
var _volume_slider: HSlider
var _volume_value: Label
var _master_slider: HSlider
var _master_value: Label
var _test_sound_button: Button
var ray_tracing_activity := "fixed_wing"
var ray_tracing_flight_shell := false
var _latch_recovery_failed := false
var _status_scroll: ScrollContainer
var _status: Label
var _language_status: Label
var _language_retry: Button
var _language_save_error: int = OK
var _language_save_protected := false
var _gpu_review_button: Button
var _gpu_review_preview := false
var _gpu_review_undo := false
var _keep_button: Button
var _revert_button: Button
var _update_auto_toggle: CheckButton
var _update_channel_picker: OptionButton
var _update_check_button: Button
var _update_status: Label
var _update_notice: Label
var _touch_mode: OptionButton
## AppRoot's _update_settings_state(): { check_automatically, channel, status, cooldown, save_error }.
var _update_state := {}
var _telemetry_toggle: CheckButton
var _telemetry_disclosure: Label
var _telemetry_status: Label
var _telemetry_preview_button: Button
var _telemetry_notice_button: Button
## AppRoot's _telemetry_settings_state(): { state, reason, save_error, sent }.
var _telemetry_state := {"state": "unavailable", "reason": "build"}


func _init(store: DisplayPreferences = null, initial_language: String = "en") -> void:
	name = "Settings"
	process_mode = Node.PROCESS_MODE_ALWAYS # the 15-second display test uses wall time, even over a paused flight
	display_preferences = store if store != null else DisplayPreferences.new()
	_saved = display_preferences.config.duplicate(true)
	_draft = _saved.duplicate(true)
	_language = initial_language if Languages.NAMES.has(initial_language) else "en"
	_build()


func _process(delta: float) -> void:
	if _trial_waiting_for_draw:
		var now := _trial_now_msec()
		if _trial_last_process_msec >= 0 and now - _trial_last_process_msec >= DISPLAY_TEST_SECONDS * 1000:
			_trial_main_stall_observed = true
		_trial_last_process_msec = now
	if _trial_waiting_for_draw and _trial_deadline_msec > 0 and _trial_now_msec() >= _trial_deadline_msec:
		# Give an already submitted draw one process/render turn to finish. Its
		# queued receipt runs before the deferred rollback after a blocked sync.
		if _trial_expired_process_frame < 0:
			_trial_expired_process_frame = _trial_process_frame()
		elif _trial_process_frame() > _trial_expired_process_frame and not _trial_expiry_queued:
			_trial_expiry_queued = true
			call_deferred("_expire_waiting_trial", _trial_draw_token)
		return
	# The native SDK accepts mode changes at a later frame boundary and can
	# withdraw support during a session. Refresh the visible receipt in place.
	_reflex_poll_seconds += delta
	if _reflex_poll_seconds >= 0.5:
		_reflex_poll_seconds = 0.0
		if _current_reconstruction_failure_key() != _reconstruction_failure_key:
			_sync_reconstruction_controls()
		_refresh_graphics_info()
		# Another session may claim or release its marker without changing our flight history.
		if _ray_tracing_info != null and _ray_tracing_info.is_visible_in_tree() \
				and (_ray_tracing_outcome != RayTracingSession.menu_result() \
				or (_ray_tracing_watch_latch and _ray_tracing_blocked != RayTracingSession.preview_latch_open())):
			_refresh_ray_tracing_info()
	if _trial_deadline_msec <= 0:
		return
	var remaining_msec: int = _trial_deadline_msec - _trial_now_msec()
	if remaining_msec <= 0:
		_expire_display_trial()
		return
	_trial_remaining_seconds = int(ceil(float(remaining_msec) / 1000.0))
	_refresh_status_text()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not window_close_managed:
		close()
	elif what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_translated_text()
	elif what == NOTIFICATION_EXIT_TREE:
		_cancel_trial_draw_wait()


func _ready() -> void:
	_surface.resized.connect(_update_layout)
	get_viewport().gui_focus_changed.connect(_on_focus_changed) # UI-40e; disconnected when Settings is freed
	_update_layout()
	_refresh_shadow_info()
	# UI-35a (UI-30 AL-4): start on the first category, so a pad or keyboard moves straight into the settings.
	(_category_picker if _category_picker.visible else _category_buttons[0]).grab_focus.call_deferred()


func _build() -> void:
	_surface = Screen.mount(self)
	_surface.close_requested.connect(close)
	_surface.dismiss_option_popup_first = true
	_surface.dim(0.58)
	_layout_center = _surface.center(24.0)
	_layout_panel = PanelContainer.new()
	_layout_panel.theme_type_variation = "SettingsPanel"
	_layout_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_layout_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_layout_center.add_child(_layout_panel)
	_layout_shell = VBoxContainer.new()
	_layout_shell.add_theme_constant_override("separation", 12)
	_layout_panel.add_child(_layout_shell)
	var heading := HBoxContainer.new()
	var title := _label("Settings", "SettingsTitle")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_close_button = _button("Close", "QuietButton", "Close")
	_close_button.pressed.connect(close)
	heading.add_child(_close_button)
	_layout_shell.add_child(heading)
	var categories := GridContainer.new()
	_categories = categories
	categories.columns = 4
	categories.add_theme_constant_override("h_separation", 8)
	categories.add_theme_constant_override("v_separation", 8)
	var category_group := ButtonGroup.new()
	for caption: String in CATEGORIES:
		var tab := _button(caption, "HomeTab", caption + "Category")
		tab.toggle_mode = true
		tab.button_group = category_group
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_show_category.bind(_category_buttons.size()))
		_category_buttons.append(tab)
		categories.add_child(tab)
	_layout_shell.add_child(categories)
	_category_picker = OptionButton.new()
	_category_picker.name = "SettingsCategory"
	for caption: String in CATEGORIES:
		_category_picker.add_item(tr(caption))
	_category_picker.item_selected.connect(_show_category)
	_category_picker.hide()
	_layout_shell.add_child(_category_picker)
	_scroll = ScrollContainer.new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Let directional focus enter the page. The scroll container can follow it without taking it.
	_scroll.focus_mode = Control.FOCUS_NONE
	_layout_shell.add_child(_scroll)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	_scroll.add_child(page)
	for index: int in CATEGORIES.size():
		var category := VBoxContainer.new()
		category.name = "Category%d" % index
		category.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		category.add_theme_constant_override("separation", 16)
		page.add_child(category)
		_pages.append(category)
	var display_page := _pages[0]
	var interface_page := _pages[1]
	interface_page.add_theme_constant_override("separation", 8)
	var sound_page := _pages[2]
	var graphics_page := _pages[3]
	graphics_page.add_theme_constant_override("separation", 6)
	var camera_page := _pages[4]
	var lighting_page := _pages[5]

	_window_picker = OptionButton.new()
	_window_picker.name = "WindowMode"
	_window_picker.add_item(tr("Windowed"))
	_window_picker.set_item_metadata(0, "windowed")
	_window_picker.add_item(tr("Borderless fullscreen"))
	_window_picker.set_item_metadata(1, "borderless")
	_window_picker.item_selected.connect(_window_mode_selected)
	_add_row(display_page, "Window mode", _window_picker)

	_resolution_picker = _choice_picker("WindowResolution", "window_resolution", DisplayPreferences.WINDOW_RESOLUTIONS)
	_add_row(display_page, "Window resolution", _resolution_picker)
	# GFX-IGPU-01: beside the window size it scales; the Graphics page has no height left at 1080p.
	_render_scale_picker = _choice_picker("RenderScale", "render_scale", DisplayPreferences.RENDER_SCALES)
	_add_row(display_page, "3D render scale", _render_scale_picker)
	_dynamic_resolution_picker = _choice_picker("DynamicResolution", "dynamic_resolution_fps",
		DisplayPreferences.DYNAMIC_RESOLUTION_FPS_VALUES)
	_dynamic_resolution_caption = _add_row(display_page, "Dynamic resolution", _dynamic_resolution_picker)
	_dynamic_resolution_help = _label("", "SecondaryLabel", true)
	_dynamic_resolution_help.name = "DynamicResolutionHelp"
	display_page.add_child(_dynamic_resolution_help)

	_scale_picker = OptionButton.new()
	_scale_picker.name = "UiScale"
	for percent: int in SCALE_CHOICES:
		_scale_picker.add_item("%d%%" % percent)
		_scale_picker.set_item_metadata(_scale_picker.item_count - 1, float(percent) / 100.0)
	_scale_picker.item_selected.connect(_scale_selected)
	_add_row(display_page, "Text size", _scale_picker)
	# RC-TRACK: the RC car circuit and its physics change from the next airplane flight. Its own row lives here:
	# the Graphics page has no height left at 1080p (a shared row wraps the Scene detail label).
	_rc_track_picker = OptionButton.new()
	_rc_track_picker.name = "RcTrack"
	for level: String in DisplayPreferences.RC_TRACK_LEVELS:
		_rc_track_picker.add_item(_choice_caption("rc_track", level))
		_rc_track_picker.set_item_metadata(_rc_track_picker.item_count - 1, level)
	_rc_track_picker.item_selected.connect(_rc_track_selected)
	_add_row(display_page, "RC circuit", _rc_track_picker)
	_refresh_rc_track_captions()
	display_page.add_child(_label("Display and graphics changes have a 15-second safety timer.", "SecondaryLabel", true))

	display_page.add_child(_label("Window sizes fit the available desktop. Fullscreen uses the desktop resolution.", "SecondaryLabel", true))

	_fps_picker = _choice_picker("MaxFps", "max_fps", DisplayPreferences.MAX_FPS_VALUES)
	_add_row(graphics_page, "Frame rate limit", _fps_picker)
	_vsync_picker = _choice_picker("VSync", "vsync_mode", DisplayPreferences.VSYNC_MODES)
	_add_row(graphics_page, "Vertical synchronization", _vsync_picker)
	_reconstruction_picker = _choice_picker("Reconstruction", "reconstruction", DisplayPreferences.RECONSTRUCTION_MODES)
	# Long unavailable provider names belong in the popup, not the width budget
	# for every row on the 1080p Graphics page.
	_reconstruction_picker.fit_to_longest_item = false
	_reconstruction_picker.clip_text = true
	_add_row(graphics_page, "3D reconstruction", _reconstruction_picker)
	_reflex_picker = _choice_picker("NvidiaReflex", "nvidia_reflex", DisplayPreferences.NVIDIA_REFLEX_MODES)
	_add_row(graphics_page, "NVIDIA Reflex", _reflex_picker)
	var sharpness_control := _volume_control("Fsr2SharpnessControl", "Fsr2Sharpness", "Fsr2SharpnessValue", _fsr2_sharpness_changed)
	_fsr2_sharpness_slider = sharpness_control.get_node("Fsr2Sharpness")
	_fsr2_sharpness_value = sharpness_control.get_node("Fsr2SharpnessValue")
	_fsr2_sharpness_slider.drag_started.connect(func() -> void: _fsr2_sharpness_dragging = true)
	_fsr2_sharpness_slider.drag_ended.connect(_fsr2_sharpness_drag_ended)
	_add_row(graphics_page, "FSR sharpness", sharpness_control)
	_msaa_picker = _choice_picker("Msaa3D", "msaa_3d", DisplayPreferences.MSAA_3D_VALUES)
	_add_row(graphics_page, "Antialiasing (MSAA)", _msaa_picker)
	_msaa_picker.tooltip_text = tr("Higher antialiasing smooths edges at a higher GPU cost. VSync reduces tearing; a frame limit can save power. Test what feels smooth on your display.")
	# VQ-06b: no display trial; it cannot blank the screen. Trees and props change from the next flight.
	_scene_detail_picker = OptionButton.new()
	_scene_detail_picker.name = "SceneDetail"
	for level: String in DisplayPreferences.SCENE_DETAILS:
		_scene_detail_picker.add_item(_choice_caption("scene_detail", level))
		_scene_detail_picker.set_item_metadata(_scene_detail_picker.item_count - 1, level)
	_scene_detail_picker.item_selected.connect(_scene_detail_selected)
	_add_row(graphics_page, "Scene detail", _scene_detail_picker)
	_refresh_scene_detail_tooltip()
	_scene_lights_picker = _camera_picker("SceneLights", "scene_lights", DisplayPreferences.SCENE_LIGHT_LEVELS)
	_add_row(graphics_page, "Scene lights", _scene_lights_picker)
	_scene_lights_caption = _scene_lights_picker.get_parent().get_child(0) as Label
	_aircraft_detail_picker = _camera_picker("AircraftDetail", "aircraft_detail", DisplayPreferences.AIRCRAFT_DETAILS)
	_add_row(graphics_page, "Aircraft detail", _aircraft_detail_picker)
	_set_localized_tooltip(_aircraft_detail_picker, "Controls visual detail for supported aircraft and crash effects. Low uses fewer resources; Full keeps finer detail.")
	# L15c-F07: presentation only; changes preview without a display safety trial.
	_flag_animation_picker = OptionButton.new()
	_flag_animation_picker.name = "FlagAnimation"
	for mode: String in DisplayPreferences.FLAG_ANIMATIONS:
		_flag_animation_picker.add_item(_choice_caption("flag_animation", mode))
		_flag_animation_picker.set_item_metadata(_flag_animation_picker.item_count - 1, mode)
	_flag_animation_picker.item_selected.connect(_flag_animation_selected)
	_add_row(graphics_page, "Flag animation", _flag_animation_picker)
	_set_localized_tooltip(_flag_animation_picker, "Automatic follows Scene detail. Changes apply immediately.")
	# SC-BIRD (birds-sky-life plan D2): presentation only and live; birds fly away or arrive instead of popping.
	_birds_picker = OptionButton.new()
	_birds_picker.name = "Birds"
	for level: String in DisplayPreferences.BIRD_LEVELS:
		_birds_picker.add_item(_choice_caption("birds", level))
		_birds_picker.set_item_metadata(_birds_picker.item_count - 1, level)
	_birds_picker.item_selected.connect(_birds_selected)
	_add_row(graphics_page, "Birds", _birds_picker)
	_set_localized_tooltip(_birds_picker, "Vultures and storks in thermals, kites, swallows and evening swifts, by time of day and weather. Changes apply at once: birds fly away or arrive. Normal follows Scene detail; Many keeps full flocks at every level.")
	# L11a-R3: presentation only; hiding is live, turning it on builds the meadow at the next field load.
	_runway_meadow_picker = OptionButton.new()
	_runway_meadow_picker.name = "RunwayMeadow"
	for level: String in DisplayPreferences.RUNWAY_MEADOW_LEVELS:
		_runway_meadow_picker.add_item(_choice_caption("runway_meadow", level))
		_runway_meadow_picker.set_item_metadata(_runway_meadow_picker.item_count - 1, level)
	_runway_meadow_picker.item_selected.connect(_runway_meadow_selected)
	# Shares the Birds row: a separate row would overflow the Graphics page at 1080p.
	var birds_row := _birds_picker.get_parent() as BoxContainer
	var meadow_label := _label("Meadow", "")
	meadow_label.name = "RunwayMeadowLabel"
	meadow_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_runway_meadow_picker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_runway_meadow_picker.focus_entered.connect(func() -> void: _reveal_focused_control.call_deferred())
	birds_row.add_child(meadow_label)
	birds_row.add_child(_runway_meadow_picker)
	_set_localized_tooltip(_runway_meadow_picker, "Clumps of grass, clover and wildflowers along both runway sides. Off saves GPU work on slower computers. Turning it off applies at once; turning it on applies at the next flight. Density follows Scene detail.")
	# The collapsed toggle shares the actions row to preserve the 1080p height budget.
	_shadow_group_button = _button("Details", "QuietButton", "ShadowGroupToggle")
	_shadow_group_button.toggle_mode = true
	_shadow_group_button.toggled.connect(func(expanded: bool) -> void:
		_shadow_group.visible = expanded
		_refresh_shadow_group_button()
		# Move once, while the toggle owns focus. Deferred layout passes only reveal the current owner.
		if _shadow_group_button.has_focus():
			if expanded:
				_grab_settings_focus(_reflex_picker)
			_reveal_after_status_change())
	_shadow_group = VBoxContainer.new()
	_shadow_group.name = "ShadowGroup"
	_shadow_group.add_theme_constant_override("separation", 10)
	_shadow_group.hide()
	_refresh_shadow_group_button()
	_daylight_picker = _camera_picker("Daylight", "daylight", DisplayPreferences.DAYLIGHT_MODES)
	_add_row(_shadow_group, "Photographic daylight", _daylight_picker)
	_set_localized_tooltip(_daylight_picker, "Requires High graphics and a restart. Bounce adds local indirect light at extra GPU cost.")
	_skin_quality_picker = _camera_picker("SkinQuality", "skin_quality", DisplayPreferences.SKIN_QUALITIES)
	_add_row(_shadow_group, "Skin quality", _skin_quality_picker)
	_set_localized_tooltip(_skin_quality_picker, "Controls vehicle paint textures and surface detail. Changes apply to previews and your next session.")
	_tree_detail_picker = _camera_picker("TreeDetail", "tree_detail", DisplayPreferences.TREE_DETAILS)
	_add_row(_shadow_group, "Tree detail", _tree_detail_picker)
	_set_localized_tooltip(_tree_detail_picker, "Tree rendering only. The field and its physical obstacles stay the same.")
	_ground_detail_picker = _camera_picker("GroundDetail", "ground_detail", DisplayPreferences.GROUND_DETAILS)
	_add_row(_shadow_group, "Ground detail", _ground_detail_picker)
	_set_localized_tooltip(_ground_detail_picker, "Simple reduces grass shading. Ultra adds mowing patterns and Club foothills. Set Tree detail to Full for Club field hedges.")
	_vehicle_dirt_picker = _camera_picker("VehicleDirt", "vehicle_dirt", DisplayPreferences.VEHICLE_DIRT_LEVELS)
	_add_row(_shadow_group, "Vehicle dirt and tracks", _vehicle_dirt_picker)
	_set_localized_tooltip(_vehicle_dirt_picker, "Adjust dirt, tire tracks and splashes on RC cars. This does not affect handling.")
	_interactive_grass_picker = _camera_picker("InteractiveGrass", "interactive_grass", DisplayPreferences.GRASS_LEVELS)
	_set_localized_tooltip(_interactive_grass_picker,
		"Experimental for high-end PCs. Wheels and rotor wash bend the grass near the ground at Club. Requires Ultra ground, Forward+ and a supported vehicle.")
	_add_row(_shadow_group, "3D runway grass (experimental)", _interactive_grass_picker)
	_mountain_rainbow_toggle = _camera_toggle("MountainRainbow", "mountain_rainbow",
		"Allow occasional rainbows over the Club ridges on your next flight. Try Northern winter noon with a clear sky.")
	_add_row(_shadow_group, "Mountain rainbow", _mountain_rainbow_toggle)
	_morning_mist_picker = _camera_picker("MorningMist", "morning_mist", DisplayPreferences.MORNING_MIST_LEVELS)
	_add_row(_shadow_group, "Morning mist", _morning_mist_picker)
	_set_localized_tooltip(_morning_mist_picker, "Low mist around the field near sunrise. An aircraft at flying distance stays clear. Changes apply at once.")
	_night_vision_picker = _camera_picker("NightVision", "night_vision", DisplayPreferences.NIGHT_VISION_LEVELS)
	_add_row(_shadow_group, "Night vision", _night_vision_picker)
	_set_localized_tooltip(_night_vision_picker, "At night, colours fade where only the moon or stars give light. Lamps and what they light keep their colour. On Windows and Linux this needs High graphics. Changes apply at once.")
	_parked_enabled_toggle = _camera_toggle("ParkedAircraft", "parked_enabled",
		"Include parked models and pit equipment as obstacles in the next Club session.")
	_add_row(_shadow_group, "Parked aircraft", _parked_enabled_toggle)
	_parked_detail_picker = _camera_picker("ParkedDetail", "parked_detail", DisplayPreferences.PARKED_DETAILS)
	_add_row(_shadow_group, "Club pit detail", _parked_detail_picker)
	_set_localized_tooltip(_parked_detail_picker, "Automatic follows Scene detail. Applies when the Club field loads.")
	_balloon_model_picker = _camera_picker("BalloonModel", "balloon_model", DisplayPreferences.BALLOON_MODELS)
	_add_row(_shadow_group, "Hot air balloon", _balloon_model_picker)
	_set_localized_tooltip(_balloon_model_picker, "At the Club, turn off the RC car circuit and fly an airplane in calm air or a steady horizontal wind up to 5 m/s. Automatic turns the balloon off at Low, uses Lightweight at Medium and Detailed 3D at High and Extreme. The balloon requires native flight physics.")
	_shadow_quality_picker = _shadow_picker("ShadowQuality", "shadow_quality", ShadowSettings.QUALITY)
	_add_row(_shadow_group, "Shadow quality", _shadow_quality_picker)
	_set_localized_tooltip(_shadow_quality_picker, "Higher shadow quality can increase GPU cost.")
	_shadow_technique_picker = _shadow_picker("ShadowTechnique", "shadow_technique", ShadowSettings.TECHNIQUES)
	_add_row(_shadow_group, "Shadow technique", _shadow_technique_picker)
	_set_localized_tooltip(_shadow_technique_picker, "Automatic keeps the current mix of native and projected shadows. Native hides projected field shadows and the aircraft cue.")
	_refresh_shadow_technique_tooltip()
	_shadow_cue_picker = _shadow_picker("ShadowAircraftCue", "shadow_aircraft_cue", ShadowSettings.AIRCRAFT_CUES)
	_add_row(_shadow_group, "Aircraft shadow cue", _shadow_cue_picker)
	_set_localized_tooltip(_shadow_cue_picker, "The projected cue helps show the aircraft's height. Native shadows do not use this cue.")
	_shadow_distance_picker = _shadow_picker("ShadowDistance", "shadow_distance", ShadowSettings.DISTANCES)
	_add_row(_shadow_group, "Shadow distance", _shadow_distance_picker)
	_set_localized_tooltip(_shadow_distance_picker, "Activities may use a shorter range.")
	_shadow_softness_picker = _shadow_picker("ShadowSoftness", "shadow_softness", ShadowSettings.SOFTNESS)
	_add_row(_shadow_group, "Shadow softness", _shadow_softness_picker)
	_set_localized_tooltip(_shadow_softness_picker, "Softness changes Native and ShadowCore shadows. Projected blur stays the same.")
	_shadow_cloud_picker = _shadow_picker("ShadowCloud", "shadow_cloud", ShadowSettings.CLOUD)
	_add_row(_shadow_group, "Cloud shadows", _shadow_cloud_picker)
	_set_localized_tooltip(_shadow_cloud_picker, "Removes the moving cloud shade from the ground. Clouds stay visible.")
	# VQ-RT-F4: saved even where it cannot run (requested versus effective); a flight reads it when it starts.
	_ray_tracing_picker = _shadow_picker("RayTracing", "ray_tracing", RayTracingSettings.MODES)
	_add_row(_shadow_group, "Ray tracing (experimental)", _ray_tracing_picker)
	_set_localized_tooltip(_ray_tracing_picker, RAY_TRACING_TOOLTIP)
	_ray_tracing_quality_picker = _shadow_picker("RayTracingQuality", "ray_tracing_quality", RayTracingSettings.QUALITY)
	_add_row(_shadow_group, "Ray-tracing quality", _ray_tracing_quality_picker)
	_set_localized_tooltip(_ray_tracing_quality_picker, RAY_TRACING_QUALITY_TOOLTIP)
	_ray_tracing_info = _label("", "SecondaryLabel", true)
	_ray_tracing_info.name = "RayTracingInfo"
	_shadow_group.add_child(_ray_tracing_info)
	_shadow_info = _label("", "SecondaryLabel", true)
	_shadow_info.name = "ShadowInfo"
	_shadow_group.add_child(_shadow_info)
	var shadow_defaults := _button("Restore shadow defaults", "QuietButton", "ShadowDefaults")
	shadow_defaults.pressed.connect(_restore_shadow_defaults)
	_shadow_group.add_child(shadow_defaults)
	_graphics_info = _label("", "SecondaryLabel", true)
	_lighting_quality_picker = OptionButton.new()
	_lighting_quality_picker.name = "AircraftLightingQuality"
	for level: String in ["auto", "low", "standard", "high"]:
		_lighting_quality_picker.add_item(_choice_caption("aircraft_lighting_quality", level))
		_lighting_quality_picker.set_item_metadata(_lighting_quality_picker.item_count - 1, level)
	_lighting_quality_picker.item_selected.connect(func(index: int) -> void:
		var choice := str(_lighting_quality_picker.get_item_metadata(index))
		_draft.aircraft_lighting_quality_source = "inherited" if choice == "auto" else "explicit"
		_draft.aircraft_lighting_quality = DisplayPreferences.recommended_defaults().aircraft_lighting_quality if choice == "auto" else choice
		_on_presentation_option_changed())
	_add_row(lighting_page, "Aircraft lighting", _lighting_quality_picker)
	_set_localized_tooltip(_lighting_quality_picker, "Automatic lets Scene lights control aircraft spill. Select Low to keep only LEDs and landing lights.")
	_lighting_vfx_toggle = CheckButton.new()
	_lighting_vfx_toggle.name = "AircraftLightingShowVfx"
	_lighting_vfx_toggle.theme_type_variation = "SettingsToggle"
	_lighting_vfx_toggle.toggled.connect(func(enabled: bool) -> void:
		_draft.aircraft_lighting_show_vfx = enabled
		_on_presentation_option_changed())
	_add_row(lighting_page, "Aircraft show effects", _lighting_vfx_toggle)
	# UI-40f: the page shows a one-line summary; the reconstruction/Reflex diagnostics move under Details.
	_graphics_summary = _label("", "SecondaryLabel", true)
	_graphics_summary.name = "GraphicsSummary"
	graphics_page.add_child(_graphics_summary)
	var defaults_button := _button("Restore graphics defaults", "QuietButton", "GraphicsDefaults")
	defaults_button.tooltip_text = tr("Returns graphics settings to the recommendation for this GPU and measures it again on the next flight.")
	defaults_button.pressed.connect(_restore_graphics_defaults)
	var graphics_actions := HFlowContainer.new()
	graphics_page.add_child(graphics_actions)
	graphics_actions.add_child(_shadow_group_button)
	# Wrapping changes the nearest button. Keep the entry to Details stable across layouts.
	_runway_meadow_picker.focus_neighbor_bottom = _runway_meadow_picker.get_path_to(_shadow_group_button)
	_shadow_group_button.focus_neighbor_top = _shadow_group_button.get_path_to(_runway_meadow_picker)
	graphics_actions.add_child(defaults_button)
	_gpu_review_button = _button("Preview new GPU settings", "QuietButton", "GpuReview")
	_gpu_review_button.pressed.connect(preview_gpu_review)
	graphics_actions.add_child(_gpu_review_button)
	_graphics_restart_button = _button("Restart in Standard" if HighGraphics.active() else "Enable High (restart)", "QuietButton", "GraphicsRestart")
	_graphics_restart_button.disabled = true
	_graphics_restart_button.pressed.connect(func() -> void:
		_revert()
		graphics_restart_requested.emit("standard" if HighGraphics.active() else "high"))
	graphics_actions.add_child(_graphics_restart_button)
	graphics_page.add_child(_shadow_group)
	# UI-40f: quality first; the vendor-specific Reflex option and the diagnostics sit under Details. FSR sharpness
	# stays on the page because it matters as soon as an FSR mode is chosen.
	graphics_page.move_child(_scene_detail_picker.get_parent(), 0)
	graphics_page.move_child(_aircraft_detail_picker.get_parent(), 1)
	graphics_page.move_child(_scene_lights_picker.get_parent(), 2)
	var reflex_row := _reflex_picker.get_parent()
	reflex_row.reparent(_shadow_group, false)
	_shadow_group.move_child(reflex_row, 0)
	_reflex_picker.focus_neighbor_top = _reflex_picker.get_path_to(_shadow_group_button)
	_graphics_info.name = "GraphicsDiagnostics"
	_shadow_group.add_child(_graphics_info)
	# UI-24 T10: the report is rebuilt only while a player can see it, and at once when either label is revealed.
	_graphics_info.visibility_changed.connect(_refresh_graphics_info)
	_graphics_summary.visibility_changed.connect(_refresh_graphics_info)

	# CAM-17: camera preferences; presentation only, applied to a Home flight at once.
	_camera_view_picker = _camera_picker("CameraView", "camera_view", CameraSettings.VIEWS)
	_add_row(camera_page, "First view", _camera_view_picker)
	_set_localized_tooltip(_camera_view_picker, "The pilot view stays the reference for learning to fly; chase and orbit are aids. Right-drag turns the orbit; the wheel or +/− zooms.")
	_camera_fov_picker = _camera_picker("CameraFov", "camera_fov", CameraSettings.FOVS)
	_add_row(camera_page, "Pilot field of view", _camera_fov_picker)
	_set_localized_tooltip(_camera_fov_picker, "The pilot view's widest angle; auto zoom narrows it for a distant airplane. About 30° shows the airplane at its real size on a 24–27-inch screen at arm's length.")
	# CAM-06: one picker for auto zoom on/off (Z in flight) and its law.
	_camera_zoom_picker = OptionButton.new()
	_camera_zoom_picker.name = "CameraAutoZoom"
	for value: String in ["off"] + Array(PilotCamera.ZOOM_LAWS):
		_camera_zoom_picker.add_item(_choice_caption("camera_zoom", value))
		_camera_zoom_picker.set_item_metadata(_camera_zoom_picker.item_count - 1, value)
	_camera_zoom_picker.item_selected.connect(func(index: int) -> void:
		var value := str(_camera_zoom_picker.get_item_metadata(index))
		_draft.camera_auto_zoom = value != "off"
		if value != "off":
			_draft.camera_zoom_law = value
		_on_presentation_option_changed())
	_set_localized_tooltip(_camera_zoom_picker, "Constant size keeps a distant airplane the same size on screen. Choose ×1.5 to track it against trees. Keeps looming lets it shrink gradually with distance. Gentle zooms least. Press Z to toggle auto zoom in flight.")
	_add_row(camera_page, "Auto zoom (Z)", _camera_zoom_picker)
	# CAM-06b/28: one picker for the two pilot-view aids keeps the page within 1080p without scrolling.
	_camera_aids_picker = OptionButton.new()
	_camera_aids_picker.name = "CameraPilotAids"
	for value: String in CAMERA_AIDS:
		_camera_aids_picker.add_item(_choice_caption("camera_aids", value))
		_camera_aids_picker.set_item_metadata(_camera_aids_picker.item_count - 1, value)
	_camera_aids_picker.item_selected.connect(func(index: int) -> void:
		var value := str(_camera_aids_picker.get_item_metadata(index))
		_draft.camera_horizon_bias = value in ["horizon", "both"]
		_draft.camera_overhead_smoothing = value in ["overhead", "both"]
		_on_presentation_option_changed())
	_set_localized_tooltip(_camera_aids_picker, "Keep the horizon in view: the view tilts down so the ground shows under a high airplane. Smooth overhead passes: the picture turns gradually instead of flipping when the airplane passes overhead.")
	_add_row(camera_page, "Pilot view aids", _camera_aids_picker)
	_camera_magnifier_picker = _camera_picker("CameraMagnifier", "camera_magnifier", CameraSettings.MAGNIFIER_MODES)
	_set_localized_tooltip(_camera_magnifier_picker, "Pilot view: a small window at the top shows the airplane up close, so its attitude reads while the main view keeps the real distance. Automatic shows it when the airplane gets small.")
	_add_row(camera_page, "Magnifier", _camera_magnifier_picker)
	_sun_afterimage_toggle = _camera_toggle("SunAfterimage", "camera_sun_afterimage",
		"In pilot view, a faint spot briefly lingers after you look at the sun.")
	_add_row(camera_page, "Sun afterimage", _sun_afterimage_toggle)
	_camera_chase_picker = _camera_picker("CameraChaseDistance", "camera_chase_distance", CameraSettings.CHASE_DISTANCES)
	_add_row(camera_page, "Chase distance", _camera_chase_picker)
	_camera_sensitivity_picker = _camera_picker("CameraSensitivity", "camera_sensitivity", CameraSettings.SENSITIVITIES)
	_add_row(camera_page, "Orbit sensitivity", _camera_sensitivity_picker)
	_camera_invert_toggle = _camera_toggle("CameraInvertY", "camera_invert_y", "Invert orbit up/down")
	_add_row(camera_page, "Invert orbit up/down", _camera_invert_toggle)

	_opaque_toggle = CheckButton.new()
	_opaque_toggle.name = "OpaquePanels"
	_opaque_toggle.theme_type_variation = "SettingsToggle"
	_set_localized_tooltip(_opaque_toggle, "Use opaque panels")
	_opaque_toggle.toggled.connect(_opaque_toggled)
	_add_row(interface_page, "Use opaque panels", _opaque_toggle)

	_motion_toggle = CheckButton.new()
	_motion_toggle.name = "ReducedMotion"
	_motion_toggle.theme_type_variation = "SettingsToggle"
	_set_localized_tooltip(_motion_toggle, "Reduce interface motion")
	_motion_toggle.toggled.connect(_motion_toggled)
	_add_row(interface_page, "Reduce interface motion", _motion_toggle)

	_home_camera_picker = _camera_picker("HomeCamera", "home_camera_motion", [true, false])
	_set_localized_tooltip(_home_camera_picker, "Reduced motion overrides this setting.")
	_add_row(interface_page, "Home camera", _home_camera_picker)

	_advanced_glass_toggle = CheckButton.new()
	_advanced_glass_toggle.name = "AdvancedGlass"
	_advanced_glass_toggle.theme_type_variation = "SettingsToggle"
	_set_localized_tooltip(_advanced_glass_toggle, "Renders layered 3D fluorescent glass on buttons, panels and alerts. Turn off on low-end devices for a simpler, softer style.")
	_advanced_glass_toggle.toggled.connect(_advanced_glass_toggled)
	_add_row(interface_page, "Advanced glass effect", _advanced_glass_toggle)
	_lighting_flashes_toggle = CheckButton.new()
	_lighting_flashes_toggle.name = "AircraftLightingReducedFlashes"
	_lighting_flashes_toggle.theme_type_variation = "SettingsToggle"
	_lighting_flashes_toggle.toggled.connect(func(enabled: bool) -> void:
		_draft.aircraft_lighting_reduced_flashes = enabled
		_on_presentation_option_changed())
	_add_row(lighting_page, "Reduce aircraft flashes", _lighting_flashes_toggle)
	_set_localized_tooltip(_lighting_flashes_toggle, "Keep aircraft lights steady and disable show effects. Saved aircraft colors and sequences are preserved.")
	lighting_page.add_child(_label("These preferences apply to every aircraft and Workshop preview. Customize individual colors and sequences in Workshop.", "SecondaryLabel", true))
	var lighting_defaults := _button("Restore lighting defaults", "QuietButton", "AircraftLightingDefaults")
	lighting_defaults.pressed.connect(func() -> void:
		var defaults := DisplayPreferences.recommended_defaults()
		for key: String in ["aircraft_lighting_quality", "aircraft_lighting_quality_source", "aircraft_lighting_show_vfx", "aircraft_lighting_reduced_flashes"]:
			_draft[key] = defaults[key]
		_sync_controls()
		_on_presentation_option_changed())
	lighting_page.add_child(lighting_defaults)
	# LENS-01: lens and screen effects; presentation only, applied from the next flight.
	for entry: Array in LENS_ROWS:
		var lens_picker := _lens_picker(str(entry[0]), str(entry[1]), entry[2])
		_add_row(lighting_page, str(entry[3]), lens_picker)
	_set_localized_tooltip(_lens_pickers.lens_effects, "Blood on the screen when the aircraft strikes a person or the pilot, rain drops on the camera, and mud, grass and cracks after impacts. Automatic follows Scene detail. Off turns every lens effect off. Changes apply at once.")
	_set_localized_tooltip(_lens_pickers.impact_effects, "Classic curtain: a red sheet runs down from the top of the screen. Lens splatter: blood only on cameras with glass. Off shows no blood.")

	_language_picker = OptionButton.new()
	_language_picker.name = "Language"
	_language_picker.add_theme_font_override("font", InterfaceFont.language_names_font())
	_language_picker.get_popup().add_theme_font_override("font", InterfaceFont.language_names_font())
	for code: String in Languages.NAMES:
		_language_picker.add_item(Languages.NAMES[code])
		_language_picker.set_item_metadata(_language_picker.item_count - 1, code)
	_language_picker.item_selected.connect(_language_selected)
	_add_row(interface_page, "Language", _language_picker)
	interface_page.add_child(_label("Language is saved immediately.", "SecondaryLabel", true))

	_update_auto_toggle = CheckButton.new()
	_update_auto_toggle.name = "CheckUpdates"
	_update_auto_toggle.theme_type_variation = "SettingsToggle"
	_update_auto_toggle.button_pressed = true
	_set_localized_tooltip(_update_auto_toggle, "Asks GitHub at most once a day whether a newer version is published. Nothing is downloaded or installed automatically.")
	_update_auto_toggle.toggled.connect(func(_enabled: bool) -> void: _emit_update_preferences(false))
	_add_row(interface_page, "Check for updates automatically", _update_auto_toggle)
	_update_channel_picker = OptionButton.new()
	_update_channel_picker.name = "UpdateChannel"
	for channel: String in UpdateCheck.CHANNELS:
		_update_channel_picker.add_item(_update_channel_caption(channel))
		_update_channel_picker.set_item_metadata(_update_channel_picker.item_count - 1, channel)
	_set_localized_tooltip(_update_channel_picker, "Stable offers final releases only. Preview also offers test versions before their final release.")
	_update_channel_picker.item_selected.connect(func(_index: int) -> void: _emit_update_preferences(true))
	_add_row(interface_page, "Update channel", _update_channel_picker)
	_update_status = Widgets.label("", "SecondaryLabel", true)
	_update_status.name = "UpdateStatus"
	_update_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	interface_page.add_child(_update_status)
	_update_check_button = _button("Check now", "QuietButton", "CheckUpdatesNow")
	_update_check_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_update_check_button.pressed.connect(func() -> void: update_check_requested.emit())
	interface_page.add_child(_update_check_button)
	_update_notice = _label("Update preferences are saved immediately.", "SecondaryLabel", true)
	interface_page.add_child(_update_notice)
	_refresh_update_status_text()

	# TELEM-03: telemetry is a separate choice from update checks, saved at once by AppRoot.
	_telemetry_disclosure = _label(TelemetryScreen.AUDIENCE, "SecondaryLabel", true)
	_telemetry_disclosure.hide()
	interface_page.add_child(_telemetry_disclosure)
	_telemetry_toggle = CheckButton.new()
	_telemetry_toggle.name = "ShareTelemetry"
	_telemetry_toggle.theme_type_variation = "SettingsToggle"
	_set_localized_tooltip(_telemetry_toggle, "Performance summaries, hardware details including selected GPU models and graphics settings and the built-in aircraft you fly, sent only while this is on. Separate from update checks.")
	_telemetry_toggle.toggled.connect(func(enabled: bool) -> void: telemetry_choice_changed.emit(enabled))
	_add_row(interface_page, "Share technical telemetry", _telemetry_toggle)
	_telemetry_status = Widgets.label("", "SecondaryLabel", true)
	_telemetry_status.name = "TelemetryStatus"
	_telemetry_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	interface_page.add_child(_telemetry_status)
	var telemetry_links := BoxContainer.new()
	telemetry_links.add_theme_constant_override("separation", 12)
	_telemetry_preview_button = _button("See exactly what we send", "QuietButton", "TelemetryPreview")
	_telemetry_preview_button.pressed.connect(func() -> void: telemetry_info_requested.emit("preview"))
	telemetry_links.add_child(_telemetry_preview_button)
	_telemetry_notice_button = _button("Privacy notice", "QuietButton", "TelemetryNotice")
	_telemetry_notice_button.pressed.connect(func() -> void: telemetry_info_requested.emit("notice"))
	telemetry_links.add_child(_telemetry_notice_button)
	_telemetry_preview_button.focus_neighbor_right = _telemetry_preview_button.get_path_to(_telemetry_notice_button)
	_telemetry_notice_button.focus_neighbor_left = _telemetry_notice_button.get_path_to(_telemetry_preview_button)
	# One row sharing the width: at 1080p both captions fit on one line; a long translation or large text wraps
	# inside its button instead of widening the page (Russian at 960 px, Spanish at 200 %).
	for link: Button in [_telemetry_preview_button, _telemetry_notice_button]:
		link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		link.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	interface_page.add_child(telemetry_links)
	_refresh_telemetry_status_text()

	var master_control := _volume_control("MasterVolumeControl", "MasterVolume", "MasterVolumeValue", _master_volume_changed)
	_master_slider = master_control.get_child(0) as HSlider
	_master_value = master_control.get_child(1) as Label
	_add_row(sound_page, "Game volume", master_control)
	sound_page.add_child(_label("Everything you hear: aircraft, scenery, weather, crashes and menus.", "SecondaryLabel", true))
	var volume_control := _volume_control("VolumeControl", "MenuVolume", "VolumeValue", _volume_changed)
	_volume_slider = volume_control.get_child(0) as HSlider
	_volume_value = volume_control.get_child(1) as Label
	_add_row(sound_page, "Menu volume", volume_control)
	sound_page.add_child(_label("Subtle cues for focus, selection and navigation.", "SecondaryLabel", true))
	_test_sound_button = _button("Test sound", "QuietButton", "TestSound")
	_test_sound_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_test_sound_button.pressed.connect(func() -> void: sound_preview_requested.emit())
	sound_page.add_child(_test_sound_button)

	_destinations = BoxContainer.new()
	_destinations.add_theme_constant_override("separation", 12)
	var controls_button := _button("Controls", "QuietButton", "Controls")
	controls_button.pressed.connect(func() -> void: _request_route("controls", controls_button))
	_destinations.add_child(controls_button)
	var about_button := _button("Help", "QuietButton", "HelpAbout")
	about_button.pressed.connect(func() -> void: _request_route("about", about_button))
	_destinations.add_child(about_button)
	interface_page.add_child(_destinations)

	_status = Widgets.label("", "SecondaryLabel", true)
	_status.name = "Status"
	_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_status_scroll = ScrollContainer.new()
	_status_scroll.focus_mode = Control.FOCUS_NONE
	_status_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_status_scroll.add_child(_status)
	_layout_shell.add_child(_status_scroll)
	_status.resized.connect(_fit_status)
	_language_status = Widgets.label("", "SecondaryLabel", true)
	_language_status.name = "LanguageSaveStatus"
	_language_status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_language_status.visible = false
	interface_page.add_child(_language_status)
	_language_retry = _button("Retry", "QuietButton", "RetryLanguageSave")
	_language_retry.visible = false
	_language_retry.pressed.connect(func() -> void: language_changed.emit(_language))
	interface_page.add_child(_language_retry)
	var actions := Widgets.button_row()
	_revert_button = _button("Revert", "", "Revert")
	_revert_button.pressed.connect(_revert)
	actions.add_child(_revert_button)
	_keep_button = _button("Keep changes", "SettingsAction", "Keep")
	_keep_button.pressed.connect(keep_changes)
	actions.add_child(_keep_button)
	_layout_shell.add_child(actions)
	_set_status("instructions")
	_sync_controls()
	_show_category(0)


func _show_category(index: int) -> void:
	_category_picker.select(index)
	for page_index: int in _pages.size():
		_pages[page_index].visible = page_index == index
		_category_buttons[page_index].set_pressed_no_signal(page_index == index)
	_scroll.scroll_vertical = 0


func _grab_settings_focus(control: Control) -> void:
	# A suspended Settings screen must never reclaim focus from its top-level child screen.
	if not is_inside_tree() or not _surface.is_visible_in_tree() or not is_instance_valid(control):
		return
	if control.is_visible_in_tree() and control.focus_mode != Control.FOCUS_NONE:
		control.grab_focus()


func _volume_control(container_name: String, slider_name: String, value_name: String, on_changed: Callable) -> HBoxContainer:
	var control := HBoxContainer.new()
	control.name = container_name
	control.add_theme_constant_override("separation", 12)
	var slider := HSlider.new()
	slider.name = slider_name
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.y = 48.0
	slider.value_changed.connect(on_changed)
	slider.focus_entered.connect(func() -> void: _reveal_focused_control.call_deferred())
	control.add_child(slider)
	var value := _label("", "SecondaryLabel")
	value.name = value_name
	value.custom_minimum_size.x = 78.0
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	control.add_child(value)
	return control


func _master_volume_changed(value: float) -> void:
	_draft.master_volume = value
	_refresh_volume_text()
	_emit_presentation()
	_sync_action_buttons()


func _volume_changed(value: float) -> void:
	_draft.menu_volume = value
	_refresh_volume_text()
	_emit_presentation()
	_sync_action_buttons()


func _refresh_volume_text() -> void:
	if _volume_value == null:
		return
	_volume_value.text = _volume_text(float(_draft.menu_volume))
	if _master_value != null:
		_master_value.text = _volume_text(float(_draft.get("master_volume", 1.0)))
	var test_sound_had_focus := is_inside_tree() and get_viewport().gui_get_focus_owner() == _test_sound_button
	_test_sound_button.disabled = float(_draft.menu_volume) <= 0.0
	if test_sound_had_focus and _test_sound_button.disabled:
		_grab_settings_focus(_volume_slider)


func _volume_text(level: float) -> String:
	return tr("Muted") if level <= 0.0 else "%d%%" % roundi(level * 100.0)


func _add_row(parent: Control, caption: String, input: Control) -> Label:
	var row := BoxContainer.new()
	row.vertical = _should_stack_rows()
	row.add_theme_constant_override("separation", 12 if row.vertical else 20)
	var label := _label(caption, "")
	label.custom_minimum_size.x = 0
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	input.custom_minimum_size.x = 0
	input.size_flags_horizontal = Control.SIZE_SHRINK_END
	input.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(input)
	input.focus_entered.connect(func() -> void: _reveal_focused_control.call_deferred())
	# The row's caption names its control for screen readers (AccessKit) and agents; a picker alone only shows
	# its current value. Retranslated with the captions.
	if "accessibility_name" in input:
		input.set("accessibility_name", tr(caption))
		_localized_controls.append({"control": input, "source": caption, "property": "accessibility_name"})
	parent.add_child(row)
	_rows.append(row)
	return label


func _reveal_focused_control() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not focused.is_visible_in_tree() or not _scroll.is_ancestor_of(focused):
		return
	var body := _scroll.get_global_rect()
	var control := focused.get_global_rect().grow(6.0)
	# Scroll offsets are integers; ceil preserves fractional-sized controls and their focus outline.
	if control.end.y > body.end.y:
		_scroll.scroll_vertical += ceili(control.end.y - body.end.y)
	elif control.position.y < body.position.y:
		_scroll.scroll_vertical -= ceili(body.position.y - control.position.y)


func _window_mode_selected(index: int) -> void:
	_draft.window_mode = str(_window_picker.get_item_metadata(index))
	_on_graphics_option_changed()


func _choice_picker(node_name: String, key: String, values: Array) -> OptionButton:
	var picker := OptionButton.new()
	picker.name = node_name
	for value: Variant in values:
		picker.add_item(_choice_caption(key, value))
		picker.set_item_metadata(picker.item_count - 1, value)
	picker.item_selected.connect(func(index: int) -> void:
		var value: Variant = picker.get_item_metadata(index)
		if _trial_waiting_for_draw and _draft.get(key) == value:
			return
		_draft[key] = value
		_on_graphics_option_changed(key))
	return picker


## CAM-17: a camera option; it changes presentation only, so it applies live without the display trial timer.
func _camera_picker(node_name: String, key: String, values: Array) -> OptionButton:
	var picker := OptionButton.new()
	picker.name = node_name
	for value: Variant in values:
		picker.add_item(_choice_caption(key, value))
		picker.set_item_metadata(picker.item_count - 1, value)
	picker.item_selected.connect(func(index: int) -> void:
		_draft[key] = picker.get_item_metadata(index)
		if key == "home_camera_motion":
			_update_interface_motion()
		else:
			_on_presentation_option_changed())
	return picker


func _lens_picker(node_name: String, key: String, values: Array) -> OptionButton:
	var picker := _camera_picker(node_name, key, values)
	_lens_pickers[key] = picker
	return picker


func _shadow_picker(node_name: String, key: String, values: Array) -> OptionButton:
	var picker := OptionButton.new()
	picker.name = node_name
	for value: String in values:
		picker.add_item(_choice_caption(key, value))
		picker.set_item_metadata(picker.item_count - 1, value)
	picker.item_selected.connect(func(index: int) -> void:
		_draft[key] = picker.get_item_metadata(index)
		_on_presentation_option_changed())
	return picker


func _camera_toggle(node_name: String, key: String, tooltip: String) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.name = node_name
	toggle.theme_type_variation = "SettingsToggle"
	_set_localized_tooltip(toggle, tooltip)
	toggle.toggled.connect(func(enabled: bool) -> void:
		_draft[key] = enabled
		_on_presentation_option_changed())
	return toggle


func _choice_caption(key: String, value: Variant) -> String:
	match key:
		"home_camera_motion": return tr("Cinematic") if value else tr("Static")
		"window_resolution": return tr("Automatic") if value == "auto" else str(value).replace("x", " × ")
		"max_fps": return tr("Unlimited") if value == 0 else "%d FPS" % int(value)
		"vsync_mode": return tr("On") if value == "enabled" else tr("Off")
		"msaa_3d": return tr("Off") if value == 0 else "%d×" % (1 << int(value))
		"render_scale": return tr("Native") + " (100%)" if int(value) == 100 else "%d %%" % int(value)
		"dynamic_resolution_fps": return tr("Off (fixed scale)") if int(value) == 0 else "%d FPS" % int(value)
		"reconstruction": return {auto = tr("Auto"), native = tr("Native"),
			fsr2_native = tr("FSR2 · Native AA"), fsr2_85 = tr("FSR2 · 85%"), fsr2_quality = tr("FSR2 · Quality"),
			fsr2_balanced = tr("FSR2 · Balanced"), fsr2_performance = tr("FSR2 · Performance"),
			fsr3_native = tr("FSR3 · Native AA"), fsr3_85 = tr("FSR3 · 85%"), fsr3_quality = tr("FSR3 · Quality"),
			fsr3_balanced = tr("FSR3 · Balanced"), fsr3_performance = tr("FSR3 · Performance"),
			dlss_native = tr("DLAA · Native AA"), dlss_quality = tr("DLSS · Quality"),
			dlss_balanced = tr("DLSS · Balanced"), dlss_performance = tr("DLSS · Performance"),
			metalfx_spatial_85 = tr("MetalFX Spatial · 85%"), metalfx_spatial_quality = tr("MetalFX Spatial · Quality"),
			metalfx_temporal_native = tr("MetalFX Temporal · Native AA"), metalfx_temporal_85 = tr("MetalFX Temporal · 85%"),
			metalfx_temporal_quality = tr("MetalFX Temporal · Quality")}.get(value, str(value))
		"nvidia_reflex": return {off = tr("Off"), on = tr("On"), boost = tr("Boost"),
			unconfirmed = tr("Unconfirmed")}.get(value, str(value))
		"scene_lights":
			if value == "auto":
				var effective := SceneLightPolicy.effective_level("auto")
				var caption := _choice_caption(key, str(effective)) if effective > 0 else tr("Current lighting")
				return tr("Automatic (%s)") % caption
			return {"1": tr("1 Essential"), "2": tr("2 Nearby"), "3": tr("3 Balanced"),
				"4": tr("4 Decorative"), "5": tr("5 Maximum")}.get(value, str(value))
		"scene_detail":
			if value == SceneDetail.AUTO:
				return tr("Automatic (%s)") % tr(str(SceneDetail.detected().level).capitalize())
			return tr(str(value).capitalize())
		"aircraft_detail": return {low = tr("Low"), balanced = tr("Balanced"), full = tr("Full")}.get(value, str(value))
		"daylight": return {off = tr("Off"), on = tr("On"), bounce = tr("On + bounce")}.get(value, str(value))
		"skin_quality":
			if value == "scene":
				# Automatic may have a different calibration for the pinned skin.
				var tier := SkinQuality.resolve(SkinQuality.FOLLOW, SceneDetail.level(str(_draft.scene_detail), true, SkinQuality.FOLLOW))
				return tr("Follow scene (%s)") % tr(tier.capitalize())
			return tr(str(value).capitalize())
		"flag_animation": return {"auto": tr("Automatic"), "static": tr("Static"), "basic": tr("Basic"),
			"detailed": tr("Detailed")}.get(value, str(value))
		"parked_detail": return {auto = tr("Automatic"), lightweight = tr("Low"), standard = tr("Medium"), detailed = tr("High")}.get(value, str(value))
		"balloon_model": return {off = tr("Off"), auto = tr("Automatic"), classic = tr("Lightweight"), detailed = tr("Detailed 3D")}.get(value, str(value))
		"morning_mist", "night_vision": return {off = tr("Off"), light = tr("Faint"), full = tr("Normal")}.get(value, str(value))
		"birds": return {off = tr("Off"), few = tr("Few"), normal = tr("Normal"), many = tr("Many")}.get(value, str(value))
		"interactive_grass": return {off = tr("Disabled"), low = tr("Low"), medium = tr("Medium"), high = tr("High")}.get(value, str(value))
		"vehicle_dirt": return tr(str(value).capitalize())
		"tree_detail", "ground_detail": return {off = tr("Off"), simple = tr("Simple"), full = tr("Full"), ultra = tr("Ultra")}.get(value, str(value))
		"runway_meadow": return {off = tr("Off"), on = tr("On")}.get(value, str(value))
		"rc_track":
			if value == RcTrackOption.AUTO:
				return tr("Automatic (%s)") % (tr("On") if bool(_rc_track_automatic().enabled) else tr("Off"))
			return {off = tr("Off"), on = tr("On")}.get(value, str(value))
		"shadow_quality": return {current = tr("Current"), low = tr("Low"), medium = tr("Medium"),
			high = tr("High"), ultra = tr("Ultra")}.get(value, str(value))
		"shadow_technique": return {auto = tr("Automatic"), native = tr("Native"), projected = tr("Projected"), shadowcore = "ShadowCore",
			off = tr("Off")}.get(value, str(value))
		"shadow_aircraft_cue": return {auto = tr("Automatic"), sun = tr("Sun"), vertical = tr("Vertical"),
			off = tr("Off")}.get(value, str(value))
		"shadow_distance": return {auto = tr("Automatic"), near = tr("Near (100 m)"), field = tr("Field (300 m)"),
			far = tr("Far (600 m)")}.get(value, str(value))
		"shadow_softness": return {auto = tr("Automatic"), hard = tr("Hard"), soft = tr("Soft")}.get(value, str(value))
		"shadow_cloud": return {on = tr("On"), off = tr("Off")}.get(value, str(value))
		"ray_tracing": return {off = tr("Off"), aircraft_shadows = tr("Aircraft shadows"), full = tr("Full")}.get(value, str(value))
		"ray_tracing_quality":
			if value == "maximum":
				var label := tr("Maximum (experimental)")
				if _draft.get("ray_tracing") != "full" or not RayTracingSettings.offers_maximum():
					return label + " → " + tr("High")
				return label
			return {low = tr("Low"), medium = tr("Medium"), high = tr("High")}.get(value, str(value))
		"aircraft_lighting_quality": return {auto = tr("Automatic"), low = tr("Low"), standard = tr("Standard"), high = tr("High")}.get(value, str(value))
		"lens_effects": return {off = tr("Off"), auto = tr("Automatic"), low = tr("Low"), medium = tr("Medium"),
			high = tr("High"), ultra = tr("Ultra")}.get(value, str(value))
		"impact_effects": return {off = tr("Off"), curtain = tr("Classic curtain"), splatter = tr("Lens splatter")}.get(value, str(value))
		"impact_colour": return {red = tr("Red"), dark = tr("Dark"), desaturated = tr("Desaturated")}.get(value, str(value))
		"lens_rain", "lens_grime", "lens_glasses", "lens_clear_centre": return {off = tr("Off"), on = tr("On")}.get(value, str(value))
		"camera_magnifier": return {off = tr("Off"), auto = tr("Automatic"), on = tr("On")}.get(value, str(value))
		"camera_aids": return {off = tr("Off"), horizon = tr("Keep the horizon in view"), overhead = tr("Smooth overhead passes"),
			both = tr("Both")}.get(value, str(value))
		"camera_view": return {pilot = tr("Pilot"), chase = tr("Chase"), flyby = tr("Fly-by"), orbit = tr("Orbit"), fpv = tr("FPV (when available)")}.get(value, str(value))
		"camera_zoom": return {off = tr("Off"), constant = tr("%s (default)") % tr("Constant size"), partial = tr("Keeps looming"),
			gentle = tr("Gentle"), large = tr("Constant size") + " ×%.1f" % PilotCamera.LARGE_SPAN_FACTOR}.get(value, str(value))
		"camera_fov":
			var degrees := "%d°" % int(value)
			return tr("%s (default)") % degrees if int(value) == int(CameraSettings.DEFAULTS.camera_fov) else degrees
		"camera_chase_distance", "camera_sensitivity":
			var percent := "%d %%" % roundi(float(value) * 100.0)
			return tr("%s (default)") % percent if is_equal_approx(float(value), 1.0) else percent
	return str(value)


func _fsr2_sharpness_changed(value: float) -> void:
	_draft.fsr2_sharpness = value
	_fsr2_sharpness_value.text = tr("Off") if is_zero_approx(value) else "%d %%" % roundi(value * 100.0)
	# Godot 4.7.2 reconfigures render buffers on sharpness changes. Coalesce a
	# pointer drag into one preview on release; keyboard steps still apply at once.
	if _fsr2_sharpness_dragging:
		return
	_on_graphics_option_changed()


func _fsr2_sharpness_drag_ended(changed: bool) -> void:
	_fsr2_sharpness_dragging = false
	if changed:
		_on_graphics_option_changed()


func _on_graphics_option_changed(changed_key: String = "") -> void:
	var changed := false
	var reconstruction_only := true
	for key: String in DISPLAY_TRIAL_KEYS:
		changed = changed or _draft[key] != _saved[key]
		if key != "reconstruction" and _draft[key] != _saved[key]:
			reconstruction_only = false
	var begin_draw_wait := false
	if not changed:
		_cancel_trial_draw_wait()
		_trial_deadline_msec = 0
		_trial_first_deadline_msec = 0
		_trial_baseline.clear()
	elif _trial_deadline_msec == 0:
		_trial_baseline = _saved.duplicate(true)
		_trial_deadline_msec = _trial_now_msec() + DISPLAY_TEST_SECONDS * 1000
		_trial_first_deadline_msec = _trial_deadline_msec
		_trial_remaining_seconds = DISPLAY_TEST_SECONDS
		begin_draw_wait = is_inside_tree() and reconstruction_only and changed_key == "reconstruction" \
			and str(_draft.reconstruction).begins_with("metalfx_temporal_")
		if begin_draw_wait:
			_trial_waiting_for_draw = true
			_trial_draw_token += 1
			_trial_viewport_id = get_viewport().get_instance_id()
			_trial_viewport_rid = get_viewport().get_viewport_rid()
			_trial_reconstruction = str(_draft.reconstruction)
		_set_status("preparing_trial" if begin_draw_wait else "trial", DISPLAY_TEST_SECONDS)
	elif _trial_waiting_for_draw:
		# A second display edit retains the original first-edit safety deadline.
		_cancel_trial_draw_wait()
		_trial_deadline_msec = mini(_trial_deadline_msec, _trial_first_deadline_msec)
		_set_status("trial")
	_emit_presentation()
	if begin_draw_wait and _trial_waiting_for_draw:
		# The apply signal itself may synchronously block in driver compilation;
		# no main-thread rollback can run until it returns.
		_trial_deadline_msec = _trial_now_msec() + DISPLAY_TEST_SECONDS * 1000
		_trial_last_process_msec = _trial_now_msec()
		_trial_viewport_mode = int(get_viewport().scaling_3d_mode)
		_trial_viewport_scale = get_viewport().scaling_3d_scale
		_queue_trial_render_barrier(_trial_draw_token)
	if not changed:
		# Selecting the saved option is a rollback even if Close sees a clean draft.
		presentation_reverted.emit()
	_sync_controls()
	_refresh_graphics_info.call_deferred()


func _trial_now_msec() -> int:
	return Time.get_ticks_msec()


func _trial_process_frame() -> int:
	return Engine.get_process_frames()


func _trial_main_was_blocked(now: int) -> bool:
	return _trial_main_stall_observed or (_trial_last_process_msec >= 0 \
		and now - _trial_last_process_msec >= DISPLAY_TEST_SECONDS * 1000)


func _cancel_trial_draw_wait() -> void:
	_trial_waiting_for_draw = false
	_trial_barrier_seen = false
	_trial_draw_token += 1
	if _trial_draw_callback.is_valid() and RenderingServer.frame_post_draw.is_connected(_trial_draw_callback):
		RenderingServer.frame_post_draw.disconnect(_trial_draw_callback)
	_trial_draw_callback = Callable()
	_trial_expiry_queued = false
	_trial_expired_process_frame = -1
	_trial_last_process_msec = -1
	_trial_main_stall_observed = false
	_trial_viewport_id = 0
	_trial_viewport_rid = RID()
	_trial_reconstruction = ""


func _queue_trial_render_barrier(token: int) -> void:
	# The render-thread callback queues a value-only lambda. It neither reads
	# nor changes the screen; the weak target is resolved on the main thread.
	var screen: WeakRef = weakref(self)
	var continuation: Callable = func() -> void:
		var target: Object = screen.get_ref()
		if is_instance_valid(target):
			target.call("_trial_render_barrier_passed", token)
	RenderingServer.call_on_render_thread(func() -> void:
		continuation.call_deferred())


func _trial_render_barrier_passed(token: int) -> void:
	if not _trial_waiting_for_draw or _trial_barrier_seen or token != _trial_draw_token or not is_inside_tree():
		return
	_trial_barrier_seen = true
	# A receipt queued before a delayed expiry may arrive after the main loop
	# was blocked. Give the first ordered draw a bounded chance to finish.
	if _trial_now_msec() >= _trial_deadline_msec:
		if not _trial_main_was_blocked(_trial_now_msec()):
			_expire_waiting_trial(token)
			return
		_trial_deadline_msec = _trial_now_msec() + DISPLAY_TEST_SECONDS * 1000
		_trial_expired_process_frame = -1
		_trial_last_process_msec = _trial_now_msec()
		_trial_main_stall_observed = false
	_listen_for_trial_draw(token)


func _listen_for_trial_draw(token: int) -> void:
	_trial_draw_callback = Callable(self, "_trial_frame_drawn").bind(token)
	if not RenderingServer.frame_post_draw.is_connected(_trial_draw_callback):
		RenderingServer.frame_post_draw.connect(_trial_draw_callback, CONNECT_ONE_SHOT)


func _trial_frame_drawn(token: int) -> void:
	if not _trial_waiting_for_draw or not _trial_barrier_seen or token != _trial_draw_token:
		return
	_trial_draw_callback = Callable()
	if _trial_now_msec() >= _trial_deadline_msec and not _trial_main_was_blocked(_trial_now_msec()):
		_expire_waiting_trial(token)
		return
	if not _trial_preview_ready():
		if _trial_now_msec() >= _trial_deadline_msec:
			_expire_waiting_trial(token)
		else:
			_listen_for_trial_draw(token)
		return
	if _trial_now_msec() >= _trial_deadline_msec and not _trial_main_was_blocked(_trial_now_msec()):
		_expire_waiting_trial(token)
		return
	_cancel_trial_draw_wait()
	_trial_deadline_msec = _trial_now_msec() + DISPLAY_TEST_SECONDS * 1000
	_trial_first_deadline_msec = _trial_deadline_msec
	_trial_remaining_seconds = DISPLAY_TEST_SECONDS
	_set_status("trial", DISPLAY_TEST_SECONDS)
	_sync_action_buttons()


func _expire_waiting_trial(token: int) -> void:
	if not _trial_waiting_for_draw or token != _trial_draw_token:
		return
	_trial_expiry_queued = false
	if _trial_deadline_msec > 0 and _trial_now_msec() >= _trial_deadline_msec:
		_expire_display_trial()


static func _trial_receipt_ready(requested: String, rid: RID, mode: int, scale: float, policy: Dictionary,
		scope: Dictionary, status: Dictionary, failure: Dictionary) -> bool:
	return rid.is_valid() and policy.get("requested") == requested and policy.get("provider") == "metalfx_temporal" \
		and typeof(policy.get("fallback")) == TYPE_BOOL and policy.fallback == false \
		and typeof(policy.get("scaling_3d_mode")) == TYPE_INT and policy.scaling_3d_mode == mode \
		and typeof(policy.get("scale")) in [TYPE_FLOAT, TYPE_INT] and is_equal_approx(float(policy.scale), scale) \
		and scope.get("rid") == rid and scope.get("provider") == "metalfx_temporal" \
		and typeof(scope.get("mode")) == TYPE_INT and scope.mode == mode \
		and typeof(scope.get("generation")) == TYPE_INT and int(scope.generation) >= 0 \
		and typeof(status.get("render_buffers_available")) == TYPE_BOOL and status.render_buffers_available == true \
		and typeof(status.get("requested_mode")) == TYPE_INT and status.requested_mode == mode \
		and typeof(status.get("configured_mode")) == TYPE_INT and status.configured_mode == mode \
		and typeof(status.get("generation")) == TYPE_INT \
		and int(status.generation) >= int(scope.generation) and status.get("provider") == "temporal" \
		and status.get("allocation") == "created" and status.get("submission") == "enqueued" \
		and failure.get("provider", "") != "metalfx_temporal"


func _trial_preview_ready() -> bool:
	if not is_inside_tree():
		return false
	var viewport := get_viewport()
	if viewport.get_instance_id() != _trial_viewport_id or viewport.get_viewport_rid() != _trial_viewport_rid \
			or not viewport is Window or not (viewport as Window).can_draw() \
			or not RenderingServer.is_render_loop_enabled() \
			or int(viewport.scaling_3d_mode) != _trial_viewport_mode \
			or not is_equal_approx(viewport.scaling_3d_scale, _trial_viewport_scale) \
			or str(_draft.get("reconstruction", "")) != _trial_reconstruction \
			or not RenderingServer.has_method(Reconstruction.METALFX_STATUS_METHOD):
		return false
	var policy: Variant = viewport.get_meta(Reconstruction.POLICY_META, {})
	var scope: Variant = viewport.get_meta(Reconstruction.METALFX_STATUS_META, {})
	var failure: Variant = viewport.get_meta(Reconstruction.RUNTIME_FAILURE_META, {})
	var status: Variant = RenderingServer.call(Reconstruction.METALFX_STATUS_METHOD, _trial_viewport_rid)
	if not policy is Dictionary or not scope is Dictionary or not failure is Dictionary or not status is Dictionary:
		return false
	# This is a same-viewport CPU submission receipt after a draw, not a GPU
	# completion, changed-pixel check or OS presentation guarantee.
	return _trial_receipt_ready(_trial_reconstruction, _trial_viewport_rid, _trial_viewport_mode, _trial_viewport_scale, policy, scope, status, failure)


## Adapter migration uses the same presentation preview, Keep, Revert and display timeout as manual settings.
func preview_gpu_review() -> void:
	if _has_pending_changes():
		return
	var changes := display_preferences.adapter_review_changes()
	_gpu_review_undo = changes.is_empty()
	if _gpu_review_undo:
		changes = display_preferences.adapter_review_changes(true)
	if changes.is_empty():
		return
	_show_category(3)
	_draft.merge(changes, true)
	_gpu_review_preview = true
	_on_graphics_option_changed()
	_grab_settings_focus(_keep_button)


func _restore_graphics_defaults() -> void:
	_gpu_review_preview = false
	var recommended := DisplayPreferences.recommended_defaults() # VQ-07h: this GPU's first-launch values
	for key: String in DisplayPreferences.graphics_default_keys(): # the set telemetry's graphics_profile compares
		_draft[key] = recommended[key]
	_calibration_reset_pending = true # VQ-07h: kept restores also forget the measured first-flight verdicts
	_calibration_reset_display_committed = false
	_on_graphics_option_changed()


func _restore_shadow_defaults() -> void:
	for key: String in DisplayPreferences.SHADOW_FILE_KEYS:
		_draft[key] = DisplayPreferences.DEFAULTS[key]
	_on_presentation_option_changed()
	_sync_controls()


func _refresh_shadow_group_button() -> void:
	if _shadow_group_button != null:
		_shadow_group_button.text = tr("Details") + ("  −" if _shadow_group_button.button_pressed else "  +")


func _refresh_shadow_technique_tooltip() -> void:
	if _shadow_technique_picker == null:
		return
	for index: int in _shadow_technique_picker.item_count:
		if _shadow_technique_picker.get_item_metadata(index) == "native":
			_shadow_technique_picker.set_item_tooltip(index, tr(NATIVE_SHADOW_LIMITATION))
		elif _shadow_technique_picker.get_item_metadata(index) == "projected":
			_shadow_technique_picker.set_item_tooltip(index, tr(PROJECTED_SHADOW_LIMITATION))
		elif _shadow_technique_picker.get_item_metadata(index) == "shadowcore":
			_shadow_technique_picker.set_item_tooltip(index, tr(SHADOW_CORE_INFO))


func _refresh_shadow_info() -> void:
	_refresh_ray_tracing_info() # it depends on the drafted shadow technique too
	if _shadow_info == null:
		return
	var receipt := ShadowSettings.describe()
	var requested: Dictionary = receipt.get("requested", {})
	for key: String in DisplayPreferences.SHADOW_FILE_KEYS:
		if requested.get(key) != _draft.get(key):
			_shadow_info.text = ""
			return # a standalone settings screen has not applied this draft
	var effective: Dictionary = receipt.get("effective", {})
	if effective.is_empty():
		_shadow_info.text = ""
		return
	var native := bool(effective.get("native", false))
	var active_maps := native or effective.has("core")
	var inactive := tr("Not active")
	var quality := _choice_caption("shadow_quality", effective.get("quality", "current")) if active_maps else inactive
	var distance := tr("%.0f m") % float(effective.get("distance_m", 0.0)) if active_maps else inactive
	var softness := _choice_caption("shadow_softness", effective.get("softness", "auto")) if active_maps else inactive
	# SA-24: name the filter Soft actually resolves to (PCF in Standard, solar PCSS only with High graphics).
	var filter := str(effective.get("filter_technique", ""))
	if active_maps and filter in ["pcf", "pcss"]:
		softness += " (%s)" % filter.to_upper()
	var technique := _choice_caption("shadow_technique", effective.get("technique", "auto"))
	if effective.has("shadow_core_fit"):
		technique += " (%s)" % effective.shadow_core_fit
	_shadow_info.text = tr("Active technique: %s · Quality: %s") % [technique, quality]
	_shadow_info.text += "\n" + tr("Configured cue: %s · Distance limit: %s · Softness: %s") % [
		_choice_caption("shadow_aircraft_cue", requested.get("shadow_aircraft_cue", "auto")), distance,
		softness]
	if active_maps:
		_shadow_info.text += "\n" + tr("Activities may use a shorter range.")
	if effective.get("technique", "") == "native":
		_shadow_info.text += "\n" + tr(NATIVE_SHADOW_LIMITATION)
	elif effective.get("technique", "") == "projected":
		_shadow_info.text += "\n" + tr(PROJECTED_SHADOW_LIMITATION)
	elif effective.get("technique", "") == "shadowcore":
		_shadow_info.text += "\n" + tr(SHADOW_CORE_INFO)
	if requested.shadow_technique in ["auto", "native"] and not native and bool(effective.get("projected", false)):
		_shadow_info.text += "\n" + tr("Native shadows are unavailable in this graphics session; projected shadows are active.")


## VQ-RT-F4: requested and effective ray tracing for the next airplane flight, with the primary reason when it would
## not run. The request is saved either way. Off queries nothing (render/ray_tracing/admission.gd). While this build
## delivers no ray-traced effect the rows are hidden and unfocusable; the saved keys still load, save and reset.
func _refresh_ray_tracing_info() -> void:
	if _ray_tracing_info == null:
		return
	var offered := RayTracingSettings.any_delivered()
	for picker: OptionButton in [_ray_tracing_picker, _ray_tracing_quality_picker]:
		(picker.get_parent() as Control).visible = offered
		picker.focus_mode = Control.FOCUS_ALL if offered else Control.FOCUS_NONE
	_ray_tracing_info.visible = offered
	if not offered:
		_ray_tracing_info.text = ""
		return
	var request := RayTracingSettings.normalize(_draft)
	var maximum: bool = request.ray_tracing == "full" and RayTracingSettings.offers_maximum()
	var extra := RayTracingSettings.QUALITY.size()
	if maximum or request.ray_tracing_quality == "maximum":
		var caption := _choice_caption("ray_tracing_quality", "maximum")
		if _ray_tracing_quality_picker.item_count == extra:
			_ray_tracing_quality_picker.add_item(caption)
			_ray_tracing_quality_picker.set_item_metadata(extra, "maximum")
		else:
			_ray_tracing_quality_picker.set_item_text(extra, caption)
		_ray_tracing_quality_picker.set_item_disabled(extra, not maximum)
	elif _ray_tracing_quality_picker.item_count > extra:
		_ray_tracing_quality_picker.remove_item(extra)
	_select_metadata(_ray_tracing_quality_picker, request.ray_tracing_quality)
	_ray_tracing_quality_picker.disabled = request.ray_tracing == "off"
	var native := bool(ShadowSettings.resolve(_draft, RenderingServer.get_current_rendering_method(), false).effective.native)
	var resolved := RayTracingSession.preview(request, ray_tracing_activity, native, ray_tracing_flight_shell)
	var receipt := RayTracingSettings.describe(resolved)
	var expected := RayTracingAdmission.start_mode(resolved)
	var lines := PackedStringArray([tr("Ray tracing: Requested %s → Expected %s") % [
		_choice_caption("ray_tracing", receipt.requested_mode), _choice_caption("ray_tracing", expected)]])
	if request.ray_tracing != "off":
		if not str(receipt.reason).is_empty():
			lines.append(tr(RayTracingSettings.reason_text(str(receipt.reason))))
		if RayTracingAdmission.may_start(resolved) and not str(receipt.note).is_empty(): # e.g. Full on a build without the ray-tracing engine
			lines.append(tr(RayTracingSettings.note_text(str(receipt.note))))
		# Only where it would run: an untested card is labelled, a refused one already has its reason.
		if not bool(receipt.tested_hardware) and RayTracingAdmission.may_start(resolved):
			lines.append(tr(RAY_TRACING_UNTESTED))
		if RayTracingAdmission.may_start(resolved) and resolved.memory.status == "unknown":
			lines.append(tr(RayTracingSettings.reason_text("memory_unknown")))
		lines.append(tr("Changes apply at the next flight."))
		if expected == "full":
			lines.append(tr("Full can also take effect on supported workbenches when you return to the main menu."))
	var outcome := RayTracingSession.menu_result()
	_ray_tracing_outcome = outcome
	# Reuse admission's owner-aware observation. Off has no admission check and
	# only needs to watch the marker if the previous flight asked for recovery.
	var recovery: bool = outcome.get("reason") == "crash_latch_open"
	_ray_tracing_watch_latch = request.ray_tracing != "off" or recovery
	_ray_tracing_blocked = "crash_latch_open" in resolved.reasons
	if request.ray_tracing == "off" and recovery:
		_ray_tracing_blocked = RayTracingSession.preview_latch_open()
	if not outcome.is_empty():
		var actual := tr("Unconfirmed") if outcome.reason == "unconfirmed" else _choice_caption("ray_tracing", outcome.mode)
		if not outcome.quality.is_empty():
			actual += " · " + (tr("Maximum (experimental)") if outcome.quality == "maximum" else
				_choice_caption("ray_tracing_quality", outcome.quality))
		var caption := tr("Ray tracing this flight: %s") if outcome.get("current", false) else tr("Ray tracing last flight: %s")
		lines.append(caption % actual)
		if outcome.reason not in ["", "unconfirmed", receipt.reason] and (not recovery or _ray_tracing_blocked):
			lines.append(tr(RayTracingSettings.reason_text(outcome.reason)))
	_ray_tracing_info.text = "\n".join(lines)


func _refresh_scene_lights_caption(args: PackedStringArray = OS.get_cmdline_user_args()) -> void:
	var request := str(_draft.scene_lights)
	var level := SceneLightPolicy.effective_level(request, args)
	var active := _choice_caption("scene_lights", str(level)) if level > 0 else tr("Current lighting")
	var requested := tr("Automatic") if request == "auto" else _choice_caption("scene_lights", request)
	_scene_lights_caption.text = tr("Scene lights: Requested %s → Active %s") % [requested, active]
	if SceneLightPolicy.forced_level(args) > 0:
		_scene_lights_caption.text += "\n" + tr("The launch option fixes the preview and flight lighting.")
	_scene_lights_picker.accessibility_description = _scene_lights_caption.text


## Poll the live controls on every tab. Only build the diagnostic text while Details is open.
func _refresh_graphics_info() -> void:
	if not is_inside_tree() or _graphics_info == null:
		return
	var details_visible := _graphics_info.is_visible_in_tree()
	var summary_visible := _graphics_summary != null and _graphics_summary.is_visible_in_tree()
	if not details_visible and not summary_visible:
		return
	# SC-BIRD: one line (the renderer name moved to the tooltip) so the Graphics page, with its Birds row, still fits
	# at 1080p; it ends with the effective VSync state.
	var tooltip := tr("The driver or desktop compositor may override VSync.") + "\n" \
		+ tr("Renderer: %s") % RenderingServer.get_current_rendering_method() + "\n" + _automatic_graphics_text()
	var summary := tr("Graphics mode: %s") % (tr("High") if HighGraphics.active() else tr("Standard")) \
		+ " · " + tr("Output: %d × %d · VSync: %s") % [get_window().size.x, get_window().size.y,
		tr("On") if DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED else tr("Off")]
	if summary_visible:
		_graphics_summary.text = summary
		_graphics_summary.tooltip_text = tooltip
	if not details_visible:
		return
	var selected_lights := str(_draft.scene_lights)
	var effective_lights := SceneLightPolicy.effective_level(selected_lights)
	var detail := summary
	if _draft.dynamic_resolution_fps > 0:
		detail += "\n" + _dynamic_resolution_caption.text + " · " + _dynamic_resolution_picker.text
	if effective_lights == 0:
		detail += "\n" + tr("This session uses the original scene lighting.")
	elif _draft.aircraft_lighting_quality_source != "inherited" and _draft.aircraft_lighting_quality == "low":
		detail += "\n" + tr("Aircraft lighting is set to Low. Choose Automatic on the Lighting page to allow aircraft spill.")
	if effective_lights > 0:
		var view_world := get_viewport().find_world_3d()
		for field in get_tree().get_nodes_in_group("scene_light_consumers"):
			if not field is Node3D or field.get_world_3d() != view_world or not field.has_meta("scene_light_budget"):
				continue
			var receipt: Dictionary = field.get_meta("scene_light_budget")
			if receipt.get("reason", "") == "fixed_overflow":
				detail += "\n" + tr("Existing lights exceed the budget. The field uses its original lighting.")
				break
			var limits: Dictionary = receipt.get("limits", {})
			var used: Dictionary = receipt.get("used", {})
			if not limits.has("world/spot"): continue
			detail += "\n" + tr("Field budget · Spots %d/%d · Omnis %d/%d") % [
				used.get("world/spot", 0), limits["world/spot"], used.get("world/omni", 0), limits["world/omni"]]
			if (receipt.denied as Dictionary).values().any(func(reason: Variant) -> bool: return str(reason).begins_with("receiver/")):
				detail += "\n" + tr("A receiving surface has reached its light limit.")
			break
	if HighGraphics.requested() == "high" and not HighGraphics.active():
		detail += "\n" + tr("High is unavailable with the current renderer. Standard remains active.")
	var requested := str(_draft.get("reconstruction", "native"))
	var viewport := get_viewport()
	var capabilities := Reconstruction.capabilities_for_viewport(viewport)
	var active_policy := _reconstruction_preview_policy(requested, capabilities)
	var effective := str(active_policy.get("effective", "native"))
	var output_size := Reconstruction.viewport_output_size(viewport)
	var scale := float(active_policy.get("scale", 1.0))
	var input_size := Reconstruction.nominal_input_size(output_size, scale)
	detail += "\n" + tr("Reconstruction: Requested %s → Active %s") % [
		_choice_caption("reconstruction", requested), tr("Unconfirmed") if active_policy.get("execution_status", "") == "unverified_trial" \
		else _choice_caption("reconstruction", effective)]
	if output_size.x > 0 and output_size.y > 0:
		detail += "\n" + tr("Estimated 3D input: %d × %d → Output: %d × %d") % [
			input_size.x, input_size.y, output_size.x, output_size.y]
	if bool(active_policy.get("fallback", false)):
		var reason := str(active_policy.get("fallback_reason", ""))
		detail += "\n" + _reconstruction_fallback_text(requested, reason)
	# The picker and report are both in Details. Share one SDK query while visible, including the first reveal.
	var reflex := _sync_reflex_controls()
	var reflex_requested := str(reflex.requested)
	detail += "\n" + tr("Reflex: Requested %s → SDK accepted %s") % [
		_choice_caption("nvidia_reflex", reflex_requested), _choice_caption("nvidia_reflex", reflex.accepted)]
	if not reflex.available and reflex_requested != "off":
		detail += "\n" + _reflex_unavailable_text(str(reflex.reason))
	elif reflex.pending:
		detail += "\n" + tr("Reflex mode change is waiting for the next frame.")
	_graphics_info.text = detail
	_graphics_info.tooltip_text = tooltip


## VQ-07h-A7: Automatic's choice for this GPU, how far its estimate is trusted and the first-flight measurement.
## Tooltip only: the Graphics page must still fit at 1080p.
func _automatic_graphics_text() -> String:
	var report := AutoGraphicsReport.runtime(false)
	var summary := AutoGraphicsReport.player_summary(report)
	var preference := str(_draft.scene_detail)
	var scene_level := SceneDetail.level(preference, false)
	var workload := AutoCalibration.current_workload(null, scene_level)
	var estimate: String = {"measured": "measured on this GPU model", "benchmarks": "from benchmark data",
		"extrapolated": "extrapolated from a measured GPU"}.get(str(summary.estimate), "GPU not in the table")
	var text := tr("Automatic for this GPU: %s mode, %s scene detail.") % [
		tr("High") if summary.mode == "high" else tr("Standard"), tr(str(summary.scene_detail).capitalize())]
	var recommended := DisplayPreferences.first_run_defaults
	if int(recommended.get("dynamic_resolution_fps", 0)) > 0:
		text += "\n" + tr("Automatic targets %d FPS with a maximum 3D scale of %d%%. Change this in Display.") % [
			recommended.dynamic_resolution_fps, recommended.get("render_scale", 100)]
	text += "\n" + tr("GPU estimate: %s.") % tr(estimate)
	if AutoCalibration.retry_delayed(str(report.inputs.adapter), str(report.inputs.rendering_method),
			int(workload.get("pixels", 0)), workload):
		text += "\n" + tr("Not enough GPU timing samples were collected. Restart or restore graphics defaults to retry.")
	elif float(summary.measured_p95_ms) > 0.0:
		text += "\n" + tr("Measured in flight: %.1f ms of GPU time per frame (95th percentile).") % float(summary.measured_p95_ms)
	else:
		text += "\n" + tr("The next flight measures this GPU once and adjusts Automatic if needed.")
	return text


func _refresh_scene_detail_tooltip() -> void:
	var detected: Dictionary = SceneDetail.detected()
	_scene_detail_picker.tooltip_text = tr("Trees, props and model detail, from your next flight. Automatic picks a level for your GPU. Extreme draws every nearby field tree in 3D and needs a strong GPU.") \
		+ "\n" + tr("High and Extreme add detailed grass at walking-path edges.") \
		+ "\n" + tr("Low also leaves out the thin high cirrus and the soft edges of engine smoke.") \
		+ "\n" + tr("Detected: %s (%s).") % [RenderingServer.get_video_adapter_name(), tr(str(detected.reason))]


func configure_android_preview(mode: int) -> void:
	for picker: Control in [_window_picker, _resolution_picker, _vsync_picker, _update_auto_toggle, _update_channel_picker]:
		picker.get_parent().hide()
	_graphics_restart_button.hide()
	_update_status.hide()
	_update_check_button.hide()
	_update_notice.hide()
	_touch_mode = OptionButton.new()
	_touch_mode.name = "TouchStickMode"
	_touch_mode.add_item(tr("Mode 1 (throttle right)"))
	_touch_mode.add_item(tr("Mode 2 (throttle left)"))
	_touch_mode.select(mode - 1)
	_touch_mode.item_selected.connect(func(index: int) -> void: touch_mode_changed.emit(index + 1))
	_add_row(_pages[1], "Stick mode", _touch_mode)
	_pages[1].move_child(_touch_mode.get_parent(), 0)


func set_graphics_restart_available(available: bool) -> void:
	_graphics_restart_button.disabled = not available
	_graphics_restart_button.tooltip_text = tr("Softer shadows, ambient occlusion and sky reflections. Requires a Forward+ capable GPU.") \
		+ "\n" + tr("Keep your changes before restarting.") \
		if available else tr("End your flight and return Home to change graphics mode.")


func _scale_selected(index: int) -> void:
	_draft.ui_scale = float(_scale_picker.get_item_metadata(index))
	_on_presentation_option_changed()


func _scene_detail_selected(index: int) -> void:
	_draft.scene_detail = str(_scene_detail_picker.get_item_metadata(index))
	_refresh_rc_track_captions()
	_on_presentation_option_changed()


func _flag_animation_selected(index: int) -> void:
	_draft.flag_animation = str(_flag_animation_picker.get_item_metadata(index))
	_on_presentation_option_changed()


func _rc_track_selected(index: int) -> void:
	_draft.rc_track = str(_rc_track_picker.get_item_metadata(index))
	_on_presentation_option_changed()


## Automatic selects the same scenario regardless of graphics settings.
func _rc_track_automatic() -> Dictionary:
	return RcTrackOption.automatic()


## Show the scenario selected by Automatic.
func _refresh_rc_track_captions() -> void:
	if _rc_track_picker == null:
		return
	for index in _rc_track_picker.item_count:
		_rc_track_picker.set_item_text(index, _choice_caption("rc_track", _rc_track_picker.get_item_metadata(index)))
	var picked: Dictionary = _rc_track_automatic()
	_rc_track_picker.tooltip_text = tr(RC_TRACK_TOOLTIP) + "\n" + tr("Automatic (%s)") % \
		(tr("On") if bool(picked.enabled) else tr("Off"))


func _birds_selected(index: int) -> void:
	_draft.birds = str(_birds_picker.get_item_metadata(index))
	_on_presentation_option_changed()


func _runway_meadow_selected(index: int) -> void:
	_draft.runway_meadow = str(_runway_meadow_picker.get_item_metadata(index))
	_on_presentation_option_changed()


func _opaque_toggled(enabled: bool) -> void:
	_draft.opaque_panels = enabled
	_on_presentation_option_changed()


func _motion_toggled(enabled: bool) -> void:
	_draft.reduced_motion = enabled
	_update_interface_motion()


## Motion edits leave layout, theme and lighting unchanged.
func _update_interface_motion() -> void:
	_emit_presentation()
	_sync_action_buttons()


func _advanced_glass_toggled(enabled: bool) -> void:
	_draft.advanced_glass = enabled
	_on_presentation_option_changed()


func _language_selected(index: int) -> void:
	var selected := str(_language_picker.get_item_metadata(index))
	if selected == _language:
		return
	_language = selected
	language_changed.emit(_language)


func set_language_save_outcome(error: int, protected_file := false) -> void:
	_language_save_error = error
	_language_save_protected = protected_file
	if error == OK and _language_retry.has_focus() and _language_picker.is_visible_in_tree():
		_language_picker.grab_focus()
	_refresh_language_save_text()
	if error != OK and _language_status.is_visible_in_tree():
		_scroll.ensure_control_visible.call_deferred(_language_status)


func _refresh_language_save_text() -> void:
	_language_status.visible = _language_save_error != OK
	_language_retry.visible = _language_save_error != OK and _language_save_error != ERR_ALREADY_IN_USE
	_language_retry.disabled = _language_save_protected
	if _language_save_error == ERR_ALREADY_IN_USE:
		_language_status.text = tr(PROFILE_CONFLICT)
	elif _language_save_error != OK:
		_language_status.text = tr("Language applied for this session, but it could not be saved (error %d).") % _language_save_error
		_language_status.text += " " + (tr("This settings file is protected from overwrite.") if _language_save_protected \
			else tr("Check that the settings folder is writable, then retry."))
	else:
		_language_status.text = ""


func _on_presentation_option_changed() -> void:
	_refresh_scene_lights_caption()
	_emit_presentation()
	_refresh_skin_quality_caption()
	_refresh_shadow_info()
	_sync_action_buttons()
	call_deferred("_refresh_shared_theme")


func _refresh_skin_quality_caption() -> void:
	_skin_quality_picker.set_item_text(0, _choice_caption("skin_quality", "scene"))


## The current presentation choices, including an applied preview.
func presentation_snapshot() -> Dictionary:
	return _draft.duplicate(true)


func _emit_presentation(config: Dictionary = {}) -> void:
	presentation_changed.emit((config if not config.is_empty() else _draft).duplicate(true))


func _request_route(route: String, from: Control) -> void:
	route_requested.emit(route, from)


func keep_changes() -> void:
	if _trial_waiting_for_draw:
		feedback_requested.emit(&"reject")
		return
	# Input can precede the first _process after a stall. Never commit an expired preview.
	if _trial_deadline_msec > 0 and _trial_now_msec() >= _trial_deadline_msec:
		_expire_display_trial()
		return
	var err: Error = OK
	var recover_latch := _latch_recovery_failed
	if _draft != _saved or (not _calibration_reset_display_committed and (not recover_latch or _calibration_reset_pending)):
		if _calibration_reset_pending:
			err = display_preferences.save_gpu_defaults(_draft)
		elif _gpu_review_preview:
			err = display_preferences.save_adapter_review(_draft, _gpu_review_undo)
		else:
			err = display_preferences.save(_draft)
		if err != OK:
			_set_status("save_error", err)
			feedback_requested.emit(&"reject")
			return
		_gpu_review_preview = false
		recover_latch = recover_latch or str(_saved.get("ray_tracing", "off")) != "off"
		_saved = _draft.duplicate(true)
		_cancel_trial_draw_wait()
		_trial_deadline_msec = 0
		_trial_first_deadline_msec = 0
		_trial_baseline.clear()
		_calibration_reset_display_committed = _calibration_reset_pending
		# Display settings are committed even if the separate calibration file cannot be deleted. AppRoot must
		# keep that checkpoint. An unchanged retry need not rewrite this already committed display file.
		presentation_committed.emit()
	# Retry a busy marker independently of the already committed display preferences.
	_latch_recovery_failed = false
	if recover_latch and str(_saved.get("ray_tracing", "off")) == "off" \
			and display_preferences.path == Preferences.DEFAULT_PATH + ".display":
		var recovery := RayTracingAdmission.close_latch()
		if recovery != OK:
			push_warning("Could not clear ray tracing marker: " + error_string(recovery))
			_latch_recovery_failed = true
		else:
			_refresh_ray_tracing_info()
	# Only the production profile owns the calibration file (AppRoot's preferences_path + ".display").
	if _calibration_reset_pending and display_preferences.path == Preferences.DEFAULT_PATH + ".display":
		err = AutoCalibration.clear()
		if err != OK:
			_set_status("calibration_reset_error", err)
			_sync_action_buttons()
			feedback_requested.emit(&"reject")
			return
		SceneDetail.calibration = {}
		if is_inside_tree():
			SceneDetail.apply(get_viewport(), str(_draft.scene_detail))
		calibration_reset.emit(_draft.duplicate(true)) # refresh dependent effects without replaying display configuration
		_refresh_skin_quality_caption()
	_calibration_reset_pending = false
	_calibration_reset_display_committed = false
	_set_status("saved")
	_sync_action_buttons()
	feedback_requested.emit(&"saved")


func _revert() -> void:
	_gpu_review_preview = false
	_calibration_reset_pending = false
	_calibration_reset_display_committed = false
	_cancel_trial_draw_wait()
	_trial_deadline_msec = 0
	_trial_first_deadline_msec = 0
	_trial_baseline.clear()
	_draft = _saved.duplicate(true)
	_emit_presentation(_saved)
	presentation_reverted.emit()
	_refresh_graphics_info.call_deferred()
	call_deferred("_refresh_shared_theme")
	_sync_controls()
	_set_status("reverted")
	feedback_requested.emit(&"cancel")


func _expire_display_trial() -> void:
	if _gpu_review_preview:
		# Roll back the proposed detail changes as well. Keep unrelated edits in the draft.
		var proposed := display_preferences.adapter_review_changes(_gpu_review_undo)
		for key: String in proposed:
			if _draft[key] == proposed[key]:
				_draft[key] = _saved[key]
		_gpu_review_preview = false
	# The safety timer owns only display-test keys. Sound/accessibility edits
	# remain in the draft until Keep, explicit Revert or Close resolves them.
	for key: String in DISPLAY_TRIAL_KEYS:
		_draft[key] = _trial_baseline.get(key, _saved[key])
	_cancel_trial_draw_wait()
	_trial_deadline_msec = 0
	_trial_first_deadline_msec = 0
	_trial_baseline.clear()
	_emit_presentation()
	presentation_reverted.emit()
	_refresh_graphics_info.call_deferred()
	call_deferred("_refresh_shared_theme")
	_sync_controls()
	feedback_requested.emit(&"cancel")
	_set_status("expired")


func close() -> void:
	if _has_pending_changes() or _trial_deadline_msec > 0:
		_revert()
	closed.emit()
	if is_inside_tree(): # standalone use; ScreenStack owns restoration for managed screens
		_surface.close()


func _sync_controls() -> void:
	_select_metadata(_window_picker, _draft.window_mode)
	_select_metadata(_resolution_picker, _draft.window_resolution)
	_resolution_picker.disabled = _draft.window_mode == "borderless"
	_select_metadata(_fps_picker, _draft.max_fps)
	_select_metadata(_vsync_picker, _draft.vsync_mode)
	_select_metadata(_msaa_picker, _draft.msaa_3d)
	_select_metadata(_render_scale_picker, _draft.get("render_scale", 100))
	_select_metadata(_dynamic_resolution_picker, _draft.get("dynamic_resolution_fps", 0))
	_select_metadata(_reconstruction_picker, _draft.get("reconstruction", "native"))
	_sync_reconstruction_controls()
	_select_metadata(_reflex_picker, _draft.get("nvidia_reflex", NvidiaReflex.DEFAULT_MODE))
	_sync_reflex_controls()
	_select_metadata(_scene_lights_picker, _draft.scene_lights)
	_refresh_scene_lights_caption()
	_select_metadata(_scene_detail_picker, _draft.scene_detail)
	_select_metadata(_aircraft_detail_picker, _draft.get("aircraft_detail", DisplayPreferences.DEFAULTS.aircraft_detail))
	_select_metadata(_daylight_picker, _draft.get("daylight", DisplayPreferences.DEFAULTS.daylight))
	_select_metadata(_skin_quality_picker, _draft.get("skin_quality", DisplayPreferences.DEFAULTS.skin_quality))
	_refresh_skin_quality_caption()
	_select_metadata(_flag_animation_picker, _draft.get("flag_animation", DisplayPreferences.DEFAULTS.flag_animation))
	for key: String in _lens_pickers:
		_select_metadata(_lens_pickers[key], _draft.get(key, DisplayPreferences.DEFAULTS[key]))
	_mountain_rainbow_toggle.set_pressed_no_signal(_draft.get("mountain_rainbow", DisplayPreferences.DEFAULTS.mountain_rainbow))
	_select_metadata(_interactive_grass_picker, _draft.get("interactive_grass", DisplayPreferences.DEFAULTS.interactive_grass))
	_parked_enabled_toggle.set_pressed_no_signal(_draft.get("parked_enabled", DisplayPreferences.DEFAULTS.parked_enabled))
	_select_metadata(_parked_detail_picker, _draft.get("parked_detail", DisplayPreferences.DEFAULTS.parked_detail))
	_select_metadata(_balloon_model_picker, _draft.get("balloon_model", DisplayPreferences.DEFAULTS.balloon_model))
	_select_metadata(_birds_picker, _draft.get("birds", DisplayPreferences.DEFAULTS.birds))
	_select_metadata(_morning_mist_picker, _draft.get("morning_mist", DisplayPreferences.DEFAULTS.morning_mist))
	_select_metadata(_night_vision_picker, _draft.get("night_vision", DisplayPreferences.DEFAULTS.night_vision))
	_select_metadata(_tree_detail_picker, _draft.tree_detail)
	_select_metadata(_ground_detail_picker, _draft.ground_detail)
	_select_metadata(_vehicle_dirt_picker, _draft.get("vehicle_dirt", DisplayPreferences.DEFAULTS.vehicle_dirt))
	_select_metadata(_runway_meadow_picker, _draft.get("runway_meadow", DisplayPreferences.DEFAULTS.runway_meadow))
	_refresh_rc_track_captions()
	_select_metadata(_rc_track_picker, _draft.get("rc_track", DisplayPreferences.DEFAULTS.rc_track))
	_select_metadata(_shadow_quality_picker, _draft.get("shadow_quality", DisplayPreferences.DEFAULTS.shadow_quality))
	_select_metadata(_shadow_technique_picker, _draft.get("shadow_technique", DisplayPreferences.DEFAULTS.shadow_technique))
	_select_metadata(_shadow_cue_picker, _draft.get("shadow_aircraft_cue", DisplayPreferences.DEFAULTS.shadow_aircraft_cue))
	_select_metadata(_shadow_distance_picker, _draft.get("shadow_distance", DisplayPreferences.DEFAULTS.shadow_distance))
	_select_metadata(_shadow_softness_picker, _draft.get("shadow_softness", DisplayPreferences.DEFAULTS.shadow_softness))
	_select_metadata(_shadow_cloud_picker, _draft.get("shadow_cloud", DisplayPreferences.DEFAULTS.shadow_cloud))
	var ray_tracing_defaults := RayTracingSettings.default_request()
	_select_metadata(_ray_tracing_picker, _draft.get("ray_tracing", ray_tracing_defaults.ray_tracing))
	_select_metadata(_ray_tracing_quality_picker, _draft.get("ray_tracing_quality", ray_tracing_defaults.ray_tracing_quality))
	_refresh_shadow_info()
	_select_metadata(_lighting_quality_picker, "auto" if _draft.aircraft_lighting_quality_source == "inherited" else _draft.aircraft_lighting_quality)
	_lighting_vfx_toggle.set_pressed_no_signal(bool(_draft.get("aircraft_lighting_show_vfx", true)))
	_lighting_flashes_toggle.set_pressed_no_signal(bool(_draft.get("aircraft_lighting_reduced_flashes", false)))
	_select_metadata(_camera_view_picker, _draft.get("camera_view", CameraSettings.DEFAULTS.camera_view))
	_select_metadata(_camera_fov_picker, _draft.get("camera_fov", CameraSettings.DEFAULTS.camera_fov))
	_select_metadata(_camera_chase_picker, _draft.get("camera_chase_distance", CameraSettings.DEFAULTS.camera_chase_distance))
	_select_metadata(_camera_sensitivity_picker, _draft.get("camera_sensitivity", CameraSettings.DEFAULTS.camera_sensitivity))
	_select_metadata(_camera_zoom_picker, str(_draft.get("camera_zoom_law", CameraSettings.DEFAULTS.camera_zoom_law))
		if bool(_draft.get("camera_auto_zoom", CameraSettings.DEFAULTS.camera_auto_zoom)) else "off")
	_select_metadata(_camera_magnifier_picker, str(_draft.get("camera_magnifier", CameraSettings.DEFAULTS.camera_magnifier)))
	_sun_afterimage_toggle.set_pressed_no_signal(_draft.camera_sun_afterimage)
	var horizon := bool(_draft.get("camera_horizon_bias", CameraSettings.DEFAULTS.camera_horizon_bias))
	var overhead := bool(_draft.get("camera_overhead_smoothing", CameraSettings.DEFAULTS.camera_overhead_smoothing))
	_select_metadata(_camera_aids_picker, "both" if horizon and overhead else ("horizon" if horizon else ("overhead" if overhead else "off")))
	_camera_invert_toggle.set_pressed_no_signal(bool(_draft.get("camera_invert_y", CameraSettings.DEFAULTS.camera_invert_y)))
	_select_metadata(_scale_picker, _draft.ui_scale)
	_opaque_toggle.set_pressed_no_signal(bool(_draft.opaque_panels))
	_motion_toggle.set_pressed_no_signal(bool(_draft.reduced_motion))
	_select_metadata(_home_camera_picker, _draft.get("home_camera_motion", DisplayPreferences.DEFAULTS.home_camera_motion))
	_advanced_glass_toggle.set_pressed_no_signal(bool(_draft.get("advanced_glass", DisplayPreferences.DEFAULTS.advanced_glass)))
	_select_metadata(_language_picker, _language)
	_volume_slider.set_value_no_signal(float(_draft.menu_volume))
	_master_slider.set_value_no_signal(float(_draft.get("master_volume", 1.0)))
	_refresh_volume_text()
	_refresh_language_save_text()
	_sync_action_buttons()


func _reconstruction_preview_policy(requested: String, capabilities: Dictionary) -> Dictionary:
	var policy := Reconstruction.resolve(requested, capabilities)
	if is_inside_tree():
		var receipt := Reconstruction.describe(get_viewport())
		# A matching receipt reflects runtime rollback; a different draft has not
		# yet been previewed and must use its own policy.
		if str(receipt.get("requested", "")) == requested:
			return receipt
	return policy


func _current_reconstruction_failure_key() -> String:
	if not is_inside_tree():
		return ""
	var failure: Variant = get_viewport().get_meta(Reconstruction.RUNTIME_FAILURE_META, {})
	if typeof(failure) != TYPE_DICTIONARY or failure.is_empty():
		return ""
	return str(failure.get("provider", "")) + ":" + str(failure.get("reason", ""))


func _sync_reconstruction_controls(capabilities_override: Dictionary = {}) -> void:
	var viewport := get_viewport() if is_inside_tree() else null
	var capabilities := Reconstruction.capabilities_for_viewport(viewport, capabilities_override)
	_reconstruction_failure_key = _current_reconstruction_failure_key()
	var high_active := bool(capabilities.high)
	# After a temporal reset failure, allow Native selection even when no other
	# reconstruction provider is available on this renderer.
	var reset_latched: bool = capabilities.get("metalfx_temporal_reason", "") == "metalfx_history_reset_unavailable"
	_reconstruction_picker.disabled = not Reconstruction.options_available(capabilities) and not reset_latched
	_reconstruction_picker.tooltip_text = tr("Choose a reconstruction option available in High graphics. Check distant aircraft detail in motion.") if high_active \
		else tr("Restart in High from Home to use reconstruction.")
	if reset_latched:
		_reconstruction_picker.tooltip_text = _reconstruction_unavailable_text("metalfx_temporal", "metalfx_history_reset_unavailable")
	elif bool(capabilities.get("metalfx_spatial", false)) or bool(capabilities.get("metalfx_temporal", false)):
		_reconstruction_picker.tooltip_text = tr("MetalFX is an experimental Mac option. Compare distant aircraft detail in motion.")
	_reconstruction_picker.tooltip_text += "\n" + tr("At 1080p, Quality uses about 1280 × 720 3D input; Performance uses 960 × 540. Quality keeps more input detail than Balanced or Performance. Lower input may soften distant detail; compare while moving.")
	# The closed picker may clip a long option; keep its full name available.
	_reconstruction_picker.tooltip_text += "\n" + _choice_caption("reconstruction", _draft.get("reconstruction", "native"))
	for index: int in _reconstruction_picker.item_count:
		var mode := str(_reconstruction_picker.get_item_metadata(index))
		var status := Reconstruction.option_status(mode, capabilities)
		var is_unavailable := not bool(status.available)
		_reconstruction_picker.set_item_disabled(index, is_unavailable)
		_reconstruction_picker.set_item_text(index, _choice_caption("reconstruction", mode)
			+ (" — " + tr("Unavailable") if is_unavailable else ""))
		_reconstruction_picker.set_item_tooltip(index, _reconstruction_option_tooltip(mode, str(status.reason)))
	var policy := _reconstruction_preview_policy(str(_draft.get("reconstruction", "native")), capabilities)
	var strength := float(_draft.get("fsr2_sharpness", DisplayPreferences.DEFAULTS.fsr2_sharpness))
	_fsr2_sharpness_slider.set_value_no_signal(strength)
	_fsr2_sharpness_slider.editable = high_active and policy.provider in ["fsr2", "fsr3"]
	_fsr2_sharpness_slider.focus_mode = Control.FOCUS_ALL if _fsr2_sharpness_slider.editable else Control.FOCUS_NONE
	_fsr2_sharpness_value.text = tr("Off") if is_zero_approx(strength) else "%d %%" % roundi(strength * 100.0)
	var requested_mode := str(_draft.get("reconstruction", "native"))
	var requested_provider := str(Reconstruction.MODE_PROVIDERS.get(requested_mode, ""))
	if policy.provider == "dlss":
		_fsr2_sharpness_slider.tooltip_text = tr("DLSS controls its own reconstruction sharpness. This saved FSR value is kept for FSR2 or FSR3.")
	elif policy.provider in Reconstruction.MetalFX.PROVIDERS:
		_fsr2_sharpness_slider.tooltip_text = tr("MetalFX does not use FSR sharpness. Your saved value is kept.")
	elif requested_provider == "dlss" and policy.fallback:
		_fsr2_sharpness_slider.tooltip_text = tr("FSR sharpness is inactive while Native is active. This saved value stays for FSR2 or FSR3. DLSS controls sharpness when it is active.")
	elif policy.provider in ["fsr2", "fsr3"]:
		_fsr2_sharpness_slider.tooltip_text = tr("0% disables FSR sharpening. Higher values sharpen edges but can exaggerate halos and shimmer.")
	else:
		_fsr2_sharpness_slider.tooltip_text = tr("Native rendering does not use FSR sharpness. This saved value is kept for FSR2 or FSR3.")
	_msaa_picker.disabled = bool(policy.temporal)
	# FSR, DLSS and MetalFX choose their own input size; the saved render scale returns with Native.
	_render_scale_picker.disabled = str(policy.provider) != "native"
	_render_scale_picker.tooltip_text = tr("FSR, DLSS and MetalFX set their own render scale. Your choice returns with Native reconstruction.") \
		if _render_scale_picker.disabled \
		else tr("Renders the 3D view at a lower resolution and enlarges it. Lower values raise the frame rate on integrated graphics; the image becomes softer.")
	_msaa_picker.tooltip_text = tr("Temporal reconstruction provides antialiasing. Your MSAA choice returns with Native rendering.") if _msaa_picker.disabled \
		else tr("Higher antialiasing smooths edges at a higher GPU cost. VSync reduces tearing; a frame limit can save power. Test what feels smooth on your display.")
	_sync_dynamic_resolution_controls(viewport, policy)


func _sync_dynamic_resolution_controls(viewport: Viewport, policy: Dictionary) -> void:
	var reason := ""
	var completed_gpu := FlightDynamicResolution.supports(viewport)
	# The viewport is only available after the settings screen enters the tree.
	_dynamic_resolution_caption.text = tr("Dynamic resolution (experimental)") if completed_gpu else tr("Dynamic resolution")
	_dynamic_resolution_picker.accessibility_name = _dynamic_resolution_caption.text
	var compatibility := not completed_gpu and FlightDynamicResolution.supports_compatibility(viewport)
	var floor_percent := FlightCompatibilityResolution.MIN_SCALE_PERCENT if compatibility else FlightDynamicResolution.MIN_SCALE_PERCENT
	if not completed_gpu and not compatibility:
		reason = tr("Dynamic resolution is unavailable on this renderer and GPU.")
	elif str(policy.provider) != "native":
		reason = tr("Dynamic resolution requires Native reconstruction.")
	elif int(_draft.render_scale) <= floor_percent:
		reason = tr("Choose a 3D render scale above %d%% to allow dynamic resolution.") % floor_percent
	var window := viewport as Window
	var refresh := DisplayServer.screen_get_refresh_rate(window.current_screen) if window != null else -1.0
	_update_resolution_targets(viewport, reason, compatibility, refresh)


func _update_resolution_targets(viewport: Viewport, reason: String, compatibility: bool, refresh: float) -> void:
	var selected := int(_draft.dynamic_resolution_fps)
	var recommended := int(DisplayPreferences.first_run_defaults.get("dynamic_resolution_fps", 0))
	var explanation := reason
	var source := "rendered_frame_interval" if compatibility else "completed_gpu"
	var method := tr("Draw intervals") if compatibility else tr("Completed GPU frames")
	var hint := tr("%s. Flight target %s. Maximum 3D scale %d%%.") % [
		method, _choice_caption("dynamic_resolution_fps", selected), int(_draft.render_scale)]
	var highest_available := 0
	var first_blocker := ""
	for index: int in _dynamic_resolution_picker.item_count:
		var target := int(_dynamic_resolution_picker.get_item_metadata(index))
		var blocker := reason
		if target > 0 and blocker.is_empty():
			var limit := FlightDynamicResolution.Policy.pacing_reason(target, int(_draft.max_fps),
				_draft.vsync_mode == "enabled", refresh)
			if limit == "target_exceeds_frame_cap":
				blocker = tr("Raise the frame limit to at least %d FPS or choose a lower target.") % target
			elif limit == "target_exceeds_refresh_rate":
				blocker = tr("This target exceeds the display refresh rate with VSync on.")
		var unavailable := target > 0 and not blocker.is_empty()
		var caption := _choice_caption("dynamic_resolution_fps", target)
		if not unavailable:
			highest_available = maxi(highest_available, target)
			if target > 0 and target == recommended:
				caption = tr("%d FPS (recommended)") % target
		_dynamic_resolution_picker.set_item_disabled(index, unavailable)
		_dynamic_resolution_picker.set_item_text(index, caption + (" — " + tr("Unavailable") if unavailable else ""))
		_dynamic_resolution_picker.set_item_tooltip(index, blocker if unavailable else "")
		if unavailable and first_blocker.is_empty():
			first_blocker = blocker
		if unavailable and selected == target:
			explanation = blocker
	_dynamic_resolution_picker.disabled = highest_available == 0 and selected == 0
	if _dynamic_resolution_picker.disabled:
		explanation = first_blocker
	if explanation.is_empty():
		if selected == 0:
			explanation = tr("3D scale stays at %d%%. Choose an FPS target to let it adjust in flight.") % _draft.render_scale
		else:
			explanation = tr("In flight, the 3D scale changes automatically up to a maximum of %d%%.") % _draft.render_scale
		if highest_available >= 60 and selected <= 60:
			explanation += " " + tr("30 FPS favors detail. 60 FPS favors smoother motion.")
	else:
		hint = explanation
	_dynamic_resolution_help.text = explanation
	_dynamic_resolution_picker.accessibility_description = explanation
	if selected > 0 and reason.is_empty() and is_instance_valid(viewport):
		var result: Dictionary = viewport.get_meta(FlightDynamicResolution.Policy.LAST_STATUS_META, {})
		if result.get("target_fps") == selected and result.get("source") == source \
				and is_equal_approx(float(result.get("saved_ceiling", -1)), _draft.render_scale * 0.01):
			hint += "\n" + _resolution_result_text(str(result.get("reason", "")))
	_dynamic_resolution_picker.tooltip_text = hint


func _resolution_result_text(reason: String) -> String:
	match reason:
		"no_measured_gain": return tr("The last reduction did not improve pacing. The previous scale was restored.")
		"trial_timeout": return tr("The last trial timed out without enough draws. The previous scale was restored.")
		"trial_interrupted": return tr("The last trial lost draw continuity. The previous scale was restored.")
		"no_legal_scale_range": return tr("The last output size left no distinct lower resolution.")
		"target_exceeds_frame_cap": return tr("The last flight was limited by the frame cap.")
		"target_exceeds_refresh_rate": return tr("VSync limited the last flight to the display refresh rate.")
		"viewport_owner_changed": return tr("Another graphics setting took control of the 3D scale.")
		"apply_timeout", "apply_unverified": return tr("The renderer did not confirm the requested resolution in time.")
		_: return tr("The last flight lacked reliable GPU timing. Dynamic resolution stopped.")


func _sync_reflex_controls() -> Dictionary:
	var requested := str(_draft.get("nvidia_reflex", NvidiaReflex.DEFAULT_MODE))
	var status := NvidiaReflex.describe(requested)
	_reflex_picker.tooltip_text = tr("NVIDIA Reflex can reduce rendering latency on supported NVIDIA hardware. Boost also requests higher GPU clocks.")
	if not status.available:
		_reflex_picker.tooltip_text += "\n" + _reflex_unavailable_text(str(status.reason))
	for index: int in _reflex_picker.item_count:
		var mode := str(_reflex_picker.get_item_metadata(index))
		var option := NvidiaReflex.option_status(mode, status)
		var unavailable := not bool(option.available)
		_reflex_picker.set_item_disabled(index, unavailable)
		_reflex_picker.set_item_text(index, _choice_caption("nvidia_reflex", mode)
			+ (" — " + tr("Unavailable") if unavailable else ""))
		_reflex_picker.set_item_tooltip(index, _reflex_unavailable_text(str(option.reason)) if unavailable else "")
	return status


func _reflex_unavailable_text(reason: String) -> String:
	match reason:
		"support_missing": return tr("NVIDIA Reflex is not included in this game build.")
		"runtime_failure": return tr("NVIDIA Reflex could not continue in this graphics session. Your saved choice is kept.")
		"status_invalid": return tr("NVIDIA Reflex status is unavailable. Your saved choice is kept.")
	return tr("The current graphics session does not report NVIDIA Reflex support. Your saved choice is kept.")


func _reconstruction_option_tooltip(mode: String, reason: String) -> String:
	var provider := str(Reconstruction.MODE_PROVIDERS.get(mode, ""))
	if not reason.is_empty():
		if reason == "high_profile_inactive":
			return tr("Restart in High from Home to use reconstruction.")
		return _reconstruction_unavailable_text(provider, reason)
	if not is_inside_tree():
		return ""
	var output_size := Reconstruction.viewport_output_size(get_viewport())
	if output_size.x <= 0 or output_size.y <= 0:
		return ""
	var policy := Reconstruction.resolve(mode, Reconstruction.runtime_capabilities())
	var input_size := Reconstruction.nominal_input_size(output_size, float(policy.scale))
	if provider == "native":
		return tr("Native keeps full-resolution 3D input and uses your MSAA choice.")
	if is_equal_approx(float(policy.scale), 1.0):
		return tr("%s keeps full-resolution 3D input and provides antialiasing. Your MSAA choice returns with Native rendering.") % _choice_caption("reconstruction", mode)
	return tr("%s renders 3D at about %d × %d while output stays %d × %d. Lower input may soften distant detail; compare while moving.") % [
		_choice_caption("reconstruction", mode), input_size.x, input_size.y,
		output_size.x, output_size.y]


func _reconstruction_unavailable_text(provider: String, reason: String) -> String:
	if provider in Reconstruction.MetalFX.PROVIDERS:
		if reason == "metalfx_history_reset_unavailable":
			return tr("MetalFX Temporal returned to Native after a camera change. Select Native before retrying.")
		if reason in ["metalfx_scale_out_of_range", "metalfx_invalid_scale_limits"]:
			return tr("This MetalFX input scale is unavailable on the current device.")
		if reason == "metalfx_trial_disabled": # DT-MAC-07a: only Temporal remains a trial
			return tr("MetalFX requires an explicitly enabled Metal trial on a supported Mac.")
		return tr("This reconstruction option is unavailable in the current graphics session.")
	if reason == "engine_mode_missing":
		return tr("The current game build does not offer %s reconstruction.") % str({
			"fsr2": "FSR2", "fsr3": "FSR3", "dlss": "DLSS"}.get(provider, "this"))
	match reason:
		"fsr3_support_missing": return tr("FSR3 support is not included in this game build.")
		"fsr3_unavailable": return tr("The current graphics session does not report FSR3 support.")
		"fsr3_runtime_failure": return tr("FSR3 could not continue in this graphics session.")
		"dlss_support_missing": return tr("DLSS support is not included in this game build.")
		"dlss_unavailable": return tr("The current graphics session does not report DLSS support.")
		"dlss_runtime_failure": return tr("DLSS could not continue in this graphics session.")
		"fsr2_unavailable": return tr("The current graphics session does not offer FSR2.")
	match provider:
		"fsr2": return tr("The current graphics session does not offer FSR2.")
		"fsr3": return tr("The current graphics session does not report FSR3 support.")
		"dlss": return tr("The current graphics session does not report DLSS support.")
	return tr("This reconstruction option is unavailable in the current graphics session.")


func _reconstruction_fallback_text(mode: String, reason: String) -> String:
	var provider := str(Reconstruction.MODE_PROVIDERS.get(mode, ""))
	if reason == "high_profile_inactive":
		return tr("High graphics is not active. Native rendering is active; restart in High to use your saved choice.")
	var unavailable := _reconstruction_unavailable_text(provider, reason)
	return tr("%s Native rendering is active, and your saved choice is kept.") % unavailable


func _has_pending_changes() -> bool:
	return _draft != _saved or _calibration_reset_pending


func _sync_action_buttons() -> void:
	var dirty := _has_pending_changes()
	if _gpu_review_button != null:
		var review := not display_preferences.adapter_review_changes().is_empty()
		var undo := not display_preferences.adapter_review_changes(true).is_empty()
		_gpu_review_button.visible = review or undo
		_gpu_review_button.disabled = dirty
		_gpu_review_button.text = "Undo GPU settings change" if undo else "Preview new GPU settings"
	var focus_was_on_action := false
	var focus_was_on_keep := false
	if is_inside_tree():
		var focused := get_viewport().gui_get_focus_owner()
		focus_was_on_action = focused == _keep_button or focused == _revert_button
		focus_was_on_keep = focused == _keep_button
	_keep_button.disabled = (not dirty and not _latch_recovery_failed) or _trial_waiting_for_draw
	_revert_button.disabled = not dirty
	if not dirty and focus_was_on_action and (not focus_was_on_keep or _keep_button.disabled):
		_grab_settings_focus(_close_button)
	elif dirty and _trial_waiting_for_draw and focus_was_on_keep:
		_grab_settings_focus(_revert_button)
	if dirty and _trial_deadline_msec <= 0 and _status_state in ["saved", "reverted"]:
		_set_status("instructions")
	elif _status_state == "instructions":
		_refresh_status_text() # the instructions say whether there is anything to keep
	if _trial_deadline_msec <= 0 and _status_state == "trial":
		_set_status("instructions")


func _should_stack_rows() -> bool:
	return ScreenTheme.text_scale > 1.25 or (_surface != null and _surface.size.x < 960.0)


func _update_layout() -> void:
	if _surface == null or _layout_panel == null:
		return
	var compact_height := ScreenTheme.text_scale >= 1.75 and _surface.size.y <= 600.0
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focus_on_category_button := false
	for category_button: Button in _category_buttons:
		if focused == category_button:
			focus_on_category_button = true
			break
	var transfer_category_focus := (compact_height and focus_on_category_button) \
		or (not compact_height and focused == _category_picker)
	var selected_category := clampi(_category_picker.selected, 0, _category_buttons.size() - 1)
	_fit_status()
	var tight_spacing := ScreenTheme.text_scale >= 1.75 and _surface.size.y <= 720.0
	var gutter := 16.0 if tight_spacing else 24.0
	_layout_center.offset_left = gutter
	_layout_center.offset_top = gutter
	_layout_center.offset_right = -gutter
	_layout_center.offset_bottom = -gutter
	_layout_shell.add_theme_constant_override("separation", 4 if tight_spacing else 12)
	if tight_spacing:
		var panel_style := _surface.theme.get_stylebox("panel", "SettingsPanel").duplicate() as StyleBoxFlat
		panel_style.content_margin_top = 12
		panel_style.content_margin_bottom = 12
		_layout_panel.add_theme_stylebox_override("panel", panel_style)
	else:
		_layout_panel.remove_theme_stylebox_override("panel")
	var available: Vector2 = _surface.size - Vector2(gutter * 2.0, gutter * 2.0)
	# Give the full 1080p Graphics page room without shrinking its controls or
	# text. Smaller viewports still fit within their available height and scroll.
	_layout_panel.custom_minimum_size = Vector2(minf(800.0, maxf(0.0, available.x)), minf(1024.0, maxf(0.0, available.y)))
	_refresh_graphics_info()
	_sync_reconstruction_controls()
	var stack_rows := _should_stack_rows()
	# Two rows of tabs when stacked, as with four categories: a third row would leave the page no room at 200 % text.
	_categories.columns = ceili(CATEGORIES.size() / 2.0) if stack_rows else CATEGORIES.size()
	_categories.visible = not compact_height
	_category_picker.visible = compact_height
	if transfer_category_focus:
		_grab_settings_focus(_category_picker if compact_height else _category_buttons[selected_category])
	_destinations.vertical = stack_rows
	for row: BoxContainer in _rows:
		row.vertical = stack_rows
		row.add_theme_constant_override("separation", 8 if stack_rows else 24)
		var input := row.get_child(1) as Control
		if input is OptionButton or input.name in ["VolumeControl", "MasterVolumeControl", "Fsr2SharpnessControl"]:
			input.custom_minimum_size.x = minf(300.0 * ScreenTheme.text_scale, _layout_panel.custom_minimum_size.x - 64.0)
			input.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if stack_rows else Control.SIZE_SHRINK_END
		else:
			row.vertical = false


func _refresh_shared_theme() -> void:
	if is_instance_valid(_surface):
		_surface.theme = ScreenTheme.build()
		_update_layout()


func _refresh_translated_text() -> void:
	for index: int in CATEGORIES.size():
		_category_picker.set_item_text(index, tr(CATEGORIES[index]))
	for entry: Dictionary in _localized_controls:
		var control: Control = entry.control
		if entry.has("property"):
			control.set(entry.property, tr(str(entry.source)))
		elif control is Button or control is Label:
			control.text = tr(str(entry.source))
	if _window_picker != null:
		_window_picker.set_item_text(0, tr("Windowed"))
		_window_picker.set_item_text(1, tr("Borderless fullscreen"))
	if _touch_mode != null:
		_touch_mode.set_item_text(0, tr("Mode 1 (throttle right)"))
		_touch_mode.set_item_text(1, tr("Mode 2 (throttle left)"))
	if _update_channel_picker != null:
		for index: int in _update_channel_picker.item_count:
			_update_channel_picker.set_item_text(index, _update_channel_caption(str(_update_channel_picker.get_item_metadata(index))))
	_refresh_update_status_text()
	_refresh_telemetry_status_text()
	for entry: Array in [[_resolution_picker, "window_resolution"], [_fps_picker, "max_fps"], [_vsync_picker, "vsync_mode"], [_msaa_picker, "msaa_3d"], [_render_scale_picker, "render_scale"], [_reconstruction_picker, "reconstruction"], [_reflex_picker, "nvidia_reflex"], [_scene_lights_picker, "scene_lights"], [_scene_detail_picker, "scene_detail"], [_aircraft_detail_picker, "aircraft_detail"], [_flag_animation_picker, "flag_animation"], [_birds_picker, "birds"], [_balloon_model_picker, "balloon_model"], [_parked_detail_picker, "parked_detail"], [_runway_meadow_picker, "runway_meadow"], [_tree_detail_picker, "tree_detail"], [_ground_detail_picker, "ground_detail"], [_rc_track_picker, "rc_track"],
			[_interactive_grass_picker, "interactive_grass"], [_vehicle_dirt_picker, "vehicle_dirt"], [_daylight_picker, "daylight"], [_morning_mist_picker, "morning_mist"], [_night_vision_picker, "night_vision"], [_skin_quality_picker, "skin_quality"], [_shadow_quality_picker, "shadow_quality"], [_shadow_technique_picker, "shadow_technique"],
			[_shadow_cue_picker, "shadow_aircraft_cue"], [_shadow_distance_picker, "shadow_distance"], [_shadow_softness_picker, "shadow_softness"], [_shadow_cloud_picker, "shadow_cloud"],
			[_ray_tracing_picker, "ray_tracing"], [_ray_tracing_quality_picker, "ray_tracing_quality"],
			[_lighting_quality_picker, "aircraft_lighting_quality"], [_home_camera_picker, "home_camera_motion"],
			[_camera_view_picker, "camera_view"], [_camera_fov_picker, "camera_fov"], [_camera_zoom_picker, "camera_zoom"], [_camera_magnifier_picker, "camera_magnifier"], [_camera_aids_picker, "camera_aids"], [_camera_chase_picker, "camera_chase_distance"], [_camera_sensitivity_picker, "camera_sensitivity"]]:
		var picker: OptionButton = entry[0]
		for index: int in picker.item_count:
			picker.set_item_text(index, _choice_caption(entry[1], picker.get_item_metadata(index)))
	for key: String in _lens_pickers:
		var lens_picker: OptionButton = _lens_pickers[key]
		for index: int in lens_picker.item_count:
			lens_picker.set_item_text(index, _choice_caption(key, lens_picker.get_item_metadata(index)))
	_refresh_scene_lights_caption()
	_refresh_graphics_info()
	_refresh_rc_track_captions()
	_refresh_shadow_group_button()
	_refresh_shadow_technique_tooltip()
	_refresh_shadow_info()
	_sync_reconstruction_controls()
	for entry: Dictionary in _localized_tooltips:
		entry.control.tooltip_text = tr(str(entry.source))
	_refresh_scene_detail_tooltip()
	set_graphics_restart_available(not _graphics_restart_button.disabled)
	if _status != null:
		_refresh_status_text()
	_refresh_volume_text()
	_refresh_language_save_text()


## DT-UPD-04a: AppRoot's update preferences and status (see _update_state); never emits a change.
func set_update_state(state: Dictionary) -> void:
	_update_state = state.duplicate(true)
	var status: Dictionary = _update_state.get("status", {})
	_update_auto_toggle.set_pressed_no_signal(bool(_update_state.get("check_automatically", true)))
	var channel := str(_update_state.get("channel", ""))
	if not channel in UpdateCheck.CHANNELS:
		channel = str(status.get("channel", UpdateCheck.CHANNEL_STABLE))
	_select_metadata(_update_channel_picker, channel)
	_update_check_button.disabled = str(status.get("kind", "")) == "unavailable" or bool(status.get("checking", false))
	_refresh_update_status_text()


func _emit_update_preferences(channel_changed: bool) -> void:
	var channel := str(_update_state.get("channel", ""))
	if channel_changed and _update_channel_picker.selected >= 0:
		channel = str(_update_channel_picker.get_item_metadata(_update_channel_picker.selected))
	_update_state.channel = channel
	_update_state.check_automatically = _update_auto_toggle.button_pressed
	update_preferences_changed.emit(_update_auto_toggle.button_pressed, channel)


func _update_channel_caption(channel: String) -> String:
	return tr("Preview releases") if channel == UpdateCheck.CHANNEL_PREVIEW else tr("Stable releases")


func _refresh_update_status_text() -> void:
	if _update_status == null:
		return
	var status: Dictionary = _update_state.get("status", {})
	var version := str(status.get("version", ""))
	var size := int(status.get("size", 0))
	var last := int(status.get("last_success_unix", 0))
	var kind := str(status.get("kind", UpdateCheck.STATUS_NOT_CHECKED))
	var lines := PackedStringArray()
	if bool(status.get("checking", false)):
		lines.append(tr("Checking for updates…"))
	elif kind == "unavailable":
		lines.append(tr("Update checks are only available in released builds."))
	elif kind == UpdateCheck.STATUS_CURRENT:
		lines.append(tr("You're using the latest version on this channel. Last checked: %s.") % _local_time(last) if last > 0
			else tr("You're using the latest version on this channel."))
	elif kind == UpdateCheck.STATUS_AVAILABLE:
		lines.append(tr("Version %s is available (%s download).") % [version, UpdateCheck.format_bytes(size)] if size > 0
			else tr("Version %s is available.") % version)
	elif kind == UpdateCheck.STATUS_NO_PACKAGE:
		lines.append(tr("Version %s is available, but it has no package for this system.") % version)
	elif kind == UpdateCheck.STATUS_FAILED:
		lines.append(tr("Could not check for updates. Last successful check: %s.") % _local_time(last) if last > 0
			else tr("Could not check for updates. No check has succeeded yet."))
	else:
		lines.append(tr("Updates have not been checked yet."))
	if bool(_update_state.get("cooldown", false)):
		lines.append(tr("Wait a moment before checking again."))
	var save_error := int(_update_state.get("save_error", OK))
	if save_error == ERR_ALREADY_IN_USE:
		lines.append(tr(PROFILE_CONFLICT))
	elif save_error != OK:
		lines.append(tr("Could not save update preferences (error %d).") % save_error)
	_update_status.text = "\n".join(lines)


## TELEM-03: AppRoot's telemetry state (see _telemetry_state); never emits a change.
func set_telemetry_state(state: Dictionary) -> void:
	_telemetry_state = state.duplicate(true)
	var current := str(_telemetry_state.get("state", "unavailable"))
	var reason := str(_telemetry_state.get("reason", ""))
	_telemetry_toggle.set_pressed_no_signal(current == "on")
	# Unavailable builds, unreviewed languages and a suspended service cannot be switched on from here.
	_telemetry_toggle.disabled = current == "unavailable" or reason in ["locale", "suspended"]
	_telemetry_disclosure.visible = not _telemetry_toggle.disabled and current != "on"
	_telemetry_preview_button.disabled = current == "unavailable"
	_telemetry_notice_button.disabled = current == "unavailable"
	_refresh_telemetry_status_text()


func _refresh_telemetry_status_text() -> void:
	if _telemetry_status == null:
		return
	var current := str(_telemetry_state.get("state", "unavailable"))
	var reason := str(_telemetry_state.get("reason", ""))
	var lines := PackedStringArray()
	if current == "unavailable":
		lines.append(tr("Telemetry is not available in this build."))
	elif current == "on":
		lines.append(tr("Telemetry is on for this launch. Batches sent this session: %d.") % int(_telemetry_state.get("sent", 0)))
	elif current == "ask":
		lines.append(tr("Telemetry is off until you choose."))
	elif reason == "locale":
		lines.append(tr("Telemetry is off: it is not offered in this language yet. Switch to English or Spanish to choose."))
	elif reason == "suspended":
		lines.append(tr("The receiving service paused telemetry, so it is off until you restart the simulator."))
	elif reason == "unreadable":
		lines.append(tr("The saved telemetry choice could not be read, so telemetry is off."))
	else:
		lines.append(tr("Telemetry is off."))
	var save_error := int(_telemetry_state.get("save_error", OK))
	if save_error != OK:
		lines.append(tr("Could not save the telemetry choice (error %d). It applies to this session; check it again after restarting.") % save_error)
	_telemetry_status.text = "\n".join(lines)


## "2026-11-17 14:03" in the system's time zone.
static func _local_time(unix: int) -> String:
	var bias_s := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	return Time.get_datetime_string_from_unix_time(unix + bias_s, true).substr(0, 16)


func _set_localized_tooltip(control: Control, source: String) -> void:
	control.tooltip_text = tr(source)
	_localized_tooltips.append({"control": control, "source": source})


func _label(source: String, variation: String, wrap := false) -> Label:
	var label := Widgets.label(source, variation, wrap, false)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = tr(source)
	_localized_controls.append({"control": label, "source": source})
	return label


func _button(source: String, variation := "", node_name := "") -> Button:
	var button := Widgets.button(tr(source), variation, node_name)
	button.focus_entered.connect(func() -> void: _reveal_focused_control.call_deferred())
	button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_localized_controls.append({"control": button, "source": source})
	return button


## UI-40e: keyboard/gamepad users see the same explanation a mouse user gets as a tooltip.
func _on_focus_changed(focused: Control) -> void:
	var description := ""
	if focused != null and _scroll != null and _scroll.is_ancestor_of(focused):
		description = focused.tooltip_text
		if description.is_empty() and focused.get_parent() != null:
			description = (focused.get_parent() as Control).tooltip_text if focused.get_parent() is Control else ""
	if description == _focus_description:
		return
	_focus_description = description
	_refresh_status_text()
	_reveal_after_status_change()


## The status line can change height with the description; keep the focused control in view once layout settles.
func _reveal_after_status_change(frames_left := 2) -> void:
	if not is_inside_tree():
		return
	_reveal_focused_control()
	var next := _reveal_after_status_change.bind(frames_left - 1)
	if frames_left > 0 and not get_tree().process_frame.is_connected(next):
		get_tree().process_frame.connect(next, CONNECT_ONE_SHOT)


func _set_status(state: String, value := 0) -> void:
	_status_state = state
	_status_value = value
	if state == "save_error":
		_save_error = value
	elif state in ["saved", "reverted", "calibration_reset_error"]:
		_save_error = OK
	_refresh_status_text()


func _fit_status() -> void:
	# Long translations and large text must leave space for both the focused row and the actions.
	_status_scroll.custom_minimum_size.y = minf(_status.size.y, floorf(_surface.size.y * 0.2))


# Let a picker or a remapped UI action consume the input first, before Screen handles unused keys.
func _shortcut_input(event: InputEvent) -> void:
	if not _status_scroll.is_visible_in_tree() or not _status_scroll.get_v_scroll_bar().visible:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not _surface.is_ancestor_of(focused) or (focused is OptionButton and focused.get_popup().visible):
		return
	var direction := 0
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_PAGEUP:
			direction = -1
		elif event.keycode == KEY_PAGEDOWN:
			direction = 1
	elif event is InputEventJoypadButton and event.pressed and event.device == UiInput.selected_gamepad_id():
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			direction = -1
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			direction = 1
	if direction != 0:
		_status_scroll.scroll_vertical += direction * maxi(1, int(_status_scroll.size.y * 0.75))
		get_viewport().set_input_as_handled()


func _refresh_status_text() -> void:
	if _status == null:
		return
	var previous := _status.text
	match _status_state:
		"trial", "save_error": _status.text = ""
		"preparing_trial": _status.text = tr("Preparing display preview…")
		"expired": _status.text = tr("Display settings restored. Your other changes are still unsaved.") if _has_pending_changes() \
			else tr("Display test expired. Saved settings restored.")
		"saved":
			_status.text = tr("Settings saved.")
			if _latch_recovery_failed:
				_status.text += " " + tr("Ray tracing is unavailable.") + " " + tr("Check that the settings folder is writable, then retry.")
		"calibration_reset_error": _status.text = tr("Settings saved, but automatic graphics could not be reset (error %d). Keep changes retries.") % _status_value
		"reverted": _status.text = tr("Changes reverted. Saved settings restored.")
		# UI-36 (UI-30 SC-1): one transaction, stated plainly; Keep changes is the only commit.
		# UI-40e: with an option focused, its explanation replaces the idle note (same line, no layout shift).
		_: _status.text = tr("Unsaved preview: Keep changes saves it, Close discards it.") if _has_pending_changes() \
			else _focus_description if not _focus_description.is_empty() \
			else tr("Changes preview at once. Keep changes saves them; Close discards them.")
	if _save_error != OK:
		var message := tr(PROFILE_CONFLICT) if _save_error == ERR_ALREADY_IN_USE else tr("Could not save settings (error %d).") % _save_error
		_status.text = message + ("\n" + _status.text if not _status.text.is_empty() else "")
	if _trial_deadline_msec > 0 and not _trial_waiting_for_draw:
		_status.text += ("\n" if not _status.text.is_empty() else "") + tr("Keep the display test within %d seconds.") % _trial_remaining_seconds
	if previous != _status.text:
		_status_scroll.scroll_vertical = 0


func _select_metadata(picker: OptionButton, value: Variant) -> void:
	for index: int in picker.item_count:
		if picker.get_item_metadata(index) == value:
			picker.select(index)
			return
	if value is float:
		for index: int in picker.item_count:
			if is_equal_approx(float(picker.get_item_metadata(index)), value):
				picker.select(index)
				return

