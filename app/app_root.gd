# Entry point (MENU-PLAN §8/§9, steps UI-01a/01b/01d). It decides the route before loading any menu:
# - --input-report[=path]: standalone input diagnostics (F1), no field, flight or preferences;
# - user arguments after `--` (--trace, --capture, --frametimes, --scripted, --inspect, --quick-flight, ...):
#   the flight scene starts at once in English, without player settings; manual approaches also load controller profiles;
# - no user arguments: the Home screen in the saved language (English by default, whatever the OS locale);
#   Fly creates the flight scene with the aircraft chosen on Home (remembered in the settings), Quit closes the app.
#   The direct route flies `--aircraft=<id>` or the Ugly Stik (main.gd reads it).
# The flight lives under this node: Esc (or losing focus) opens the pause menu over it (UI-02), and "End flight"
# frees it and shows Home again (UI-03). Menus hold the session; continuing is always an explicit action.
extends Node

const ScreenStack := preload("res://ui/screen_stack.gd")
const NativeFallback := preload("res://app_state/native_fallback.gd")
const Home := preload("res://ui/home.gd")
const HomeScene := preload("res://ui/home_scene.gd")
const FireworkChoice := preload("res://app_state/firework_choice.gd")
const ToyLoadStore := preload("res://app_state/toy_load_store.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const HomePreviewResources := preload("res://ui/home_preview_resources.gd")
const HomePreviewGeometry := preload("res://ui/home_preview_geometry.gd")
const FlightLoading := preload("res://ui/flight_loading.gd")
const FlightSceneLoad := preload("res://ui/flight_scene_load.gd")
const HomePreviewStream := preload("res://ui/home_preview_stream.gd")
const HomeFlightPreparation := preload("res://ui/home_flight_preparation.gd")
const FieldLoader = preload("res://data/field_loader.gd")
const Landscapes = preload("res://landscapes/catalog.gd")
const UiInput := preload("res://ui/ui_input.gd")
const ControllerService := preload("res://input/controller_service.gd")
const ControllerActions := preload("res://input/controller_actions.gd")
const ControllerPrompts := preload("res://ui/controller_prompts.gd")
const Preferences := preload("res://app_state/preferences.gd")
const TraceRecovery := preload("res://ui/trace_recovery.gd")
const HeldKeys := preload("res://ui/held_keys.gd")
const WindPresets := preload("res://ui/wind_presets.gd") # UI-40q
const RadioMenu := preload("res://input/radio_menu.gd")
const RadioMenuInput := preload("res://ui/radio_menu_input.gd")
const RadioMenuSetup := preload("res://ui/radio_menu_setup.gd")
const UpdateChecker := preload("res://app_state/update_checker.gd")
const UpdateCheck := preload("res://app_state/update_check.gd")
const TelemetryService := preload("res://telemetry/telemetry_service.gd")
const TelemetryRelease := preload("res://telemetry/telemetry_release.gd")
const TelemetryPolicy := preload("res://telemetry/telemetry_policy.gd")
const TelemetryConsentStore := preload("res://telemetry/telemetry_consent_store.gd")
const TelemetryScreen := preload("res://ui/telemetry_screen.gd")
const BuildInfo := preload("res://app_state/build_info.gd")
const RendererGuard := preload("res://app_state/renderer_guard.gd")
const RTSmoke := preload("res://app_state/rt_smoke.gd")
const RendererPreference := preload("res://app_state/renderer_preference.gd")
const WorldResourceHold := preload("res://render/world/world_resource_hold.gd")
const GpuCapability := preload("res://render/gpu_capability.gd")
const AutoGraphicsPolicy := preload("res://render/auto_graphics_policy.gd")
const AutoCalibration := preload("res://render/auto_calibration.gd")
const FrameDiagnostics := preload("res://render/frame_diagnostics.gd")
const AutoGraphicsReport := preload("res://render/auto_graphics_report.gd")
const LateScripts := preload("res://app_state/late_scripts.gd")
const FlightStarts := preload("res://sim/flight_starts.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const VehicleRoster := preload("res://app_state/vehicle_roster.gd")
const Conditions := preload("res://render/world/conditions.gd")
const WeatherSettings := preload("res://physics/wind_config.gd")
const TimeOfDay := preload("res://environment/time_of_day_config.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const MoonConfig := preload("res://environment/moon_config.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const World := preload("res://render/world/world.gd")
const FailureConfig := preload("res://failures/config.gd")
const FailureCatalog := preload("res://failures/catalog.gd")
const AircraftData := preload("res://physics/aircraft_data.gd")
const OutOfTrim := preload("res://sim/out_of_trim.gd")
const TrimPracticeMenu := preload("res://ui/trim_practice_menu.gd")
const CompanionConfig := preload("res://ai/companions/config.gd")
const CompanionsDialog := preload("res://ui/companions_dialog.gd")
const HomePaints := preload("res://app_state/home_paints.gd")
const LiveryPicker := preload("res://ui/livery_picker.gd")
const VariantPicker := preload("res://ui/variant_picker.gd")
const SkinTools := preload("res://ui/skin_tools.gd")
const CustomSkin := preload("res://aircraft/custom_skin.gd")
const FLIGHT_SCENE := "res://main.tscn"
const InputReport = preload("res://input/input_report.gd")
const ScenarioConfig = preload("res://scenarios/scenario_config.gd")
const HELICOPTER_MAIN_SCRIPT := "res://helicopter_main.gd"
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const SceneLightPolicy := preload("res://render/lighting/scene_light_policy.gd")
const AircraftLightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const HighGraphics := preload("res://render/high_graphics_profile.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const RayTracingAdmission := preload("res://render/ray_tracing/admission.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const FlightDynamicResolution := preload("res://render/flight_dynamic_resolution.gd")
const FlightCompatibilityResolution := preload("res://render/flight_compatibility_resolution.gd")
const FieldDetailPreferences := preload("res://render/field_detail_preferences.gd")
const AircraftDetail := preload("res://render/aircraft_detail.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const SkinQuality := preload("res://render/skin_quality.gd")
const BirdDirector := preload("res://scenery/birds/bird_director.gd")
const FlagQuality := preload("res://render/flag_quality.gd")
const LensSettings := preload("res://render/lens/lens_settings.gd")
## LENS-01: the lens tier last applied, so a Scene detail change rebuilds an Automatic lens.
var _lens_tier_applied := ""
var _last_presentation: Dictionary = {}
const FlagIdentity := preload("res://app_state/flag_identity.gd")
var _flag_identity: RefCounted = FlagIdentity.shared()
const RunwayMeadow := preload("res://scenery/runway_meadow.gd")
const RcTrackOption := preload("res://scenery/rc_track_option.gd")
const AccessibleLabels := preload("res://ui/accessible_labels.gd")
const UiTheme := preload("res://ui/ui_theme.gd")
const UiScale := preload("res://ui/ui_scale.gd")
const UiSurface := preload("res://ui/screen.gd")
const MenuSounds := preload("res://ui/menu_audio.gd")

## Loaded after the first Home, or when first used (app_state/late_scripts.gd).
static var ControllerSetup: GDScript:
	get: return LateScripts.fetch("res://ui/controller_setup.gd")
static var DebugBridge: GDScript:
	get: return LateScripts.fetch("res://debug/debug_bridge.gd")
static var FlightDrawWarmup: GDScript:
	get: return LateScripts.fetch("res://render/flight_draw_warmup.gd")
static var SettingsScreen: GDScript:
	get: return LateScripts.fetch("res://ui/settings_screen.gd")
static var CreatorTrial: GDScript:
	get: return LateScripts.fetch("res://workshop/creator/trial.gd")
static var FirstFlightHint: GDScript:
	get: return LateScripts.fetch("res://ui/first_flight_hint.gd")
static var HeliDonor: GDScript:
	get: return LateScripts.fetch("res://workshop/creator/clearview/heli_donor.gd")
static var FixedWingDonor: GDScript:
	get: return LateScripts.fetch("res://workshop/creator/clearview/donor.gd")
static var WeatherDialog: GDScript:
	get: return LateScripts.fetch("res://ui/weather_dialog.gd")
static var ExplorerScreen: GDScript:
	get: return LateScripts.fetch("res://explore/explorer_screen.gd")
static var OverlaysDialog: GDScript:
	get: return LateScripts.fetch("res://ui/overlays_dialog.gd")
static var PauseMenu: GDScript:
	get: return LateScripts.fetch("res://ui/pause_menu.gd")
static var RadioCalibrationSetup: GDScript:
	get: return LateScripts.fetch("res://ui/radio_calibration_setup.gd")
static var CalibrationCard: GDScript:
	get: return LateScripts.fetch("res://ui/calibration_card.gd")
static var NaturalRandom: GDScript:
	get: return LateScripts.fetch("res://scenarios/natural_random.gd")
static var StatisticsRecordView: GDScript:
	get: return LateScripts.fetch("res://statistics/record_view.gd")
static var TimeOfDayDialog: GDScript:
	get: return LateScripts.fetch("res://ui/time_of_day_dialog.gd")
static var HelpScreen: GDScript:
	get: return LateScripts.fetch("res://ui/help_screen.gd")
static var FailureMenu: GDScript:
	get: return LateScripts.fetch("res://ui/failures_menu.gd")
static var ActiveAlerts: GDScript:
	get: return LateScripts.fetch("res://ui/active_alerts.gd")
static var NaturalRandomScreen: GDScript:
	get: return LateScripts.fetch("res://ui/natural_random_screen.gd")
static var FlightSession: GDScript:
	get: return LateScripts.fetch("res://sim/flight_session.gd")

var menu_audio: Node
var _popup_realign_pending := false
## Test seam. Production restart is temporary: a normal launch always retains Compatibility.
var graphics_restart: Callable = Callable(self, "_perform_graphics_restart")
var display_preferences: DisplayPreferences
var _flight_dynamic_resolution: RefCounted
var _show_light_graphics_notice := false
var _flight_graphics_calibration: Node
var _display_window_mode := "windowed"
var _display_resolution := "auto"
var _automatic_window_size := Vector2i(1280, 720)
var _display_preview_checkpoint: Dictionary = {}
var _windowed_size := Vector2i(1280, 720)
var _windowed_position := Vector2i.ZERO
var _windowed_borderless := false
var _windowed_mode := DisplayServer.WINDOW_MODE_WINDOWED
var _auto_accept_quit_tree: SceneTree
var _auto_accept_quit_before_root := true
var _wm_close_pending := false
var _exit_request_active := false
var _exit_request_generation := 0
var _exit_request_phase := ""
var _incomplete_log_dialog: ConfirmationDialog
var _exit_request_ground: Node
var _exit_request_focus: Control
var _quit_audio_pending := false
var last_quit_audio_retirement: Dictionary = {}
const QUIT_AUDIO_RETIRE_TIMEOUT_USEC := 250_000
const QUIT_PREVIEW_DRAIN_USEC := 250_000
var _exit_request_kind := ""
var _exit_request_commit := Callable()
var _exit_request_recorders: Array[RefCounted] = []
var _exit_request_recorder_index := 0
var _exit_request_editors: Array[Node] = []
var _exit_authorized_editors: Array[Node] = []
var _exit_request_holds: Array[Dictionary] = []
var _exit_request_input: Array[Dictionary] = []
var _exit_request_surfaces: Array[Dictionary] = []
var _trace_recovery := TraceRecovery.new()
var _trace_recovery_dialog: ConfirmationDialog
var _trace_retry_button: Button
var _trace_discard_button: Button
var _trace_recording_generation := -1

## Set before adding the node to change the route or the settings file (tests never touch the player's files).
var user_args: PackedStringArray = BuildInfo.launch_args(OS.get_cmdline_user_args())
var android_preview := OS.has_feature("openrc_android_preview")
## Allocated only for the isolated direct OpenXR flight.
var _vr_pilot: Node
var preferences_path := Preferences.DEFAULT_PATH
## DT-MAC-05b: post-initialization recovery marker for the RD Standard renderer (empty outside the Home route).
var renderer_guard_path := ""
## A33: the departing activity's disk-backed meshes/materials/textures, held until Home is rebuilt.
var _departing_world_resources: Array[Resource] = []
## UI-FS: tests/headless routes are memory-only unless they explicitly supply an isolated store.
var statistics_path := ""
var statistics_service: Node
var _statistics_discard_exit := false
var _statistics_save_dialog: ConfirmationDialog
var _statistics_decision_pending := false
var _statistics_dialog_generation := 0
var _statistics_release_hold := Callable()
## Test seam; both routes always use the same file, including after Home → Fly.
var field_path: String = FieldLoader.DEFAULT_PATH
var landscape_id: String = Landscapes.DEFAULT_ID
var preferences := {}
var screens: ScreenStack = ScreenStack.new(self)
# Compatibility views for the UI driver/capture contracts. All membership lives in the stack.
var home: Control:
	get:
		return screens.get_screen("home") as Control
var home_scene: Node3D
var _workbench_quality := ""
## TPD-14b: the toy parachutes packed for each airplane and saved build. Read when Home or the Workshop first needs it.
var toy_loads: ToyLoadStore:
	get:
		if toy_loads == null:
			# Tests and tools use their own preference files and must not touch the player's loads.
			toy_loads = ToyLoadStore.new(ToyLoadStore.DEFAULT_PATH if preferences_path == Preferences.DEFAULT_PATH
				else preferences_path + ".toy_loads.json")
		return toy_loads
var _preview_stream := HomePreviewStream.new()
var home_preview_lookahead := DisplayServer.get_name() != "headless" and OS.get_environment("OPENRC_HOME_PREVIEW_STREAM") != "off"
var home_wait_for_predictions := true
var home_cover_warmup_usec := HomePreviewStream.COVER_BUDGET_USEC
var _next_preview_poll_msec := 0
## UI-39-S9: the first helicopter selection compiled the rotorcraft session to check its weather admission
## (0.4–0.8 s before the card updated on a 5900X). Load that script on a loader thread once Home is idle.
const ROTORCRAFT_SESSION := "res://sim/helicopter_flight_session.gd"
var _late_scripts_started := false
var _late_loader: Node
var _rotorcraft_prewarm := 0 # 0 not started, 1 loading, 2 finished
var _rotorcraft_session_script: Script
var _home_preview_startup := {}
var _startup_targets := Callable()
var _startup_selected_resource := ""
var _startup_broker_mode := Node.PROCESS_MODE_INHERIT
var _home_preview_resources: Node
var _home_preview_geometry: Node
## Advance one selected flight after Home draws. Technical/headless routes keep preparation disabled.
## Modes remain available to the loading probe for matched comparisons.
var home_flight_prefetch_mode := "off" if DisplayServer.get_name() == "headless" else "scene_trim"
var home_flight_prefetch_delay_msec := 350
var _home_idle_cap_experiment := OS.get_environment("OPENRC_MENU_IDLE_CAP") == "1"
## Detached diagnostics for the loading probe. Ordinary frames only advance the preparation owner.
var home_flight_preparation: Dictionary:
	get:
		if not is_instance_valid(_home_flight_preparation):
			return _last_home_preparation.duplicate(true)
		var result: Dictionary = _home_flight_preparation.snapshot()
		# No physics in memory means no trim was ever asked for.
		result.trim_cache = FlightSession.launch_trim_cache_stats() if LateScripts.held("res://sim/flight_session.gd") else {loaded = false}
		return result
var _last_home_preparation := {mode = "off", drained = true, scene_active = false, trim_active = false}
var _home_flight_preparation: Node
var _home_prefetch_suspended := false
var _home_preparation_route_pending := false
var _home_activity_revision := 0 # a confirmed vehicle, paint or field change invalidates a pending start
var _home_preparation_quit_pending := false
## UI-28-R5: the branded startup sets this before adding AppRoot. The first Home is then built in
## checkpointed stages under the intro, and each stage name is reported here (synchronous, may be stale).
var startup_progress := Callable()
## True while that first staged Home is still being built; the startup holds its intro until it clears.
var home_build_pending := false
var _home_build_cancelled := false
var _home_build_yield_usec := 0
var _home_build_progress := Callable()
var _home_rebuild_after_build := false
var _debug_bridge_deferred := false
## UI-34c: rendered interactive launches are staged; headless callers retain their synchronous contract.
var flight_loading_enabled := DisplayServer.get_name() != "headless"
## Debug bridge opt-in for fixed-wing loading receipts until explicitly reset.
var trace_flight_sound_preparation := false
var last_flight_loading: Dictionary = {}
var _loading_active := false
var _loading_cancelled := false
var _loading_quit_requested := false
var _loading_focus_lost := false
var _boat_waves := false
var _boat_energy := {}
var _loading_screen: CanvasLayer
var _loading_retained_home: Control
var _loading_retained_random: CanvasLayer
var _loading_started_usec := 0
var _loading_phase_usec := 0
var _loading_stage_started_usec := 0
var _loading_phase := ""
var _loading_resource_done := false
var _loading_resource_ok := false
var _loading_scene_job: Node
var _loading_scene_resource: PackedScene
var _home_rebuild_queued := false
var _home_rebuild_source: WeakRef
## A Home rebuild that a staged flight launch set aside; an early cancel queues it again (optimization review row 8).
var _loading_restore_home_rebuild := false
var flight: Node
var ground_vehicle: Node3D
## Only the opt-in Club entry point supplies this factory. Ordinary startup
## does not load a networking script, extension or invitation.
var online_factory := Callable()
var online: Node
## The last RC car started. Home keeps its vehicle selection in preferences.home_vehicle.
var selected_ground_vehicle_id := "mt8-bisonte"
var _home_paints: HomePaints
## Test seam: custom ground activity factory, default remains the packaged scene script.
var ground_vehicle_factory := Callable()
var pause_menu: CanvasLayer:
	get:
		return screens.get_screen("pause") as CanvasLayer
var help: CanvasLayer:
	get:
		return screens.get_screen("help") as CanvasLayer
var weather_dialog: CanvasLayer:
	get:
		return screens.get_screen("weather") as CanvasLayer
var time_of_day_dialog: CanvasLayer:
	get:
		return screens.get_screen("time_of_day") as CanvasLayer
var companions_dialog: CanvasLayer:
	get:
		return screens.get_screen("companions") as CanvasLayer
var failure_menu: CanvasLayer:
	get:
		return screens.get_screen("failures") as CanvasLayer
var trim_practice_menu: CanvasLayer:
	get:
		return screens.get_screen("trim_practice") as CanvasLayer
## D6-TRIM-01: the airframes flown this app session (first flight only keeps each one, and its trim, until quit).
## Published at flight handoff, then shared with the accepted flight for live trim edits.
var _out_of_trim_airframes: Dictionary = {}
## The interactive route has a Home to return to; the direct route (`--` arguments) only flies and quits.
var has_home := false
var controllers: Node
var _radio_menu_input: RefCounted
var _radio_menu_identity: Dictionary = {}
var _radio_menu_context: Dictionary = {}
var _radio_menu_releases: Array[InputEventAction] = []
var _radio_menu_ingress_connected := false
var _radio_menu_hint: Label
var _radio_menu_ready_once := false
var _radio_menu_epoch := 0
var _radio_menu_delivery_targets: Dictionary = {}
var _controller_action_edges: Dictionary = {}
var _controller_action_require_off: Dictionary = {}
var _controller_action_identities: Dictionary = {}
var _controller_event_active := false
var _controller_event_bindings: Dictionary = {}
var _controller_event_profiles: Dictionary = {}
var _controller_restart_edges: Dictionary = {}
var _controller_rate_edges: Dictionary = {}
var _controller_edge_identities: Dictionary = {}
var _controller_edge_require_off: Dictionary = {}
## The flight session's own keyboard reader (HeldKeys masks wrap it, never each other).
var _keyboard_reader: Callable
var _settings_note: String = ""
## Natural Random flights and Workshop trials do not expose companion setup; direct and normal fixed-wing flights do.
var _flight_companions_available := false
## NR: a draft never enters preferences; only an accepted flight can become the repeat selection.
var last_random_scenario: Dictionary = {}
var random_seed_source: Callable = Callable()
var _random_seed_rng := RandomNumberGenerator.new()
var _selection_save_error: Error = OK
var _retry_commit_aircraft := false
## Whether the OS window still has focus; tests replace it (headless always reports focus).
var window_focus_probe: Callable = func() -> bool: return DisplayServer.window_is_focused(get_window().get_window_id())
var natural_random_screen: CanvasLayer:
	get:
		return screens.get_screen("natural_random") as CanvasLayer
## TELEM-02 product telemetry: the session's service (null unless this build and route offer telemetry) and its
## test seams. `telemetry_release` {} reads TelemetryRelease.current(); `telemetry_route_override` null applies the
## interactive-route policy, a bool replaces it (tests only).
var telemetry: Node
var telemetry_release: Dictionary = {}
var telemetry_route_override: Variant = null
var telemetry_consent_path := TelemetryConsentStore.DEFAULT_PATH
var _telemetry_prompted := false
## The telemetry status line last placed on Home (so it is replaced, but no other notice is).
var _telemetry_home_note := ""
## The renderer_unavailable session fact was checked (once per session, when collection is first on).
var _telemetry_renderer_noted := false
var _telemetry_graphics_values: Dictionary = {}
var _telemetry_graphics_profile := "unknown"
var _telemetry_graphics_revision := 0
var _telemetry_automatic := false
var _telemetry_reset_source: WeakRef
var _telemetry_reset_signal: StringName
var _telemetry_activity_revision := 0
## Headless tests may override the minimized state independently of the reported mode.
var window_minimized_probe := Callable()
## UI-16 update notice seams. `update_check_url` "" means the default policy (_start_update_check); tests point it
## at a local server, give the cache its own file and name the running version. `open_url` is what Download calls.
var update_check_url := ""
var update_state_path: String = UpdateCheck.STATE_PATH
var update_running_version := ""
var open_url: Callable = OS.shell_open
var update_checker: Node
var _update_info := {}
## DT-UPD-04a: the tag the player put off with Later; not offered again until the next launch.
var _update_later_tag := ""
## The last update-preferences save error shown in Settings (OK after a successful save).
var _update_save_error: int = OK
## The editor and previous flight stay detached while a trial runs; return restores their exact state.
var _workshop_screens: Array[Dictionary] = []
## UI-40j: the Workshop reopens on the page last used in this app run.
var _last_workshop_page := "setup"
## UI-40q: the player's own (non-preset) wind, kept for the session when Home's Wind row cycles away from it.
var _custom_wind: Dictionary = {}
var _preferences_save_pending := false
var _workshop_previous_flight: Node
var _workshop_previous_keyboard: Callable
var _workshop_previous_sky_transport: Dictionary = {}
var _workshop_previous_world_context: Dictionary = {}
var _workshop_home_detached := false


func _enter_tree() -> void:
	_auto_accept_quit_tree = get_tree()
	if not is_instance_valid(_auto_accept_quit_tree):
		return
	_auto_accept_quit_before_root = _auto_accept_quit_tree.auto_accept_quit
	_auto_accept_quit_tree.set_auto_accept_quit(false)
	if android_preview:
		_auto_accept_quit_tree.root.go_back_requested.connect(_android_back)


func _ready() -> void:
	# The VR edition adds --vr-pilot on launch. A headless replay must use
	# only the original, strictly checked CLI options and never attach XR.
	if OS.has_feature(BuildInfo.VR_VARIANT) and DisplayServer.get_name() == "headless" \
			and OS.get_cmdline_user_args().has("--flight-log-cli"):
		var log_host: Node = LateScripts.fetch("res://tools/flight_log_cli_host.gd").new()
		add_child(log_host)
		log_host.start(OS.get_cmdline_user_args())
		return
	for argument in user_args:
		if argument.begins_with("--vr-pilot"):
			if OS.has_feature("template") and OS.has_feature("windows") and not OS.has_feature(BuildInfo.VR_VARIANT):
				printerr("VR_PILOT refused: use the separate OpenRC Simulator VR edition.")
				get_tree().quit(ERR_UNAVAILABLE)
				return
			_vr_pilot = load("res://app_state/vr_pilot.gd").new()
			var refusal: String = _vr_pilot.prepare(user_args)
			if not refusal.is_empty():
				printerr("VR_PILOT refused: ", refusal, " ", _vr_pilot.recovery_hint())
				_vr_pilot.free()
				_vr_pilot = null
				get_tree().quit(ERR_UNAVAILABLE)
				return
			user_args = _vr_pilot.flight_args()
			SceneDetail.set_preference("low") # Process-local, never save over desktop settings.
			break
	preload("res://scenery/club_pits.gd").next_visit()
	# Global graphics switches also apply to direct vehicle routes and never select a flight.
	if user_args.has("--managed-scene-lights"):
		SceneLightPolicy.apply({"scene_lights": "auto", "aircraft_lighting_quality_source": "inherited"})
		var route_args := PackedStringArray()
		for arg in user_args:
			if arg != "--managed-scene-lights" and not arg.begins_with("--scene-lights="):
				route_args.append(arg)
		user_args = route_args
	if _vr_pilot == null:
		Reconstruction.apply(get_viewport(), Reconstruction.startup_config())
	if _vr_pilot == null and OS.get_environment("OPENRC_METALFX_FRAME_GENERATION") == "1" and OS.get_environment("OPENRC_METALFX_DISPLAY_LINK") == "1":
		load("res://render/frame_generation.gd").install(self)
	# UI-28-R5: the staged first Home attaches the bridge once Home exists, so "bridge answers" keeps
	# meaning a usable route for agents that act right after launch.
	_debug_bridge_deferred = not android_preview and _debug_bridge_requested() and _first_home_staged_requested()
	if not android_preview and _debug_bridge_requested() and not _debug_bridge_deferred: # PT1h-R7: opt-in agent debug bridge
		add_child(DebugBridge.new())
	if InputReport.requested(user_args):
		var options: Dictionary = InputReport.options(user_args)
		if not options.ok:
			printerr(options.error)
			get_tree().quit(ERR_INVALID_PARAMETER)
			return
		var diagnostic: InputReport = InputReport.new()
		diagnostic.duration_s = options.duration_s
		diagnostic.output_path = options.path
		add_child(diagnostic)
		return
	# PT1h-R12: labels name the value controls that follow them, on every route with UI (not the diagnostic one).
	add_child(AccessibleLabels.new())
	UiInput.isolate_joypads() # before any menu exists (UI-01b): radio sticks never move the focus
	# Window ingress runs before embedded popups consume raw controller events.
	get_tree().root.window_input.connect(_observe_radio_menu_event)
	_radio_menu_ingress_connected = true
	get_tree().root.focus_entered.connect(func() -> void: _radio_menu_epoch += 1)
	get_tree().root.focus_exited.connect(func() -> void: _radio_menu_epoch += 1)
	screens.surface_opened.connect(func(_surface: Control, id: String, _feedback: bool) -> void:
		_radio_menu_epoch += 1
		if id in ["pause", "home", "loading"]: _frame_generation_boundary("surface_open:" + id))
	screens.surface_closed.connect(func(id: String, _restore: bool) -> void:
		_radio_menu_epoch += 1
		if id in ["pause", "home", "loading"]: _frame_generation_boundary("surface_close:" + id))
	screens.surface_opened.connect(_cancel_home_drag.unbind(3))
	screens.surface_closed.connect(_cancel_home_drag.unbind(2))
	if _home_idle_cap_experiment:
		screens.surface_opened.connect(_wake_home_idle_cap.unbind(3))
		screens.surface_closed.connect(_wake_home_idle_cap.unbind(2))
	if VehicleRoster.GroundCatalog.IDS.any(func(id: String) -> bool: return user_args.has("--vehicle=" + id)):
		TranslationServer.set_locale("en")
		if user_args.size() != 1:
			printerr("The RC route accepts exactly one --vehicle=<id> option")
			get_tree().quit(ERR_INVALID_PARAMETER)
			return
		start_ground_vehicle(user_args[0].trim_prefix("--vehicle="))
		return
	# A floatplane flies the aircraft kernel, so its route also takes the aircraft's --physics-backend (heron.gd reads it).
	var floatplane_args := Array(user_args).filter(func(arg: String) -> bool: return not arg.begins_with("--physics-backend="))
	if floatplane_args.size() == 1 and floatplane_args[0].begins_with("--vehicle="):
		var requested: String = floatplane_args[0].trim_prefix("--vehicle=")
		if VehicleRoster.family(requested) == VehicleRoster.FLOATPLANE:
			TranslationServer.set_locale("en")
			_start_dedicated_activity(requested)
			return
	var boat_id := ""
	for id: String in VehicleRoster.BOAT_IDS:
		if user_args.has("--vehicle=" + id):
			boat_id = id
			break
	if not boat_id.is_empty() or user_args.has("--boat") or user_args.has("--boat-waves"):
		TranslationServer.set_locale("en")
		var explicit_boat := not boat_id.is_empty() or user_args.has("--boat")
		if user_args.size() != int(explicit_boat) + int(user_args.has("--boat-waves")):
			printerr("Use --boat or --vehicle=<boat-id> with optional --boat-waves")
			get_tree().quit(ERR_INVALID_PARAMETER)
			return
		_start_dedicated_activity(VehicleRoster.BOAT_ID if boat_id.is_empty() else boat_id, user_args.has("--boat-waves"))
		return
	# BL-10: the experimental RC blimp has its own activity route and data contract.
	if user_args.size() == 1 and user_args[0].begins_with("--airship="):
		TranslationServer.set_locale("en")
		start_airship(user_args[0].trim_prefix("--airship="))
		return
	# DR-36a: the experimental FPV quad has its own activity route; it never reaches the airplane parser.
	var multirotor_route: Dictionary = preload("res://vehicles/multirotor/multirotor_catalog.gd").route_from_args(user_args)
	if multirotor_route.requested:
		TranslationServer.set_locale("en")
		if not multirotor_route.ok:
			printerr(multirotor_route.error)
			get_tree().quit(ERR_INVALID_PARAMETER)
			return
		start_multirotor(multirotor_route.id)
		return
	for arg in user_args:
		if arg.begins_with("--vehicle"):
			printerr("Unknown RC vehicle; expected " + ", ".join(VehicleRoster.launch_ids()))
			get_tree().quit(ERR_INVALID_PARAMETER)
			return
	if wants_direct_flight(user_args):
		var technical_id := aircraft_argument(user_args)
		if Catalog.has(technical_id) and not Catalog.is_player_selectable(technical_id):
			print("research-only aircraft: ", technical_id, " (retained technical configuration)")
		# The engine starts in the OS locale (es_ES on a Spanish system): automation is always English.
		TranslationServer.set_locale("en")
		Conditions.session_preset = "" # no interactive sky choice may leak into a later technical route
		MoonConfig.session_config = {} # nor a saved moon choice (FW-MOON-12)
		var direct_aircraft := aircraft_argument(user_args)
		# Rotorcraft bypass Main's fixed-wing start parser. A mixed airship request also reaches this route.
		for option: String in user_args:
			if option == "--approach" or option.begins_with("--approach="):
				if Catalog.is_rotorcraft(direct_aircraft) or Array(user_args).any(func(arg: String) -> bool: return arg.begins_with("--airship=")):
					printerr("--approach requires the default Stik")
					get_tree().quit(ERR_INVALID_PARAMETER)
					return
		var checked_companions := CompanionConfig.from_args(user_args)
		if not checked_companions.get("ok", false):
			var companion_errors: PackedStringArray = checked_companions.get("errors", PackedStringArray())
			printerr("; ".join(companion_errors))
			get_tree().quit(ERR_INVALID_PARAMETER)
			return
		if companion_cli_options_unsupported_for_aircraft(direct_aircraft, user_args):
			printerr("AI companions currently support fixed-wing aircraft only.")
			get_tree().quit(ERR_INVALID_PARAMETER)
			return
		if failure_cli_options_unsupported_for_aircraft(direct_aircraft, user_args):
			printerr("Failure options currently support fixed-wing aircraft only.")
			get_tree().quit(ERR_INVALID_PARAMETER)
			return
		if _vr_pilot != null or user_args.has("--approach=east") or user_args.has("--approach=west"):
			_initialize_controllers() # the opt-in manual approach uses the same calibrated controls as Home
		if _vr_pilot != null:
			add_child(_vr_pilot)
			# Startup changes scenes after idle processing. Build before the next
			# idle pass so XRCamera3D installs both projections before its first draw.
			get_tree().process_frame.connect(start_flight, CONNECT_ONE_SHOT)
		else:
			start_flight()
		return
	renderer_guard_path = preferences_path + ".renderer"
	if not android_preview and RendererGuard.begin(get_tree(), renderer_guard_path):
		return # restarting into Compatibility after an unconfirmed RD launch of this build
	has_home = true
	var ui_window: Window = get_tree().root
	_automatic_window_size = ui_window.size
	var initial_ui_scale: Dictionary = UiScale.apply(ui_window)
	UiTheme.compact_layout = bool(initial_ui_scale.compact)
	ui_window.size_changed.connect(_on_ui_window_resized)
	# VQ-07h: a fresh production install (no settings or display file yet) starts with this GPU's efficient defaults
	# and stores them at once; upgraders keep their values. Restore graphics defaults offers the same recommendation.
	var display_path := preferences_path + ".display"
	var fresh_install := false
	var player_display := preferences_path == Preferences.DEFAULT_PATH and DisplayServer.get_name() != "headless"
	var screen := ui_window.current_screen
	var adapter := RenderingServer.get_video_adapter_name()
	DisplayPreferences.first_run_defaults = {}
	if player_display:
		SceneDetail.calibration = AutoCalibration.load_result(adapter, RenderingServer.get_current_rendering_method())
		# Resolve missing options against this adapter before reading an older display file.
		DisplayPreferences.first_run_defaults = AutoGraphicsPolicy.first_run(adapter, OS.get_name(),
			DisplayServer.screen_get_scale(screen), DisplayServer.screen_get_refresh_rate(screen),
			{screen = DisplayServer.screen_get_size(screen), usable = DisplayServer.screen_get_usable_rect(screen).size,
			arm64 = OS.has_feature("arm64")})
		fresh_install = not FileAccess.file_exists(preferences_path) and not FileAccess.file_exists(display_path)
	DisplayPreferences.first_run_applies = fresh_install
	display_preferences = DisplayPreferences.new(display_path)
	HighGraphics.daylight = HighGraphics.resolve_daylight(display_preferences.config.daylight)
	SkinQuality.mode = str(display_preferences.config.get("skin_quality", SkinQuality.FOLLOW))
	SceneDetail.set_preference(str(display_preferences.config.scene_detail))
	AutoGraphicsPolicy.startup_output_pixels = 0
	if DisplayServer.get_name() != "headless":
		AutoGraphicsPolicy.startup_output_pixels = AutoGraphicsPolicy.output_pixels(
			DisplayServer.screen_get_size(ui_window.current_screen), display_preferences.config, ui_window.size)
	if not android_preview and RendererPreference.apply_at_startup(get_tree(), RendererGuard.load_state(renderer_guard_path),
			RendererGuard.build_identity(), preferences_path == Preferences.DEFAULT_PATH):
		RendererGuard.confirm(renderer_guard_path) # a deliberate restart is not a renderer failure
		return # restarting into the saved graphics mode (exported builds only)
	if player_display:
		DisplayPreferences.first_run_defaults = AutoGraphicsPolicy.first_run(adapter,
			OS.get_name(), DisplayServer.screen_get_scale(screen), DisplayServer.screen_get_refresh_rate(screen),
			{screen = DisplayServer.screen_get_size(screen), usable = DisplayServer.screen_get_usable_rect(screen).size,
			cpu_threads = OS.get_processor_count(), arm64 = OS.has_feature("arm64"),
			forward_plus = RenderingServer.get_current_rendering_method() == RendererPreference.HIGH_METHOD,
			output_pixels = AutoGraphicsPolicy.startup_output_pixels,
			dynamic_resolution_supported = FlightDynamicResolution.supports(ui_window),
			compatibility_adaptation_supported = FlightDynamicResolution.supports_compatibility(ui_window),
			metalfx_spatial_available = OS.get_name() == "macOS" and Reconstruction.runtime_capabilities().metalfx_spatial})
		var recommends_light_graphics: bool = DisplayPreferences.first_run_defaults.get("ground_detail") == "simple"
		_show_light_graphics_notice = fresh_install and recommends_light_graphics
		if display_preferences.apply_gpu_defaults(fresh_install, AutoCalibration.adapter_key(adapter), not recommends_light_graphics) != OK:
			push_warning("Could not store the recommended display settings; they apply to this session only.")
	# VQ-07h-A0: one line explaining every automatic graphics decision for this host (also `debugctl graphics_auto`).
	if DisplayServer.get_name() != "headless":
		var report := AutoGraphicsReport.runtime(false)
		print("Graphics auto: %s → %s · %s" % [report.inputs.adapter, AutoGraphicsReport.compact(report.decisions),
			JSON.stringify(report.decisions.reasons)])
	menu_audio = MenuSounds.attach(self, func() -> Control:
		return ScreenStack._surface(screens.top()) if screens.top() != null else null)
	screens.surface_opened.connect(func(surface: Control, id: String, feedback: bool) -> void:
		menu_audio.observe(surface)
		if feedback and id != "home":
			menu_audio.play(&"pause" if id == "pause" else &"open"))
	screens.surface_closed.connect(func(id: String, restoring_focus: bool) -> void:
		if restoring_focus and id not in ["home", "pause", "loading"]:
			menu_audio.play(&"back"))
	_apply_presentation(display_preferences.config)
	_initialize_controllers()
	preferences = Preferences.load_from(preferences_path, true)
	_home_paints = HomePaints.new(preferences_path, preferences.writable)
	landscape_id = preferences.landscape
	if field_path == FieldLoader.DEFAULT_PATH:
		field_path = Landscapes.entry(landscape_id).field_path
	if preferences.note != "":
		print("settings: ", preferences.note)
		print("settings path: ", ProjectSettings.globalize_path(preferences_path))
	TranslationServer.set_locale(preferences.language)
	if not bool(preferences.get("writable", true)):
		_settings_note = tr("Saved settings are protected or unavailable. Changes will apply only to this session.")
	if preferences.get("lighting_invalid", false):
		_settings_note = tr("Invalid saved time-of-day settings; using legacy daylight.")
	statistics_service = load("res://statistics/service.gd").new()
	statistics_service.name = "FlightStatistics"
	add_child(statistics_service)
	var persistent_statistics: bool = not statistics_path.is_empty() or \
		(DisplayServer.get_name() != "headless" and preferences_path == Preferences.DEFAULT_PATH)
	statistics_service.setup(statistics_path if not statistics_path.is_empty() else "user://flight_statistics", persistent_statistics)
	if _first_home_staged_requested():
		_show_first_home_staged()
		return
	show_home()
	_start_update_check()


func _initialize_controllers() -> void:
	controllers = ControllerService.new()
	controllers.allow_automatic_selection = func() -> bool:
		return flight == null and ground_vehicle == null and online == null and _workshop_screens.is_empty() \
			and (screens.top() == null or screens.is_top("home"))
	if preferences_path != Preferences.DEFAULT_PATH:
		controllers.store = ControllerService.Store.new(preferences_path + ".controllers", preferences_path + ".legacy_rc")
	controllers.ui_selection_changed.connect(_controller_ui_changed)
	controllers.flight_selection_changed.connect(_update_controller_home)
	controllers.flight_selection_changed.connect(_refresh_first_flight_hint)
	controllers.flight_selection_changed.connect(func() -> void:
		_clear_controller_actions(false)
		if is_instance_valid(flight) and flight.has_method("discard_toy_press"):
			flight.discard_toy_press())
	controllers.registry.devices_changed.connect(_update_controller_home)
	controllers.continuity_lost.connect(func() -> void:
		if statistics_service != null:
			statistics_service.interrupt_landing_practice()
		_clear_controller_actions()
		open_pause.call_deferred())
	add_child(controllers)


func _process(_delta: float) -> void:
	_tick_radio_menu(_delta)
	_poll_controller_action_releases()
	_tick_home_showcase(_delta)
	_tick_home_flight_preparation()
	_tick_preview_stream()
	_tick_telemetry_prompt()
	_tick_flight_dynamic_resolution()
	if not _home_scene_preparation_busy():
		if _home_rebuild_queued:
			_flush_home_scene_rebuild()
	if Engine.get_process_frames() % 60 != 0 or not has_home:
		return
	# The shell owns the window viewport for Home and Home-started flights. Direct
	# flights leave has_home false and are monitored by main.gd instead.
	Reconstruction.guard_runtime_failure(get_viewport())


func _tick_flight_dynamic_resolution() -> void:
	if display_preferences == null:
		return
	var config: Dictionary = display_preferences.config
	var target := int(config.get("dynamic_resolution_fps", 0))
	if target <= 0:
		if _flight_dynamic_resolution != null:
			_flight_dynamic_resolution.stop(get_viewport())
			_flight_dynamic_resolution = null
			if get_viewport().has_meta(FlightDynamicResolution.Policy.LAST_STATUS_META):
				get_viewport().remove_meta(FlightDynamicResolution.Policy.LAST_STATUS_META)
		return
	if _flight_dynamic_resolution == null:
		if FlightDynamicResolution.supports(get_viewport()):
			_flight_dynamic_resolution = FlightDynamicResolution.new()
		elif FlightDynamicResolution.supports_compatibility(get_viewport()):
			_flight_dynamic_resolution = FlightCompatibilityResolution.new()
		else:
			return
	if _loading_active and _flight_dynamic_resolution is FlightCompatibilityResolution \
			and _flight_dynamic_resolution.entry_prepared():
		return
	var session: Node
	var running := false
	if has_home and is_instance_valid(flight):
		session = flight.session
		running = is_instance_valid(session) and is_instance_valid(session.sim) \
			and not session.sim.paused and session.holds.is_empty()
	elif has_home and is_instance_valid(ground_vehicle) and ground_vehicle.get("vehicle_id") == VehicleRoster.Glider.ID:
		session = ground_vehicle.flight
		running = is_instance_valid(session) and not session.sim.paused
	elif has_home and is_instance_valid(ground_vehicle) and ground_vehicle.get("vehicle_id") in VehicleRoster.BOAT_IDS:
		session = ground_vehicle.session
		running = is_instance_valid(session) and not session.paused
	elif has_home and is_instance_valid(ground_vehicle) and VehicleRoster.family(str(ground_vehicle.get("vehicle_id"))) == VehicleRoster.FLOATPLANE:
		session = ground_vehicle.session
		running = is_instance_valid(session) and not session.sim.paused
	elif has_home and is_instance_valid(ground_vehicle):
		session = ground_vehicle.session
		var menu: CanvasLayer = ground_vehicle.dashboard if "dashboard" in ground_vehicle else ground_vehicle.hud
		running = is_instance_valid(session) and session.prepared and not session.paused \
			and is_instance_valid(menu) and not menu.menu_visible
	var active := running and not _loading_active and not _quit_audio_pending \
		and not is_instance_valid(_flight_graphics_calibration) and screens.top() == null
	_flight_dynamic_resolution.tick(get_viewport(), session.get_instance_id() if is_instance_valid(session) else 0,
		active and _dynamic_resolution_window_ready(), config)


func _dynamic_resolution_window_ready() -> bool:
	var window := get_window()
	return window != null and window.mode != Window.MODE_MINIMIZED \
		and DisplayServer.window_can_draw(window.get_window_id()) and bool(window_focus_probe.call())


func _warmup_ready() -> bool:
	return not is_instance_valid(_flight_graphics_calibration) and _covered_view_ready()


func _covered_view_ready() -> bool:
	return not _flight_loading_is_cancelled() and not _loading_focus_lost and not _loading_quit_requested \
		and _dynamic_resolution_window_ready()


## Draw the scaled scene and sky once behind the opaque cover, while the
## session is still held. Leave cadence measurement to the first active tick.
func _prepare_scaled_entry(session: Node) -> void:
	var controller := _flight_dynamic_resolution as FlightCompatibilityResolution
	if controller == null or not is_instance_valid(session) or not _loading_active \
			or _loading_cancelled or _loading_focus_lost or _loading_quit_requested \
			or is_instance_valid(_flight_graphics_calibration) or not _dynamic_resolution_window_ready():
		return
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d()
	if camera == null or not controller.prepare_entry(viewport, session.get_instance_id(), display_preferences.config):
		return
	var started := Time.get_ticks_usec()
	var scale := viewport.scaling_3d_scale
	await _flight_loading_draw()
	last_flight_loading.scaled_draw = {scale = scale, wait_usec = Time.get_ticks_usec() - started,
		same_camera = is_instance_valid(camera) and camera == viewport.get_camera_3d()}
	if _loading_cancelled or _loading_focus_lost or _loading_quit_requested or not is_inside_tree():
		controller.stop(viewport)
	elif controller.restore_paced_entry(viewport):
		var restored := Time.get_ticks_usec()
		await _flight_loading_draw()
		last_flight_loading.scaled_draw.restore_usec = Time.get_ticks_usec() - restored


func _frame_generation_boundary(reason: String) -> void:
	var viewport := get_viewport()
	if not is_instance_valid(viewport) or not viewport.has_meta(&"openrc_frame_generation_owner"):
		return
	var owner: Variant = viewport.get_meta(&"openrc_frame_generation_owner")
	if owner is WeakRef and is_instance_valid(owner.get_ref()):
		owner.get_ref().call("note_discontinuity", reason)


func _frame_generation_bind_flight() -> void:
	var viewport := get_viewport()
	if not is_instance_valid(viewport) or not viewport.has_meta(&"openrc_frame_generation_owner") or not is_instance_valid(flight):
		return
	var owner: Variant = viewport.get_meta(&"openrc_frame_generation_owner")
	var current_session: Variant = flight.get("session") if _has_property(flight, "session") else null
	if owner is WeakRef and is_instance_valid(owner.get_ref()) and is_instance_valid(current_session) and _has_property(current_session, "sim"):
		owner.get_ref().call("bind_simulation", current_session.get("sim"))


## Passive dialogs keep Home's resource queue alive. A settings screen
## opened over a paused flight must never restart menu work.
func _home_stream_visible() -> bool:
	if not has_home or not is_instance_valid(home) or screens.get_screen("home") != home:
		return false
	for id: String in ["home", "liveries", "variants", "settings", "controls", "help", "telemetry_info", "statistics"]:
		if screens.is_top(id):
			return true
	return false


func _tick_preview_stream() -> void:
	if not home_preview_lookahead or not is_instance_valid(_home_preview_resources) or home_build_pending:
		return
	var now := Time.get_ticks_msec()
	if now < _next_preview_poll_msec:
		return
	_next_preview_poll_msec = now + 40
	if not _home_stream_visible() or not _dynamic_resolution_window_ready():
		_preview_stream.suspend(_home_preview_resources, now)
		return
	if _loading_active or _quit_audio_pending or _home_prefetch_suspended \
			or not is_instance_valid(home_scene) or home_scene.preview_pending or home_scene.presentation_pending \
			or (is_instance_valid(_home_flight_preparation) and _home_flight_preparation.work_pending()):
		_preview_stream.stop(_home_preview_resources)
		return
	var vehicle: String = home.selected_id()
	if screens.is_top("variants"):
		var variants := screens.top() as VariantPicker
		var focused := variants.preview_variant()
		var key := "variant|%d|%s|%s" % [variants.get_instance_id(), vehicle, focused]
		_preview_stream.tick(_home_preview_resources, key, _focused_variant_target.bind(vehicle, focused), now)
		# Only warm the focused scene. A shape can be expensive to build synchronously.
		return
	if screens.is_top("liveries"):
		var picker: LiveryPicker = screens.top() as LiveryPicker
		var index := maxi(0, picker.preview_card()) if picker != null else 0
		var paint_key := "%d|%s|%d|%s" % [picker.get_instance_id(), vehicle, index, home.livery_id]
		_preview_stream.tick(_home_preview_resources, paint_key, _next_gallery_target.bind(vehicle, index), now)
	else:
		var focus: String = home.preview_row() if screens.is_top("home") else ""
		var direction: int = home.focused_arrow() if screens.is_top("home") else 0
		if direction == 0: direction = home.preview_direction
		var key := "%d|%s|%s|%d" % [home_scene.get_instance_id(), vehicle, focus, direction]
		_preview_stream.tick(_home_preview_resources, key, _next_roster_target.bind(vehicle, direction, focus), now)
	_stage_idle_preview(now)
	# UI-39-S8: one detached prediction per turn joins the tree hidden, after the same short idle time.
	if now - _preview_stream.context_since_msec >= HomeScene.IDLE_QUICK_MSEC:
		if not home_scene.warm_detached_preview():
			home_scene.flush_geometry_cache() # UI-39-S6
	_load_late_scripts(now)
	_prewarm_rotorcraft_session(now)


## The bridge is a large developer tool: an ordinary start must not load it to learn that nobody asked for it.
static func _debug_bridge_requested() -> bool:
	return OS.is_debug_build() and OS.has_environment("OPENRC_DEBUG_BRIDGE") and DebugBridge.requested()


func _load_late_scripts(now: int) -> void:
	if _late_scripts_started or now - _preview_stream.context_since_msec < HomePreviewStream.IDLE_MSEC or home_scene.preview_pending:
		return
	_late_scripts_started = true
	_late_loader = preload("res://app_state/late_script_loader.gd").new()
	get_tree().root.add_child(_late_loader)


func _prewarm_rotorcraft_session(now: int) -> void:
	if _rotorcraft_prewarm == 2:
		return
	if _rotorcraft_prewarm == 0:
		if ResourceLoader.has_cached(ROTORCRAFT_SESSION):
			_rotorcraft_prewarm = 2
		elif now - _preview_stream.context_since_msec >= HomePreviewStream.IDLE_MSEC and not home_scene.preview_pending:
			_rotorcraft_prewarm = 1 if ResourceLoader.load_threaded_request(ROTORCRAFT_SESSION, "Script") == OK else 2
		return
	var status := ResourceLoader.load_threaded_get_status(ROTORCRAFT_SESSION)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_rotorcraft_prewarm = 2
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_rotorcraft_session_script = ResourceLoader.load_threaded_get(ROTORCRAFT_SESSION) as Script


## UI-39-S4: build at most one predicted model per turn once its inputs are loaded and Home has stayed
## on the same intent long enough. HomeScene decides capacity, residency and the idle time it needs.
func _stage_idle_preview(now: int) -> void:
	if _preview_stream.ready.is_empty():
		return
	var target: Dictionary = _preview_stream.ready[0]
	# A skipped prediction may already have built and discarded a whole model.
	var outcome: String = home_scene.stage_idle_preview(str(target.vehicle), str(target.paint), now - _preview_stream.context_since_msec)
	if outcome != "wait":
		_preview_stream.ready.pop_front()


## UI-39-S13: each shape owns a separate aircraft and session paint. Hovering
## must neither select a paint nor fall through to unrelated roster neighbours.
func _focused_variant_target(cursor: Dictionary, current: String, focused: String) -> Dictionary:
	if not cursor.is_empty() or focused.is_empty() or focused == current or not Catalog.variants(current).has(focused):
		return {}
	cursor.visited = true
	var choices := HomePaints.choices_for(focused, true)
	var paint: Variant = _home_paints.peek_stock(focused, choices, preferences.paint_favorites.get(focused),
		CustomSkin.may_have_installed(focused), _home_paints.lookahead_rng())
	if paint != null and home_scene.preview_cached(focused, str(paint)):
		return {}
	return {vehicle = focused, paint = str(paint) if paint != null else "", known = paint != null, part = &"scene"}


func _next_gallery_target(cursor: Dictionary, vehicle: String, index: int) -> Dictionary:
	if cursor.is_empty():
		cursor.choices = home.livery_choices()
		cursor.offset = 0
		cursor.cards = 0
		cursor.roster = {}
		cursor.vehicle_turn = false
	# Give the focused cards first access, then share time and memory
	# between the gallery and the rest of the roster.
	if cursor.vehicle_turn:
		cursor.vehicle_turn = false
		var target := _next_roster_target(cursor.roster, vehicle, home.preview_direction, "", true)
		if not target.is_empty():
			return target
	var choices: Array = cursor.choices
	while cursor.offset < choices.size():
		var card := (index + int(cursor.offset)) % choices.size()
		cursor.offset += 1
		var paint := HomePaints.build_id(choices, card, VehicleRoster.is_activity(vehicle))
		if paint != home.livery_id and not CustomSkin.is_custom_id(paint) and not home_scene.preview_cached(vehicle, paint):
			cursor.cards += 1
			cursor.vehicle_turn = cursor.cards >= HomePreviewStream.NEAR_TARGETS
			return {vehicle = vehicle, paint = paint, known = true}
	return _next_roster_target(cursor.roster, vehicle, home.preview_direction, "", true)


func _next_roster_target(cursor: Dictionary, current: String, direction: int, focused: String, gallery := false) -> Dictionary:
	if cursor.is_empty():
		cursor.rng = _home_paints.lookahead_rng()
		cursor.remaining = VehicleRoster.ids().size()
		cursor.vehicle = focused if not focused.is_empty() else VehicleRoster.step(current, direction)
		cursor.near = 0 if gallery else HomePreviewStream.NEAR_TARGETS
		cursor.maps = []
		cursor.variants = []
	while cursor.remaining > 0 and not cursor.vehicle.is_empty():
		cursor.remaining -= 1
		var vehicle: String = cursor.vehicle
		cursor.vehicle = VehicleRoster.step(vehicle, direction)
		if vehicle == current:
			continue
		var activity := VehicleRoster.is_activity(vehicle)
		var choices := HomePaints.choices_for(vehicle, true)
		var paint: Variant = _home_paints.peek_stock(vehicle, choices, preferences.paint_favorites.get(vehicle), not activity and CustomSkin.may_have_installed(vehicle), cursor.rng)
		# Unknown paint permits common inputs now. The optional final pass
		# can still visit the stock catalog without predicting a selection.
		HomePreviewStream.queue_variants(cursor.variants, vehicle, paint, choices, activity)
		if paint == null:
			cursor.rng = null # An unknown inventory can consume the next random draw.
		elif home_scene.preview_cached(vehicle, str(paint)):
			continue
		var target := {vehicle = vehicle, paint = str(paint) if paint != null else "", known = paint != null}
		if cursor.near > 0:
			cursor.near -= 1
		else:
			# Reserve space for other vehicles before a distant skin's maps.
			cursor.maps.append(target.duplicate())
			target.part = &"scene"
		return target
	if not cursor.maps.is_empty():
		var maps: Dictionary = cursor.maps.pop_front()
		maps.part = &"maps"
		return maps
	if not cursor.has("current_done"):
		cursor.current_done = true
		if not gallery:
			var activity := VehicleRoster.is_activity(current)
			var choices := HomePaints.choices_for(current, true)
			HomePreviewStream.queue_variants(cursor.variants, current, home.livery_id, choices, activity, true)
	return HomePreviewStream.next_variant(cursor.variants)


## Use frame boundaries already owned by the startup curtain. The selected
## resource gets first access to the loader while the scenery is being built.
func _begin_startup_preview(vehicle: String, selected_resource: String) -> void:
	if not home_preview_lookahead or home_cover_warmup_usec <= 0:
		return
	_startup_selected_resource = selected_resource
	_startup_targets = _next_roster_target.bind(vehicle, 1, "")
	_startup_broker_mode = _home_preview_resources.process_mode
	_home_preview_resources.process_mode = Node.PROCESS_MODE_ALWAYS


func _tick_startup_preview() -> void:
	if not _can_warm_startup():
		_preview_stream.stop(_home_preview_resources)
		return
	if not _startup_selected_resource.is_empty():
		if ResourceLoader.load_threaded_get_status(_startup_selected_resource) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_startup_selected_resource = ""
	# The normal startup never waits for predictions. Use spare time for one
	# more scene under the broker's stricter idle budget, leaving its maps for Home.
	_preview_stream.tick(_home_preview_resources, "startup", _startup_targets, Time.get_ticks_msec(), 0,
		not home_wait_for_predictions)


func _can_warm_startup() -> bool:
	return home_cover_warmup_usec > 0 and is_inside_tree() and not _home_build_cancelled and _dynamic_resolution_window_ready()


func _finish_startup_preview() -> void:
	if not home_wait_for_predictions or not _startup_targets.is_valid():
		return
	var early := _preview_stream.completed
	var started := Time.get_ticks_usec()
	var deadline := started + mini(home_cover_warmup_usec, HomePreviewStream.COVER_BUDGET_USEC)
	while not _preview_stream.settled() and _can_warm_startup() and Time.get_ticks_usec() < deadline:
		_tick_startup_preview()
		if not _preview_stream.settled():
			await _flight_loading_draw()
	var staged := 0
	for target in _preview_stream.ready:
		if not _can_warm_startup() or Time.get_ticks_usec() >= deadline:
			break
		if home_scene.stage_startup_preview(target.vehicle, target.paint, deadline):
			staged += 1
			await _flight_loading_draw()
	_home_preview_startup = {elapsed_usec = Time.get_ticks_usec() - started, ready_models = staged, completed_during_scenery = early,
		offers = _preview_stream.offered, completed = _preview_stream.completed}


func _tick_home_flight_preparation() -> void:
	var enabled := home_flight_prefetch_mode in ["scene", "trim", "scene_trim"]
	var eligible: bool = enabled and not _home_prefetch_suspended and not _loading_active and not _quit_audio_pending \
		and not _home_preparation_route_pending and flight == null and ground_vehicle == null \
		and not _home_preparation_quit_pending and has_home and home != null and screens.is_top("home") \
		and is_instance_valid(home_scene) and home.activity_id.is_empty() \
		and Catalog.can_fly(home.aircraft_id) and not Catalog.is_rotorcraft(home.aircraft_id)
	var browsing: bool = screens.is_top("liveries") or screens.is_top("variants") or (eligible and home.browsing_vehicles())
	if is_instance_valid(_home_flight_preparation):
		_home_flight_preparation.set_browsing(browsing)
	eligible = eligible and not browsing
	if eligible and DisplayServer.get_name() != "headless":
		eligible = get_window().mode != Window.MODE_MINIMIZED and bool(window_focus_probe.call())
	if not is_instance_valid(_home_flight_preparation):
		if not eligible:
			return
		_home_flight_preparation = HomeFlightPreparation.new()
		_home_flight_preparation.configure(self, _home_preview_resources)
		# The trim starts after the flight scene, which brings the physics with it. Naming FlightSession here would load it now.
		_home_flight_preparation.trim_prepare = func(path: String, id: String) -> Dictionary: return FlightSession.prepare_menu_trim(path, id)
		_home_flight_preparation.trim_poll = func() -> Dictionary: return FlightSession.poll_menu_trim()
		_home_flight_preparation.trim_abandon = func() -> void: FlightSession.abandon_menu_trim()
		_home_flight_preparation.tree_exiting.connect(_remember_home_preparation, CONNECT_ONE_SHOT)
		get_tree().root.add_child(_home_flight_preparation)
	if not enabled:
		_home_flight_preparation.shutdown()
	else:
		_home_flight_preparation.mode = home_flight_prefetch_mode
		_home_flight_preparation.delay_msec = maxi(0, home_flight_prefetch_delay_msec)
		if eligible:
			_home_flight_preparation.observe_home(home)
			_home_flight_preparation.tick(true, home_scene.preview_pending or home_scene.presentation_pending,
				Catalog.data_for(home.aircraft_id, home.battery_mode) if not Catalog.is_rotorcraft(home.aircraft_id) else "", home.aircraft_id)


func _remember_home_preparation() -> void:
	_last_home_preparation = home_flight_preparation


func _on_home_launch_setup_changed() -> void:
	if is_instance_valid(home) and home.activity_id in VehicleRoster.BOAT_IDS:
		if home.boat_waves != _boat_waves or home.boat_energy != _boat_energy:
			_boat_waves = home.boat_waves
			_boat_energy = home.boat_energy.duplicate()
			_home_activity_revision += 1
	if is_instance_valid(_home_flight_preparation):
		_home_flight_preparation.intent_changed()


func _home_scene_preparation_busy() -> bool:
	return is_instance_valid(_home_flight_preparation) and _home_flight_preparation.scene_busy()


## Stop admissions and yield while workers drain. Safe for benchmark cleanup and muted/paused Quit.
func shutdown_home_flight_preparation() -> void:
	_preview_stream.stop(_home_preview_resources, true)
	_home_prefetch_suspended = true
	var preparation: Node = _home_flight_preparation
	if not is_instance_valid(preparation):
		return
	preparation.shutdown()
	while is_instance_valid(preparation) and not preparation.is_drained():
		await get_tree().process_frame
		if not is_inside_tree():
			return


## Flight arguments select the technical route. The graphics experiment opens the normal menu.
static func wants_direct_flight(args: PackedStringArray) -> bool:
	for argument: String in args:
		if argument != FlightDynamicResolution.EXPERIMENT_FLAG:
			return true
	return false


## Direct-flight route selector. Plane arguments remain parsed by main.gd; Home supplies its selected catalog ID.
static func aircraft_argument(args: PackedStringArray) -> String:
	for arg in args:
		if arg.begins_with("--aircraft="):
			return Catalog.canonical_id(arg.trim_prefix("--aircraft="))
	return ""


## The helicopter entry point currently has no failure runtime, so reject failure settings instead of ignoring them.
static func failure_cli_options_unsupported_for_aircraft(id: String, args: PackedStringArray) -> bool:
	if not Catalog.is_rotorcraft(id):
		return false
	for arg in args:
		for option in ["--failures", "--catastrophic", "--failure-notices", "--failure-seed",
				"--failure-severity", "--failure-onset", "--failure-exclude"]:
			if arg == option or arg.begins_with(option + "="):
				return true
	return false


## Rotorcraft do not host companion flights; zero explicitly disables the optional CLI group.
static func companion_cli_options_unsupported_for_aircraft(id: String, args: PackedStringArray) -> bool:
	if not Catalog.is_rotorcraft(id):
		return false
	var checked: Dictionary = CompanionConfig.from_args(args)
	return checked.get("ok", false) and bool(checked.config.get("enabled", false))


## Keep the existing airplane scene route intact and select the rotorcraft script for explicit catalog IDs.
static func flight_script_path_for_aircraft(id: String) -> String:
	return HELICOPTER_MAIN_SCRIPT if Catalog.is_rotorcraft(id) else FLIGHT_SCENE


## Rotorcraft accept steady wind and repeating gusts, but turbulence integration is not yet qualified.
## Keep the selected wind/gust values and clear only the unsupported turbulent component.
static func weather_for_aircraft(id: String, raw: Variant) -> Dictionary:
	var checked: Dictionary = WeatherSettings.validate(raw)
	var config: Dictionary = checked.config.duplicate(true) if checked.get("ok", false) else WeatherSettings.defaults()
	if Catalog.is_rotorcraft(id) and WeatherSettings.has_turbulence(config):
		config.turbulence_rms_mps = [0.0, 0.0, 0.0]
	return config


func show_home() -> void:
	var setup := _home_setup()
	home_scene = HomeScene.new(setup.vehicle, field_path, setup.lighting_config, setup.night_options,
		preferences.get("sky_config", SkyConfig.defaults()), landscape_id, setup.vehicle_livery) # still backdrop
	_connect_home_preview(home_scene)
	add_child(home_scene)
	if not home_scene.field_errors.is_empty():
		return
	_install_home(setup)


## UI-28-R5: the startup route builds the same Home in the flight's world stages, yielding frames so
## the intro stays animated. Renderer confirmation waits for the first drawn 3D Home. Tests, headless
## and argument routes keep the synchronous show_home().
func _show_first_home_staged() -> void:
	RendererGuard.confirm_hold = true
	await _build_home_staged(startup_progress, Callable(), true)


## UI-28-R5b: ending an activity rebuilds Home in the same stages under the opaque loading surface,
## instead of holding the last activity frame. `after` runs once Home exists (for example the debrief).
## Headless routes, and a request while a staged build is already running, stay synchronous.
func _return_home(after: Callable = Callable()) -> void:
	preload("res://scenery/club_pits.gd").next_visit()
	if not flight_loading_enabled or home_build_pending or not is_inside_tree():
		show_home()
		if not home_build_pending:
			_departing_world_resources.clear()
		if after.is_valid():
			after.call()
		return
	home_build_pending = true # claimed before the first frame: no second route may start meanwhile
	var surface: CanvasLayer = FlightLoading.new()
	surface.name = "HomeLoading"
	surface.configure_home(tr(Landscapes.entry(landscape_id).get("name", "")))
	screens.push("loading", surface, null, false)
	await _flight_loading_draw() # the surface is visible before construction starts
	if not is_inside_tree():
		home_build_pending = false
		return
	var close_surface := func() -> void:
		if screens.is_top("loading") and ScreenStack._surface(screens.top()) == surface.surface:
			screens.pop(true, false)
	await _build_home_staged(surface.set_stage, close_surface)
	close_surface.call()
	if home != null and after.is_valid():
		after.call()


## Shared staged construction. `progress(stage)` receives each stage name; `before_install` runs just
## before the Home menu is pushed (the loading surface leaves first). The selected aircraft model
## loads on a worker meanwhile. Quit cancels at the next checkpoint; any other failure falls back to
## the synchronous show_home(), so Home is never left empty.
func _build_home_staged(progress: Callable, before_install: Callable, first_home := false) -> void:
	home_build_pending = true
	_home_build_progress = progress
	_home_build_yield_usec = Time.get_ticks_usec()
	var setup := _home_setup()
	var livery: String = setup.vehicle_livery
	var scene := HomeScene.new(setup.vehicle, field_path, setup.lighting_config, setup.night_options,
		preferences.get("sky_config", SkyConfig.defaults()), landscape_id, livery, true)
	home_scene = scene
	_connect_home_preview(scene)
	if not scene.field_errors.is_empty():
		if before_install.is_valid():
			before_install.call()
		add_child(scene) # reports the field error exactly as show_home() does
		_start_update_check()
		_finish_home_build()
		return
	var portable_path := HomePreviewResources.path_for(setup.vehicle, livery)
	var model_path := HomePreviewResources.startup_path_for(setup.vehicle, portable_path) if first_home \
		else HomePreviewResources.NativeTextureScene.preferred(portable_path)
	var model_requested := not model_path.is_empty() \
		and ResourceLoader.load_threaded_request(model_path, "PackedScene", false) == OK
	if first_home:
		_begin_startup_preview(setup.vehicle, model_path if model_requested else "")
	# Untyped: a coroutine aborted by a script error resumes with null, which must read as a failure.
	var outcome: Variant = await scene.build_world_staged(_home_build_checkpoint)
	var built: bool = outcome is bool and outcome
	var model: Resource = null
	if model_requested:
		# Every request is drained with frames still drawn, including after cancellation, so the
		# engine releases its load token (the loader may need main-thread work to finish).
		while ResourceLoader.load_threaded_get_status(model_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if is_inside_tree() and not _home_build_cancelled and _home_build_progress.is_valid():
				_home_build_progress.call("Preparing aircraft")
			await _flight_loading_draw()
		_startup_selected_resource = ""
		model = ResourceLoader.load_threaded_get(model_path)
		_home_build_yield_usec = Time.get_ticks_usec()
	if not portable_path.is_empty() and model_path != portable_path and not model is PackedScene:
		HomePreviewResources.NativeTextureScene.discard(portable_path)
	if built:
		# Present the stage before the indivisible aircraft build.
		outcome = await _home_build_checkpoint("Preparing aircraft", true)
		built = outcome is bool and outcome
	if built and is_inside_tree():
		outcome = await scene.finish_staged_construction(_light_geometry_worker(),
			_home_build_checkpoint.bind("Preparing aircraft lighting", true))
		built = outcome is bool and outcome
		if built and first_home:
			# Present the curtain between assembly and the first 3D pipeline uploads.
			outcome = await _home_build_checkpoint("Preparing aircraft", true)
			built = outcome is bool and outcome
	if not built or not is_inside_tree():
		if home_scene == scene:
			home_scene = null
		scene.free()
		if not is_inside_tree():
			_finish_home_build()
			return
		if _home_build_cancelled:
			_finish_home_build()
			if not renderer_guard_path.is_empty():
				RendererGuard.confirm(renderer_guard_path) # a deliberate quit is not a renderer failure
			await shutdown_home_for_exit() # drain workers, as the normal quit does
			if is_inside_tree():
				_finish_app_quit(false)
			return
		# Any other staged failure keeps the former synchronous route, so Home is never left empty.
		push_warning("Staged Home construction failed; building Home synchronously.")
		if before_install.is_valid():
			before_install.call()
		show_home()
		_start_update_check()
		_finish_home_build()
		return
	# The Stik engine is a build dependency, never a selectable model. The
	# local reference covers construction without using a broker slot.
	if not portable_path.is_empty() and model is PackedScene and is_instance_valid(_home_preview_resources):
		_home_preview_resources.retain_loaded(model_path, model) # the same bounded broker as preview loads
	add_child(scene)
	# The 3D view's first draw (shader and texture preparation) gets its own frame, before the menu.
	await _flight_loading_draw()
	if not is_inside_tree():
		_finish_home_build()
		return
	if first_home:
		await _finish_startup_preview()
		if not is_inside_tree():
			_finish_home_build()
			return
	if before_install.is_valid():
		before_install.call()
	_install_home(setup)
	_start_update_check()
	var quit_requested := _home_build_cancelled
	_finish_home_build()
	if quit_requested:
		quit_app() # a close request after the last checkpoint takes the normal Home quit route


func _finish_home_build() -> void:
	if _startup_targets.is_valid():
		_startup_targets = Callable()
		_startup_selected_resource = ""
		if not home_wait_for_predictions and home_cover_warmup_usec > 0 and not _home_build_cancelled \
				and is_instance_valid(home_scene) and screens.is_top("home"):
			var key := "%d|%s||1" % [home_scene.get_instance_id(), home.selected_id()]
			_preview_stream.enter_home(key, Time.get_ticks_msec())
		else:
			_preview_stream.stop(_home_preview_resources)
		if is_instance_valid(_home_preview_resources):
			_home_preview_resources.process_mode = _startup_broker_mode
	home_build_pending = false
	_departing_world_resources.clear() # Home now references what it reused; the rest may unload
	_home_build_cancelled = false
	if _home_rebuild_after_build:
		_home_rebuild_after_build = false
		_queue_home_scene_rebuild.call_deferred()
	_home_build_progress = Callable()
	startup_progress = Callable()
	RendererGuard.confirm_hold = false
	if _debug_bridge_deferred and is_inside_tree():
		_debug_bridge_deferred = false
		add_child(DebugBridge.new())


## Reports the stage and yields one drawn frame once roughly a 60 Hz frame of work has accumulated
## (or always, before an indivisible step), so small stages batch while long ones still show progress.
## Quit cancels at the next checkpoint.
func _home_build_checkpoint(stage: String, always_yield := false) -> bool:
	if _home_build_cancelled or not is_inside_tree():
		return false
	if _home_build_progress.is_valid():
		_home_build_progress.call(stage)
	if always_yield or Time.get_ticks_usec() - _home_build_yield_usec >= 12000:
		if _startup_targets.is_valid():
			_tick_startup_preview()
		await _flight_loading_draw()
		_home_build_yield_usec = Time.get_ticks_usec()
	return not _home_build_cancelled and is_inside_tree()


## Only the branded startup's Home route; arguments select technical routes that never stage.
func _first_home_staged_requested() -> bool:
	return startup_progress.is_valid() and DisplayServer.get_name() != "headless" and user_args.is_empty()


## Home choices and their session side effects, shared by both Home construction routes.
func _home_setup() -> Dictionary:
	var aircraft: String = Preferences.resolve_player_selection(preferences)
	# UI-32 (UI-30 AS-3): a rotorcraft only shows the weather without turbulence; the saved selection keeps it.
	var home_weather: Dictionary = weather_for_aircraft(aircraft, preferences.get("weather_config", WeatherSettings.defaults()))
	var night_options: Dictionary = _night_options_from_preferences()
	var checked_lighting: Dictionary = TimeOfDay.validate(preferences.get("lighting_config", TimeOfDay.defaults()))
	var lighting_config: Dictionary = checked_lighting.config if checked_lighting.get("ok", false) else TimeOfDay.defaults()
	var world_preset: String = preferences.get("time_of_day", "day")
	if lighting_config.mode == "astronomical":
		world_preset = "day" # one active lighting selection; an explicit lighting config supersedes the FW selector
		preferences.time_of_day = world_preset
	Conditions.session_preset = world_preset
	MoonConfig.session_config = _moon_config_from_preferences() # FW-MOON-12: before Home and Fly build their worlds
	# UI-39: a saved RC vehicle (car, quad, blimp) is Home's selection and backdrop; the aircraft stays remembered.
	var activity := str(preferences.get("home_vehicle", ""))
	if not VehicleRoster.is_activity(activity):
		activity = ""
	var vehicle := activity if not activity.is_empty() else aircraft
	var vehicle_livery := _home_paint_for(vehicle)
	return {aircraft = aircraft, activity = activity, vehicle = vehicle, vehicle_livery = vehicle_livery,
		home_weather = home_weather, night_options = night_options, lighting_config = lighting_config, world_preset = world_preset}


func _install_home(setup: Dictionary) -> void:
	var aircraft: String = setup.aircraft
	var home_weather: Dictionary = setup.home_weather
	var lighting_config: Dictionary = setup.lighting_config
	var world_preset: String = setup.world_preset
	var home := Home.new(not android_preview and online_factory.is_valid())
	if android_preview:
		home.set_touch_mode(preferences.get("touch_stick_mode", 2))
	if home.online_button:
		home.online_requested.connect(_start_online)
	home.boat_waves = _boat_waves
	home.boat_energy = _boat_energy.duplicate()
	home.statistics_service = statistics_service
	home.ground_vehicle_id = selected_ground_vehicle_id
	home.runway_available = Landscapes.has_bundled_runway(landscape_id, home_scene.field.get("id", ""))
	home.rotorcraft_pad_available = not home_scene.field.get("rotorcraft_pad", {}).is_empty()
	home.set_landscape(landscape_id)
	home.set_battery_mode(preferences.get("battery_mode", Preferences.DEFAULTS.battery_mode))
	home.set_fuel_fill(preferences.get("fuel_fill", Preferences.DEFAULTS.fuel_fill))
	home.aerotow.restore(preferences.get("glider_tow", ""))
	home.set_aircraft(aircraft)
	home.set_start_preferences(preferences.get("start_choice", Preferences.DEFAULTS.start_choice),
		preferences.get("rotorcraft_start_choice", Preferences.DEFAULTS.rotorcraft_start_choice),
		preferences.get("airship_start_choice", Preferences.DEFAULTS.airship_start_choice))
	if not str(setup.get("activity", "")).is_empty():
		home.set_activity(setup.activity)
	home.set_livery(setup.vehicle_livery)
	home.custom_wind_available = _can_recall_custom_wind(aircraft)
	home.set_weather_config(home_weather)
	home.set_lighting_config(lighting_config)
	home.set_sky_config(preferences.get("sky_config", SkyConfig.defaults()))
	home.set_failure_config(preferences.get("failure_config", FailureConfig.defaults()))
	home.set_out_of_trim_config(preferences.get("out_of_trim_config", OutOfTrim.defaults()))
	home.set_companion_config(preferences.get("companion_config", CompanionConfig.defaults()))
	home.set_time_of_day(world_preset)
	home.fly_requested.connect(_start_home_flight)
	home.imported_flight_requested.connect(_start_imported_flight)
	home.launch_setup_changed.connect(_on_home_launch_setup_changed)
	home.ground_vehicle_requested.connect(start_ground_vehicle)
	home.airship_requested.connect(start_airship)
	home.multirotor_requested.connect(start_multirotor)
	home.glider_requested.connect(_start_dedicated_activity.bind(VehicleRoster.Glider.ID))
	home.floatplane_requested.connect(_start_dedicated_activity)
	home.boat_requested.connect(func(waves: bool) -> void:
		_start_dedicated_activity(home.activity_id, waves))
	home.workshop_requested.connect(open_workshop)
	home.parachutes.scene_source = func() -> Node3D: return home_scene
	home.parachutes.use_store(toy_loads)
	home.smoke.saved_choice = func(id: String) -> Dictionary: return preferences.get("smoke", {}).get(id, {})
	home.smoke.choice_changed.connect(set_smoke_choice)
	home.smoke.reload()
	home.aerotow.choice_changed.connect(func(choice: String) -> void:
		preferences.glider_tow = choice
		_save_home_selection())
	home.fireworks.scene_source = home.parachutes.scene_source
	home.fireworks.saved_choice = func(id: String) -> String: return preferences.get("fireworks", {}).get(id, "")
	home.fireworks.saved_skin = func(id: String) -> String: return preferences.get("firework_skins", {}).get(id, "")
	home.fireworks.skin_changed.connect(func(id: String, skin: String) -> void:
		var skins: Dictionary = preferences.get("firework_skins", {}).duplicate()
		skins[id] = skin
		preferences.firework_skins = skins
		_save_home_selection())
	home.fireworks.choice_changed.connect(func(id: String, choice: String) -> void:
		var choices: Dictionary = preferences.get("fireworks", {}).duplicate()
		if choice.is_empty():
			choices.erase(id)
		else:
			choices[id] = choice
		preferences.fireworks = choices
		_save_home_selection())
	home.fireworks.reload()
	home.toy_workshop_requested.connect(func(from: Control) -> void:
		_last_workshop_page = "setup"
		open_workshop(from))
	home.landing_practice_requested.connect(func(direction: String) -> void: start_flight({}, "", direction))
	home.natural_random_requested.connect(open_natural_random)
	home.aircraft_requested.connect(set_aircraft)
	home.activity_requested.connect(set_vehicle)
	home.livery_picker_requested.connect(open_livery_picker)
	home.variants_requested.connect(open_variant_picker)
	home.explore_requested.connect(open_explorer)
	home.landscape_requested.connect(set_landscape)
	home.start_requested.connect(set_start_choice)
	home.quit_requested.connect(quit_app)
	home.language_requested.connect(set_language)
	home.help_requested.connect(open_help)
	home.controls_requested.connect(open_controls)
	home.settings_requested.connect(open_settings)
	home.gpu_review_requested.connect(open_settings.bind(true))
	home.statistics_requested.connect(open_statistics)
	home.weather_requested.connect(open_weather)
	home.time_requested.connect(set_time_of_day)
	home.wind_preset_requested.connect(set_wind_preset)
	home.failures_requested.connect(open_failures_settings)
	home.trim_practice_requested.connect(open_trim_practice_settings)
	home.companions_requested.connect(open_companions_settings)
	home.update_download_requested.connect(_on_update_download)
	home.update_hidden.connect(_on_update_hidden)
	home.update_later.connect(_on_update_later)
	screens.push("home", home)
	RTSmoke.record("home", renderer_guard_path)
	if controllers != null: controllers.refresh()
	_update_controller_home()
	_update_controller_button_prompts()
	home.set_note(_settings_note)
	_refresh_basic_graphics_notice(display_preferences.config)
	_refresh_telemetry_home_note()
	home.set_stock_selection_notice(Preferences.retained_aircraft(preferences))
	if not _update_info.is_empty():
		home.show_update(_update_info) # the notice survives a flight: Home is rebuilt after End flight


func _activity_landscape_refused() -> bool:
	var error := Landscapes.vehicle_activity_error(landscape_id)
	if error.is_empty():
		return false
	if home != null:
		home.set_note(tr(error))
	_menu_feedback(&"reject")
	return true


## Home remains interactive while these two activity routes wait for earlier preparation.
func _drain_activity_preparation() -> bool:
	if not _home_scene_preparation_busy() and (not is_instance_valid(_home_flight_preparation) or _home_flight_preparation.is_drained()):
		return true
	var surface := home
	var revision := _home_activity_revision
	_home_preparation_route_pending = true
	await shutdown_home_flight_preparation()
	_home_preparation_route_pending = false
	_home_prefetch_suspended = false
	return is_inside_tree() and screens.is_top("home") and is_instance_valid(surface) and home == surface \
		and not _home_preparation_quit_pending and not _loading_active \
		and _home_activity_revision == revision


## A cancelled launch must leave Home able to finish any pending change to its backdrop.
func _suspend_preview_for_launch() -> void:
	_preview_stream.stop(_home_preview_resources, true)
	_loading_restore_home_rebuild = _home_rebuild_queued
	_home_rebuild_queued = false
	_home_rebuild_source = null
	if home_scene != null:
		home_scene.suspend_preview()


## The loading surface owns foreground checkpoints until a complete activity can replace Home.
func _prepare_activity_launch(departing_home: Control, vehicle_id: String, staged: bool) -> bool:
	if not staged:
		return await _drain_activity_preparation()
	_loading_active = true
	_loading_cancelled = false
	_loading_quit_requested = false
	_loading_focus_lost = false
	_loading_started_usec = Time.get_ticks_usec()
	_loading_phase_usec = _loading_started_usec
	_loading_phase = ""
	last_flight_loading = {status = "loading", phases = [], aircraft = vehicle_id,
		landscape = Landscapes.DEFAULT_ID if VehicleRoster.family(vehicle_id) in [VehicleRoster.BOAT, VehicleRoster.FLOATPLANE] else landscape_id,
		accepted_usec = _loading_started_usec}
	_suspend_preview_for_launch()
	_loading_screen = FlightLoading.new(departing_home.theme)
	_loading_screen.configure("%s · %s" % [tr(VehicleRoster.short_name(vehicle_id)), departing_home.start_button.text])
	_loading_screen.show_preparation_notice(false)
	_loading_screen.cancel_requested.connect(cancel_flight_loading)
	screens.push("loading", _loading_screen, null, false)
	if not await _flight_loading_checkpoint("Preparing resources"):
		if is_inside_tree():
			_cancel_loading_before_candidate(departing_home)
		return false
	if _home_scene_preparation_busy() or (is_instance_valid(_home_flight_preparation) and not _home_flight_preparation.is_drained()):
		_home_preparation_route_pending = true
		await shutdown_home_flight_preparation()
		_home_preparation_route_pending = false
		_home_prefetch_suspended = false
		if not is_inside_tree() or _home_preparation_quit_pending:
			return false
	if not await _flight_loading_checkpoint("Checking landscape"):
		if is_inside_tree():
			_cancel_loading_before_candidate(departing_home)
		return false
	return true


func _attach_activity_candidate(candidate: Node3D, departing_home: Control, staged: bool) -> bool:
	if departing_home != null and "camera_preferences" in candidate:
		candidate.camera_preferences = DisplayPreferences.CameraSettings.normalized(display_preferences.config)
	if staged:
		candidate.process_mode = Node.PROCESS_MODE_DISABLED
		if candidate.has_method("prepare_activity"):
			candidate.startup_checkpoint = _flight_loading_checkpoint
	add_child(candidate)
	if staged:
		if candidate.has_method("prepare_activity"):
			await candidate.prepare_activity()
		if is_inside_tree() and "session" in candidate \
				and str(candidate.get("startup_error")).is_empty():
			last_flight_loading.draw_warmup = await FlightDrawWarmup.prepare(candidate, _warmup_ready,
				_flight_dynamic_resolution is FlightCompatibilityResolution)
			if is_inside_tree() and is_instance_valid(candidate):
				await _prepare_scaled_entry(candidate.session)
				# Trucks already draw their drive view under cover. Keep the blimp and
				# quad held while their first camera draws finish compiling pipelines.
				if is_instance_valid(candidate) and RenderingServer.get_rendering_device() != null \
						and not candidate.has_method("prepare_drive_view"):
					last_flight_loading.draw_warmup = await FlightDrawWarmup.settle_flight(candidate, _covered_view_ready)
		if not is_inside_tree() or not is_instance_valid(candidate):
			return false
		if _loading_cancelled:
			remove_child(candidate)
			candidate.queue_free()
			_cancel_loading_before_candidate(departing_home, "", true)
			return false
		candidate.process_mode = Node.PROCESS_MODE_INHERIT
	return true


func _commit_activity_loading() -> void:
	_loading_screen.set_committing()
	_remove_flight_loading_screen()
	screens.pop(false, false)
	_finish_flight_loading("ready")


## Ground vehicles have their own data/session contract; aircraft catalog and preferences stay aircraft-only.
func start_ground_vehicle(vehicle_id: String = "") -> void:
	if online or _home_preparation_route_pending or _home_preparation_quit_pending or _loading_active or home_build_pending:
		return
	if not await _drain_activity_preparation():
		return
	if ground_vehicle != null or flight != null:
		return
	if vehicle_id.is_empty():
		vehicle_id = home.ground_vehicle_id if home != null else "mt8-bisonte"
	if not preload("res://vehicles/ground/vehicle_catalog.gd").contains(vehicle_id) or _activity_landscape_refused():
		return
	var departing_home := home
	if departing_home != null and not screens.is_top("home"):
		return
	var staged := departing_home != null and flight_loading_enabled
	if staged and not await _prepare_activity_launch(departing_home, vehicle_id, staged):
		return
	if departing_home != null and not staged:
		screens.pop(false, false)
	if home_scene != null:
		remove_child(home_scene)
	var candidate: Node3D
	if ground_vehicle_factory.is_valid():
		candidate = ground_vehicle_factory.call()
	else:
		var script = load("res://vehicles/ground/ground_scene.gd")
		if script != null and script.can_instantiate():
			candidate = script.new()
	var error := "Ground vehicle activity could not be loaded"
	if candidate != null:
		if _has_property(candidate, "departure_managed"):
			candidate.departure_managed = true
		if _has_property(candidate, "vehicle_id"):
			candidate.vehicle_id = vehicle_id
		if _has_property(candidate, "vehicle_skin"):
			candidate.vehicle_skin = _home_paint_for(vehicle_id) if departing_home != null else ""
		if _has_property(candidate, "field_path"):
			candidate.field_path = field_path
			candidate.lighting_config = preferences.get("lighting_config", TimeOfDay.defaults()).duplicate(true)
			candidate.night_options = _night_options_from_preferences()
			candidate.sky_config = preferences.get("sky_config", SkyConfig.defaults()).duplicate(true)
		if controllers != null and _has_property(candidate, "controller_registry"):
			candidate.controller_registry = controllers.registry
		if not await _attach_activity_candidate(candidate, departing_home, staged):
			return
		error = str(candidate.get("startup_error"))
		if error.is_empty():
			if staged:
				_commit_activity_loading()
			_menu_feedback(&"accept")
			ground_vehicle = candidate
			selected_ground_vehicle_id = vehicle_id
			ground_vehicle.home_requested.connect(end_ground_vehicle)
			if departing_home != null: departing_home.queue_free()
			if home_scene != null: home_scene.queue_free()
			home_scene = null
			return
		remove_child(candidate)
		candidate.queue_free()
	if staged:
		_cancel_loading_before_candidate(departing_home, error, true)
		return
	if home_scene != null:
		add_child(home_scene)
		home_scene.camera.make_current()
	if departing_home != null:
		screens.push("home", departing_home)
		departing_home.set_note(error)
		_menu_feedback(&"reject")
	else:
		printerr(error)
		get_tree().quit(ERR_CANT_CREATE)


## BL-10: the RC blimp activity occupies the same exclusive activity slot as ground vehicles, so every existing
## "no activity running" guard, controller hook and exit request also covers it. Its physics/data are its own.
func start_airship(skin_id: String = "") -> void:
	if online or _home_preparation_route_pending or _home_preparation_quit_pending or _loading_active or home_build_pending:
		return
	if ground_vehicle != null or flight != null or _activity_landscape_refused():
		return
	var departing_home := home
	if departing_home != null and not screens.is_top("home"):
		return
	var staged := departing_home != null and flight_loading_enabled
	if not await _prepare_activity_launch(departing_home, "rc-blimp-5m", staged):
		return
	if skin_id.is_empty():
		skin_id = home.airship_skin_id if home != null else "tiburon-blanco"
	if departing_home != null and not staged:
		screens.pop(false, false)
	if home_scene != null:
		remove_child(home_scene)
	var candidate: Node3D
	var script = load("res://vehicles/airship/airship_scene.gd")
	if script != null and script.can_instantiate():
		candidate = script.new()
	var error := "RC blimp activity could not be loaded"
	if candidate != null:
		candidate.departure_managed = true
		candidate.skin_id = skin_id
		if departing_home != null:
			candidate.start_index = 1 if departing_home.start_choice == "runway" else 0
			if departing_home.selected_id() == VehicleRoster.AirshipCatalog.STOCK_ID:
				candidate.firework_choice = departing_home.fireworks.launch_choice()
				candidate.firework_skin = departing_home.fireworks.launch_skin()
		candidate.field_path = field_path
		candidate.lighting_config = preferences.get("lighting_config", TimeOfDay.defaults()).duplicate(true)
		candidate.night_options = _night_options_from_preferences()
		candidate.sky_config = preferences.get("sky_config", SkyConfig.defaults()).duplicate(true)
		if controllers != null:
			candidate.controller_registry = controllers.registry
			candidate.controller_profile_for = Callable(controllers, "profile_for_device")
			candidate.controller_confirmation = Callable(controllers, "_confirmed_gamepad_connection")
		if not await _attach_activity_candidate(candidate, departing_home, staged):
			return
		error = str(candidate.get("startup_error"))
		if error.is_empty():
			if staged:
				_commit_activity_loading()
			_menu_feedback(&"accept")
			ground_vehicle = candidate
			if departing_home != null and preferences.airship_start_choice != departing_home.airship_start_preference:
				preferences.airship_start_choice = departing_home.airship_start_preference
				var saved: Error = Preferences.save_to(preferences_path, preferences)
				if saved != OK:
					_settings_note = _settings_save_error(saved)
					candidate.hud.flash(_settings_note)
			ground_vehicle.home_requested.connect(end_ground_vehicle)
			if departing_home != null:
				ground_vehicle.skin_changed.connect(_save_activity_airship_skin)
				if (not staged or not _loading_focus_lost) and window_focus_probe.call():
					ground_vehicle.handle_action("resume")
				else:
					ground_vehicle.hud.show_menu(tr("Window focus lost. Resume when ready."), true)
				if ground_vehicle.hud.menu_visible:
					ground_vehicle.hud.resume_button.grab_focus()
			if departing_home != null: departing_home.queue_free()
			if home_scene != null: home_scene.queue_free()
			home_scene = null
			return
		remove_child(candidate)
		candidate.queue_free()
	if staged:
		_cancel_loading_before_candidate(departing_home, error, true)
		return
	if home_scene != null:
		add_child(home_scene)
		home_scene.camera.make_current()
	if departing_home != null:
		screens.push("home", departing_home)
		departing_home.set_note(error)
		_menu_feedback(&"reject")
	else:
		printerr(error)
		get_tree().quit(ERR_CANT_CREATE)


func _save_activity_airship_skin(skin: String) -> void:
	_home_paints.remember("rc-blimp-5m", skin)
	preferences.airship_skin = skin
	var error := Preferences.save_to(preferences_path, preferences)
	if error != OK:
		ground_vehicle.hud.flash(_settings_save_error(error))


## DR-36a: the experimental FPV quad occupies the same exclusive activity slot as the ground vehicles and the blimp,
## so every "no activity running" guard, controller hook and exit request also covers it. Its physics/data are its own.
func start_multirotor(vehicle_id: String = "") -> void:
	const MultirotorCatalog := preload("res://vehicles/multirotor/multirotor_catalog.gd")
	if vehicle_id.is_empty():
		vehicle_id = MultirotorCatalog.ID
	if MultirotorCatalog.contains(vehicle_id):
		await _start_dedicated_activity(vehicle_id)


## The quad uses the selected landscape. Glider lessons and lake activities supply dedicated fields.
func _start_dedicated_activity(vehicle_id: String, waves := false) -> void:
	var boat := vehicle_id in VehicleRoster.BOAT_IDS
	var floatplane := VehicleRoster.family(vehicle_id) == VehicleRoster.FLOATPLANE
	var glider := vehicle_id == VehicleRoster.Glider.ID
	if online or _home_preparation_route_pending or _home_preparation_quit_pending or _loading_active or home_build_pending:
		return
	if not await _drain_activity_preparation():
		return
	if ground_vehicle != null or flight != null:
		return
	if not glider and not boat and not floatplane and _activity_landscape_refused():
		return
	var departing_home := home
	if departing_home != null and not screens.is_top("home"):
		return
	var tow: String = departing_home.aerotow.launch_choice() if glider and departing_home != null else ""
	var staged := departing_home != null and flight_loading_enabled
	if staged and not await _prepare_activity_launch(departing_home, vehicle_id, staged):
		return
	if departing_home != null and not staged:
		screens.pop(false, false)
	if home_scene != null:
		remove_child(home_scene)
	var candidate: Node3D
	var path := "res://vehicles/multirotor/multirotor_scene.gd"
	if glider:
		path = "res://vehicles/glider/glider_scene.gd"
	elif boat:
		path = VehicleRoster.BOAT_SCENE
	elif floatplane:
		path = VehicleRoster.HERON_SCENE
	var script = load(path)
	if script != null and script.can_instantiate():
		candidate = script.new()
	var error := tr("Glider activity could not be loaded") if glider else tr("FPV quad activity could not be loaded")
	if boat:
		error = tr("Speedboat activity could not be loaded")
	if floatplane:
		error = tr("Floatplane activity could not be loaded")
		if candidate != null:
			candidate.vehicle_id = vehicle_id
			candidate.controller_service = controllers
			candidate.has_home = has_home
	if candidate != null:
		candidate.vehicle_skin = _home_paint_for(vehicle_id) if departing_home != null else ""
	if candidate != null and not glider and not floatplane:
		if boat:
			candidate.vehicle_id = vehicle_id
			candidate.waves = waves
			candidate.energy_option = int(_boat_energy.get(vehicle_id, 0))
			if controllers != null:
				candidate.controller_profile_for = Callable(controllers, "profile_for_device")
				candidate.controller_confirmation = Callable(controllers, "_confirmed_gamepad_connection")
		else:
			candidate.departure_managed = true
			candidate.vehicle_id = vehicle_id
			candidate.field_path = field_path
		candidate.lighting_config = preferences.get("lighting_config", TimeOfDay.defaults()).duplicate(true)
		candidate.night_options = _night_options_from_preferences()
		candidate.sky_config = preferences.get("sky_config", SkyConfig.defaults()).duplicate(true)
		if controllers != null:
			candidate.controller_registry = controllers.registry
	if candidate != null:
		if not await _attach_activity_candidate(candidate, departing_home, staged):
			return
		error = str(candidate.get("startup_error"))
		if error.is_empty() and not tow.is_empty() and not candidate.start_tow(tow == "breeze"):
			error = tr("Glider activity could not be loaded") + " " + candidate.notice
		if error.is_empty():
			if staged:
				if candidate.has_method("finish_activity_preparation"): candidate.finish_activity_preparation()
				_commit_activity_loading()
			_menu_feedback(&"accept")
			if boat and staged and (_loading_focus_lost or not window_focus_probe.call()):
				candidate.session.set_pause(true)
			ground_vehicle = candidate
			ground_vehicle.home_requested.connect(end_ground_vehicle)
			if departing_home != null: departing_home.queue_free()
			if home_scene != null: home_scene.queue_free()
			home_scene = null
			return
		remove_child(candidate)
		candidate.queue_free()
	if staged:
		_cancel_loading_before_candidate(departing_home, error, true)
		return
	if home_scene != null:
		add_child(home_scene)
		home_scene.camera.make_current()
	if departing_home != null:
		screens.push("home", departing_home)
		departing_home.set_note(error)
		_menu_feedback(&"reject")
	else:
		printerr(error)
		get_tree().quit(ERR_CANT_CREATE)


func end_ground_vehicle() -> void:
	if ground_vehicle == null:
		return
	if not has_home:
		quit_app()
		return
	_begin_exit_request("end_ground", [_ground_recorder()], Callable(self, "_commit_end_ground_vehicle"))


func _commit_end_ground_vehicle() -> void:
	if ground_vehicle.get("vehicle_id") in VehicleRoster.BOAT_IDS:
		_boat_waves = ground_vehicle.waves
	_menu_feedback(&"exit")
	_departing_world_resources = WorldResourceHold.collect(ground_vehicle) # Home reuses them instead of reloading
	remove_child(ground_vehicle)
	ground_vehicle.queue_free()
	ground_vehicle = null
	_complete_exit_request()
	if controllers != null:
		_controller_ui_changed(controllers.registry.selected_device_id("ui"))
	_return_home()


func _settings_save_error(error: int) -> String:
	if error == ERR_ALREADY_IN_USE:
		return tr(SettingsScreen.PROFILE_CONFLICT)
	return tr("Could not save settings (error %d).") % error


## Applies a language at once and remembers it. A failed save keeps the language for this session and says so.
## Returns whether the requested value is now in effect: false for an unknown id, while loading, or when the
## app adjusted it (game findings #7). UI callers may ignore it; scripts and tools must not.
func set_language(code: String) -> bool:
	if not Preferences.LANGUAGES.has(code):
		return false
	TranslationServer.set_locale(code)
	preferences.language = code
	if is_instance_valid(telemetry):
		telemetry.set_locale(code) # TELEM-03: a language without a reviewed notice turns collection off
	var err := Preferences.save_to(preferences_path, preferences)
	var active_settings: Node = screens.get_screen("settings") if screens != null else null
	if active_settings != null:
		active_settings.set_language_save_outcome(err, not bool(preferences.get("writable", true)))
	if err != OK:
		_menu_feedback(&"reject")
	if home != null:
		home.set_note("" if err == OK else _settings_save_error(err))
		_refresh_telemetry_home_note() # the status line in the new language, unless an error took the line
	return true # a failed save keeps the language for this session


## Shows another aircraft on Home (card and backdrop) and remembers it, like the language: a failed save keeps the
## choice for this session and says so.
## Returns whether the requested value is now in effect: false for an unknown id, while loading, or when the
## app adjusted it (game findings #7). UI callers may ignore it; scripts and tools must not.
func set_aircraft(id: String) -> bool:
	if _loading_active: return false
	if home == null or not Catalog.is_player_selectable(id):
		return false
	id = Catalog.canonical_id(id)
	if _telemetry_is_on():
		telemetry.note_aircraft_choice(id)
	if home.selected_id() != id:
		_home_activity_revision += 1
	preferences.aircraft = id
	preferences.home_vehicle = "" # UI-39: an aircraft replaces a selected RC vehicle
	home.custom_wind_available = _can_recall_custom_wind(id)
	home.set_aircraft(id) # shows the start remembered for this vehicle class (UI-32, UI-30 AS-7)
	home.set_livery(_home_paint_for(id, home.livery_choices()))
	# UI-32 (UI-30 AS-3): show and fly a rotorcraft without turbulence; never remove it from the saved weather.
	home.set_weather_config(weather_for_aircraft(id, preferences.get("weather_config", WeatherSettings.defaults())))
	if preferences.start_choice == FlightStarts.HALF_POWER:
		preferences.start_choice = "airborne" # D6e-R4: the former explicit choice is Home's airborne start
	if home_scene != null:
		home_scene.request_aircraft(id, home.livery_id)
	_save_home_selection(true)
	home.set_stock_selection_notice(Preferences.retained_aircraft(preferences))
	return true


## UI-39: selects any Home vehicle (a VehicleRoster id): an aircraft through set_aircraft(), or an RC car, the FPV
## quad or the RC blimp, which Home's Fly then starts as its activity. Remembered like the aircraft; the aircraft
## preference itself is never overwritten by a vehicle. Same return contract as set_aircraft().
func set_vehicle(id: String) -> bool:
	if not VehicleRoster.is_activity(id):
		return set_aircraft(id)
	if _loading_active or home == null:
		return false
	if home.selected_id() != id:
		_home_activity_revision += 1
	preferences.home_vehicle = id
	home.set_activity(id)
	home.set_livery(_home_paint_for(id, home.livery_choices()))
	if home_scene != null:
		home_scene.request_aircraft(id, home.livery_id)
	_save_home_selection()
	home.set_stock_selection_notice(Preferences.retained_aircraft(preferences))
	return true


## UI-39: the model a rebuilt Home backdrop shows: Home's selected vehicle (an RC vehicle or the aircraft).
func _home_backdrop_vehicle() -> String:
	if home != null:
		return home.selected_id()
	var activity := str(preferences.get("home_vehicle", ""))
	return activity if VehicleRoster.is_activity(activity) else str(preferences.get("aircraft", Preferences.DEFAULTS.aircraft))


func _home_backdrop_livery() -> String:
	if home != null:
		return home.livery_id
	var vehicle := _home_backdrop_vehicle()
	return _home_paint_for(vehicle)


## A concrete session paint feeds both preview and launch, including Natural Random's aircraft.
func _home_paint_for(vehicle: String, choices: Variant = null) -> String:
	if _home_paints == null:
		return ""
	if choices == null:
		choices = HomePaints.choices_for(vehicle)
	return _home_paints.choose(vehicle, choices, preferences.paint_favorites.get(vehicle))


func _launch_paint(vehicle: String, departing_home: Control) -> String:
	if departing_home.selected_id() != vehicle:
		return _home_paint_for(vehicle)
	var selected: String = departing_home.livery_id
	if selected.is_empty() or AirplaneBuilder.has_livery(vehicle, selected):
		return selected
	return _refresh_launch_paint(vehicle, departing_home)


func _refresh_launch_paint(vehicle: String, departing_home: Control) -> String:
	departing_home.refresh_liveries()
	return departing_home.set_livery(_home_paint_for(vehicle, departing_home.livery_choices()))


## A failed or cancelled launch can return to a retained model after an archive
## disappeared. Lighting refresh alone does not change the displayed paint.
func _restore_launch_paint(departing_home: Control, vehicle: String) -> void:
	if departing_home.selected_id() != vehicle or not CustomSkin.supports(vehicle):
		return
	if CustomSkin.is_custom_id(departing_home.livery_id):
		_launch_paint(vehicle, departing_home)
	if home_scene != null and home_scene.requested_aircraft == vehicle and home_scene.requested_livery != departing_home.livery_id:
		home_scene.request_aircraft(vehicle, departing_home.livery_id)


## Trying a paint changes the active selection. Only the gallery's favorite action pins a startup paint.
func set_livery(livery: String) -> void:
	if _loading_active: return
	if home == null:
		return
	var previous: String = home.livery_id
	var resolved: String = home.set_livery(livery)
	if home.has_multiple_liveries():
		_home_paints.remember(home.selected_id(), resolved)
	if previous != resolved:
		_home_activity_revision += 1
	if not home.activity_id.is_empty():
		var vehicle: String = home.activity_id
		if VehicleRoster.uses_stock_paints(vehicle):
			# The delivered paint ("") keeps no entry.
			var skins: Dictionary = (preferences.get("vehicle_skins", {}) as Dictionary).duplicate()
			if resolved.is_empty():
				skins.erase(vehicle)
			else:
				skins[vehicle] = resolved
			preferences.vehicle_skins = skins
			if home_scene != null:
				home_scene.request_aircraft(vehicle, resolved)
			_save_home_selection()
			return
		if resolved.is_empty():
			return
		preferences.airship_skin = resolved
		if home_scene != null:
			home_scene.request_aircraft(vehicle, resolved)
		_save_home_selection()
		return
	var id: String = home.aircraft_id
	var liveries: Dictionary = preferences.get("liveries", {}).duplicate()
	if resolved.is_empty():
		liveries.erase(id)
	else:
		liveries[id] = resolved
	preferences.liveries = liveries
	if home_scene != null:
		home_scene.request_aircraft(id, home.livery_id)
	_save_home_selection()


## SM-27: the smoke card of Home. {} takes the smoke off.
func set_smoke_choice(id: String, choice: Dictionary) -> void:
	var smokes: Dictionary = preferences.get("smoke", {}).duplicate()
	if choice.is_empty():
		smokes.erase(id)
	else:
		smokes[id] = choice
	preferences.smoke = smokes
	_save_home_selection()


func open_livery_picker(from: Control = null) -> void:
	if _loading_active or home == null or not screens.is_top("home"): return
	var choices: Array = home.livery_choices()
	var vehicle_id: String = home.selected_id() # UI-39: the RC blimp's skins use the same gallery
	var custom_skins: bool = home.activity_id.is_empty() and CustomSkin.supports(vehicle_id)
	if choices.size() < 2 and not custom_skins: return
	var dialog := LiveryPicker.new(choices, home.livery_id, tr(VehicleRoster.short_name(vehicle_id)), home.livery_preview_cache, home.theme, custom_skins,
		preferences.paint_favorites.get(vehicle_id))
	if home_scene != null and home_scene.requested_aircraft == vehicle_id and home_scene.requested_livery == home.livery_id:
		dialog.set_preview_state(home_scene.preview_state())
	dialog.set_save_error(_selection_save_error)
	if home_scene is HomeScene and home_scene.showcase != null:
		dialog.enable_inspection(home_scene.showcase.inspect, _home_pointer)
	dialog.save_retry_requested.connect(func() -> void:
		if not _loading_active and screens.top() == dialog and home != null \
				and home.selected_id() == vehicle_id and _selection_save_error != OK:
			_save_home_selection())
	dialog.retry_requested.connect(_retry_home_preview.bind(dialog, vehicle_id))
	dialog.favorite_changed.connect(func(id: Variant) -> void:
		if _loading_active or screens.top() != dialog or home == null or home.selected_id() != vehicle_id:
			return
		if id == null:
			preferences.paint_favorites.erase(vehicle_id)
		else:
			# The picker emits the current card, whose factory ID can differ from its runtime ID.
			preferences.paint_favorites[vehicle_id] = home.livery_id
		dialog.set_favorite(preferences.paint_favorites.get(vehicle_id))
		_save_home_selection())
	dialog.close_requested.connect(close_livery_picker)
	dialog.create_skin_requested.connect(open_skin_tools)
	dialog.load_skin_requested.connect(open_skin_tools.bind(true))
	dialog.selected.connect(func(id: String) -> void:
		# UI-40c: try-on — the paint applies at once and the panel stays open beside the model.
		if _loading_active or screens.top() != dialog:
			return
		if home == null or home.selected_id() != vehicle_id:
			close_livery_picker()
			return
		var resolved: String = id if not home.activity_id.is_empty() else AirplaneBuilder.resolve_livery_choice(choices, id)
		if resolved != home.livery_id:
			set_livery(id)
		if is_instance_valid(dialog):
			dialog.mark_selected(id)
	)
	if not screens.push("liveries", dialog, from): dialog.free()


func close_livery_picker() -> void:
	if screens.is_top("liveries"): screens.pop()


## Retry only the failed preview. Do not select a new session paint or write preferences again.
func _retry_home_preview(dialog: CanvasLayer, id: String) -> void:
	if not _loading_active and screens.top() == dialog and home != null and home.selected_id() == id and home_scene != null \
			and home_scene.requested_aircraft == id and home_scene.requested_livery == home.livery_id \
			and home_scene.preview_state() == "failed":
		home_scene.request_aircraft(id, home.livery_id)


## MGS-16: the Variants try-on panel; choosing a card selects that variant as the Home aircraft at once.
func open_variant_picker(from: Control = null) -> void:
	if _loading_active or home == null or not screens.is_top("home") or not home.activity_id.is_empty(): return
	var family := Catalog.variants(home.aircraft_id)
	if family.size() < 2: return
	var choices: Array = []
	for id in family:
		var variant: Dictionary = Catalog.entry(id)
		choices.append({id = id, label = tr(str(variant.get("variant_label", variant.short_name))),
			summary = tr(str(variant.get("summary", ""))), thumbnail = str(variant.get("variant_thumbnail", ""))})
	var base: Dictionary = Catalog.entry(Catalog.variant_base(home.aircraft_id))
	var dialog := VariantPicker.new(choices, home.aircraft_id, tr(str(base.short_name)), home.theme)
	if home_scene != null and home_scene.requested_aircraft == home.aircraft_id and home_scene.requested_livery == home.livery_id:
		dialog.set_preview_state(home_scene.preview_state())
	dialog.retry_requested.connect(func(id: String) -> void: _retry_home_preview(dialog, id))
	dialog.close_requested.connect(func() -> void: if screens.is_top("variants"): screens.pop())
	dialog.selected.connect(func(id: String) -> void:
		if _loading_active or screens.top() != dialog or home == null or not family.has(home.selected_id()) or not family.has(id):
			return
		if set_aircraft(id) and is_instance_valid(dialog):
			dialog.mark_selected(id))
	if not screens.push("variants", dialog, from): dialog.free()


## XPL-03: "Explore This Model" for the Home aircraft: its exploration packs in their own 3D world.
func open_explorer(from: Control = null) -> void:
	if _loading_active or home == null or not screens.is_top("home") or not home.activity_id.is_empty(): return
	var sources: Array = Catalog.exploration_sources(home.aircraft_id)
	if sources.is_empty(): return
	var translated: Array = []
	for source: Dictionary in sources:
		translated.append({label = tr(str(source.label)), path = str(source.path)})
	var screen: CanvasLayer = ExplorerScreen.new(translated, tr(VehicleRoster.short_name(home.aircraft_id)), home.theme)
	screen.close_requested.connect(func() -> void: if screens.is_top("explorer"): screens.pop())
	if not screens.push("explorer", screen, from): screen.free()


func open_skin_tools(load_file := false) -> void:
	if _loading_active or home == null or not CustomSkin.supports(home.aircraft_id): return
	close_livery_picker()
	if not screens.is_top("home"): return
	var aircraft_id: String = home.aircraft_id
	var dialog := SkinTools.new(aircraft_id, home.theme)
	dialog.close_requested.connect(func() -> void:
		if screens.is_top("skin_tools"): screens.pop()
	)
	dialog.imported.connect(func(id: String) -> void:
		if screens.is_top("skin_tools"): screens.pop()
		if home != null and home.aircraft_id == aircraft_id:
			home.refresh_liveries()
			set_livery(id)
	)
	if not screens.push("skin_tools", dialog, home.livery_button):
		dialog.free()
	elif load_file:
		dialog.choose_skin.call_deferred()


## UI-32 (UI-30 F8): a selection keeps Home's note (failure debrief, launch rejection) unless saving it failed;
## a later successful save clears only its own error.
func _save_home_selection(commit_aircraft := false) -> void:
	# A later paint/favorite save can also finish a previously refused explicit aircraft selection.
	var replace_retained := commit_aircraft or _retry_commit_aircraft
	var err := Preferences.save_to(preferences_path, preferences, replace_retained)
	if err == OK and _retry_commit_aircraft:
		home.set_stock_selection_notice(Preferences.retained_aircraft(preferences))
	_retry_commit_aircraft = err != OK and replace_retained
	if err == OK and _selection_save_error == OK:
		return
	_selection_save_error = err
	if err != OK:
		_menu_feedback(&"reject")
	home.set_note(_settings_save_error(err) if err != OK else "")
	var picker := screens.get_screen("liveries") as LiveryPicker
	if picker != null:
		picker.set_save_error(err)


func _reset_home_view() -> void:
	if home_scene is HomeScene and home_scene.showcase != null:
		home_scene.showcase.reset_view()


func _cancel_home_drag() -> void:
	if is_instance_valid(home_scene) and home_scene is HomeScene and home_scene.showcase != null:
		home_scene.showcase.cancel_drag()


func _home_pointer(event: InputEvent) -> void:
	if not event is InputEventMouse or not home_scene is HomeScene or home_scene.showcase == null:
		return
	if not _home_showcase_visible() or not (screens.is_top("home") or screens.is_top("liveries")):
		_cancel_home_drag()
		return
	home_scene.inspect_pointer(event)


func _home_showcase_visible() -> bool:
	return not home_build_pending and not _loading_active and not _quit_audio_pending and not _home_prefetch_suspended


func _tick_home_showcase(delta: float) -> void:
	if not home_scene is HomeScene or not home_scene.is_inside_tree() or home_scene.showcase == null:
		return
	var travel := false
	var area := Rect2()
	if _home_showcase_visible():
		if screens.is_top("home"):
			if home.reset_view == null:
				home.enable_inspection(_home_pointer, _reset_home_view)
			if home.reset_view.visible != home_scene.showcase.manual:
				home.reset_view.visible = home_scene.showcase.manual
			home_scene.showcase.track_focus(get_viewport().gui_get_focus_owner())
			area = home.showcase_area()
			travel = not UiTheme.reduced_motion and _last_presentation.get("home_camera_motion", true) \
				and home.showcase_can_travel() and _dynamic_resolution_window_ready()
		elif screens.is_top("liveries"):
			var picker := screens.top() as LiveryPicker
			if picker != null:
				area = picker.showcase_area()
	home_scene.update_showcase(delta, travel, area)
	# The camera can isolate the plane below the deck. Decide after this frame's orbit.
	if _workbench_quality != "" or home_scene._workbench_rt != null:
		var shown := _home_showcase_visible() and (screens.is_top("home") or screens.is_top("liveries") or screens.is_top("variants"))
		home_scene.sync_workbench_rt(_workbench_quality if shown else "", delta)


func _light_geometry_worker() -> Node:
	if not is_instance_valid(_home_preview_geometry):
		_home_preview_geometry = HomePreviewGeometry.new()
		add_child(_home_preview_geometry)
	return _home_preview_geometry


func _connect_home_preview(scene: Node3D) -> void:
	if DisplayServer.get_name() != "headless" and user_args.is_empty() and not OS.get_cmdline_args().has("--write-movie") \
			and not OS.get_cmdline_args().has("--script") and landscape_id in Landscapes.ids() \
			and field_path == Landscapes.entry(landscape_id).field_path and OS.get_environment("OPENRC_HOME_SHOWCASE") != "off":
		scene.showcase = HomeScene.Showcase.new()
	if _home_idle_cap_experiment and user_args.is_empty() and DisplayServer.get_name() != "headless" \
			and not OS.get_cmdline_args().has("--write-movie"):
		scene.idle_cap_eligible = _can_limit_home_frames
	if not is_instance_valid(_home_preview_resources):
		_home_preview_resources = HomePreviewResources.new()
		add_child(_home_preview_resources)
	scene.preview_resources = _home_preview_resources
	scene.preview_geometry = _light_geometry_worker()
	scene.presentation_refresh_failed.connect(func() -> void:
		if scene == home_scene and home != null:
			home.set_note(tr("Could not update Home lighting; the previous view remains active.")))
	scene.preview_state_changed.connect(_on_home_preview_state.bind(scene))
	if home != null: home.set_preview_state("ready")


func _on_home_preview_state(id: String, state: String, scene: Node3D) -> void:
	if scene == home_scene and home != null and home.selected_id() == id:
		_wake_home_idle_cap()
		_on_home_launch_setup_changed() # Start the quiet period after this choice is visible.
		home.set_preview_state(state)
		var picker := screens.get_screen("liveries") as LiveryPicker
		if picker != null and scene.requested_livery == home.livery_id:
			picker.set_preview_state(state)
		var variants := screens.get_screen("variants") as VariantPicker
		if variants != null and scene.requested_livery == home.livery_id:
			variants.set_preview_state(state)
		if state == "failed":
			_menu_feedback(&"reject")


func _can_limit_home_frames() -> bool:
	return not home_build_pending and not _home_rebuild_queued and not _loading_active and not _quit_audio_pending \
		and not _home_preparation_route_pending and not _home_preparation_quit_pending \
		and is_instance_valid(home_scene) and not home_scene.preview_pending and not home_scene.presentation_pending \
		and (not home_scene is HomeScene or home_scene.showcase == null or not home_scene.showcase.moving) \
		and not get_viewport().has_meta(&"openrc_frame_generation_owner") \
		and (not is_instance_valid(_home_flight_preparation) or not _home_flight_preparation.work_pending())


func _wake_home_idle_cap() -> void:
	if _home_idle_cap_experiment and is_instance_valid(home_scene):
		var budget := home_scene.get_node_or_null("HomeRenderBudget")
		if budget != null:
			budget.wake()


## Preview the launch choice; only a successful Fly remembers it.
## Returns whether the requested value is now in effect: false for an unknown id, while loading, or when the
## app adjusted it (game findings #7). UI callers may ignore it; scripts and tools must not.
func set_start_choice(choice: String) -> bool:
	if _loading_active or home == null:
		return false
	home.set_start_choice(choice)
	# Home falls back for this aircraft and landscape (no runway, no hand launch, no pad): report it.
	return str(home.start_choice) == choice


## Quick presets take over lighting without erasing the date and place used for astronomical time.
## Returns whether the requested value is now in effect: false for an unknown id, while loading, or when the
## app adjusted it (game findings #7). UI callers may ignore it; scripts and tools must not.
func set_time_of_day(preset: String) -> bool:
	if _loading_active: return false
	if home == null or not Conditions.HOME_CHOICES.has(preset):
		return false
	var legacy := TimeOfDay.preset(preferences.lighting_config, "legacy")
	preferences.time_of_day = preset
	preferences.lighting_config = legacy.config if legacy.ok else TimeOfDay.defaults()
	preferences.lighting_invalid = false
	Conditions.session_preset = preset
	home.set_time_of_day(preset)
	home.set_lighting_config(preferences.lighting_config)
	_queue_home_scene_rebuild()
	var err: Error = Preferences.save_to(preferences_path, preferences)
	home.set_note("" if err == OK else _settings_save_error(err))
	return true


func _can_recall_custom_wind(aircraft: String) -> bool:
	# Spatial wind cannot carry the airplane's saved turbulence and cannot fly on a helicopter.
	return not _custom_wind.is_empty() and not (Catalog.is_rotorcraft(aircraft) \
		and _custom_wind.format == WeatherSettings.SPATIAL_FORMAT)


## UI-40q: Home's one-step wind preset. The same weather and storage rules as Apply in Conditions with only that preset
## chosen: the air and, for a selected rotorcraft, the saved airplane turbulence stay as they were. Returns whether
## the preset is now in effect.
func set_wind_preset(id: String) -> bool:
	if _loading_active or home == null or not screens.is_top("home"):
		return false
	var selected_aircraft := str(preferences.get("aircraft", Preferences.DEFAULTS.aircraft))
	var saved: Dictionary = WeatherSettings.validate(preferences.get("weather_config", WeatherSettings.defaults())).config
	var shown: Dictionary = weather_for_aircraft(home.aircraft_id, saved)
	var restoring := id == WindPresets.CUSTOM_ID
	if restoring and not _can_recall_custom_wind(selected_aircraft):
		return false
	var applied := WindPresets.with_wind(shown, _custom_wind) if restoring else WindPresets.apply(shown, id)
	if applied.is_empty():
		return false
	if not restoring and WindPresets.current_id(shown, Catalog.is_rotorcraft(home.aircraft_id)).is_empty():
		_custom_wind = saved.duplicate(true) # one press must not lose an authored wind
		home.custom_wind_available = _can_recall_custom_wind(selected_aircraft)
	preferences.weather_config = _weather_keeping_saved_turbulence(selected_aircraft, applied).duplicate(true)
	home.set_weather_config(weather_for_aircraft(selected_aircraft, applied))
	_save_home_selection()
	return true


## FW-MOON-12: the saved moon choices, validated (an invalid value recovers to the real moon).
func _moon_config_from_preferences() -> Dictionary:
	var checked: Dictionary = MoonConfig.validate(preferences.get("moon_config", MoonConfig.DEFAULTS))
	return checked.config if checked.ok else MoonConfig.defaults()


## Publish a validated Moon choice. The route owner saves the complete visual
## draft once, after admission; this helper never accesses player preferences.
func _apply_moon_config(raw: Variant) -> bool:
	var checked: Dictionary = MoonConfig.validate(raw)
	if not checked.ok:
		push_warning("Moon choices refused: %s" % "; ".join(checked.errors))
		return false
	MoonConfig.session_config = checked.config.duplicate()
	World.set_moon_config(checked.config)
	return true


func _night_options_from_preferences() -> Dictionary:
	var checked: Dictionary = Preferences.validate_night_options({
		"field_lighting": preferences.get("night_field_lighting", Preferences.DEFAULTS.night_field_lighting),
		"campfire": preferences.get("night_campfire", Preferences.DEFAULTS.night_campfire),
		"field_activation": preferences.get("night_field_activation", Preferences.DEFAULTS.night_field_activation),
	})
	return checked.options.duplicate(true) if checked.get("ok", false) else Preferences.NIGHT_DEFAULTS.duplicate(true)


func _start_imported_flight(revision: String) -> void:
	start_flight({}, Landscapes.phoenix_id(revision))


func _online_blocked() -> bool:
	return android_preview or not online_factory.is_valid() or not screens.is_top("home") or online or flight or ground_vehicle \
			or _home_preparation_route_pending or _home_preparation_quit_pending or _loading_active \
			or home_build_pending or _exit_request_active or _quit_audio_pending \
			or not home.activity_id.is_empty() or Catalog.is_rotorcraft(home.aircraft_id)


func _start_online() -> void:
	if _online_blocked() or not await _drain_activity_preparation() or _online_blocked():
		return
	online = online_factory.call()
	if not online:
		home.set_note(tr("The optional Club client is unavailable."))
		return
	_suspend_preview_for_launch()
	_loading_restore_home_rebuild = false
	_clear_controller_actions()
	screens.pop(true, false)
	remove_child(home_scene)
	home_scene.queue_free()
	home_scene = null
	var title := get_window().title
	online.finished.connect(_end_online.bind(title), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	add_child(online)
	online.open_from_home()


func _end_online(_reason: String, title: String) -> void:
	var closing: bool = online.closing_application()
	remove_child(online)
	online.queue_free()
	online = null
	get_window().title = title
	_clear_controller_actions()
	if closing:
		quit_app()
	else:
		_return_home()


func _start_home_flight() -> void:
	if _home_preparation_route_pending:
		home.reject_start("")
		return
	start_flight()


## Interactive rendering gets explicit loading checkpoints; direct/headless entry retains same-frame construction.
func start_flight(request: Dictionary = {}, imported_landscape := "", landing_direction := "") -> void:
	if online or _home_preparation_route_pending or _home_preparation_quit_pending or home_build_pending:
		return
	if flight != null or _loading_active or _quit_audio_pending:
		return
	var launch_preferences: Dictionary = preferences.duplicate(true)
	var launch_landscape := landscape_id
	var imported_field_name := ""
	var launch_field_path := field_path
	if not imported_landscape.is_empty():
		if not has_home or not screens.is_top("home") or not request.is_empty():
			return
		var calibration := Landscapes.entry(imported_landscape)
		if not Landscapes.is_phoenix(imported_landscape) or calibration.is_empty():
			home.fail_start("The installed scenery could not be verified for flight.")
			return
		# Flight requests are deferred. Check the current aircraft and verified revision again.
		var blocker := Landscapes.PhoenixLibrary.runway_blocker(calibration, home.imported_runway_aircraft())
		if not blocker.is_empty():
			home.fail_start(blocker)
			return
		launch_landscape = imported_landscape
		imported_field_name = str(calibration.name)
		launch_field_path = str(calibration.field_path)
	var lesson := not landing_direction.is_empty()
	if lesson:
		if not has_home or not screens.is_top("home") or not request.is_empty() or not imported_landscape.is_empty() or landing_direction not in ["east", "west"]:
			return
		if statistics_service == null or (statistics_service.persistent and not statistics_service.store.writable):
			home.show_landing_briefing.call_deferred(tr("Landing practice needs writable local flight history."))
			return
		launch_landscape = Landscapes.DEFAULT_ID
		launch_field_path = FieldLoader.DEFAULT_PATH
	var launch_night := _night_options_from_preferences()
	var staged := has_home and flight_loading_enabled
	var is_random: bool = not request.is_empty()
	if is_random:
		if not has_home or not screens.is_top("natural_random"):
			return
		var checked_request: Dictionary = ScenarioConfig.validate(request)
		var checked_sources: Dictionary = ScenarioConfig.validate_sources(request, field_path) if checked_request.ok else checked_request
		if not checked_sources.ok:
			natural_random_screen.show_error("; ".join(checked_sources.errors))
			return
		request = checked_request.scenario.duplicate(true)
		if Catalog.is_rotorcraft(str(request.get("aircraft_id", ""))):
			natural_random_screen.show_error(tr("Natural Random currently supports airplanes only."))
			return
	elif not lesson and home != null and not home.activity_id.is_empty():
		return # UI-39: Home's Fly starts the selected RC vehicle as its own activity, never the hidden aircraft
	# Retain the exact briefing through failed startup, including its draft and focus.
	var departing_random: CanvasLayer = null
	var departing_home: Control = home
	var aircraft: String = departing_home.aircraft_id if departing_home != null else ""
	var chosen_start: String = departing_home.start_choice if departing_home != null else "airborne"
	if not imported_landscape.is_empty():
		chosen_start = FlightStarts.RUNWAY
	var chosen_battery: String = departing_home.battery_mode if departing_home != null else ""
	var chosen_fuel: float = departing_home.fuel_start_fill if departing_home != null else 1.0
	# UI-32: the pilot's preferences (not the per-aircraft effective values) are what a successful Fly saves.
	var battery_preference: String = departing_home.battery_preference() if departing_home != null else Preferences.DEFAULTS.battery_mode
	var fuel_preference: float = departing_home.fuel_preference() if departing_home != null else Preferences.DEFAULTS.fuel_fill
	var chosen_toys: Dictionary = departing_home.parachutes.launch_load() \
		if departing_home != null and not is_random and not lesson else {}
	var chosen_fireworks: String = departing_home.fireworks.launch_choice() \
		if departing_home != null and not is_random and not lesson else ""
	var firework_skin: String = departing_home.fireworks.launch_skin() if not chosen_fireworks.is_empty() else ""
	var chosen_smoke: Dictionary = departing_home.smoke.launch_choice() \
		if departing_home != null and not is_random and not lesson else {}
	var saved_fixed_start: String = departing_home.start_preference(false) if departing_home != null else "airborne"
	var saved_rotor_start: String = departing_home.start_preference(true) if departing_home != null else "runway"
	var chosen_weather: Dictionary = WeatherSettings.defaults()
	var chosen_lighting: Dictionary = TimeOfDay.defaults()
	if has_home:
		var checked_weather := WeatherSettings.validate(launch_preferences.get("weather_config", WeatherSettings.defaults()))
		if checked_weather.ok:
			chosen_weather = checked_weather.config.duplicate(true)
		var checked_lighting: Dictionary = TimeOfDay.validate(launch_preferences.get("lighting_config", TimeOfDay.defaults()))
		if checked_lighting.get("ok", false):
			chosen_lighting = checked_lighting.config.duplicate(true)
	if not imported_landscape.is_empty():
		# Calibrations use local runway axes and were checked in calm air.
		chosen_weather = WeatherSettings.defaults()
	if is_random:
		aircraft = request.aircraft_id
		chosen_start = request.start_choice
		chosen_weather = request.weather_config.duplicate(true)
		chosen_lighting = request.lighting_config.duplicate(true)
	if lesson:
		aircraft = Catalog.DEFAULT_ID
		chosen_start = FlightStarts.AIRBORNE
		chosen_weather = WeatherSettings.defaults()
		chosen_lighting = TimeOfDay.defaults()
	var route_aircraft_id := aircraft
	if has_home and not is_random and not Catalog.is_player_selectable(aircraft):
		if departing_home != null:
			departing_home.reject_start(tr("This aircraft is available only through technical compatibility routes."))
		return
	if not has_home and not is_random:
		route_aircraft_id = aircraft_argument(user_args)
	var helicopter_route: bool = Catalog.is_rotorcraft(route_aircraft_id)
	if has_home and helicopter_route:
		var helicopter_session: Script = load("res://sim/helicopter_flight_session.gd")
		var admission: Dictionary = helicopter_session.validate_weather_selection(weather_for_aircraft(route_aircraft_id, chosen_weather))
		if not admission.ok:
			departing_home.refuse_conditions()
			_menu_feedback(&"reject")
			return
	var launch_livery := _launch_paint(route_aircraft_id, departing_home) if has_home else ""
	var failure_config_for_flight: Dictionary = FailureConfig.defaults()
	if has_home and not is_random and not lesson and not helicopter_route:
		var checked_failures: Dictionary = FailureConfig.validate(
			launch_preferences.get("failure_config", FailureConfig.defaults())
		)
		if checked_failures.get("ok", false):
			failure_config_for_flight = checked_failures.config.duplicate(true)
	var out_of_trim_for_flight: Dictionary = OutOfTrim.defaults()
	if has_home and not is_random and not lesson and not helicopter_route:
		var checked_trim: Dictionary = OutOfTrim.validate(launch_preferences.get("out_of_trim_config", OutOfTrim.defaults()))
		if checked_trim.ok:
			out_of_trim_for_flight = checked_trim.config.duplicate(true)
	if staged:
		_loading_active = true
		_loading_cancelled = false
		_loading_quit_requested = false
		_loading_focus_lost = false
		_loading_retained_home = departing_home
		_loading_started_usec = Time.get_ticks_usec()
		_loading_phase_usec = _loading_started_usec
		_loading_phase = ""
		last_flight_loading = {status = "loading", phases = [], aircraft = route_aircraft_id,
			landscape = launch_landscape, accepted_usec = _loading_started_usec}
		_suspend_preview_for_launch()
		_loading_screen = FlightLoading.new(departing_home.theme if departing_home != null else null)
		_loading_screen.name = "FlightLoading"
		_loading_screen.configure("%s · %s · %s" % [tr(Catalog.short_name(route_aircraft_id)),
			tr(Landscapes.entry(launch_landscape).name),
			tr("Start: runway") if not imported_landscape.is_empty() else
			(tr("Airborne") if lesson or is_random or departing_home == null else departing_home.start_button.text)])
		_loading_screen.cancel_requested.connect(cancel_flight_loading)
		screens.push("loading", _loading_screen, null, false)
		last_flight_loading.surface_prepare_usec = Time.get_ticks_usec() - _loading_started_usec
		var selected_asset := HomePreviewResources.path_for(route_aircraft_id, launch_livery) if not helicopter_route else ""
		if is_instance_valid(_home_flight_preparation):
			last_flight_loading.scene_prefetch_adopted = _home_flight_preparation.adopt()
		if not selected_asset.is_empty() and is_instance_valid(_home_preview_resources):
			_home_preview_resources.request(selected_asset, _flight_resource_ready)
		if not await _flight_loading_checkpoint("Preparing resources"):
			_cancel_loading_before_candidate(departing_home)
			return
		# Keep the preview's bounded resource references, but stop its builders and world updates.
		if home_scene != null and home_scene.is_inside_tree():
			home_scene.retain_resources_on_exit = true
			remove_child(home_scene)
		var resource_ready := true
		if not helicopter_route:
			# Transfer an in-flight preview request to this launch instead of draining and reloading it.
			if not selected_asset.is_empty():
				resource_ready = await _prepare_flight_resource(selected_asset)
			if resource_ready and not _loading_cancelled:
				if await _flight_loading_checkpoint("Preparing flight scene"):
					resource_ready = await _prepare_flight_scene()
				else:
					resource_ready = false
		if not is_inside_tree():
			return
		if _loading_cancelled:
			_cancel_loading_before_candidate(departing_home)
			return
		if not resource_ready:
			_cancel_loading_before_candidate(departing_home, "Flight scene could not be loaded.")
			if lesson: departing_home.show_landing_briefing.call_deferred(tr("Flight scene could not be loaded."))
			return
	# Build before removing Home so a missing or unusable route resource cannot strand the shell.
	if _home_scene_preparation_busy():
		# A rotorcraft/synchronous route still shares resources with the common scene loader.
		while _home_scene_preparation_busy():
			await get_tree().process_frame
			if not is_inside_tree():
				return
	# Optimization review row 8: Cancel can arrive during the wait above (the rotorcraft route's only wait). Do not
	# build, start and then discard a whole candidate world and rebuild Home for a launch the player already left.
	if staged and _loading_cancelled:
		_cancel_loading_before_candidate(departing_home)
		return
	var candidate_flight: Node = _create_flight(route_aircraft_id)
	if candidate_flight == null:
		if staged:
			_cancel_loading_before_candidate(departing_home, "Flight scene could not be created.")
			if lesson: departing_home.show_landing_briefing.call_deferred(tr("Flight scene could not be created."))
			return
		var reason := "Flight scene could not be created."
		var route_path := flight_script_path_for_aircraft(route_aircraft_id)
		_note_telemetry_error("asset_load_failed")
		if is_random:
			natural_random_screen.show_error(tr("Could not start flight: %s") % tr(reason))
		elif has_home and departing_home != null:
			departing_home.fail_start(reason)
			if lesson: departing_home.show_landing_briefing.call_deferred(tr(reason))
		else:
			printerr("Flight start refused: %s (%s)" % [reason, route_path])
			get_tree().quit(ERR_CANT_CREATE)
		if has_home:
			_menu_feedback(&"reject")
		return
	if staged:
		screens.pop(false, false) # keep the loading layer while taking Home/briefing out of the stack
	if is_random:
		departing_random = screens.pop(false, false) as CanvasLayer
		_loading_retained_random = departing_random if staged else null
	while screens.top() != null and not screens.is_top("home"):
		screens.pop()
	if helicopter_route:
		if not has_home: chosen_start = "runway"
		# Rotorcraft has no sky editor/event consumer yet; never inherit the retired Home renderer.
		Atmosphere.configure_appearance(SkyConfig.defaults())
	if departing_home != null:
		screens.pop(false, false)
	if home_scene != null and home_scene.is_inside_tree():
		remove_child(home_scene) # one camera and one WorldEnvironment when the flight builds its own
	flight = candidate_flight
	if _vr_pilot != null:
		flight.vr_pilot = true
	_flight_companions_available = not lesson and not is_random and not helicopter_route \
		and launch_landscape == Landscapes.DEFAULT_ID and _has_property(flight, "companion_config") \
		and CompanionConfig.engine_qualified()
	if lesson:
		flight.landing_direction = landing_direction
		flight.failure_seed = 0
		flight.out_of_trim_seed = 0
	flight.field_path = launch_field_path
	flight.landscape_id = launch_landscape
	if not imported_field_name.is_empty():
		flight.set_meta("installed_field_name", imported_field_name)
	if flight.has_method("set_user_args"):
		var flight_args := user_args
		if android_preview and has_home and not helicopter_route:
			flight_args = user_args + PackedStringArray(["--physics-backend=gdscript_reference"])
		flight.call("set_user_args", flight_args)
	# The legacy airplane entry point still reads direct --aircraft options itself. Rotorcraft needs its route ID.
	flight.aircraft_id = route_aircraft_id if has_home or is_random or helicopter_route else ""
	flight.start_choice = chosen_start
	if (has_home or is_random) and not lesson and not helicopter_route and imported_landscape.is_empty():
		flight.trim_throttle = FlightStarts.CRUISE_TRIM_THROTTLE # D6e-R4: Home's launches fly trimmed for 50 % throttle
	if "battery_mode" in flight: # BAT-13: Home's battery choice; random and direct routes use the aircraft default or --battery=
		flight.battery_mode = chosen_battery if has_home and not is_random and not lesson else ""
	if "fuel_start_fill" in flight: # FUEL-07: Home's fuel choice; random and direct routes start full or use --fuel=
		flight.fuel_start_fill = chosen_fuel if has_home and not is_random and not lesson else 1.0
	if "toy_load" in flight:
		flight.toy_load = chosen_toys
	if "firework_choice" in flight:
		flight.firework_choice = chosen_fireworks
		flight.firework_skin = firework_skin
	if "smoke_choice" in flight:
		flight.smoke_choice = chosen_smoke
	if "livery" in flight: # F4U-16: the pilot's paint scheme for this aircraft; the direct route uses --livery=
		flight.livery = launch_livery
	# UI-32 (UI-30 AS-3): rotorcraft fly without the turbulence they cannot use; the saved selection keeps it.
	flight.weather_config = (weather_for_aircraft(route_aircraft_id, chosen_weather) if helicopter_route else chosen_weather).duplicate(true)
	flight.lighting_config = chosen_lighting.duplicate(true)
	if not helicopter_route:
		flight.sky_config = launch_preferences.get("sky_config", SkyConfig.defaults()).duplicate(true) if has_home and not is_random and not lesson else SkyConfig.defaults()
	flight.night_options = launch_night if has_home else Preferences.NIGHT_DEFAULTS.duplicate(true)
	flight.interactive_start = has_home
	flight.external_controller_selection = controllers != null
	if not helicopter_route:
		flight.remember_lighting_selection = not is_random
	flight.latency_marker_enabled = has_home and bool(launch_preferences.get("latency_marker", Preferences.DEFAULTS.latency_marker))
	# HUD: the Home route flies with the player's overlays; the direct route keeps the legacy labels (--hud=).
	flight.overlays_enabled = has_home
	flight.overlay_settings = launch_preferences.get("hud", Preferences.DEFAULTS.hud)
	# CAM-17: Home flights start with the player's camera settings; direct routes keep --view and --autozoom.
	if has_home and "camera_preferences" in flight:
		flight.camera_preferences = DisplayPreferences.CameraSettings.normalized(display_preferences.config)
	if not helicopter_route and _has_property(flight, "failure_config"):
		flight.set("failure_config", failure_config_for_flight.duplicate(true))
	if not helicopter_route and _has_property(flight, "failure_notifications"):
		flight.set("failure_notifications", bool(failure_config_for_flight.get("notify", true)))
	var carries_trim := not helicopter_route and _has_property(flight, "out_of_trim_config")
	if carries_trim:
		flight.set("out_of_trim_config", out_of_trim_for_flight.duplicate(true))
		flight.set("out_of_trim_airframes", _out_of_trim_airframes.duplicate(true))
	# Home preferences feed only the ordinary Club fixed-wing route. Direct CLI arguments and Natural Random
	# remain owned by their flight entry points, and are never overwritten with Home settings.
	if has_home and not is_random and not lesson and not helicopter_route and launch_landscape == Landscapes.DEFAULT_ID \
			and _has_property(flight, "companion_config"):
		var checked_companions: Dictionary = CompanionConfig.for_current_engine(
			launch_preferences.get("companion_config", CompanionConfig.defaults())
		)
		flight.set("companion_config", checked_companions.config if checked_companions.get("ok", false) else CompanionConfig.defaults())
	var trace_sound := staged and trace_flight_sound_preparation and _has_property(flight, "trace_sound_preparation")
	if staged:
		screens.push("loading", _loading_screen, null, false)
		flight.process_mode = Node.PROCESS_MODE_DISABLED
		if _has_property(flight, "startup_checkpoint"):
			flight.startup_checkpoint = _flight_loading_checkpoint
		if _has_property(flight, "startup_cancel_requested"):
			flight.startup_cancel_requested = _flight_loading_is_cancelled
		if trace_sound:
			flight.trace_sound_preparation = true
	add_child(flight)
	if _vr_pilot != null and (not flight.startup_error.is_empty() or flight.session == null or flight.vr_view == null):
		printerr("VR_PILOT refused: could not prepare pilot view. ", flight.startup_error, " ", _vr_pilot.recovery_hint())
		get_tree().quit(ERR_CANT_CREATE)
		return
	if staged and _has_property(flight, "startup_complete") and not flight.startup_complete:
		await flight.startup_finished
	_frame_generation_bind_flight()
	if trace_sound and not flight.sound_preparation_stamps.is_empty():
		last_flight_loading.sound_preparation_stamps = flight.sound_preparation_stamps
	if staged and not _loading_cancelled and flight.startup_error.is_empty() \
			and (flight.session == null or not flight.session.is_flyable()):
		flight.startup_error = "Flight preparation did not produce a valid session."
	if staged and not _loading_cancelled and flight.startup_error.is_empty():
		if flight.session != null:
			flight.session.hold("loading")
		flight.process_mode = Node.PROCESS_MODE_INHERIT
		await _flight_loading_checkpoint("Finishing flight")
	if staged and _loading_cancelled:
		flight.startup_error = "Flight preparation cancelled."
	if is_random and flight.startup_error.is_empty():
		var accepted: Dictionary = flight.bind_scenario(request)
		if not accepted.ok:
			flight.startup_error = "; ".join(accepted.errors)
	if lesson and flight.startup_error.is_empty() and not (staged and _loading_cancelled):
		_attach_statistics(flight)
		if not statistics_service.observing(flight.session):
			flight.startup_error = tr("Landing practice needs writable local flight history.")
	if has_home and not flight.startup_error.is_empty():
		var reason: String = flight.startup_error
		if staged: _remove_flight_loading_screen()
		if flight.recorder != null:
			flight.recorder.detach()
		remove_child(flight)
		flight.queue_free()
		flight = null
		_flight_companions_available = false
		add_child(home_scene)
		home_scene.camera.make_current()
		screens.push("home", departing_home)
		_restore_launch_paint(departing_home, route_aircraft_id)
		# Any candidate World.build may change shared sky state, including a failed normal flight.
		Conditions.session_preset = departing_home.time_of_day
		_rebuild_home_scene()
		# Keep the launch failure visible even if restoring the backdrop also fails.
		if staged and _loading_cancelled:
			departing_home.cancel_start()
		else:
			departing_home.fail_start(reason)
			if lesson:
				departing_home.show_landing_briefing.call_deferred(tr(reason))
		if is_random:
			screens.push("natural_random", departing_random, departing_home.natural_random_button, false)
			if staged and _loading_cancelled:
				departing_random.set_busy(false)
				departing_random.focus_fly()
			else:
				departing_random.show_error(tr("Could not start flight: %s") % tr(reason))
		_menu_feedback(&"back" if staged and _loading_cancelled else &"reject")
		if staged: _finish_flight_loading("cancelled" if _loading_cancelled else "failed")
		return
	if carries_trim and flight.startup_error.is_empty():
		_out_of_trim_airframes = flight.out_of_trim_airframes
	_menu_feedback(&"accept")
	if staged:
		_loading_screen.set_committing()
	for screen in [departing_home, home_scene, departing_random]:
		if screen != null:
			screen.queue_free()
	home_scene = null
	_loading_retained_home = null
	_loading_retained_random = null
	if has_home and not is_random and not lesson:
		preferences.aircraft = aircraft
		if departing_home != null:
			preferences.start_choice = saved_fixed_start
			preferences.rotorcraft_start_choice = saved_rotor_start
		preferences.battery_mode = battery_preference
		preferences.fuel_fill = fuel_preference
		if imported_landscape.is_empty():
			preferences.weather_config = chosen_weather.duplicate(true)
		preferences.lighting_config = chosen_lighting.duplicate(true)
		var selected_night: Dictionary = launch_night
		preferences.night_field_lighting = selected_night.field_lighting
		preferences.night_campfire = selected_night.campfire
		preferences.night_field_activation = selected_night.field_activation
		var err: Error = Preferences.save_to(preferences_path, preferences, true)
		_settings_note = "" if err == OK else _settings_save_error(err)
		flight._note = _settings_note
	if is_random:
		last_random_scenario = flight.flight_scenario.duplicate(true)
	if flight.session != null:
		screens.set_session(flight.session)
		if lesson:
			flight.session.hold("landing_briefing")
		else:
			_attach_statistics(flight)
		if lesson:
			statistics_service.landing_attempt = flight.landing_attempt
			flight.landing_attempt.finished.connect(_landing_result_ready.bind(flight), CONNECT_DEFERRED)
		flight.pause_requested.connect(open_pause)
		if flight.has_signal("restart_requested"):
			flight.restart_requested.connect(_request_flight_restart)
		if has_home:
			flight.overlay_settings_changed.connect(_on_overlay_settings_changed)
			if flight.has_signal("latency_marker_changed"):
				flight.latency_marker_changed.connect(func(on: bool) -> void:
					preferences.latency_marker = on
					_save_preferences_after_flying())
			if flight.has_signal("scenario_changed"):
				flight.scenario_changed.connect(_on_scenario_changed)
		if android_preview and has_home and not helicopter_route and not lesson and flight.session.input_enabled:
			var touch: CanvasLayer = LateScripts.fetch("res://ui/touch_flight.gd").new(flight.session)
			touch.set_mode(preferences.get("touch_stick_mode", 2))
			touch.pause_requested.connect(open_pause)
			if flight.get("_overlays") != null:
				touch.hud_area_changed.connect(flight._overlays.set_touch_area)
			flight.add_child(touch)
			flight.session.read_raw = touch.sticks.read_raw
			if not staged:
				touch.sync_launch()
			flight.session.sim.stepped.connect(_android_first_tick.unbind(5), CONNECT_ONE_SHOT)
		_keyboard_reader = flight.session.read_raw
		if _vr_pilot == null:
			_attach_calibration_card(flight)
		if controllers != null:
			controllers.attach_session(flight.session)
			if _vr_pilot != null:
				_vr_pilot.attach(self)
			elif controllers.registry.selected_device_id("flight") >= 0:
				_finish_controller_launch.call_deferred(flight.session)
		if is_random:
			HeldKeys.mask(flight.session, _keyboard_reader)
		if has_home:
			_refresh_first_flight_hint()
		_attach_graphics_calibration()

	if staged:
		# Let disposal and the fully configured paused candidate draw behind the opaque layer.
		await _flight_loading_draw()
		if not lesson:
			last_flight_loading.draw_warmup = await FlightDrawWarmup.prepare(flight, _warmup_ready,
				_flight_dynamic_resolution is FlightCompatibilityResolution)
			if not is_inside_tree() or not is_instance_valid(flight):
				return
			await _prepare_scaled_entry(flight.session)
			if RenderingServer.get_rendering_device() != null and not Catalog.is_rotorcraft(aircraft):
				last_flight_loading.draw_warmup = await FlightDrawWarmup.settle_flight(flight, _covered_view_ready)
				if not is_inside_tree() or not is_instance_valid(flight):
					return
		_remove_flight_loading_screen()
		if flight.session != null:
			flight.session.release("loading")
		_finish_flight_loading("ready")
		if _loading_focus_lost or not window_focus_probe.call():
			open_pause()
		elif flight.session != null and not lesson:
			_finish_controller_launch(flight.session)
	if has_home and flight != null:
		RTSmoke.record("flight_ready", renderer_guard_path, flight)
	if lesson and flight != null:
		open_pause()
		flight.session.release("landing_briefing")
		pause_menu.set_note(tr("Ready on final approach. Select Resume to take control."))
		pause_menu.continue_button.grab_focus()


func _landing_result_ready(result: Dictionary, owner: Node) -> void:
	if not is_instance_valid(owner) or flight != owner or result != owner.landing_attempt.result:
		return
	open_pause()
	if pause_menu == null:
		return
	pause_menu.set_landing_result(result)
	pause_menu.restart_button.grab_focus()


## VQ-07h: the first eligible flight on a GPU measures its GPU time once, when Automatic still decides the
## Scene detail or the graphics mode (render/auto_calibration.gd). Production profile and rendered sessions only.
func _attach_graphics_calibration() -> void:
	if not has_home or flight == null or flight.session == null or preferences_path != Preferences.DEFAULT_PATH \
			or display_preferences == null or not SkinQuality.matches_installation(flight):
		return
	var method := RenderingServer.get_current_rendering_method()
	# Same gate as frame diagnostics: no viewport GPU timings headless or on macOS Compatibility.
	if not FrameDiagnostics._timing_unavailable_reason(DisplayServer.get_name(), OS.get_name(), method).is_empty():
		return
	var adapter := RenderingServer.get_video_adapter_name()
	var automatic_scene := str(display_preferences.config.get("scene_detail", SceneDetail.AUTO)) == SceneDetail.AUTO
	var automatic_high := str(RendererPreference.load_state().mode) == "auto" and HighGraphics.active()
	var pixels := get_window().size.x * get_window().size.y
	var automatic_level := SceneDetail.workload_level() if automatic_scene else ""
	var installed_level := SceneDetail.level()
	var workload := AutoCalibration.current_workload(get_viewport(), automatic_level if automatic_scene else installed_level)
	if not (automatic_scene or automatic_high) or not AutoCalibration.needed(adapter, method, pixels, automatic_level, workload):
		return
	var calibration := AutoCalibration.new(flight.session, adapter, installed_level)
	_flight_graphics_calibration = calibration
	calibration.finished.connect(func(result: Dictionary) -> void:
		SceneDetail.calibration = AutoCalibration.load_result(adapter, method)
		_refresh_skin_quality()
		print("Graphics calibration: ", JSON.stringify(result)))
	flight.add_child(calibration) # freed with the flight; an interrupted flight measures again next time


## Fly is the explicit launch action; a ready airplane needs no second Continue action.
func _finish_controller_launch(target: Node) -> void:
	if not is_instance_valid(target) or flight == null or flight.session != target or screens.top() != null:
		return # a newer route or an explicit pause takes precedence over this deferred launch
	if not Catalog.is_rotorcraft(str(flight.get("aircraft_id"))):
		target._poll_controller(false) # readiness only: leave staged launch throttle untouched
		# D6-GP-10: with the radio's throttle cut on, Pause says why the engine would not run.
		if target.can_resume() and _radio_menu_flight_centered() and target.switch_warning().is_empty():
			HeldKeys.mask(target, _keyboard_reader)
			_resume_launch(target)
			return
	open_pause()


## Seed absolute touch input after the keyboard mask and the unpause reset.
func _resume_launch(session: Node) -> void:
	session.resume()
	if android_preview and flight.has_node("TouchFlight"):
		flight.get_node("TouchFlight").sync_launch()


## UI-31: the radio calibration steps stay visible whatever overlay preset is active (UI-30 PS-1).
func _attach_calibration_card(target: Node) -> void:
	var session: Variant = target.get("session") if target != null else null
	if session is Node and _has_property(session, "calibration"):
		target.add_child(CalibrationCard.new(session))


func _create_flight(aircraft_id: String = "") -> Node:
	var route_path := flight_script_path_for_aircraft(aircraft_id)
	if not ResourceLoader.exists(route_path):
		return null
	if Catalog.is_rotorcraft(aircraft_id):
		var helicopter_script: Script = load(route_path) as Script
		if helicopter_script == null or not helicopter_script.can_instantiate():
			return null
		var instance: Variant = helicopter_script.new()
		return instance as Node if instance is Node else null
	var flight_scene: PackedScene = _loading_scene_resource if _loading_active and _loading_scene_resource != null else load(route_path) as PackedScene
	if flight_scene == null or not flight_scene.can_instantiate():
		return null
	if _loading_active and is_instance_valid(_home_preview_resources):
		_home_preview_resources.retain_loaded(route_path, flight_scene)
	return flight_scene.instantiate()


## Only the loading owner may cancel; a worker result is drained without applying an obsolete request.
func cancel_flight_loading() -> void:
	if not _loading_active:
		return
	_loading_cancelled = true
	if is_instance_valid(_home_flight_preparation):
		_home_flight_preparation.cancel_launch()
	if is_instance_valid(_loading_screen):
		_loading_screen.set_cancelling()


func _flight_loading_is_cancelled() -> bool:
	return _loading_cancelled or not _loading_active or not is_inside_tree()


func _flight_loading_draw() -> void:
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	else:
		await get_tree().process_frame
		await get_tree().process_frame


func _flight_loading_checkpoint(stage: String) -> bool:
	if _loading_cancelled or not is_inside_tree():
		return false
	var now := Time.get_ticks_usec()
	_record_flight_loading_stage(now)
	_loading_phase = stage
	_loading_stage_started_usec = now
	_loading_screen.set_stage(stage)
	await _flight_loading_draw()
	if not last_flight_loading.has("feedback_usec"):
		last_flight_loading.feedback_usec = Time.get_ticks_usec() - _loading_started_usec
	_loading_phase_usec = Time.get_ticks_usec()
	return not _loading_cancelled and is_inside_tree()


func _record_flight_loading_stage(ended_usec: int) -> void:
	if _loading_phase.is_empty():
		return
	last_flight_loading.phases.append({
		stage = _loading_phase,
		started_usec = _loading_stage_started_usec,
		checkpoint_wait_usec = _loading_phase_usec - _loading_stage_started_usec,
		work_usec = ended_usec - _loading_phase_usec,
	})


func _prepare_flight_resource(path: String) -> bool:
	_loading_resource_done = false
	_loading_resource_ok = false
	if not is_instance_valid(_home_preview_resources):
		_home_preview_resources = HomePreviewResources.new()
		add_child(_home_preview_resources)
	_home_preview_resources.request(path, _flight_resource_ready)
	while not _loading_resource_done and not _loading_cancelled:
		await get_tree().process_frame
	if _loading_cancelled:
		_home_preview_resources.cancel_for(self, false)
	return _loading_resource_ok and not _loading_cancelled


## Selected/cache-hit/procedural intent may leave an obsolete GLB request draining.
## Serialize scene loading after that request, with main-thread frames available throughout.
func _prepare_flight_scene() -> bool:
	while _home_scene_preparation_busy():
		await get_tree().process_frame
		if not is_inside_tree():
			return false
	while is_instance_valid(_home_preview_resources) and _home_preview_resources.foreground_busy():
		if _flight_loading_is_cancelled():
			return false
		await get_tree().process_frame
	if _flight_loading_is_cancelled():
		return false
	if is_instance_valid(_home_preview_resources):
		var retained: PackedScene = _home_preview_resources.retained(FLIGHT_SCENE)
		if retained != null and retained.can_instantiate():
			_loading_scene_resource = retained
			return true
	_loading_scene_job = _new_flight_scene_load()
	get_tree().root.add_child(_loading_scene_job)
	var start_error: Error = _loading_scene_job.start(FLIGHT_SCENE)
	if start_error != OK:
		# Preserve the former synchronous load when the OS cannot start a worker.
		last_flight_loading.scene_load_fallback = "thread_start_failed"
		_loading_scene_job.abandon()
		_loading_scene_job = null
		return true
	# Cancellation changes intent, but ownership remains here until the job joins.
	# Keep the local job: _exit_tree abandons and clears the owner's field while it drains.
	var job: Node = _loading_scene_job
	var frame: Signal = get_tree().process_frame
	while is_instance_valid(job) and not job.complete:
		await frame
		if not is_inside_tree():
			return false
	if not is_instance_valid(job):
		_loading_scene_job = null
		return false
	var scene: PackedScene = job.take_scene()
	_loading_scene_job = null
	if _flight_loading_is_cancelled():
		return false
	if scene == null or not scene.can_instantiate():
		return false
	_loading_scene_resource = scene
	if is_instance_valid(_home_preview_resources):
		_home_preview_resources.retain_loaded(FLIGHT_SCENE, scene)
	return true


## Test seam; production jobs are siblings of AppRoot, so AppRoot.free cannot release a live Thread.
func _new_flight_scene_load() -> Node:
	return FlightSceneLoad.new()


func _flight_resource_ready(ok: bool) -> void:
	_loading_resource_ok = ok
	_loading_resource_done = true


func _remove_flight_loading_screen() -> void:
	if screens.is_top("loading"):
		screens.pop(true, false)
	_loading_screen = null


func _finish_flight_loading(outcome: String) -> void:
	_loading_scene_resource = null
	var now := Time.get_ticks_usec()
	_record_flight_loading_stage(now)
	last_flight_loading.status = outcome
	last_flight_loading.total_usec = now - _loading_started_usec
	_loading_phase = ""
	_loading_active = false
	_loading_restore_home_rebuild = false
	_loading_retained_home = null
	_loading_retained_random = null
	if _loading_quit_requested:
		quit_app.call_deferred()


func _cancel_loading_before_candidate(departing_home: Control, error := "", restore_world := false) -> void:
	if is_instance_valid(_home_preview_resources):
		_home_preview_resources.cancel_for(self, false)
	if home_scene != null and not home_scene.is_inside_tree():
		add_child(home_scene)
		home_scene.camera.make_current()
	if home_scene != null:
		home_scene.retain_resources_on_exit = false
		_restore_launch_paint(departing_home, last_flight_loading.aircraft)
		home_scene.resume_preview()
		if restore_world:
			Conditions.session_preset = departing_home.time_of_day
			_rebuild_home_scene()
		elif _loading_restore_home_rebuild:
			_queue_home_scene_rebuild() # the selection the launch set aside still applies to Home
	_loading_restore_home_rebuild = false
	_remove_flight_loading_screen()
	var note := tr("Flight preparation cancelled.") if error.is_empty() else tr("Could not start flight: %s") % tr(error)
	if not error.is_empty():
		_note_telemetry_error("asset_load_failed") # the flight scene could not be loaded or created
	departing_home.cancel_start() if error.is_empty() else departing_home.fail_start(error)
	if natural_random_screen != null:
		if error.is_empty():
			natural_random_screen.set_busy(false)
			natural_random_screen.focus_fly()
		else:
			natural_random_screen.show_error(note)
	_finish_flight_loading("cancelled" if error.is_empty() else "failed")


func _configure_ray_tracing_preview(settings: CanvasLayer, id: String) -> void:
	var family := VehicleRoster.family(id)
	match family:
		VehicleRoster.AIRCRAFT:
			settings.ray_tracing_activity = "helicopter" if Catalog.is_rotorcraft(id) else "fixed_wing"
		VehicleRoster.GROUND:
			settings.ray_tracing_activity = "ground_vehicle"
		_:
			settings.ray_tracing_activity = family
	settings.ray_tracing_flight_shell = family == VehicleRoster.AIRCRAFT and AirplaneBuilder.uses_flight_shell(Catalog.visual_family(id))


func open_settings(from: Control = null, review_gpu := false) -> void:
	if not has_home or not (screens.is_top("home") or screens.is_top("pause")):
		return
	_automatic_window_size = get_window().size if _display_window_mode == "windowed" else _windowed_size
	var settings: CanvasLayer = SettingsScreen.new(display_preferences, preferences.get("language", "en"))
	if android_preview:
		settings.configure_android_preview(preferences.get("touch_stick_mode", 2))
		settings.touch_mode_changed.connect(_set_touch_mode)
	_configure_ray_tracing_preview(settings, _context_vehicle_id())
	settings.window_close_managed = true
	settings.presentation_changed.connect(_apply_presentation)
	if is_instance_valid(flight) and flight.has_method("create_zoom_preview"):
		var zoom: RefCounted = flight.create_zoom_preview()
		if zoom != null:
			# Apply the draft first, then recover live overrides for any picker back at its saved value.
			settings.presentation_changed.connect(func(config: Dictionary) -> void:
				zoom.restore_unchanged(config, display_preferences.config))
			settings.presentation_committed.connect(zoom.capture)
	settings.calibration_reset.connect(_apply_calibration_reset)
	if RTSmoke.enabled():
		# Keep emits before attempting latch recovery. Read the committed result after both.
		settings.presentation_committed.connect(RTSmoke.record.bind("keep", renderer_guard_path), CONNECT_DEFERRED)
	var window_checkpoint := _capture_display_window_state()
	_display_preview_checkpoint = window_checkpoint
	settings.presentation_committed.connect(func() -> void:
		if _show_light_graphics_notice and DisplayPreferences.graphics_profile(display_preferences.config) == "custom":
			_show_light_graphics_notice = false
		_refresh_basic_graphics_notice(display_preferences.config)
		_automatic_window_size = get_window().size if _display_window_mode == "windowed" else _windowed_size
		window_checkpoint.clear()
		window_checkpoint.merge(_capture_display_window_state()))
	settings.presentation_reverted.connect(func() -> void: _restore_display_window_state(window_checkpoint))
	settings.language_changed.connect(set_language)
	settings.sound_preview_requested.connect(func() -> void: menu_audio.play(&"accept"))
	settings.feedback_requested.connect(_menu_feedback)
	settings.closed.connect(func() -> void:
		if screens.is_top("settings"): screens.pop())
	settings.route_requested.connect(func(route: String, opener: Control) -> void:
		if route == "controls": open_controls(opener)
		elif route == "about": open_help(opener))
	settings.set_graphics_restart_available(_can_restart_graphics())
	settings.graphics_restart_requested.connect(_request_graphics_restart)
	_update_save_error = OK
	settings.set_update_state(_update_settings_state())
	settings.update_preferences_changed.connect(set_update_preferences)
	settings.update_check_requested.connect(check_updates_now)
	settings.set_telemetry_state(_telemetry_settings_state())
	settings.telemetry_choice_changed.connect(set_telemetry_choice)
	settings.telemetry_info_requested.connect(func(kind: String) -> void: open_telemetry_info(kind))
	if screens.push("settings", settings, from) and review_gpu:
		settings.preview_gpu_review()


func _set_touch_mode(mode: int) -> void:
	if not android_preview or mode not in [1, 2] or not screens.is_top("settings"):
		return
	if is_instance_valid(flight) and flight.has_node("TouchFlight"):
		flight.get_node("TouchFlight").set_mode(mode)
	preferences.touch_stick_mode = mode
	if is_instance_valid(home):
		home.set_touch_mode(mode)
	var err := Preferences.save_to(preferences_path, preferences)
	if err != OK:
		_menu_feedback(&"reject")
		screens.top()._set_status("save_error", err)


func _can_restart_graphics() -> bool:
	if android_preview or OS.has_feature(BuildInfo.VR_VARIANT):
		return false # Setup uses OpenGL. A normal renderer restart would launch the headset.
	return has_home and flight == null and ground_vehicle == null and _workshop_screens.is_empty() \
		and not _exit_request_active


func _request_graphics_restart(profile: String) -> void:
	if profile not in ["standard", "high"] or not _can_restart_graphics():
		return
	graphics_restart.call(profile)


func _perform_graphics_restart(profile: String) -> void:
	# No profile preference or pending marker: failed initialization cannot create a restart loop.
	# Only Home can enter here, so no flight log or Workshop draft can be discarded.
	if not renderer_guard_path.is_empty():
		RendererGuard.confirm(renderer_guard_path) # a deliberate restart is not a renderer failure
	# Resolve the target before saving: a saved High override makes this session's project renderer
	# Forward+, and only the state read before the save still records the host's Standard renderer.
	var arguments := HighGraphics.restart_arguments(profile, OS.has_feature("editor"),
		ProjectSettings.globalize_path("res://"))
	# VQ-07h: exported builds remember the choice; later launches start in it directly.
	var persistent := preferences_path == Preferences.DEFAULT_PATH
	if RendererPreference.save_choice(profile, persistent, HighGraphics.standard_rendering_method()) \
			and profile == "high" and not renderer_guard_path.is_empty():
		RendererGuard.forget_failure(renderer_guard_path) # an explicit request retries High; the guard re-arms
	OS.set_environment(HighGraphics.ENVIRONMENT_KEY, profile)
	OS.set_restart_on_exit(true, arguments)
	_finish_app_quit(false)


func _capture_display_window_state() -> Dictionary:
	if android_preview or DisplayServer.get_name() == "headless":
		return {}
	var window := get_window()
	return {"mode": window.mode, "borderless": window.borderless, "size": window.size,
		"position": window.position, "windowed_size": _windowed_size,
		"windowed_position": _windowed_position, "windowed_borderless": _windowed_borderless,
		"windowed_mode": _windowed_mode}


func _restore_display_window_state(state: Dictionary) -> void:
	if state.is_empty() or DisplayServer.get_name() == "headless":
		return
	var window := get_window()
	# Geometry is a transaction too: automatic/manual sizing and maximized windows
	# cannot be reconstructed from the saved resolution label alone.
	if window.mode != int(state.mode) or window.borderless != bool(state.borderless) \
			or window.size != Vector2i(state.size) or window.position != Vector2i(state.position):
		window.mode = Window.MODE_WINDOWED
		if window.borderless != bool(state.borderless):
			window.borderless = bool(state.borderless)
		window.size = state.get("normal_size", state.size)
		window.position = state.get("normal_position", state.position)
		window.mode = int(state.mode) as Window.Mode
	_windowed_size = state.windowed_size
	_windowed_position = state.windowed_position
	_windowed_borderless = state.windowed_borderless
	_windowed_mode = state.windowed_mode


func _leave_maximized_preview(window: Window) -> void:
	if window.mode != Window.MODE_MAXIMIZED:
		return
	# Let the OS restore its normal rectangle before replacing it with a preview.
	window.mode = Window.MODE_WINDOWED
	if int(_display_preview_checkpoint.get("mode", -1)) == Window.MODE_MAXIMIZED \
			and not _display_preview_checkpoint.has("normal_size"):
		_display_preview_checkpoint.normal_size = DisplayServer.window_get_size()
		_display_preview_checkpoint.normal_position = DisplayServer.window_get_position()


func _menu_feedback(cue: StringName) -> void:
	if is_instance_valid(menu_audio) and not _quit_audio_pending:
		menu_audio.play(cue)


## AUD-12b: the whole game, on Master (linear amplitude, as the menu volume). Zero mutes instead of -inf dB.
static func apply_master_volume(level: float) -> void:
	var master: int = AudioServer.get_bus_index(&"Master")
	var clamped: float = clampf(level, 0.0, 1.0)
	AudioServer.set_bus_mute(master, clamped <= 0.0)
	AudioServer.set_bus_volume_db(master, linear_to_db(clamped) if clamped > 0.0 else -80.0)


func _refresh_basic_graphics_notice(config: Dictionary) -> void:
	if home != null and home.is_node_ready():
		home.set_basic_graphics_notice(_show_light_graphics_notice and
				DisplayPreferences.graphics_profile(config) == "current_default",
				not display_preferences.adapter_review_changes().is_empty(), config.dynamic_resolution_fps > 0)


func _only_audio_or_motion_changed(config: Dictionary) -> bool:
	if config.size() != _last_presentation.size():
		return false
	var changed := false
	for key: String in config:
		if not _last_presentation.has(key):
			return false
		if config[key] != _last_presentation[key]:
			if key not in ["menu_volume", "master_volume", "home_camera_motion", "reduced_motion"]:
				return false
			changed = true
	return changed


func _apply_presentation(config: Dictionary) -> void:
	if is_instance_valid(menu_audio):
		menu_audio.set_volume(float(config.get("menu_volume", DisplayPreferences.DEFAULTS.menu_volume)))
	apply_master_volume(float(config.get("master_volume", DisplayPreferences.DEFAULTS.master_volume)))
	# An identical request can be an explicit reapply after the viewport changes.
	var lightweight := _only_audio_or_motion_changed(config)
	_last_presentation = config.duplicate(true)
	if lightweight:
		UiTheme.reduced_motion = bool(config.reduced_motion)
		return
	_remember_telemetry_graphics(config)
	_refresh_basic_graphics_notice(config)
	var previous_scene_revision := SceneLightPolicy.revision
	SceneLightPolicy.apply(config)
	var previous_quality := AircraftLightingPolicy.quality
	var previous_flashes := AircraftLightingPolicy.reduced_flashes
	var parked_home := home_scene as HomeScene
	var previous_shadows := ShadowSettings.native_enabled() if is_instance_valid(parked_home) else false
	ShadowSettings.apply(config)
	FieldDetailPreferences.apply(get_tree(), config)
	SkinQuality.mode = str(config.get("skin_quality", SkinQuality.FOLLOW))
	AircraftDetail.apply(get_tree(), config)
	AircraftLightingPolicy.apply(config)
	if home is Home and is_instance_valid(home.fireworks):
		home.fireworks.refresh_hint()
	if previous_scene_revision != SceneLightPolicy.revision:
		get_tree().call_group("scene_light_consumers", "refresh_scene_lights")
	if is_instance_valid(parked_home) and parked_home.is_inside_tree() and (
			previous_scene_revision != SceneLightPolicy.revision or previous_quality != AircraftLightingPolicy.quality or previous_flashes != AircraftLightingPolicy.reduced_flashes
			or previous_shadows != ShadowSettings.native_enabled()):
		parked_home.refresh_aircraft_lighting()
	# Audio, motion policy and window mode do not change Theme resources. A volume drag
	# must not rebuild every screen and invalidate its text/layout on each slider step.
	var theme_changed := not is_equal_approx(UiTheme.text_scale, float(config.ui_scale)) \
		or UiTheme.opaque_panels != bool(config.opaque_panels)
	UiTheme.text_scale = float(config.ui_scale)
	UiTheme.opaque_panels = bool(config.opaque_panels)
	UiTheme.reduced_motion = bool(config.reduced_motion)
	UiTheme.set_advanced_glass(bool(config.get("advanced_glass", DisplayPreferences.DEFAULTS.advanced_glass)))
	if theme_changed:
		_refresh_screen_themes(self)
	# These settings affect presentation only, including an already paused flight.
	_wake_home_idle_cap() # relinquish a matching limit before applying the player's latest setting
	Engine.max_fps = int(config.get("max_fps", 0))
	_apply_guarded_reconstruction(get_viewport(), config)
	# VQ-06b: the LOD threshold applies at once; scenery and 3D trees follow at the next world build.
	SceneDetail.apply(get_viewport(), str(config.get("scene_detail", DisplayPreferences.DEFAULTS.scene_detail)))
	# SC-BIRD: live; a built bird layer sends birds away or brings them in (scenery/birds/birds_runtime.gd).
	BirdDirector.set_preference(str(config.get("birds", DisplayPreferences.DEFAULTS.birds)))
	FlagQuality.set_preference(str(config.get("flag_animation", "auto")))
	# LENS-01: a running flight (airplane, helicopter or FPV quad) rebuilds its lens stack at once; presentation only.
	var lens_changed: bool = LensSettings.validate(config) != LensSettings.preference()
	LensSettings.set_preference(config)
	_refresh_scene_detail_dependents(lens_changed)
	# L11a-R3: hiding is live; turning the meadow on builds it at the next field load.
	RunwayMeadow.set_preference(str(config.get("runway_meadow", DisplayPreferences.DEFAULTS.runway_meadow)))
	get_tree().call_group(RunwayMeadow.GROUP, "set_visible", RunwayMeadow.preference() == "on")
	# RC-TRACK: the circuit (and its physics) changes at the next airplane flight, never during one.
	RcTrackOption.set_preference(str(config.get("rc_track", DisplayPreferences.DEFAULTS.rc_track)))
	# Home reads this after Settings closes. Flights still take the request once at launch.
	RayTracingAdmission.set_preference(config)
	_workbench_quality = ""
	if config.get("ray_tracing") == "full" and RayTracingAdmission.RayTracingSettings.engine_offers_scene_queries():
		_workbench_quality = str(config.get("ray_tracing_quality", "high"))
	# CAM-17: a Home flight takes camera changes at once (the flight ignores them on direct routes).
	if is_instance_valid(flight) and flight.has_method("apply_camera_preferences"):
		flight.apply_camera_preferences(config)
	if android_preview or DisplayServer.get_name() == "headless":
		return
	var requested_vsync := DisplayServer.VSYNC_ENABLED if config.get("vsync_mode", "enabled") == "enabled" else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != requested_vsync:
		DisplayServer.window_set_vsync_mode(requested_vsync)
	var requested: String = config.window_mode
	var resolution: String = config.get("window_resolution", "auto")
	var resolution_changed := resolution != _display_resolution
	var window := get_window()
	if requested != _display_window_mode:
		if requested == "borderless":
			_windowed_size = DisplayServer.window_get_size()
			_windowed_position = DisplayServer.window_get_position()
			_windowed_borderless = DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS)
			_windowed_mode = DisplayServer.window_get_mode()
			_leave_maximized_preview(window)
			if _windowed_mode == DisplayServer.WINDOW_MODE_MAXIMIZED:
				_windowed_size = DisplayServer.window_get_size()
				_windowed_position = DisplayServer.window_get_position()
			window.mode = Window.MODE_FULLSCREEN
		else:
			window.mode = Window.MODE_WINDOWED
			if window.borderless != _windowed_borderless:
				window.borderless = _windowed_borderless
			window.size = _windowed_size
			window.position = _windowed_position
			if _windowed_mode != DisplayServer.WINDOW_MODE_WINDOWED and not resolution_changed:
				window.mode = _windowed_mode as Window.Mode
	if resolution_changed and requested == "windowed":
		_leave_maximized_preview(window)
		window.mode = Window.MODE_WINDOWED
		var target := _automatic_window_size
		if resolution != "auto":
			var dimensions := resolution.split("x")
			target = Vector2i(int(dimensions[0]), int(dimensions[1]))
		var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
		# Keep title bar and recovery controls reachable after monitor changes.
		if usable.size.x > 0 and usable.size.y > 0:
			var available := Vector2i(maxi(320, usable.size.x - 32), maxi(240, usable.size.y - 64))
			var fit := minf(1.0, minf(float(available.x) / target.x, float(available.y) / target.y))
			target = Vector2i(Vector2(target) * fit)
		window.size = target
		if usable.size.x > 0 and usable.size.y > 0:
			window.position = usable.position + (usable.size - target) / 2
	_display_window_mode = requested
	# A window-size request is deferred while desktop fullscreen owns the size.
	if requested == "windowed":
		_display_resolution = resolution


## A successful Restore changes Automatic's evidence after its preview was applied. Refresh only the
## presentation that follows Scene detail; preserve reconstruction receipts, camera state and window geometry.
func _apply_calibration_reset(config: Dictionary) -> void:
	_remember_telemetry_graphics(config, true)
	SceneDetail.apply(get_viewport(), str(config.get("scene_detail", DisplayPreferences.DEFAULTS.scene_detail)))
	_refresh_scene_detail_dependents()


func _refresh_skin_quality() -> void:
	if SkinQuality.apply(get_tree()):
		# The shelf and speculative loader can outlive the last Home.
		_preview_stream.stop(_home_preview_resources, true)
		HomeScene.discard_parked_preview()


func _refresh_scene_detail_dependents(lens_changed: bool = false) -> void:
	_refresh_skin_quality()
	var lens_tier: String = str(LensSettings.resolve({}, true).quality)
	lens_changed = lens_changed or (not _lens_tier_applied.is_empty() and lens_tier != _lens_tier_applied)
	_lens_tier_applied = lens_tier
	if lens_changed:
		for activity: Node in [flight, ground_vehicle]:
			if is_instance_valid(activity) and activity.has_method("apply_lens_preferences"):
				activity.apply_lens_preferences()
	get_tree().call_group("landscape_flags", "apply_quality")


func _refresh_screen_themes(node: Node) -> void:
	if node is UiSurface:
		node.theme = UiTheme.build()
	for child: Node in node.get_children(): _refresh_screen_themes(child)


func _apply_guarded_reconstruction(viewport: Viewport, config: Dictionary) -> void:
	var selected := Reconstruction.resolve_for_viewport(viewport, config)
	RendererGuard.observe_metalfx(get_tree(), renderer_guard_path,
		str(selected.get("provider", "")) in Reconstruction.MetalFX.PROVIDERS,
		{provider = selected.get("provider", ""), mode = selected.get("scaling_3d_mode", -1),
			scale = selected.get("scale", 1.0), output = Reconstruction.viewport_output_size(viewport)})
	# A failed marker write blocks MetalFX before this reconstruction apply changes provider or scale.
	# The OS may already have resized the viewport before delivering a size_changed callback.
	Reconstruction.apply(viewport, config)


func _on_ui_window_resized() -> void:
	var ui_window: Window = get_tree().root
	var scale_state: Dictionary = UiScale.apply(ui_window)
	# The active viewport config can be an unsaved Settings preview. Reusing saved preferences here would
	# replace that preview, or skip an Auto preview, when a window-size change triggers this callback.
	var active_config: Variant = ui_window.get_meta(Reconstruction.CONFIG_META, {})
	if active_config is Dictionary and str(active_config.get("reconstruction", "")) == Reconstruction.AUTO:
		_apply_guarded_reconstruction(ui_window, active_config)
	if not _popup_realign_pending:
		_popup_realign_pending = true
		call_deferred("_realign_open_popups")
	var compact: bool = bool(scale_state.compact)
	if UiTheme.compact_layout == compact:
		return
	UiTheme.compact_layout = compact
	_refresh_screen_themes(self)


func _realign_open_popups() -> void:
	_popup_realign_pending = false
	# A resize can invalidate Automatic's measured tier during a pending build.
	if is_inside_tree() and SkinQuality.mode == SkinQuality.FOLLOW:
		_refresh_skin_quality()
	UiScale.realign_popups(self)


func open_controls(from: Control = null) -> void:
	if controllers == null or not (screens.is_top("home") or screens.is_top("pause") or screens.is_top("settings")):
		return
	_clear_controller_actions(false)
	var setup: CanvasLayer = ControllerSetup.new()
	setup.calibration_saves_first = flight != null
	setup.save_and_apply = func(candidate: Dictionary, flight_id: int, ui_id: int) -> Dictionary:
		return controllers.save_settings_from_setup(candidate, flight_id, ui_id, setup.connection_leases())
	var capabilities := _controls_capabilities().duplicate() # the catalog's own table is read-only
	setup.diagnostic_capabilities = capabilities.duplicate()
	# Allow assignments before fitting the toys. Diagnostics still describe the active load.
	if capabilities.has("toy_release"):
		capabilities.toy_release = true
	if FireworkChoice.offered(_context_vehicle_id()):
		capabilities.toy_bomb = true
		capabilities.toy_rocket = true
	setup.configure(controllers.registry, controllers.store, controllers.registry.selected_device_id("flight"), controllers.registry.selected_device_id("ui"), capabilities)
	if flight != null and _has_property(flight.session, "pending_controller_calibration"):
		var pending: Dictionary = flight.session.pending_controller_calibration
		var pending_owner_id := str(setup.current_profile().get("profile_id", ""))
		var selected_id: int = controllers.registry.selected_device_id("flight")
		if not pending.is_empty() and selected_id == int(pending.device_id) \
				and int(pending.get("generation", -1)) == controllers.registry.connection_generation(selected_id) \
				and flight.session.radio.device_key == str(pending.device_key):
			setup.apply_calibration_draft(pending.profile, selected_id, controllers.registry.connection_generation(selected_id), str(pending.get("warning", "")))
		setup.profile_saved.connect(func(saved_profile: Dictionary) -> void:
			if str(saved_profile.get("profile_id", "")) == pending_owner_id and flight != null \
					and _has_property(flight.session, "pending_controller_calibration") \
					and flight.session.pending_controller_calibration == pending:
				flight.session.pending_controller_calibration = {})
		setup.drafts_discarded.connect(func() -> void:
			if flight != null and _has_property(flight.session, "pending_controller_calibration") \
					and flight.session.pending_controller_calibration == pending:
				flight.session.pending_controller_calibration = {})
	setup.close_requested.connect(func() -> void:
		if screens.is_top("controls"): screens.pop())
	_update_controller_calibration_button(setup)
	setup.draft_changed.connect(func() -> void: _update_controller_calibration_button(setup))
	setup.calibration_requested.connect(func() -> void:
		if not screens.is_top("controls"): return
		if flight == null or not setup.radio_mapping_verified(setup.current_profile()):
			_open_radio_calibration(setup)
			return
		if not setup._save_profile(false): return
		screens.pop()
		if screens.is_top("settings"): screens.get_screen("settings").close()
		if screens.is_top("pause"): _close_pause()
		if not flight.session.start_calibration():
			open_pause()
			if pause_menu != null:
				pause_menu.set_localized_note("Profile saved and device selections applied, but calibration could not start.")
				pause_menu.note_label.get_parent().move_child(pause_menu.note_label, pause_menu.status_label.get_index() + 1))
	setup.menu_verification_requested.connect(func() -> void: _open_radio_menu_verification(setup))
	setup.profile_saved.connect(func(profile: Dictionary) -> void:
		if ground_vehicle != null and ground_vehicle.has_method("apply_controller_selection"):
			ground_vehicle.apply_controller_selection(controllers.registry.selected_device_id("flight"))
		_update_controller_calibration_button(setup)
		_controller_ui_changed(controllers.registry.selected_device_id("ui"))
		var samples: Dictionary = setup.menu_seed_samples(profile)
		if _radio_menu_input != null and not samples.is_empty() \
				and int(samples.lease.id) == int(_radio_menu_identity.get("id", -1)) \
				and int(samples.lease.generation) == int(_radio_menu_identity.get("generation", 0)):
			_radio_menu_input.seed_verified_samples(samples.axes, samples.buttons))
	screens.push("controls", setup, from)
	var current: Dictionary = controllers.profile_for_device(controllers.registry.selected_device_id("flight"))
	if not current.is_empty(): setup.load_selected_profile(current)


func _update_controller_calibration_button(setup: Node) -> void:
	setup.calibration_saves_first = flight != null and setup.radio_mapping_verified(setup.current_profile())
	var device: Dictionary = controllers.registry.device_for_id(setup.selected_flight_device_id())
	var available: bool = bool(device.get("connected", false)) and setup.current_profile().get("kind", "") == "radio"
	var connected_nonradio: bool = bool(device.get("connected", false)) \
		and setup.current_profile().get("kind", "") != "radio"
	# Known gamepad observations already qualify for menu ownership; do not expose
	# new radio reclassification until that shared input policy is reconciled.
	var can_choose_radio: bool = connected_nonradio and (not bool(device.get("known", false)) \
		 or str(device.get("kind", "")) == "joystick")
	setup.update_calibration_controls(available, can_choose_radio, connected_nonradio)


## Home calibration edits only the setup draft; its existing Save commits both device roles.
func _open_radio_calibration(setup: Node) -> void:
	if setup._is_capture_active():
		setup._set_status(tr("Finish or cancel remapping before calibrating."), true)
		return
	var device_id: int = setup.selected_flight_device_id()
	var generation: int = controllers.registry.connection_generation(device_id)
	var wizard: CanvasLayer = RadioCalibrationSetup.new()
	if not wizard.configure(controllers.registry, device_id, setup.current_profile(), setup._calibration_stick_mode):
		wizard.free()
		_update_controller_calibration_button(setup)
		# Always answer the request: the Setup assistant waits for a result (UI-15-UX-07).
		setup.calibration_cancelled(tr("Calibration could not start. Select a connected radio with a radio profile."))
		return
	wizard.completed.connect(func(profile: Dictionary, warning: String) -> void:
		if not screens.is_top("radio_calibration"): return
		screens.pop()
		setup.apply_calibration_draft(profile, device_id, generation, warning)
		_restore_calibration_controls_focus.call_deferred(setup))
	wizard.cancelled.connect(func(reason: String) -> void:
		if not screens.is_top("radio_calibration"): return
		screens.pop()
		setup.calibration_cancelled(reason)
		_restore_calibration_controls_focus.call_deferred(setup))
	if not screens.push("radio_calibration", wizard, setup.calibrate_button):
		wizard.free()
		setup.calibration_cancelled(tr("Calibration could not start. Select a connected radio with a radio profile."))


func _restore_calibration_controls_focus(setup: Node) -> void:
	if not is_instance_valid(setup) or not screens.is_top("controls") or screens.top() != setup:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and focused.is_visible_in_tree() and focused.focus_mode != Control.FOCUS_NONE \
			and (not focused is BaseButton or not focused.disabled):
		return
	for target: Control in [setup.flight_device_picker, setup.save_button]:
		if is_instance_valid(target) and target.is_visible_in_tree() and target.focus_mode != Control.FOCUS_NONE \
				and (not target is BaseButton or not target.disabled):
			target.grab_focus()
			return


func _open_radio_menu_verification(setup: Node) -> void:
	if not screens.is_top("controls") or setup._is_capture_active(): return
	var profile: Dictionary = setup._profile_candidate()
	if not setup.radio_mapping_verified(profile): return
	var id: int = setup.selected_flight_device_id()
	var generation: int = controllers.registry.connection_generation(id)
	var wizard := RadioMenuSetup.new()
	if not wizard.configure(controllers.registry, id, profile):
		wizard.free()
		return
	wizard.completed.connect(func(verified: Dictionary) -> void:
		if not screens.is_top("radio_menu_verification"): return
		screens.pop()
		setup.apply_menu_verification(verified, id, generation)
		_restore_calibration_controls_focus.call_deferred(setup))
	wizard.cancelled.connect(func(reason: String) -> void:
		if not screens.is_top("radio_menu_verification"): return
		screens.pop()
		setup._set_status(reason, false)
		_restore_calibration_controls_focus.call_deferred(setup))
	if not screens.push("radio_menu_verification", wizard, setup.verify_menus_button): wizard.free()


func _context_vehicle_id() -> String:
	if is_instance_valid(ground_vehicle):
		return str(ground_vehicle.vehicle_id) if "vehicle_id" in ground_vehicle else VehicleRoster.AirshipCatalog.STOCK_ID
	if is_instance_valid(flight):
		return str(flight.aircraft_id)
	return home.selected_id() if is_instance_valid(home) else ""


func _controls_capabilities() -> Dictionary:
	if flight != null and flight.has_method("controller_capabilities"):
		return flight.controller_capabilities()
	var id := _context_vehicle_id()
	match VehicleRoster.family(id):
		VehicleRoster.MULTIROTOR: return ControllerActions.MULTIROTOR_CAPABILITIES
		VehicleRoster.AIRSHIP:
			if is_instance_valid(ground_vehicle) and ground_vehicle.has_method("controller_capabilities"):
				return ground_vehicle.controller_capabilities()
			return {toy_bomb = true, toy_rocket = true}
		VehicleRoster.AIRCRAFT:
			var capabilities := (ControllerActions.HELICOPTER_CAPABILITIES if Catalog.is_rotorcraft(id)
				else ControllerActions.AIRPLANE_CAPABILITIES).duplicate()
			capabilities.toy_bomb = FireworkChoice.offered(id)
			capabilities.toy_rocket = capabilities.toy_bomb
			return capabilities
	return {}


func _controller_bindings(id: int, flight_context := false) -> Dictionary:
	var key := "%d:%s" % [id, str(flight_context)]
	if _controller_event_active and _controller_event_bindings.has(key):
		return _controller_event_bindings[key]
	var bindings := _resolve_controller_bindings(id, flight_context)
	if _controller_event_active: _controller_event_bindings[key] = bindings
	return bindings


func _controller_profile(id: int) -> Dictionary:
	if _controller_event_active and _controller_event_profiles.has(id):
		return _controller_event_profiles[id]
	var profile: Dictionary = controllers.profile_for_device(id) if controllers != null and id >= 0 else {}
	if _controller_event_active: _controller_event_profiles[id] = profile
	return profile


func _resolve_controller_bindings(id: int, flight_context := false) -> Dictionary:
	if controllers != null and id >= 0:
		if flight_context and is_instance_valid(flight) and is_instance_valid(flight.session) \
				and flight.session.get("external_controller_selection") == true:
			var radio: RefCounted = flight.session.radio
			if flight.session._controller_lost or not radio.connected or radio.device_id != id:
				return ControllerActions.clean_radio_bindings()
		var profile := _controller_profile(id)
		if profile.is_empty() or not bool(profile.get("configured", true)):
			return ControllerActions.clean_radio_bindings()
		if flight_context:
			return ControllerActions.effective_bindings(profile, _controls_capabilities())
		return ControllerActions.effective_bindings(profile)
	return ControllerActions.default_bindings()


func _controller_ui_changed(id: int) -> void:
	if _radio_menu_input != null:
		_radio_menu_releases.append_array(_radio_menu_input.reset_context(true))
	_radio_menu_input = null
	_radio_menu_identity = {}
	_radio_menu_context = {}
	_radio_menu_ready_once = false
	if ground_vehicle != null:
		if ground_vehicle.has_method("_refresh_controller_ui"): ground_vehicle._refresh_controller_ui()
		return
	var profile: Dictionary = controllers.profile_for_device(id) if controllers != null and id >= 0 else {}
	if RadioMenu.is_verified(profile):
		var generation: int = controllers.registry.connection_generation(id)
		var router := RadioMenuInput.new()
		if router.configure(id, generation, profile):
			_radio_menu_input = router
			_radio_menu_identity = {"id": id, "generation": generation}
			UiInput.set_radio(id)
		else: UiInput.set_gamepad(-1)
	else:
		if controllers != null and controllers.is_ui_gamepad(id):
			UiInput.set_gamepad(id, _controller_bindings(id))
		else:
			UiInput.set_gamepad(-1)
	_clear_controller_actions(false)
	_update_controller_home()
	_update_controller_button_prompts()


## Only real window events update the radio cache. Dispatch happens later, outside
## raw-event propagation, so a nested GUI push cannot leak the original event.
func _observe_radio_menu_event(event: InputEvent) -> void:
	if _radio_menu_input == null: return
	if _vr_pilot != null and not _vr_pilot.menu_focused(): return
	if not bool(window_focus_probe.call()): return
	_radio_menu_input.observe(event)
	# A popup must not hide a held Pause activation from flight's OFF gate.
	if controllers != null and event.device == int(_radio_menu_identity.get("id", -1)) \
			and (screens.top() != null or _exit_request_active):
		var id: int = event.device
		var binding: Dictionary = _controller_bindings(id).get("pause", {})
		var on := false
		if event is InputEventJoypadButton and binding.get("type") == "button":
			on = event.button_index == int(binding.get("button", -1)) and event.pressed
		elif event is InputEventJoypadMotion and binding.get("type") == "axis" and event.axis == int(binding.get("axis", -1)):
			on = RadioMenu.axis_action_active(event.axis_value, binding, false)
		if on: _controller_action_require_off["%d:pause" % id] = binding.duplicate(true)


func _radio_menu_popup() -> Window:
	var focused := Window.get_focused_window()
	return focused if focused != null and focused != get_tree().root and focused.visible and focused.is_embedded() else null


func _radio_menu_state() -> Dictionary:
	var top: Node = screens.top()
	var capturing: bool = top != null and ((top.has_method("_is_capture_active") and top._is_capture_active()) \
		or top.has_method("owns_controller_event"))
	var calibrating: bool = flight != null and flight.session != null and flight.session.calibration != null
	var accident: bool = flight != null and flight.has_method("accident_menu_active") and flight.accident_menu_active()
	var focused: bool = window_focus_probe.call()
	if _vr_pilot != null:
		focused = focused and _vr_pilot.menu_focused()
	var popup := _radio_menu_popup()
	return {"surface": top.get_instance_id() if top != null else 0, "epoch": _radio_menu_epoch,
		"popup": popup.get_instance_id() if popup != null else 0,
		"capture": capturing or calibrating, "focused": focused,
		"exit_phase": _exit_request_phase, "accident": accident,
		"enabled": ground_vehicle == null and not _loading_active and not _quit_audio_pending and focused \
			and not capturing and not calibrating and (top != null or accident or _exit_request_active) \
			and get_tree().root.gui_embed_subwindows}


func _tick_radio_menu(delta: float) -> void:
	if _radio_menu_input != null and controllers != null:
		var id: int = _radio_menu_identity.get("id", -1)
		if controllers.registry.selected_device_id("ui") != id \
				or controllers.registry.connection_generation(id) != int(_radio_menu_identity.get("generation", 0)) \
				or not bool(controllers.registry.device_for_id(id).get("connected", false)):
			_controller_ui_changed(controllers.registry.selected_device_id("ui"))
	_flush_radio_menu_releases()
	if _radio_menu_input == null:
		if is_instance_valid(_radio_menu_hint): _radio_menu_hint.hide()
		return
	var state := _radio_menu_state()
	if state != _radio_menu_context:
		var lost_focus: bool = not _radio_menu_context.is_empty() and state.focused != _radio_menu_context.focused
		_radio_menu_releases.append_array(_radio_menu_input.reset_context(lost_focus))
		if lost_focus: _radio_menu_ready_once = false
		_radio_menu_context = state
		_flush_radio_menu_releases()
	var router: RefCounted = _radio_menu_input
	var events: Array = router.advance(minf(delta, RadioMenuInput.MAX_DELTA), bool(state.enabled))
	for event: InputEventAction in events:
		_deliver_radio_menu_action(event)
		router.mark_dispatched(event)
		# Cancel is one level per physical activation, including deferred popup
		# hides and a disclosure group closing within the same screen.
		if _radio_menu_input != router or _radio_menu_state() != state \
				or (event.pressed and event.action in [&"ui_cancel", &"openrc_radio_pause"]):
			_radio_menu_releases.append_array(router.reset_context(false))
			_radio_menu_context = {}
			break
	if router == _radio_menu_input and router.ready_for_commands(): _radio_menu_ready_once = true
	_update_radio_menu_hint(bool(state.enabled) and not _radio_menu_ready_once)
	_flush_radio_menu_releases()


func _flush_radio_menu_releases() -> void:
	var releases := _radio_menu_releases.duplicate()
	_radio_menu_releases.clear()
	for event: InputEventAction in releases: _deliver_radio_menu_action(event)


func _deliver_radio_menu_action(event: InputEventAction) -> void:
	if event.action == &"openrc_radio_pause":
		event = event.duplicate()
		event.action = &"ui_cancel"
		event.set_meta("openrc_radio_pause", true)
	event.set_meta("openrc_radio_ui", true)
	var window: Window = get_tree().root
	var popup := _radio_menu_popup()
	var viewport: Viewport = popup if popup != null else window
	var focused := viewport.gui_get_focus_owner()
	var target := {"window": viewport.get_instance_id(), "focus": focused.get_instance_id() if focused != null else 0,
		"context": _radio_menu_state()}
	var delivery_key := "%d:%s" % [event.device, event.action]
	if not event.pressed:
		var previous: Dictionary = _radio_menu_delivery_targets.get(delivery_key, {})
		_radio_menu_delivery_targets.erase(delivery_key)
		# Focus exit already cancels BaseButton's press. A cleanup release must
		# never complete a keyboard/mouse press on a different recipient.
		if previous != target or bool(event.get_meta("openrc_radio_reset", false)):
			_cancel_radio_menu_press(previous)
			return
	if event.pressed and popup == null:
		if event.action == &"ui_cancel" and focused is LineEdit and focused.is_editing():
			var parent_spin := focused.get_parent() as SpinBox
			if parent_spin != null: focused.text = str(parent_spin.value)
			focused.unedit()
			focused.editing_toggled.emit(false)
			return
		# Numeric controls keep their normal range/step and value_changed path.
		var spin: SpinBox = focused.get_parent() as SpinBox if focused is LineEdit else focused as SpinBox
		if spin != null and event.action in [&"ui_left", &"ui_right"]:
			if spin.editable: spin.value += spin.step * (-1.0 if event.action == &"ui_left" else 1.0)
			return
	if event.pressed: _radio_menu_delivery_targets[delivery_key] = target
	window.push_input(event)
	if popup == null and event.pressed and event.action in [&"ui_up", &"ui_down", &"ui_left", &"ui_right"]:
		var next := window.gui_get_focus_owner()
		# LineEdit auto-edits on focus when no global keyboard action is held.
		# Semantic navigation leaves text entry an explicit Accept/keyboard choice.
		if next is LineEdit and next != focused and next.is_editing():
			next.unedit()
			next.editing_toggled.emit(false)


func _cancel_radio_menu_press(target: Dictionary) -> void:
	if int(target.get("focus", 0)) == 0: return
	var recipient: Object = instance_from_id(int(target.focus))
	if not is_instance_valid(recipient) or not recipient is BaseButton or not recipient.has_focus(): return
	recipient.release_focus() # Native BaseButton focus-exit cancels its pending press.
	if UiSurface.can_focus(recipient) and get_tree().root.gui_get_focus_owner() == null:
		recipient.grab_focus()


func _update_radio_menu_hint(show_hint: bool) -> void:
	if _vr_pilot != null:
		return # The VR menu displays readiness in world space.
	if show_hint and not is_instance_valid(_radio_menu_hint):
		var layer := CanvasLayer.new()
		layer.name = "RadioMenuHint"
		layer.layer = 60
		add_child(layer)
		_radio_menu_hint = Label.new()
		_radio_menu_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_radio_menu_hint.theme = UiTheme.build()
		_radio_menu_hint.theme_type_variation = "SecondaryLabel"
		_radio_menu_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_radio_menu_hint.offset_left = 420.0
		_radio_menu_hint.offset_right = -24.0
		_radio_menu_hint.offset_top = 12.0
		_radio_menu_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		layer.add_child(_radio_menu_hint)
	if is_instance_valid(_radio_menu_hint):
		_radio_menu_hint.text = tr("Move roll and pitch away and back to center. Cycle Accept, Back and Pause to OFF. Keyboard and mouse remain available.")
		_radio_menu_hint.visible = show_hint


func _clear_controller_actions(require_off := true) -> void:
	_controller_event_bindings.clear()
	_controller_event_profiles.clear()
	_release_controller_holds()
	if controllers == null:
		return
	# Setup and menu routing do not end a physical activation. Preserve press
	# history; focus/continuity loss additionally requires each flight source OFF.
	_sync_controller_generic_actions(require_off)
	var id: int = controllers.registry.selected_device_id("flight")
	var bindings := _controller_bindings(id, true)
	for action: String in ["restart_flight", "rates_toggle"]:
		var binding: Dictionary = bindings.get(action, {"type": "unbound"})
		_sync_controller_edge_identity(action, id, binding)
		if require_off and id >= 0 and binding.get("type", "unbound") != "unbound":
			_controller_edge_require_off[action] = true
			_controller_edges_for(action).clear()


func _sync_controller_generic_actions(require_off := false) -> void:
	var id: int = controllers.registry.selected_device_id("flight")
	var bindings := _controller_bindings(id, true)
	var kind := str(_controller_profile(id).get("kind", ""))
	for action_id: String in bindings:
		if not ControllerActions.is_flight_action(action_id): continue
		var binding: Dictionary = bindings[action_id]
		# D6 V04: compare the stored detached identity field by field and replace it only on change; a steady map no
		# longer deep-copies every action definition and binding on each input event.
		var generation: int = controllers.registry.connection_generation(id)
		var previous: Variant = _controller_action_identities.get(action_id)
		var changed: bool = previous != null \
			and (previous.device != id or previous.generation != generation or previous.binding != binding)
		if changed:
			_controller_action_require_off.erase("%d:%s" % [previous.device, action_id])
		var first_raw_device: bool = previous == null and kind in ["radio", "joystick"]
		if previous == null or changed:
			_controller_action_identities[action_id] = {device = id, generation = generation, binding = binding.duplicate(true)}
		if (changed or require_off or first_raw_device) and id >= 0 and binding.get("type", "unbound") in ["button", "axis"] \
				and not (action_id == "throttle_cut" and _cut_is_switch()):
			_controller_action_require_off["%d:%s" % [id, action_id]] = binding.duplicate(true)


## Mapped gamepads can establish released controls from the same trusted live
## poll used by flight readiness. Raw radios still require actual OFF events.
func _poll_controller_action_releases() -> void:
	if controllers == null or _controller_action_require_off.is_empty() \
		or not controllers.has_method("_confirmed_gamepad_connection"): return
	var id: int = controllers.registry.selected_device_id("flight")
	if id < 0 or not controllers._confirmed_gamepad_connection(id, id, controllers.registry.connection_generation(id)): return
	for key: String in _controller_action_require_off.keys():
		if not key.begins_with("%d:" % id): continue
		var binding: Dictionary = _controller_action_require_off[key]
		var released := false
		if binding.get("type", "") == "button":
			released = not Input.is_joy_button_pressed(id, int(binding.button))
		elif binding.get("type", "") == "axis":
			var event := InputEventJoypadMotion.new()
			event.device = id
			event.axis = int(binding.axis) as JoyAxis
			event.axis_value = Input.get_joy_axis(id, int(binding.axis))
			released = is_finite(event.axis_value) and not ControllerActions.matches_binding(binding, event, id, true)
		if released:
			_controller_action_require_off.erase(key)
			var action_id := key.substr(key.find(":") + 1)
			var source := _controller_binding_source(binding, id)
			var active: PackedStringArray = _controller_action_edges.get(source, PackedStringArray())
			active.erase(action_id)
			if active.is_empty(): _controller_action_edges.erase(source)
			else: _controller_action_edges[source] = active


## The two edge-triggered flight actions keep their history through unrelated UI
## changes. A new mapping or connection cannot inherit the old source's history.
func _sync_controller_edge_identity(action: String, id: int, binding: Dictionary) -> void:
	var identity := {"device": id, "generation": controllers.registry.connection_generation(id),
		"binding": binding.duplicate(true)}
	if not _controller_edge_identities.has(action):
		_controller_edge_identities[action] = identity
		_controller_edge_require_off[action] = id >= 0 and binding.get("type", "unbound") != "unbound"
		return
	if _controller_edge_identities[action] != identity:
		_controller_edge_identities[action] = identity
		_controller_edges_for(action).clear()
		_controller_edge_require_off[action] = id >= 0 and binding.get("type", "unbound") != "unbound"


func _controller_edges_for(action: String) -> Dictionary:
	return _controller_restart_edges if action == "restart_flight" else _controller_rate_edges


## An unrelated event, a nonfinite axis value, or threshold jitter is not an OFF
## observation. Direction reversal is OFF for the opposite signed assignment.
func _controller_binding_observed_off(event: InputEvent, id: int, binding: Dictionary, action: String) -> bool:
	match str(binding.get("type", "")):
		"button":
			return event is InputEventJoypadButton and event.device == id \
				and event.button_index == int(binding.get("button", -1)) and not event.pressed
		"axis":
			if not event is InputEventJoypadMotion or event.device != id \
					or event.axis != int(binding.get("axis", -1)) or not is_finite(event.axis_value):
				return false
			return not ControllerActions.matches_binding(binding, event, id, true)
		"key":
			if not event is InputEventKey or event.pressed:
				return false
			var physical := int(binding.get("physical_keycode", 0))
			return event.physical_keycode == physical if physical != 0 else event.keycode == int(binding.get("keycode", 0))
	return false


func _controller_edge_transition(event: InputEvent, action: String, id: int, binding: Dictionary) -> Dictionary:
	_sync_controller_edge_identity(action, id, binding)
	if event is InputEventJoypadMotion and not is_finite(event.axis_value):
		return {"actions": PackedStringArray(), "previous": PackedStringArray()}
	var source := ControllerActions.event_source(event)
	if source.is_empty(): return {"actions": PackedStringArray(), "previous": PackedStringArray()}
	var edges := _controller_edges_for(action)
	var only_binding := {action: binding}
	var previous: PackedStringArray = edges.get(source, PackedStringArray())
	if bool(_controller_edge_require_off.get(action, false)):
		# Treat a blocked assignment as active until its own OFF is observed.
		var held := PackedStringArray([action])
		var actions := ControllerActions.resolve_event(event, only_binding, id, "flight", held)
		if _controller_binding_observed_off(event, id, binding, action):
			_controller_edge_require_off[action] = false
			edges.erase(source)
		return {"actions": actions, "previous": held}
	var actions := ControllerActions.resolve_event(event, only_binding, id, "flight", previous)
	if actions.is_empty(): edges.erase(source)
	else: edges[source] = actions
	return {"actions": actions, "previous": previous}


func _release_controller_holds() -> void:
	var cut_is_switch := _cut_is_switch()
	if controllers != null and not cut_is_switch:
		var id: int = controllers.registry.selected_device_id("flight")
		var bindings := _controller_bindings(id, true)
		for action_id: String in bindings:
			var source := _controller_binding_source(bindings[action_id], id)
			if ControllerActions.action_definition(action_id).get("mode", "press") == "hold" \
				and _controller_action_edges.get(source, PackedStringArray()).has(action_id):
				_controller_action_require_off["%d:%s" % [id, action_id]] = bindings[action_id].duplicate(true)
	if flight != null and flight.session != null and flight.session.has_method("set_controller_cut") and not cut_is_switch:
		flight.session.set_controller_cut(false)


## D6-GP-10: a radio's cut switch stays where the pilot leaves it. Only its own movement changes the cut in flight, and
## the session reads its position again when a flight continues. A cut button needs a new press after a menu instead.
func _cut_is_switch() -> bool:
	if controllers == null: return false
	var id: int = controllers.registry.selected_device_id("flight")
	return ControllerActions.is_switch(str(_controller_profile(id).get("kind", "")), _controller_bindings(id, true).get("throttle_cut", {}))


static func _controller_binding_source(binding: Dictionary, id: int) -> String:
	match str(binding.get("type", "")):
		"axis": return "%d:axis:%d" % [id, int(binding.get("axis", -1))]
		"button": return "%d:button:%d" % [id, int(binding.get("button", -1))]
		"key": return "key:%d" % int(binding.get("physical_keycode", 0) if binding.get("physical_keycode", 0) != 0 else binding.get("keycode", 0))
	return ""


func _update_controller_home() -> void:
	if home == null or controllers == null: return
	var id: int = controllers.registry.selected_device_id("flight")
	var flight_info: Dictionary = controllers.registry.device_for_id(id)
	var flight_profile: Dictionary = controllers.profile_for_device(id) if id >= 0 else {}
	home.fireworks.set_controller(flight_profile, flight_info)
	home.parachutes.set_controller(flight_profile, flight_info)
	home.smoke.set_controller(flight_profile, flight_info)
	var ui_info: Dictionary = controllers.registry.device_for_id(controllers.registry.selected_device_id("ui"))
	home.set_controller_devices(str(flight_info.get("name", "")), str(ui_info.get("name", "")))


func _update_controller_button_prompts() -> void:
	if controllers == null: return
	var id: int = controllers.registry.selected_device_id("ui")
	var profile: Dictionary = controllers.profile_for_device(id)
	var prompt: Dictionary = ControllerPrompts.prompt(_controller_bindings(id).get("accept", {}),
		str(profile.get("presentation", {}).get("glyph_family", "auto")), controllers.registry.device_for_id(id))
	for button: Button in [home.fly_button if home != null else null, pause_menu.continue_button if pause_menu != null else null]:
		if button == null: continue
		button.icon = load(prompt.texture_path) if id >= 0 and not str(prompt.texture_path).is_empty() else null
		button.add_theme_constant_override("icon_max_width", 28)
		# Keep catalog validation tooltips intact; enabled actions show their actual binding.
		if not button.disabled:
			button.tooltip_text = tr("Accept / launch") + ": " + str(prompt.text) if id >= 0 else ""


func _input(event: InputEvent) -> void:
	if home_scene is HomeScene and home_scene.showcase != null and screens.is_top("home"):
		home_scene.showcase.activity(event)
	# Reuse one immutable routing snapshot only for this synchronous event.
	# Profile/selection callbacks clear it; nothing persists into the next event.
	_controller_event_active = true
	_controller_event_bindings.clear()
	_controller_event_profiles.clear()
	_route_controller_event(event)
	_controller_event_active = false
	_controller_event_bindings.clear()
	_controller_event_profiles.clear()


func _route_controller_event(event: InputEvent) -> void:
	if controllers == null or online != null: return
	if ground_vehicle != null: return # ground sampler and garage own their distinct control scheme
	if UiInput.is_selected_radio_action(event):
		if event.is_action_pressed("ui_cancel") and not _exit_request_active:
			var popup := _radio_menu_popup()
			if popup != null and popup.has_meta("landscape_import_popup"):
				popup.close_requested.emit()
			elif screens.top() != null:
				var surface: Control = ScreenStack._surface(screens.top())
				if surface != null: surface.close_requested.emit()
			elif flight != null and flight.has_method("accident_menu_active") and flight.accident_menu_active():
				if bool(event.get_meta("openrc_radio_pause", false)): open_pause()
				else: flight.controller_action("back")
			get_viewport().set_input_as_handled()
		return
	if not _radio_menu_ingress_connected: _observe_radio_menu_event(event)
	if event is not InputEventJoypadButton and event is not InputEventJoypadMotion and event is not InputEventKey: return
	# The same saved Back key may also be installed in native ui_cancel. Keep it
	# available to the editor for this event, including repeats, then restore it.
	if event is InputEventKey and not _exit_request_active and screens.top() != null and _focused_editor_consumes_key(event) \
			and event.keycode != KEY_ESCAPE and event.physical_keycode != KEY_ESCAPE:
		var ui_id: int = controllers.registry.selected_device_id("ui")
		var back: Dictionary = _controller_bindings(ui_id).get("back", {})
		if ControllerActions.matches_binding(back, event, ui_id) and UiInput.suspend_generated_cancel_key():
			UiInput.restore_generated_cancel_key.call_deferred()
	if event is InputEventKey and event.echo: return
	# Both observers need releases, including opposite directions of a shared axis.
	var restart_handled := _route_controller_restart(event)
	var rates_handled := _route_controller_rates(event)
	_sync_controller_generic_actions()
	var source := ControllerActions.event_source(event)
	if source.is_empty(): return
	var previous: PackedStringArray = _controller_action_edges.get(source, PackedStringArray())
	# Observe the selected flight device even when another device (or keyboard)
	# owns menus. Nonfinite samples cannot erase an activation or establish OFF.
	if event is InputEventJoypadMotion and not is_finite(event.axis_value): return
	var observed := PackedStringArray()
	for role: String in ["flight", "ui"]:
		var observer_id: int = controllers.registry.selected_device_id(role)
		if observer_id < 0: continue
		var observer_bindings := _controller_bindings(observer_id, role == "flight")
		for action_id: String in observer_bindings:
			var blocked_key := "%d:%s" % [observer_id, action_id]
			if _controller_action_require_off.has(blocked_key) and _controller_binding_observed_off(
				event, observer_id, _controller_action_require_off[blocked_key], action_id):
				_controller_action_require_off.erase(blocked_key)
		for action_id: String in ControllerActions.resolve_event(event, observer_bindings, observer_id, "both" if role == "flight" else "menu", previous):
			if not observed.has(action_id): observed.append(action_id)
	if observed.is_empty(): _controller_action_edges.erase(source)
	else: _controller_action_edges[source] = observed
	var in_menu := screens.top() != null
	var calibrating: bool = flight != null and flight.session != null and flight.session.calibration != null
	var accident_menu: bool = not in_menu and flight != null and flight.has_method("accident_menu_active") and flight.accident_menu_active()
	var menu_context := in_menu or calibrating or accident_menu
	var cut_is_switch := _cut_is_switch()
	if cut_is_switch and not _exit_request_active and flight != null and flight.session != null \
			and flight.session.has_method("set_controller_cut") and not flight.session.sim.paused:
		# D6-GP-10: also under a crash report opened in flight. A paused flight reads the switch when it continues.
		var switch_id: int = controllers.registry.selected_device_id("flight")
		if source == _controller_binding_source(_controller_bindings(switch_id, true).throttle_cut, switch_id):
			flight.session.set_controller_cut(observed.has("throttle_cut"))
	if menu_context:
		_release_controller_holds()
		var flight_id: int = controllers.registry.selected_device_id("flight")
		var flight_bindings: Dictionary = _controller_bindings(flight_id, true) if not cut_is_switch else {}
		for action_id: String in observed:
			if ControllerActions.action_definition(action_id).get("mode", "press") == "hold" and flight_bindings.has(action_id):
				_controller_action_require_off["%d:%s" % [flight_id, action_id]] = flight_bindings[action_id].duplicate(true)
	var id: int = controllers.registry.selected_device_id("ui" if menu_context else "flight")
	if id < 0: return
	var actions: PackedStringArray = ControllerActions.resolve_event(event, _controller_bindings(id, not menu_context), id, "menu" if menu_context else "flight", previous)
	if _exit_request_active:
		_release_controller_holds()
		return # decision dialogs own input; observe edges without dispatching flight/menu actions
	if not cut_is_switch and flight != null and flight.session != null and flight.session.has_method("set_controller_cut"):
		var held := false
		if not menu_context and not _controller_action_require_off.has("%d:throttle_cut" % id):
			var cut_binding: Dictionary = _controller_bindings(id, true).get("throttle_cut", {})
			var cut_source := _controller_binding_source(cut_binding, id)
			held = _controller_action_edges.get(cut_source, PackedStringArray()).has("throttle_cut")
		flight.session.set_controller_cut(held)
	# Edge observers consume presses only after ordinary holds have seen the release.
	if restart_handled or rates_handled:
		get_viewport().set_input_as_handled()
		return
	for action: String in actions:
		if previous.has(action): continue
		if _controller_action_require_off.has("%d:%s" % [id, action]): continue
		# A held menu source cannot become a flight command, including signed axes.
		if (event is InputEventJoypadButton or event is InputEventJoypadMotion) and not previous.is_empty(): continue
		if menu_context and _radio_menu_input != null and event.device == int(_radio_menu_identity.get("id", -1)) \
				and action in ["back", "pause"]: continue
		if in_menu:
			if action in ["back", "pause"] and (_focused_editor_consumes_key(event) or _controller_capture_owns(event)): continue
			if _vr_pilot == null and action == "calibrate" and (screens.is_top("home") or screens.is_top("pause")):
				open_controls()
				get_viewport().set_input_as_handled()
				return
			if action not in ["back", "pause"]: continue
			var focused := get_viewport().gui_get_focus_owner()
			var popup := _radio_menu_popup()
			if popup != null:
				if popup.has_meta("landscape_import_popup"): popup.close_requested.emit()
				else: popup.hide()
			elif focused is OptionButton and focused.get_popup().visible:
				focused.get_popup().hide()
			else:
				var surface: Control = ScreenStack._surface(screens.top())
				if surface != null: surface.close_requested.emit()
			get_viewport().set_input_as_handled()
			return
		elif flight != null and flight.controller_action(action):
			get_viewport().set_input_as_handled()
			if calibrating and flight.session.calibration == null: open_pause.call_deferred()
			return


## Editable text keeps its editing keys, including user-remapped Back keys and
## modifiers. Escape remains the deliberate way to leave the current screen.
func _focused_editor_consumes_key(event: InputEvent) -> bool:
	if not event is InputEventKey:
		return false
	var focused := get_viewport().gui_get_focus_owner()
	if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE:
		return focused is LineEdit and focused.editable and focused.is_editing()
	return (focused is LineEdit and focused.editable) or (focused is TextEdit and focused.editable)


func _controller_capture_owns(event: InputEvent) -> bool:
	if screens.top() != null and screens.top().has_method("owns_controller_event") \
			and screens.top().owns_controller_event(event): return true
	if not screens.is_top("controls"):
		return false
	var setup: Node = screens.top()
	if not setup.has_method("_is_capture_active") or not setup._is_capture_active():
		return false
	return event is InputEventKey or ((event is InputEventJoypadButton or event is InputEventJoypadMotion) \
		and event.device == int(setup.get("_capturing_device_id")))


## Observe rate controls even while another device owns menus. Held buttons/axes must
## return OFF before selecting a new rate after closing a menu or calibration.
func _route_controller_rates(event: InputEvent) -> bool:
	var id: int = controllers.registry.selected_device_id("flight")
	if id < 0: return false
	var binding: Dictionary = _controller_bindings(id, true).get("rates_toggle", {"type": "unbound"})
	var transition := _controller_edge_transition(event, "rates_toggle", id, binding)
	var previous: PackedStringArray = transition.previous
	var actions: PackedStringArray = transition.actions
	if actions.is_empty() or flight == null or flight.session == null: return false
	if _exit_request_active or screens.top() != null or flight.session.calibration != null: return false
	if flight.has_method("accident_menu_active") and flight.accident_menu_active(): return false
	if previous.is_empty(): flight.controller_action("rates_toggle")
	return true


## Restart belongs to the flight device even when a separate pad navigates the crash report.
## Observe its edge in menus too: holding a switch while closing setup cannot queue a reset.
func _route_controller_restart(event: InputEvent) -> bool:
	var id: int = controllers.registry.selected_device_id("flight")
	if id < 0: return false
	var binding: Dictionary = _controller_bindings(id, true).get("restart_flight", {"type": "unbound"})
	var transition := _controller_edge_transition(event, "restart_flight", id, binding)
	var previous: PackedStringArray = transition.previous
	var actions: PackedStringArray = transition.actions
	if actions.is_empty() or flight == null or flight.session == null: return false
	if _exit_request_active or screens.top() != null or flight.session.calibration != null: return false
	if previous.is_empty():
		_request_flight_restart()
	return true


func open_natural_random(from: Control = null) -> void:
	if _home_preparation_route_pending or _home_preparation_quit_pending:
		return
	if _home_scene_preparation_busy() or (is_instance_valid(_home_flight_preparation) and not _home_flight_preparation.is_drained()):
		_home_preparation_route_pending = true
		await shutdown_home_flight_preparation()
		_home_preparation_route_pending = false
		_home_prefetch_suspended = false
		if not is_inside_tree() or _loading_active or _home_preparation_quit_pending:
			return
	if not screens.is_top("home") or flight != null:
		return
	if not home.is_club_field():
		return # UI-34d (UI-30 AS-6): the briefing draws its own airplane; only the field limits it
	var briefing: CanvasLayer = NaturalRandomScreen.new()
	briefing.fly_requested.connect(start_flight)
	briefing.reroll_requested.connect(_draw_random_scenario)
	briefing.repeat_requested.connect(_repeat_random_scenario)
	briefing.cancelled.connect(close_natural_random)
	briefing.set_repeat_available(not last_random_scenario.is_empty())
	screens.push("natural_random", briefing, from if from != null else home.natural_random_button)
	_draw_random_scenario()


func close_natural_random() -> void:
	if screens.is_top("natural_random"):
		screens.pop()
		if home_scene != null and home != null:
			home_scene.request_aircraft(home.selected_id(), home.livery_id) # UI-34c: Home shows its own selection again


func _draw_random_scenario() -> void:
	if not screens.is_top("natural_random"):
		return
	natural_random_screen.set_busy(true)
	var seed_value: int = int(random_seed_source.call()) if random_seed_source.is_valid() else _random_seed_rng.randi()
	var generated: Dictionary = NaturalRandom.generate(seed_value, field_path)
	if not generated.ok:
		natural_random_screen.show_error(tr("Could not prepare random flight: %s") % "; ".join(generated.errors))
		return
	_prepare_random_briefing(generated.scenario)


func _repeat_random_scenario() -> void:
	if screens.is_top("natural_random") and not last_random_scenario.is_empty():
		_prepare_random_briefing(last_random_scenario.duplicate(true))


## Numerical preparation only: no world build, input device, simulation tick or preference write.
func _prepare_random_briefing(scenario: Dictionary) -> void:
	natural_random_screen.set_busy(true)
	natural_random_screen.set_scenario(scenario)
	# UI-34c (UI-30 AS-11): the backdrop shows the airplane the briefing describes, never Home's selection.
	if home_scene != null:
		home_scene.request_aircraft(str(scenario.get("aircraft_id", "")), _home_paint_for(str(scenario.get("aircraft_id", ""))))
	var sources: Dictionary = ScenarioConfig.validate_sources(scenario, field_path)
	if not sources.ok:
		natural_random_screen.show_error(tr("Could not prepare random flight: %s") % "; ".join(sources.errors))
		return
	var loaded: Dictionary = FieldLoader.load_from(field_path)
	if not loaded.ok:
		natural_random_screen.show_error(tr("Could not prepare random flight: %s") % "; ".join(loaded.errors))
		return
	var candidate: Node = FlightSession.new()
	candidate.input_enabled = false
	candidate.physics_enabled = false
	candidate.start_choice = scenario.start_choice
	candidate.trim_throttle = FlightStarts.CRUISE_TRIM_THROTTLE # D6e-R4: qualify the trim the flight will use
	var default_battery_mode: String = Catalog.default_battery_mode(str(scenario.aircraft_id))
	var aircraft_data_path: String = Catalog.data_for(str(scenario.aircraft_id), default_battery_mode)
	var error: String = ""
	if aircraft_data_path.is_empty():
		error = "No default aircraft data is available for this random flight."
	elif not candidate.setup_weather(scenario.weather_config):
		error = candidate.weather_error
	else:
		candidate.setup(aircraft_data_path, scenario.aircraft_id)
		candidate.hold("preparation")
		if not candidate.set_field(loaded.field):
			error = candidate.surface_error
		else:
			candidate.reset()
			if not candidate.is_flyable():
				error = candidate.start_error if not candidate.start_error.is_empty() else candidate.pause_reason
	candidate.free()
	if not error.is_empty():
		natural_random_screen.show_error(tr("Could not prepare random flight: %s") % error)
		return
	natural_random_screen.set_busy(false)


func _on_scenario_changed(scenario: Dictionary) -> void:
	if not scenario.is_empty():
		last_random_scenario = scenario.duplicate(true)
	# Existing flight records retain their admission snapshot; a later restart
	# cannot inherit a scenario whose accepted conditions have since changed.
	if statistics_service != null and statistics_service.has_method("invalidate_launch_context"):
		statistics_service.call("invalidate_launch_context", true)


func _on_overlay_settings_changed(settings: Dictionary) -> void:
	preferences.hud = settings.duplicate(true)
	_save_preferences_after_flying()


func _hint_input_kind() -> String:
	if is_instance_valid(flight):
		return ("gamepad" if flight.session.radio.is_gamepad() else "radio") if flight.session.radio.connected else "keyboard"
	var id := int(controllers.registry.selected_device_id("flight")) if controllers != null else -1
	if id < 0:
		return "keyboard"
	return "gamepad" if _controller_profile(id).get("kind", "") == "gamepad" else "radio"


func _refresh_first_flight_hint() -> void:
	if not has_home or not is_instance_valid(flight) or not is_instance_valid(flight.session) or not _workshop_screens.is_empty():
		return
	var family := "rotorcraft" if Catalog.is_rotorcraft(str(flight.aircraft_id)) else "airplane"
	var source := _hint_input_kind()
	var key := family + "/" + source
	var seen: Dictionary = preferences.get("first_flight_hints", {})
	var previous: Node = flight.get_node_or_null("FirstFlightHint")
	if previous != null:
		flight.remove_child(previous)
		previous.queue_free()
	if android_preview and source == "keyboard" and flight.has_node("TouchFlight"):
		return
	if bool(seen.get(key, seen.is_empty() and source == "keyboard" and preferences.get("first_flight_hint_seen", false))):
		return
	var hint: CanvasLayer = FirstFlightHint.new(flight.session, family, source)
	hint.done.connect(_on_first_flight_hint_done.bind(key))
	flight.add_child(hint)


func _on_first_flight_hint_done(key: String) -> void:
	preferences.first_flight_hints[key] = true
	if key.ends_with("/keyboard"):
		preferences.first_flight_hint_seen = true
	_save_preferences_after_flying()


func _show_hint_again(family: String) -> void:
	preferences.first_flight_hints[family + "/" + _hint_input_kind()] = false
	_preferences_save_pending = true
	_flush_preferences()
	_refresh_first_flight_hint()


## The verified settings write (lock, read back, backup, rename) runs on Pause or departure, never on a flying frame.
## Every other save of `preferences` carries the change too. A failed save only means the old choice returns next flight.
func _save_preferences_after_flying() -> void:
	_preferences_save_pending = true
	if not is_instance_valid(flight) or pause_menu != null:
		_flush_preferences()


func _flush_preferences() -> void:
	if not _preferences_save_pending:
		return
	_preferences_save_pending = false
	Preferences.save_to(preferences_path, preferences)


## UI-16: one update check per launch, only on the interactive route, only in exported builds (a development run
## checks when OPENRC_UPDATE_URL names a source) and only while the preference allows it. Home never waits for it.
## One checker serves the whole session: a Home rebuilt after a flight reuses it and its announced release.
func _start_update_check() -> void:
	if android_preview or OS.has_feature(BuildInfo.VR_VARIANT):
		return # The private setup menu has no release or telemetry channel.
	_start_telemetry() # TELEM-02: the same once-per-session "Home exists" moment; independent of the update choice
	if home == null or is_instance_valid(update_checker) or not bool(preferences.get("check_updates", true)):
		return # no Home (field errors), already running, or the player said no
	var url := _update_source_url()
	if url != "":
		_create_update_checker(url, true)


## TELEM-02: product telemetry exists only on the ordinary interactive route of an approved release export (or a
## debug qualification run against a loopback receiver). Everywhere else there is no service, consent-file read,
## hardware probe or request. One service serves the whole session, like the update checker.
func _start_telemetry() -> void:
	if home == null or is_instance_valid(telemetry):
		return
	var release: Dictionary = telemetry_release if not telemetry_release.is_empty() else TelemetryRelease.current()
	var qualification := release.get("qualification") is bool and bool(release.get("qualification"))
	var environment := {}
	for key: String in TelemetryPolicy.TECHNICAL_ENVIRONMENT:
		environment[key] = OS.get_environment(key)
	# A qualification run starts from the source tree, whose engine arguments (--path) are expected.
	var interactive: bool = telemetry_route_override if telemetry_route_override is bool else \
		TelemetryPolicy.interactive_route(has_home, user_args,
			PackedStringArray() if qualification else OS.get_cmdline_args(), DisplayServer.get_name(),
			preferences_path == Preferences.DEFAULT_PATH or qualification, environment)
	if not (release.get("ok") is bool and bool(release.get("ok"))) or not interactive:
		return
	telemetry = TelemetryService.new()
	telemetry.release = release
	telemetry.interactive = true
	telemetry.consent_path = telemetry_consent_path
	telemetry.locale = TranslationServer.get_locale()
	telemetry.context_provider = _telemetry_context
	telemetry.backend_provider = _telemetry_backend
	add_child(telemetry)
	telemetry.state_changed.connect(_on_telemetry_state_changed)
	if statistics_service != null and statistics_service.has_signal("flight_events_accepted"):
		statistics_service.flight_events_accepted.connect(telemetry.note_flight_events)
	_on_telemetry_state_changed()


## The first-launch choice appears once per session over a ready Home: AppRoot only processes after the branded
## intro has faded and every held skip input was released, so neither can answer it.
func _tick_telemetry_prompt() -> void:
	if _telemetry_prompted or not is_instance_valid(telemetry) or telemetry.state != TelemetryPolicy.ASK:
		return
	if home_build_pending or _loading_active or not screens.is_top("home"):
		return
	_telemetry_prompted = true
	open_telemetry_consent()


func open_telemetry_consent() -> void:
	if not is_instance_valid(telemetry) or not screens.is_top("home"):
		return
	var screen := TelemetryScreen.new("consent", telemetry.release)
	screen.chosen.connect(func(enabled: bool) -> void:
		if screens.is_top("telemetry_consent") and screens.get_screen("telemetry_consent") == screen:
			screens.pop()
		set_telemetry_choice(enabled))
	screen.info_requested.connect(func(kind: String) -> void: open_telemetry_info(kind, screen.decline_button))
	if not screens.push("telemetry_consent", screen, home):
		screen.free() # nothing collects until a later launch asks again


## Settings switch and first-launch answer. Enable is the only path that grants.
func set_telemetry_choice(enabled: bool) -> void:
	if not is_instance_valid(telemetry):
		_push_telemetry_state()
		return
	if enabled:
		telemetry.enable()
	else:
		telemetry.disable()
	_push_telemetry_state()


func open_telemetry_info(kind: String, from: Control = null) -> void:
	var release: Dictionary = telemetry.release if is_instance_valid(telemetry) else {}
	var preview: String = telemetry.preview_text() if is_instance_valid(telemetry) else ""
	var screen := TelemetryScreen.new(kind, release, preview)
	screen.closed.connect(func() -> void:
		if screens.is_top("telemetry_info") and screens.get_screen("telemetry_info") == screen:
			screens.pop())
	if not screens.push("telemetry_info", screen, from):
		screen.free() # rejected (one already open): the caller keeps nothing


## What Settings shows: {state, reason, save_error, sent}.
func _telemetry_settings_state() -> Dictionary:
	if not is_instance_valid(telemetry):
		return {"state": TelemetryPolicy.UNAVAILABLE, "reason": "build", "save_error": OK, "sent": 0}
	var status: Dictionary = telemetry.status()
	return {"state": status.state, "reason": status.reason, "save_error": status.save_error, "sent": status.sent}


func _push_telemetry_state() -> void:
	var active_settings: Node = screens.get_screen("settings") if screens != null else null
	if active_settings != null and active_settings.has_method("set_telemetry_state"):
		active_settings.set_telemetry_state(_telemetry_settings_state())


func _on_telemetry_state_changed() -> void:
	_push_telemetry_state()
	_refresh_telemetry_home_note()
	var info := screens.get_screen("telemetry_info") as TelemetryScreen if screens != null else null
	if is_instance_valid(info) and info.mode == "preview":
		info.set_pending_data(telemetry.preview_text() if _telemetry_is_on() else "")
	if not _telemetry_is_on():
		_telemetry_graphics_values.clear()
		_telemetry_graphics_profile = "unknown"
		_telemetry_graphics_revision = 0
		_telemetry_automatic = false
		_telemetry_activity_revision = 0
		_bind_telemetry_reset(null, &"")
		return
	if not _telemetry_renderer_noted:
		_telemetry_renderer_noted = true # a session fact: checked once, counted once, when collection is on
		if _telemetry_renderer_unavailable():
			telemetry.note_error("renderer_unavailable")


## TELEM-04 error categories, counted only while telemetry is on (the service ignores them otherwise).
func _note_telemetry_error(category: String) -> void:
	if is_instance_valid(telemetry):
		telemetry.note_error(category)


## This session draws with Compatibility because RendererGuard recorded that this build's RenderingDevice renderer
## failed (it restarted into the fallback); not a player's own renderer choice.
func _telemetry_renderer_unavailable() -> bool:
	if renderer_guard_path.is_empty() or RenderingServer.get_current_rendering_method() != RendererGuard.FALLBACK_METHOD:
		return false
	# Only the guard's own restart carries this argument; a later deliberate Compatibility session does not count.
	var arguments := OS.get_cmdline_args()
	var index := arguments.find("--rendering-method")
	if index < 0 or index + 1 >= arguments.size() or arguments[index + 1] != RendererGuard.FALLBACK_METHOD:
		return false
	var failed: Variant = RendererGuard.load_state(renderer_guard_path).get("failed", {})
	return failed is Dictionary and str(failed.get("build", "")) == RendererGuard.build_identity()


func _telemetry_is_on() -> bool:
	return is_instance_valid(telemetry) and telemetry.state == TelemetryPolicy.ON


## Settings can preview and revert a configuration before it is saved. Capture the applied values here.
func _remember_telemetry_graphics(config: Dictionary, calibration_changed := false) -> void:
	if not _telemetry_is_on():
		return
	var values := {"lens": LensSettings.validate(config), "camera": DisplayPreferences.CameraSettings.normalized(config)}
	for key: String in DisplayPreferences.graphics_default_keys():
		values[key] = config.get(key)
	var profile := DisplayPreferences.graphics_profile(config)
	if calibration_changed or values != _telemetry_graphics_values or profile != _telemetry_graphics_profile:
		_telemetry_graphics_values = values
		_telemetry_graphics_profile = profile
		_telemetry_automatic = profile == "current_default" and values.get("scene_detail") == SceneDetail.AUTO \
			and RendererPreference.load_state().mode == "auto"
		_telemetry_graphics_revision += 1


func _bind_telemetry_reset(source: Object, reset_signal: StringName) -> void:
	var previous: Object = _telemetry_reset_source.get_ref() if _telemetry_reset_source != null else null
	if previous == source:
		return
	if is_instance_valid(previous):
		previous.disconnect(_telemetry_reset_signal, _note_telemetry_reset)
	_telemetry_reset_source = null
	if is_instance_valid(source) and source.has_signal(reset_signal):
		source.connect(reset_signal, _note_telemetry_reset)
		_telemetry_reset_source = weakref(source)
		_telemetry_reset_signal = reset_signal


func _note_telemetry_reset() -> void:
	# The next observation closes the old window outside the vehicle's reset publication.
	_telemetry_activity_revision += 1


## Home states the effective telemetry choice on its note line only while that line is free or still shows the
## previous telemetry status; it never replaces another notice (a launch failure, a save or browser error). State
## changes call this; sealing and sending do not change the text, so the line is left alone.
func _refresh_telemetry_home_note() -> void:
	if home == null or _settings_note != "":
		return
	var note := _telemetry_note()
	var current: String = home.note_label.text
	if current == note:
		_telemetry_home_note = note
		return
	if current != "" and current != _telemetry_home_note:
		return
	_telemetry_home_note = note
	home.set_note(note)


## Every eligible launch states the effective telemetry choice on Home (unavailable builds say nothing).
func _telemetry_note() -> String:
	if not is_instance_valid(telemetry):
		return ""
	match str(telemetry.state):
		TelemetryPolicy.ON:
			return tr("Telemetry is on · Settings → Interface")
		TelemetryPolicy.OFF:
			return tr("Telemetry is off · Settings → Interface")
	return ""


## Query only when opening a summary. Keep refusal text and session objects out of the observation.
func _telemetry_backend(activity_id: int) -> String:
	if not _telemetry_is_on() or _loading_active:
		return "unknown"
	var activity: Node = flight if is_instance_valid(flight) else ground_vehicle
	if not is_instance_valid(activity) or not &"session" in activity:
		return "unknown"
	var session: Variant = activity.get("session")
	if not session is Object or not is_instance_valid(session) or session.get_instance_id() != activity_id:
		return "unknown"
	return NativeFallback.classify(session.call("stage_backend_status")) \
		if session.has_method("stage_backend_status") else "not_applicable"


## TELEM-04: what the telemetry service may observe this frame, from state AppRoot already owns. Never inputs,
## forces or replay data. Loading, menus over an activity, a paused tree and an unfocused or minimized window are
## not eligible (the service closes its open window and re-primes its clock).
func _telemetry_context() -> Dictionary:
	if not _telemetry_is_on():
		return {}
	if _telemetry_graphics_values.is_empty():
		# Admission can happen inside Settings while a preview is applied but not yet saved.
		var settings := screens.get_screen("settings")
		var config: Dictionary = settings.presentation_snapshot() if is_instance_valid(settings) else display_preferences.config
		_remember_telemetry_graphics(config)
	var mode := "other"
	var vehicle := ""
	var custom := false
	var simulated := -1.0
	var simulation_paused := false
	var fixed_wing := false
	var runway_start := false
	var airborne_seconds := -1.0
	var activity_id := 0
	var activity: Node = flight if is_instance_valid(flight) else ground_vehicle if is_instance_valid(ground_vehicle) else null
	# A vehicle activity begins once its session runs: not while it loads behind the loading screen, when neither its
	# simulated clock nor the statistics classifier exists yet (the summary would be incomplete and unclassified).
	var session: Variant = activity.get("session") if activity != null and not _loading_active and &"session" in activity else null
	if not (session is Object and is_instance_valid(session)):
		activity = null
	if activity != null:
		var trial: Variant = activity.get("workshop_trial") if &"workshop_trial" in activity else {}
		custom = not _workshop_screens.is_empty() or (trial is Dictionary and not trial.is_empty())
		mode = "workshop" if not _workshop_screens.is_empty() else "flight"
		if activity == flight:
			vehicle = str(flight.get("aircraft_id")) if &"aircraft_id" in flight else ""
		elif &"vehicle_id" in activity:
			vehicle = str(activity.get("vehicle_id"))
		elif str(activity.get_script().resource_path if activity.get_script() != null else "").contains("/airship/"):
			vehicle = "rc-blimp-5m"
		activity_id = session.get_instance_id()
		if activity.has_signal(&"activity_reset"):
			_bind_telemetry_reset(activity, &"activity_reset")
		else:
			_bind_telemetry_reset(session, &"resetting")
		var sim: Variant = session.get("sim")
		# Manually stepped ground, multirotor and airship sessions own their pause flag.
		# Fixed-wing and helicopter sessions let the kernel own it.
		var paused: Variant = session.get("paused")
		if not paused is bool and sim is Object and is_instance_valid(sim):
			paused = sim.get("paused")
		simulation_paused = not paused is bool or bool(paused)
		if session.has_method("time_s"):
			simulated = float(session.call("time_s"))
		elif sim is Object and is_instance_valid(sim) and sim.has_method("time"):
			simulated = float(sim.call("time"))
		fixed_wing = activity == flight and statistics_service != null and statistics_service.has_method("observing") \
			and statistics_service.observing(session)
		if fixed_wing and statistics_service.has_method("observed_airborne_seconds"):
			runway_start = session.get("start_choice") == FlightStarts.RUNWAY
			airborne_seconds = statistics_service.observed_airborne_seconds(session)
	elif not _workshop_screens.is_empty():
		mode = "workshop" # editing in the Workshop: measured, but not a vehicle activity
	elif home != null or home_build_pending:
		mode = "home"
	if activity == null and not _loading_active:
		_bind_telemetry_reset(null, &"")
	var window := get_window()
	# Reuse one OS read for eligibility and the window boundary.
	var window_mode := DisplayServer.window_get_mode(window.get_window_id())
	var minimized := bool(window_minimized_probe.call()) if window_minimized_probe.is_valid() \
		else window_mode == DisplayServer.WINDOW_MODE_MINIMIZED
	var menu_over_activity := activity != null and screens.top() != null
	var eligible: bool = not _loading_active and not home_build_pending and not screens.is_top("loading") \
		and not get_tree().paused and not simulation_paused and not menu_over_activity \
		and not minimized and bool(window_focus_probe.call())
	var input_class := "unknown"
	if activity != null and activity.has_method("telemetry_input_class"):
		input_class = activity.call("telemetry_input_class")
	elif controllers != null and controllers.get("registry") != null:
		var flight_device: int = controllers.registry.selected_device_id("flight")
		if flight_device < 0:
			input_class = "keyboard"
		else:
			var kind := str(controllers.registry.device_for_id(flight_device).get("kind", ""))
			input_class = "rc" if kind == "radio" else "gamepad" if kind == "gamepad" else "other"
	return {"mode": mode, "activity": activity != null, "vehicle": vehicle, "custom": custom, "eligible": eligible,
		"simulated_seconds": simulated,
		"fixed_wing_accepted": fixed_wing, "window_size": window.size,
		"window_mode": window_mode, "screen": window.current_screen, "viewport_size": Reconstruction.viewport_output_size(window),
		"scaling_mode": window.scaling_3d_mode, "msaa": window.msaa_3d, "scene_detail": window.get_meta(SceneDetail.APPLIED_LEVEL, "unknown"),
		"scale_3d": window.scaling_3d_scale, "dynamic_scale": int(_telemetry_graphics_values.get("dynamic_resolution_fps", 0)) > 0,
		"shadows": _telemetry_graphics_values.get("shadow_quality", "unknown"),
		"graphics_selection": "automatic" if _telemetry_automatic else "manual",
		"runway_start": runway_start, "airborne_seconds": airborne_seconds,
		"vsync": DisplayServer.window_get_vsync_mode(window.get_window_id()), "max_fps": Engine.max_fps,
		"input_class": input_class, "graphics_profile": _telemetry_graphics_profile,
		"graphics_revision": _telemetry_graphics_revision, "activity_id": activity_id,
		"activity_revision": _telemetry_activity_revision}


## The releases source this run may ask, or "" (a development run without OPENRC_UPDATE_URL, or not http(s)).
func _update_source_url() -> String:
	if android_preview or OS.has_feature(BuildInfo.VR_VARIANT):
		return ""
	var url := update_check_url
	if url == "":
		url = OS.get_environment("OPENRC_UPDATE_URL")
		if url == "" and BuildInfo.current().source == "export":
			url = UpdateCheck.RELEASES_URL
	if url != "" and not (url.begins_with("https://") or url.begins_with("http://")):
		print("update check: ignoring a source that is not http(s): ", url)
		return ""
	return url


func _create_update_checker(url: String, automatic: bool) -> void:
	update_checker = UpdateChecker.new()
	update_checker.url = url
	update_checker.state_path = update_state_path
	update_checker.running_version = update_running_version
	update_checker.channel = str(preferences.get("update_channel", ""))
	update_checker.automatic = automatic
	update_checker.update_available.connect(_on_update_available)
	update_checker.update_metadata_changed.connect(_on_update_available)
	update_checker.update_withdrawn.connect(_on_update_withdrawn)
	update_checker.check_started.connect(_push_update_state)
	update_checker.check_finished.connect(func(_status: String) -> void: _push_update_state())
	add_child(update_checker)


## DT-UPD-04a: Settings' automatic-check and channel choices, saved at once like the language. Turning checks on
## starts the session's checker when Home is up; a channel change asks for that channel's releases.
func set_update_preferences(check_automatically: bool, channel: String) -> void:
	preferences.check_updates = check_automatically
	preferences.update_channel = channel if channel in UpdateCheck.CHANNELS else ""
	_update_save_error = Preferences.save_to(preferences_path, preferences)
	if is_instance_valid(update_checker):
		update_checker.set_channel(preferences.update_channel)
		update_checker.set_automatic(check_automatically)
	elif check_automatically:
		_start_update_check()
	_push_update_state()


## Check now from Settings: creates the session's checker if automatic checks are off, then asks unless a request
## is running or the cooldown has not passed (Settings says so).
func check_updates_now() -> void:
	var url := _update_source_url()
	if url == "":
		_push_update_state()
		return
	if not is_instance_valid(update_checker):
		# Automatic only when the preference says so (its start-up check is then this one: check_now waits).
		_create_update_checker(url, bool(preferences.get("check_updates", true)))
	var started: bool = update_checker.check_now()
	_push_update_state(not started and not update_checker.is_checking())


## What Settings shows about updates: the two preferences, the status (UpdateCheck.status() kinds, plus
## "unavailable" in a development run) and whether Check now was just refused by the cooldown.
func _update_settings_state(cooldown := false) -> Dictionary:
	var channel := str(preferences.get("update_channel", ""))
	var status := {}
	if is_instance_valid(update_checker):
		status = update_checker.status()
	elif _update_source_url() != "":
		var running := update_running_version if update_running_version != "" else str(BuildInfo.current().parsed.semver)
		var effective := UpdateCheck.effective_channel(channel, UpdateCheck.parse_version(running))
		status = UpdateCheck.status(running, UpdateCheck.state_for(UpdateCheck.load_state(update_state_path), running, effective), channel)
	else:
		status = { kind = "unavailable", channel = UpdateCheck.effective_channel(channel, {}) }
	return {
		check_automatically = bool(preferences.get("check_updates", true)),
		channel = channel,
		status = status,
		cooldown = cooldown,
		save_error = _update_save_error,
	}


func _push_update_state(cooldown := false) -> void:
	var active_settings: Node = screens.get_screen("settings") if screens != null else null
	if active_settings != null and active_settings.has_method("set_update_state"):
		active_settings.set_update_state(_update_settings_state(cooldown))


func _on_update_available(info: Dictionary) -> void:
	if str(info.get("tag", "")) == _update_later_tag:
		return # put off with Later in this session
	_update_info = info
	if home != null:
		home.show_update(info)


func _on_update_hidden(tag: String) -> void:
	_update_info = {}
	if update_checker != null:
		update_checker.hide(tag)


## Later: the card goes away for this session; the rebuilt Home after a flight does not bring it back.
func _on_update_later(tag: String) -> void:
	_update_info = {}
	_update_later_tag = tag


## A fresh answer says nothing newer is published: the card from the cache goes away.
func _on_update_withdrawn() -> void:
	_update_info = {}
	if home != null:
		home.hide_update()


## Download: the release page in the browser. The player is told when the OS could not open one.
func _on_update_download(url: String) -> void:
	var err: Variant = open_url.call(url)
	if err is int and err != OK and home != null:
		home.set_note(tr("Could not open the browser (error %d).") % err)


func _android_first_tick(tick: int) -> void:
	print("ANDROID_FLIGHT ", JSON.stringify({commit = BuildInfo.current().commit, tick = tick,
		aircraft = flight.aircraft_id, field = flight.landscape_id,
		renderer = RenderingServer.get_current_rendering_method(),
		driver = RenderingServer.get_current_rendering_driver_name(),
		backend = flight.session.stage_backend_identity().backend}))


## Window emits this signal after propagating the Back notification. Let each surface own cancellation.
func _android_back() -> void:
	if not is_inside_tree() or _quit_audio_pending or home_build_pending:
		return
	var popup := _radio_menu_popup()
	if popup is Popup:
		popup.hide()
		return
	if _dismiss_exit_modal() or _exit_request_active:
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit and focused.is_editing():
		focused.unedit()
		return
	if _loading_active:
		if is_instance_valid(_loading_screen):
			_loading_screen.surface.close_requested.emit()
	elif screens.is_top("pause"):
		pause_menu.back_without_resume()
	elif screens.is_top("home"):
		home.android_back()
	elif screens.top() != null:
		ScreenStack._surface(screens.top()).close_requested.emit()
	elif is_instance_valid(flight):
		open_pause()


func _android_show_pause(session: Node) -> void:
	if not is_inside_tree() or not is_instance_valid(session) or not is_instance_valid(flight) or flight.session != session:
		return
	open_pause()
	session.release("android_interruption") # Only Continue can resume the paused simulation.


func _notification(what: int) -> void:
	if android_preview and what == NOTIFICATION_APPLICATION_PAUSED:
		_flush_preferences()
		# Android can suspend without sending application focus loss first.
		what = NOTIFICATION_APPLICATION_FOCUS_OUT
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_cancel_home_drag()
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN] and _radio_menu_input != null:
		_radio_menu_releases.append_array(_radio_menu_input.reset_context(true))
		_radio_menu_ready_once = false
		_radio_menu_epoch += 1
	if _quit_audio_pending:
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# Defer mutations until this notification has finished propagating through the tree.
		if not _wm_close_pending:
			_wm_close_pending = true
			_handle_wm_close_deferred.call_deferred()
		return
	# Losing focus already pauses the simulation (simulation.gd); show the menu so continuing is one visible action.
	# Never during captures and traces (their sessions take no input).
	# Deferred: the notification is propagated through the whole tree, which refuses add_child() meanwhile.
	if _loading_active and what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_loading_focus_lost = true
		return
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_check_window_focus_out.call_deferred()
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and flight != null and flight.session != null and flight.session.input_enabled:
		_clear_controller_actions()
		flight.session.controller_focus_lost()
		if android_preview:
			var session: Node = flight.session
			if not session.holds.has("android_interruption") and pause_menu == null:
				session.hold("android_interruption")
				_android_show_pause.call_deferred(session)
			return
		open_pause.call_deferred()


## UI-31 (UI-30 PS-12): on X11 the window's focus loss arrives about 250 ms before the application's. Embedded
## dialogs also take focus from the root viewport, so only a real OS focus loss while flying opens Pause.
func _check_window_focus_out() -> void:
	if screens == null or screens.top() != null or _exit_request_active or _quit_audio_pending or window_focus_probe.call():
		return
	if flight != null and flight.session != null and flight.session.input_enabled:
		_clear_controller_actions()
		flight.session.controller_focus_lost()
		open_pause()


func _handle_wm_close_deferred() -> void:
	_wm_close_pending = false
	if not is_inside_tree():
		return
	quit_app()


## Freezes the flight under the pause menu. A running calibration is cancelled first (Esc already does that).
func open_pause() -> void:
	if _loading_active:
		return
	if flight == null or pause_menu != null or _quit_audio_pending:
		return
	_flush_preferences()
	_release_controller_holds()
	var session: Node = flight.session
	session.cancel_calibration()
	if _vr_pilot != null:
		_vr_pilot.open_pause()
		return
	var trial_pause := not _workshop_screens.is_empty()
	var pause_menu: CanvasLayer = PauseMenu.new(has_home, trial_pause)
	var helicopter_route: bool = Catalog.is_rotorcraft(str(flight.get("aircraft_id")))
	pause_menu.collective_control = helicopter_route
	pause_menu.continue_requested.connect(continue_flight)
	pause_menu.restart_requested.connect(restart_flight)
	pause_menu.change_aircraft_requested.connect(change_aircraft)
	pause_menu.change_aircraft_button.visible = has_home and not trial_pause
	pause_menu.set_identity(_flight_identity(trial_pause))
	pause_menu.set_trial_identity(flight.workshop_trial.get("display_context", {}) if trial_pause else {})
	pause_menu.workshop_requested.connect(open_workshop)
	pause_menu.workshop_button.visible = not helicopter_route and not trial_pause
	pause_menu.failure_settings_requested.connect(open_failures_settings)
	pause_menu.failure_settings_button.visible = has_home and not helicopter_route
	pause_menu.companions_requested.connect(open_companions_settings)
	pause_menu.companions_button.visible = _flight_companions_available and not trial_pause
	pause_menu.set_companion_config(_flight_companion_config())
	pause_menu.time_of_day_requested.connect(open_time_of_day)
	pause_menu.time_of_day_button.visible = not helicopter_route
	pause_menu.overlays_requested.connect(open_overlays)
	pause_menu.radio_appearance_requested.connect(func(from: Control) -> void: open_overlays(from, true))
	pause_menu.active_alerts_requested.connect(open_active_alerts)
	pause_menu.statistics_requested.connect(open_statistics)
	pause_menu.statistics_button.visible = statistics_service != null and not trial_pause \
		and session.has_signal("statistics_lifecycle")
	pause_menu.overlays_button.visible = flight.get("_overlays") != null
	pause_menu.radio_appearance_button.visible = pause_menu.overlays_button.visible
	pause_menu.set_flight_overlays(flight.get("_overlays")) # UI-40a: time, height and airspeed at the top
	pause_menu.active_alerts_button.visible = flight.get("_overlays") != null \
		and flight.get("_overlays").has_method("warning_snapshot")
	pause_menu.end_requested.connect(end_flight)
	pause_menu.quit_requested.connect(quit_app)
	pause_menu.help_requested.connect(open_help)
	pause_menu.controls_requested.connect(open_controls)
	pause_menu.settings_requested.connect(open_settings)
	pause_menu.settings_button.visible = has_home
	pause_menu.controls_button.visible = controllers != null
	if flight.get("landing_attempt") != null:
		pause_menu.landing_keyboard_reader = _keyboard_reader
		pause_menu.restart_button.text = tr("Retry same conditions")
		var free_flight: Button = pause_menu._button("Free flight", "QuietButton", "FreeFlight")
		pause_menu.essentials_container.add_child(free_flight)
		free_flight.pressed.connect(func() -> void:
			_begin_exit_request("end_flight", [_flight_recorder(flight)], _commit_end_flight.bind(FlightDestination.FREE_FLIGHT)))
	screens.push("pause", pause_menu)
	# UI-31 (UI-30 PS-4): Pause owns the frozen flight; a flight-side tool cannot keep a hold under it.
	if flight.has_method("cancel_smoke_assignment"):
		flight.cancel_smoke_assignment()
	var checked_failures: Dictionary = FailureConfig.validate(
		preferences.get("failure_config", FailureConfig.defaults())
	)
	var next_failure_config: Dictionary = checked_failures.config if checked_failures.get("ok", false) else FailureConfig.defaults()
	var failure_notifications_enabled := bool(flight.get("failure_notifications")) if _has_property(flight, "failure_notifications") else true
	pause_menu.show_for(session, next_failure_config, failure_notifications_enabled)
	_update_controller_button_prompts()
	flight.set_overlays_visible(false)


## Continue (or Esc): back to the flight. The session decides whether it flies again (never over a crash being
## shown, invalid data or a fault); keys still held from the menu stay masked until released.
## Help over whatever is showing (Home or the pause menu); closing it gives the focus back to `from`.
func open_help(from: Control = null) -> void:
	if not (screens.is_top("home") or screens.is_top("pause") or screens.is_top("settings")):
		return
	var id := _context_vehicle_id()
	var family := VehicleRoster.family(id)
	if family == VehicleRoster.AIRCRAFT:
		family = "rotorcraft" if Catalog.is_rotorcraft(id) else "airplane"
	var help: CanvasLayer = HelpScreen.new(from, family, _help_controls_text.bind(id))
	if controllers != null:
		controllers.flight_selection_changed.connect(help._refresh_controls_text)
	if family in ["rotorcraft", "airplane"]:
		help.show_hint_again.connect(_show_hint_again.bind(family))
	help.closed.connect(close_help)
	screens.push("help", help, from)


## The activity input owner describes its controls. At Home, resolve the selected device
## against a detached FPV adapter, without attaching it to the controller service or sampling input.
func _help_controls_text(vehicle_id: String) -> String:
	var id := int(controllers.registry.selected_device_id("flight")) if controllers != null else -1
	var device: Dictionary = controllers.registry.device_for_id(id) if id >= 0 else {}
	var profile: Dictionary = _controller_profile(id) if id >= 0 else {}
	match VehicleRoster.family(vehicle_id):
		VehicleRoster.FLOATPLANE:
			return tr("Space pauses or resumes. W/S adjust throttle, A/D steer, arrows roll and pitch. C changes camera, P moves the pilot, R restarts and Esc exits.")
		VehicleRoster.BOAT:
			return tr("Space arms or disarms. W accelerates, A/D steer. 1/2/3 switch cameras, R retrieves, T starts a time trial, P pauses and Esc exits.")
		VehicleRoster.GLIDER:
			return tr("Keyboard only. Use arrows for roll and pitch, A and D for rudder, Space to start or pause.")
		VehicleRoster.AIRSHIP:
			var toys := _controls_capabilities() if is_instance_valid(ground_vehicle) else {}
			return LateScripts.fetch("res://vehicles/airship/airship_hud.gd").controls_help(profile, device, toys)
		VehicleRoster.GROUND:
			var gamepad := device if device.get("kind", "") == "gamepad" and device.get("known") == true else {}
			var car := VehicleRoster.GroundCatalog.entry(vehicle_id)
			return LateScripts.fetch("res://vehicles/ground/ground_dashboard.gd").controls_help(
				bool(car.get("nitro", false)), gamepad)
		VehicleRoster.MULTIROTOR:
			var bindings: Dictionary
			if is_instance_valid(ground_vehicle):
				bindings = ground_vehicle.input.bindings()
			else:
				var adapter: RefCounted = LateScripts.fetch("res://input/multirotor_input.gd").new()
				if id >= 0 and device.get("connected", false):
					if profile.is_empty():
						device = device.duplicate()
						device.known = false
					adapter.connect_device(id, device, profile)
				bindings = adapter.bindings()
			return "\n".join(LateScripts.fetch("res://vehicles/multirotor/multirotor_hud.gd").controls_help_lines(bindings))
	if id < 0 or profile.is_empty():
		return ""
	if Catalog.is_rotorcraft(vehicle_id):
		var heli_caps := _controls_capabilities() if is_instance_valid(flight) else ControllerActions.HELICOPTER_CAPABILITIES
		return load(HELICOPTER_MAIN_SCRIPT).controller_help(profile, device, heli_caps)
	var glyphs := str(profile.get("presentation", {}).get("glyph_family", "auto"))
	var lines := PackedStringArray()
	var bindings := _controller_bindings(id, true)
	var capabilities := _controls_capabilities()
	for action: Dictionary in ControllerActions.ACTIONS:
		var binding: Dictionary = bindings.get(action.id, {})
		if action.context == "menu" or not ControllerActions.action_applies(action.id, capabilities) or binding.get("type", "unbound") == "unbound":
			continue
		lines.append("%s · %s" % [tr(action.label), ControllerPrompts.prompt(binding, glyphs, device, profile).text])
	return "\n".join(lines)


## One editor route for the whole catalog. Trial flights never replace the original selection.
func open_workshop(from: Control = null) -> void:
	if _home_preparation_route_pending or _home_preparation_quit_pending or _loading_active:
		return
	if _home_scene_preparation_busy() or (is_instance_valid(_home_flight_preparation) and not _home_flight_preparation.is_drained()):
		_home_preparation_route_pending = true
		await shutdown_home_flight_preparation()
		_home_preparation_route_pending = false
		_home_prefetch_suspended = false
		if not is_inside_tree():
			return
		if _loading_active or _home_preparation_quit_pending or not (screens.is_top("home") or screens.is_top("pause")):
			return
	if flight != null and Catalog.is_rotorcraft(str(flight.get("aircraft_id"))):
		return
	if not _workshop_screens.is_empty():
		_return_to_workshop()
		return
	if not (screens.is_top("home") or screens.is_top("pause")):
		return
	var editor: CanvasLayer = load("res://ui/workshop.gd").new()
	# Test/tool hosts use custom preference files and must not touch player recovery.
	editor.set("recovery_enabled", preferences_path == Preferences.DEFAULT_PATH)
	editor.set("toy_loads", toy_loads)
	editor.initial_aircraft_id = flight.aircraft_id if flight != null else home.aircraft_id
	if Catalog.is_rotorcraft(editor.initial_aircraft_id):
		editor.initial_aircraft_id = Catalog.DEFAULT_ID # UI-34d: Workshop builds airplanes; start from the default one
	editor.set("return_destination", "Pause" if screens.is_top("pause") else "Home")
	var weather: Dictionary = flight.weather_config if flight != null else preferences.get("weather_config", WeatherSettings.defaults())
	var lighting: Dictionary = flight.lighting_config if flight != null else preferences.get("lighting_config", TimeOfDay.defaults())
	var field_name := _flight_field_name(flight) if flight != null else str(Landscapes.entry(landscape_id).get("name", landscape_id))
	var light := TimeOfDay.format_time(int(lighting.local_seconds)) if lighting.get("mode") == "astronomical" \
		else tr(Conditions.HOME_LABELS.get(Conditions.session_preset, "Day"))
	editor.set("trial_conditions", tr("Trial field: %s") % field_name + "\n" + tr("Wind: %s") % WeatherSettings.summary(weather)
		+ "\n" + tr("Light: %s") % light
		+ "\n" + tr("Full fuel · normal control rates · current controller"))
	editor.set("initial_page", _last_workshop_page)
	editor.tree_exiting.connect(func() -> void: _last_workshop_page = str(editor.call("current_page")))
	editor.closed.connect(close_workshop)
	editor.trial_requested.connect(_start_workshop_trial)
	screens.push("workshop", editor, from)


func close_workshop() -> void:
	if screens.is_top("workshop"):
		screens.pop()


func _start_workshop_trial(payload: Dictionary) -> void:
	if not screens.is_top("workshop") or not _workshop_screens.is_empty():
		return
	var editor: Node = screens.top()
	if payload.has("creator_helicopter") or payload.has("creator_donor"):
		_start_creator_helicopter_trial(editor, payload)
		return
	# AC-CV: a ClearView airship flies its appearance on the stock RC blimp physics in the blimp activity.
	if payload.has("creator_airship"):
		var request: Variant = payload.creator_airship
		if not request is Dictionary or not FixedWingDonor.Setup.Installation.required(request.get("source")) \
				or FixedWingDonor.Setup.is_helicopter(request.get("source")) or typeof(request.get("name", "")) != TYPE_STRING:
			editor.set_note(tr(HeliDonor.UNAVAILABLE))
			_menu_feedback(&"reject")
			return
		_start_workshop_airship_trial(editor, {}, "airborne", {source = request.source, name = str(request.name)})
		return
	var chosen_start: Variant = payload.get("start_choice", "airborne")
	# AC-11: an Aircraft Creator request carries an accepted candidate instead of a catalog base. Without landing
	# gear its ground start is the hand launch, with gear (AC-21) the runway; the start check decides which is
	# available. Every other step below is the Workshop trial path.
	var creator_request: bool = CreatorTrial.is_request(payload)
	if typeof(chosen_start) != TYPE_STRING or chosen_start not in (["airborne", "hand_launch", "runway"] if creator_request else ["airborne", "runway"]):
		editor.set_note(tr("Choose an airborne or hand-launch trial start.") if creator_request else tr("Choose an airborne or runway trial start."))
		_menu_feedback(&"reject")
		return
	var trial: Dictionary = CreatorTrial.freeze(payload) if creator_request else load("res://workshop/trial.gd").freeze(payload)
	if not trial.get("ok", false):
		editor.set_note("; ".join(trial.get("errors", [])))
		_menu_feedback(&"reject")
		return
	# BL-19d: a frozen blimp variant flies in the airship activity, not in the fixed-wing flight scene.
	if trial.get("vehicle", "airplane") == "airship":
		_start_workshop_airship_trial(editor, trial, str(chosen_start))
		return
	var base_id: String = str(trial.identity.aircraft_id) if creator_request else str(payload.get("base_id", ""))
	if not creator_request and not Catalog.can_fly(base_id):
		editor.set_note(tr("The source aircraft is not available in this catalog."))
		_menu_feedback(&"reject")
		return
	# Assess and launch the context the running flight actually installed: a direct technical launch
	# resolves --landscape and wind inside Main only, so Root's own values can be stale (follow-up 02).
	var installed: Dictionary = _installed_flight_context()
	var trial_field_path: String = str(installed.get("field_path", field_path))
	var trial_landscape_id: String = str(installed.get("landscape_id", landscape_id))
	var selected_field: Dictionary = FieldLoader.load_from(trial_field_path)
	if not selected_field.get("ok", false):
		editor.set_note("; ".join(PackedStringArray(selected_field.get("errors", []))))
		_menu_feedback(&"reject")
		return
	var selected_weather: Dictionary = (installed.weather as Dictionary).duplicate(true) if installed.has("weather") \
		else preferences.get("weather_config", WeatherSettings.defaults()).duplicate(true)
	var qualified: Dictionary = CreatorTrial.check_start(trial, selected_field.field, selected_weather, chosen_start) if creator_request 		else LateScripts.fetch("res://workshop/start_qualification.gd").qualify(trial, selected_field.field, selected_weather, chosen_start)
	if not qualified.get("ok", false) or not qualified.get("available", false):
		editor.set_note(str(qualified.get("reason", "The selected trial start is unavailable.")))
		_menu_feedback(&"reject")
		return
	# Suspend, but retain the old world and recorder until the complete new flight passes startup.
	var previous: Node = flight
	var previous_sky_transport: Dictionary = Atmosphere.cloud_transport_checkpoint()
	var previous_world_context: Dictionary = World.presentation_context()
	if previous != null:
		if statistics_service != null:
			statistics_service.suspend_activity()
		_detach_tentatively(previous)
	if home_scene != null and home_scene.is_inside_tree():
		remove_child(home_scene)
		_workshop_home_detached = true
	var candidate: Node = load(FLIGHT_SCENE).instantiate()
	candidate.field_path = trial_field_path
	candidate.landscape_id = trial_landscape_id
	candidate.aircraft_id = base_id
	candidate.workshop_trial = trial.duplicate(true)
	if "toy_load" in candidate:
		candidate.toy_load = trial.get("toy_parachutes", {}).duplicate(true)
	candidate.start_choice = chosen_start
	candidate.trim_throttle = FlightStarts.CRUISE_TRIM_THROTTLE # D6e-R4: workshop flights launch with Home's trim
	candidate.interactive_start = true
	candidate.external_controller_selection = controllers != null
	candidate.weather_config = selected_weather.duplicate(true)
	candidate.lighting_config = preferences.get("lighting_config", TimeOfDay.defaults()).duplicate(true)
	candidate.sky_config = preferences.get("sky_config", SkyConfig.defaults()).duplicate(true)
	candidate.night_options = _night_options_from_preferences()
	candidate.remember_lighting_selection = has_home
	if previous != null:
		candidate.lighting_config = previous.lighting_config.duplicate(true)
		candidate.sky_config = previous.sky_config.duplicate(true)
		candidate.night_options = previous.night_options.duplicate(true)
		candidate.remember_lighting_selection = previous.remember_lighting_selection
	candidate.overlays_enabled = true
	candidate.overlay_settings = preferences.get("hud", Preferences.DEFAULTS.hud).duplicate(true)
	# Direct technical launches can open Workshop without the Home display-preference service.
	var camera_config: Dictionary = display_preferences.config if display_preferences != null else {}
	candidate.camera_preferences = DisplayPreferences.CameraSettings.normalized(camera_config)
	add_child(candidate)
	if candidate.startup_error.is_empty():
		candidate.startup_error = _finish_trial_flight_log(previous, editor)
	if not candidate.startup_error.is_empty():
		var reason: String = candidate.startup_error
		if candidate.recorder != null:
			candidate.recorder.detach()
		remove_child(candidate)
		candidate.queue_free()
		if previous != null:
			add_child(previous)
			if statistics_service != null:
				statistics_service.resume_activity()
			previous._camera.make_current()
			World.restore_presentation_context(previous_world_context)
			previous.restore_sky_presentation(previous_sky_transport)
		if _workshop_home_detached:
			add_child(home_scene)
			home_scene.camera.make_current()
			_workshop_home_detached = false
			_rebuild_home_scene()
		editor.set_note(tr("Could not start flight: %s") % tr(reason))
		_menu_feedback(&"reject")
		return
	_commit_detached(previous)
	_workshop_previous_flight = previous
	_workshop_previous_sky_transport = previous_sky_transport
	_workshop_previous_world_context = previous_world_context
	_workshop_previous_keyboard = _keyboard_reader
	while screens.top() != null:
		var node: Node = screens.top()
		var id: String = "workshop" if node == editor else ("home" if node == home else "pause")
		var surface: Control = ScreenStack._surface(node)
		var opener: Control = surface.return_focus if is_instance_valid(surface.return_focus) else null
		_workshop_screens.push_front({id = id, node = screens.pop(false, false), opener = opener})
	flight = candidate
	screens.set_session(flight.session)
	if controllers != null: controllers.attach_session(flight.session)
	_keyboard_reader = flight.session.read_raw
	flight.pause_requested.connect(open_pause)
	flight.restart_requested.connect(_request_flight_restart)
	flight.overlay_settings_changed.connect(_on_overlay_settings_changed)
	flight._note = tr("Experimental Workshop trial · Esc opens Pause · Return to Workshop is on Pause")
	_attach_calibration_card(flight)
	# UI-31 (UI-30 PS-3): attaching a selected controller pauses the session; launch it like a Home flight.
	_menu_feedback(&"accept")
	if controllers != null and controllers.registry.selected_device_id("flight") >= 0:
		_finish_controller_launch.call_deferred(flight.session)


## Import closeout: a ClearView helicopter's appearance test flies on the X-Cell .60 donor helicopter route.
## Same lifecycle as a fixed-wing trial: the retained flight and Home wait detached until the candidate starts,
## a startup refusal restores them, and Pause returns to the Workshop.
## Donor trials (import closeout packets 5-6): a stock catalog aircraft flies with its exact physics and an
## imported model's appearance. `creator_helicopter` uses the X-Cell .60 helicopter route; `creator_donor`
## {source, name, donor_id, placement} uses the fixed-wing Main with `donor_visual` (flying wings on the X8).
func _start_creator_helicopter_trial(editor: Node, payload: Dictionary) -> void:
	var heli := payload.has("creator_helicopter")
	var request: Variant = payload.get("creator_helicopter" if heli else "creator_donor")
	var chosen_start: Variant = payload.get("start_choice", "airborne")
	var donor_id: String = HeliDonor.DONOR_ID
	if not heli:
		donor_id = str(request.get("donor_id", "")) if request is Dictionary else ""
	var valid: bool = request is Dictionary and typeof(chosen_start) == TYPE_STRING 		and is_instance_of(request.get("source"), HeliDonor.InspectedSource) and typeof(request.get("name", "")) == TYPE_STRING
	if valid and heli:
		valid = HeliDonor.is_helicopter(request.get("source")) and chosen_start in ["airborne", "ground"]
	elif valid:
		# The trainer donor starts airborne only; the X8 also hand-launches.
		valid = donor_id in FixedWingDonor.DONORS and Catalog.can_fly(donor_id) \
			and request.get("placement") is Dictionary and request.get("appearance", {}) is Dictionary \
			and CreatorTrial.Paint.validate(request.get("appearance", {})).ok and (chosen_start == "airborne" \
				or (chosen_start == "hand_launch" and donor_id == FixedWingDonor.FLYING_WING_DONOR)) \
			and FixedWingDonor.Setup.Installation.required(request.get("source"))
	if not valid:
		editor.set_note(tr(HeliDonor.UNAVAILABLE))
		_menu_feedback(&"reject")
		return
	var installed: Dictionary = _installed_flight_context()
	var trial_field_path: String = str(installed.get("field_path", field_path))
	var trial_landscape_id: String = str(installed.get("landscape_id", landscape_id))
	var raw_weather: Variant = installed.get("weather", preferences.get("weather_config", WeatherSettings.defaults()))
	var selected_weather: Dictionary = weather_for_aircraft(donor_id, raw_weather)
	var admission: Dictionary = {ok = true}
	if heli:
		admission = load("res://sim/helicopter_flight_session.gd").validate_weather_selection(selected_weather)
	if not admission.get("ok", false):
		editor.set_note(tr("Could not start flight: %s") % tr(str(admission.get("error", ""))))
		_menu_feedback(&"reject")
		return
	var previous: Node = flight
	var previous_sky_transport: Dictionary = Atmosphere.cloud_transport_checkpoint()
	var previous_world_context: Dictionary = World.presentation_context()
	if previous != null:
		if statistics_service != null:
			statistics_service.suspend_activity()
		_detach_tentatively(previous)
	if home_scene != null and home_scene.is_inside_tree():
		remove_child(home_scene)
		_workshop_home_detached = true
	var candidate: Node = _create_flight(donor_id)
	var shown_name := str(request.get("name", ""))
	if candidate != null:
		candidate.aircraft_id = donor_id
		if heli:
			candidate.creator_visual = {source = request.source, name = shown_name}
			candidate.workshop_trial = {display_context = {state = "unsaved", name = shown_name}}
		else:
			candidate.donor_visual = {source = request.source, placement = (request.placement as Dictionary).duplicate(true),
				appearance = CreatorTrial.Paint.validate(request.get("appearance", {})).value}
		candidate.field_path = trial_field_path
		candidate.landscape_id = trial_landscape_id
		candidate.start_choice = chosen_start
		candidate.interactive_start = true
		candidate.external_controller_selection = controllers != null
		candidate.weather_config = selected_weather.duplicate(true)
		candidate.lighting_config = (previous.lighting_config if previous != null else preferences.get("lighting_config", TimeOfDay.defaults())).duplicate(true)
		candidate.night_options = (previous.night_options if previous != null else _night_options_from_preferences()).duplicate(true)
		candidate.overlays_enabled = true
		candidate.overlay_settings = preferences.get("hud", Preferences.DEFAULTS.hud).duplicate(true)
		var camera_config: Dictionary = display_preferences.config if display_preferences != null else {}
		candidate.camera_preferences = DisplayPreferences.CameraSettings.normalized(camera_config)
		# Direct technical launches keep their command line; the trial reads none of it.
		candidate.set_user_args(PackedStringArray())
		add_child(candidate)
	if candidate != null and candidate.startup_error.is_empty():
		candidate.startup_error = _finish_trial_flight_log(previous, editor)
	if candidate == null or not candidate.startup_error.is_empty():
		var reason: String = candidate.startup_error if candidate != null else "Flight scene could not be created."
		if candidate != null:
			if candidate.recorder != null:
				candidate.recorder.detach()
			remove_child(candidate)
			candidate.queue_free()
		if previous != null:
			add_child(previous)
			if statistics_service != null:
				statistics_service.resume_activity()
			previous._camera.make_current()
			World.restore_presentation_context(previous_world_context)
			previous.restore_sky_presentation(previous_sky_transport)
		if _workshop_home_detached:
			add_child(home_scene)
			home_scene.camera.make_current()
			_workshop_home_detached = false
			_rebuild_home_scene()
		editor.set_note(tr("Could not start flight: %s") % tr(reason))
		_menu_feedback(&"reject")
		return
	_commit_detached(previous)
	_workshop_previous_flight = previous
	_workshop_previous_sky_transport = previous_sky_transport
	_workshop_previous_world_context = previous_world_context
	_workshop_previous_keyboard = _keyboard_reader
	while screens.top() != null:
		var node: Node = screens.top()
		var id: String = "workshop" if node == editor else ("home" if node == home else "pause")
		var surface: Control = ScreenStack._surface(node)
		var opener: Control = surface.return_focus if is_instance_valid(surface.return_focus) else null
		_workshop_screens.push_front({id = id, node = screens.pop(false, false), opener = opener})
	flight = candidate
	screens.set_session(flight.session)
	if controllers != null: controllers.attach_session(flight.session)
	_keyboard_reader = flight.session.read_raw
	flight.pause_requested.connect(open_pause)
	flight.restart_requested.connect(_request_flight_restart)
	flight.overlay_settings_changed.connect(_on_overlay_settings_changed)
	flight._note = tr("Experimental Workshop trial · Esc opens Pause · Return to Workshop is on Pause")
	_attach_calibration_card(flight)
	_menu_feedback(&"accept")
	if controllers != null and controllers.registry.selected_device_id("flight") >= 0:
		_finish_controller_launch.call_deferred(flight.session)


## The field and weather the running flight actually installed, or {} without such a flight.
## Requested properties such as `weather_config` are not evidence of the installed conditions.
func _installed_flight_context() -> Dictionary:
	if flight == null or not is_instance_valid(flight) or not "field_path" in flight or not "landscape_id" in flight:
		return {}
	var context := {field_path = str(flight.field_path), landscape_id = str(flight.landscape_id)}
	var running: Variant = flight.get("session")
	if running is Node and is_instance_valid(running) and running.has_method("weather_configuration"):
		var weather: Variant = running.weather_configuration()
		if weather is Dictionary and not (weather as Dictionary).is_empty():
			context["weather"] = weather
	if not context.has("weather") and "weather_config" in flight:
		context["weather"] = (flight.weather_config as Dictionary).duplicate(true)
	return context


## Detach the running flight while a replacement starts. Its recordings stay open so a failed
## startup can re-add the same flight with the same live log (import closeout follow-up 02).
func _detach_tentatively(previous: Node) -> void:
	var tentative := previous.has_method("set_tentative_detach")
	if tentative:
		previous.set_tentative_detach(true)
	remove_child(previous)
	if tentative:
		previous.set_tentative_detach(false)


## Workshop holds the incumbent until its replacement is admitted. A failed
## close returns to the editor with the recoverable path before retiring it.
func _finish_trial_flight_log(previous: Node, editor: Node) -> String:
	if previous == null or not &"flight_log" in previous:
		return ""
	var log_file: Variant = previous.get("flight_log")
	if log_file == null or not log_file.created_file or log_file.stop("flight closed") == OK:
		return ""
	# A failed block write can stop recording before Test fly. Each recording owns its header.
	if editor.has_meta("incomplete_trial_log") and is_same(editor.get_meta("incomplete_trial_log"), log_file.header):
		return ""
	editor.set_meta("incomplete_trial_log", log_file.header)
	return tr("Flight log incomplete. The file remains at %s. Select Test fly again to continue.") % ProjectSettings.globalize_path(log_file.path)


## The replacement committed: finalize the detached flight's recordings exactly as a detach did before.
func _commit_detached(previous: Node) -> void:
	if previous != null and previous.has_method("close_recorders"):
		previous.close_recorders()


## BL-19d: the blimp trial occupies the exclusive activity slot while the Workshop, Home and any retained flight wait
## detached exactly as for a fixed-wing trial; its own menu offers Return to Workshop (home_requested).
func _start_workshop_airship_trial(editor: Node, trial: Dictionary, chosen_start: String, creator_visual: Dictionary = {}) -> void:
	var field_error := Landscapes.vehicle_activity_error(landscape_id)
	if not field_error.is_empty():
		editor.set_note(tr(field_error))
		_menu_feedback(&"reject")
		return
	if ground_vehicle != null:
		editor.set_note(tr("Close the running activity before starting a blimp trial."))
		_menu_feedback(&"reject")
		return
	var previous: Node = flight
	var previous_sky_transport: Dictionary = Atmosphere.cloud_transport_checkpoint()
	var previous_world_context: Dictionary = World.presentation_context()
	if previous != null:
		if statistics_service != null:
			statistics_service.suspend_activity()
		_detach_tentatively(previous)
	if home_scene != null and home_scene.is_inside_tree():
		remove_child(home_scene)
		_workshop_home_detached = true
	var candidate: Node3D = load("res://vehicles/airship/airship_scene.gd").new()
	candidate.departure_managed = true
	candidate.workshop_trial = trial.duplicate(true)
	candidate.creator_visual = creator_visual
	candidate.start_index = 1 if chosen_start == "runway" else 0
	candidate.field_path = field_path
	candidate.lighting_config = (previous.lighting_config if previous != null else preferences.get("lighting_config", TimeOfDay.defaults())).duplicate(true)
	candidate.night_options = (previous.night_options if previous != null else _night_options_from_preferences()).duplicate(true)
	candidate.sky_config = (previous.sky_config if previous != null else preferences.get("sky_config", SkyConfig.defaults())).duplicate(true)
	if controllers != null:
		candidate.controller_registry = controllers.registry
		candidate.controller_profile_for = Callable(controllers, "profile_for_device")
		candidate.controller_confirmation = Callable(controllers, "_confirmed_gamepad_connection")
	add_child(candidate)
	var error := str(candidate.get("startup_error"))
	if error.is_empty(): error = _finish_trial_flight_log(previous, editor)
	if not error.is_empty():
		remove_child(candidate)
		candidate.queue_free()
		if previous != null:
			add_child(previous)
			if statistics_service != null:
				statistics_service.resume_activity()
			previous._camera.make_current()
			World.restore_presentation_context(previous_world_context)
			previous.restore_sky_presentation(previous_sky_transport)
		if _workshop_home_detached:
			add_child(home_scene)
			home_scene.camera.make_current()
			_workshop_home_detached = false
			_rebuild_home_scene()
		editor.set_note(tr("Could not start flight: %s") % tr(error))
		_menu_feedback(&"reject")
		return
	_commit_detached(previous)
	_workshop_previous_flight = previous
	_workshop_previous_sky_transport = previous_sky_transport
	_workshop_previous_world_context = previous_world_context
	_workshop_previous_keyboard = _keyboard_reader
	while screens.top() != null:
		var node: Node = screens.top()
		var id: String = "workshop" if node == editor else ("home" if node == home else "pause")
		var surface: Control = ScreenStack._surface(node)
		var opener: Control = surface.return_focus if is_instance_valid(surface.return_focus) else null
		_workshop_screens.push_front({id = id, node = screens.pop(false, false), opener = opener})
	flight = null
	screens.set_session(null)
	# A retained fixed-wing flight must not receive controller changes while it waits detached.
	if controllers != null: controllers.attach_session(null, false)
	ground_vehicle = candidate
	ground_vehicle.home_requested.connect(_return_to_workshop)
	_menu_feedback(&"accept")


func _return_to_workshop() -> void:
	if _workshop_screens.is_empty() or (flight == null and ground_vehicle == null):
		return
	var recorders: Array = [_flight_recorder(flight)] if flight != null else []
	_begin_exit_request("return_workshop", recorders, Callable(self, "_commit_return_to_workshop"))


func _commit_return_to_workshop() -> void:
	_menu_feedback(&"exit")
	screens.clear()
	screens.set_session(null)
	if flight != null:
		if flight.recorder != null:
			flight.recorder.detach()
		remove_child(flight)
		flight.queue_free()
	elif ground_vehicle != null:
		# BL-19d: a blimp trial leaves the activity slot.
		remove_child(ground_vehicle)
		ground_vehicle.queue_free()
		ground_vehicle = null
	flight = _workshop_previous_flight
	if controllers != null: controllers.attach_session(flight.session if flight != null else null, false)
	_workshop_previous_flight = null
	_keyboard_reader = _workshop_previous_keyboard
	if flight != null:
		add_child(flight)
		_frame_generation_bind_flight()
		if statistics_service != null:
			statistics_service.resume_activity()
		flight._camera.make_current()
		World.restore_presentation_context(_workshop_previous_world_context)
		flight.restore_sky_presentation(_workshop_previous_sky_transport)
		screens.set_session(flight.session)
	_workshop_previous_world_context.clear()
	_workshop_previous_sky_transport.clear()
	if _workshop_home_detached:
		add_child(home_scene)
		home_scene.camera.make_current()
		_workshop_home_detached = false
		_rebuild_home_scene()
	var restored: Array[Dictionary] = _workshop_screens
	_workshop_screens = []
	for entry: Dictionary in restored:
		screens.push(entry.id, entry.node, entry.opener if is_instance_valid(entry.opener) else null)
	_complete_exit_request()


func _exit_tree() -> void:
	HomeScene.GeometryCache.finish_write()
	_flush_preferences()
	if _rotorcraft_prewarm == 1:
		ResourceLoader.load_threaded_get(ROTORCRAFT_SESSION) # drain the UI-39-S9 loader thread before release
		_rotorcraft_prewarm = 2
	if _flight_dynamic_resolution != null:
		_flight_dynamic_resolution.stop(get_viewport())
	if is_instance_valid(statistics_service):
		statistics_service.close()
	if is_instance_valid(_home_flight_preparation):
		_home_flight_preparation.shutdown()
	_loading_cancelled = true
	_loading_scene_resource = null
	if is_instance_valid(_loading_scene_job):
		# The root-owned job keeps processing and drains without applying this departed launch.
		_loading_scene_job.abandon()
		_loading_scene_job = null
	for retained: Node in [_loading_retained_home, _loading_retained_random, home_scene]:
		if _loading_active and is_instance_valid(retained) and retained.get_parent() == null:
			retained.free()
	_loading_retained_home = null
	_loading_retained_random = null
	# Suspended nodes are intentionally outside the tree, so the host must own their cleanup.
	for entry: Dictionary in _workshop_screens:
		if is_instance_valid(entry.node):
			entry.node.free()
	_workshop_screens.clear()
	if is_instance_valid(_workshop_previous_flight):
		_workshop_previous_flight.free()
	if _workshop_home_detached and is_instance_valid(home_scene):
		home_scene.free()
	if is_instance_valid(_auto_accept_quit_tree):
		if _auto_accept_quit_tree.root.go_back_requested.is_connected(_android_back):
			_auto_accept_quit_tree.root.go_back_requested.disconnect(_android_back)
		_auto_accept_quit_tree.set_auto_accept_quit(_auto_accept_quit_before_root)
		_auto_accept_quit_tree = null


## Review the manager's latest selected sample while Pause retains the menu hold.
func open_active_alerts(from: Control = null) -> void:
	if not screens.is_top("pause") or flight == null:
		return
	var manager: Object = flight.get("_overlays")
	if not is_instance_valid(manager) or not manager.has_method("warning_snapshot"):
		return
	var dialog: CanvasLayer = ActiveAlerts.new(manager.warning_snapshot())
	dialog.closed.connect(close_active_alerts)
	if not screens.push("active_alerts", dialog, from if from != null else pause_menu.active_alerts_button):
		dialog.free()


func close_active_alerts() -> void:
	if screens.is_top("active_alerts"):
		screens.pop()


## HUD-06: the flight overlays panel over the pause menu; changes apply and save at once.
func open_overlays(from: Control = null, focus_radio := false) -> void:
	if not screens.is_top("pause") or flight == null or flight.get("_overlays") == null:
		return
	var dialog: CanvasLayer = OverlaysDialog.new(flight.get("_overlays"), flight, focus_radio)
	dialog.closed.connect(close_overlays)
	if screens.push("overlays", dialog, from if from != null else pause_menu.overlays_button):
		# The player sees each switch act on the paused picture; the suspended pause column steps aside so the
		# left-hand overlays are not drawn over its buttons.
		pause_menu.visible = false
		flight.get("_overlays").preview(true)


func _attach_statistics(scene: Node) -> void:
	if statistics_service == null or scene == null or scene.session == null \
			or not scene.session.has_signal("statistics_lifecycle") or not scene.workshop_trial.is_empty():
		return
	var id: String = str(scene.aircraft_id)
	var metadata: Dictionary = {field_id = str(scene.landscape_id), field_name = _flight_field_name(scene),
		config_hash = str(scene.session.aircraft.get("input_identity", {}).get("sha256", "")),
		scenario = scene.flight_scenario.duplicate(true)}
	# This is the accepted scene after startup and scenario binding, never current preferences.
	var checked: Dictionary = FailureConfig.validate(scene.get("failure_config"))
	var seed: Variant = scene.get("failure_seed")
	var model: Variant = scene.session.aircraft.get("model", null)
	if checked.ok and typeof(seed) == TYPE_INT and int(seed) >= 0 and int(seed) <= 4294967295 and model is Dictionary:
		metadata.launch_context_format = StatisticsRecordView.CONTEXT_FORMAT
		metadata.failure_config = FailureCatalog.request_for_model(checked.config, model)
		metadata.failure_seed = int(seed)
	if scene.get("landing_attempt") != null:
		# The stock trainer carries prescribed inventory fuel. A UI fill preference
		# belongs to finite-tank installations and would misstate the lesson's mass.
		var tank: Dictionary = model.fuel_system.tanks[0]
		metadata.landing_practice = {rules_version = 1, direction = scene.landing_direction,
			weather = scene.session.weather_configuration(), fuel_fill = tank.start_fill,
			fuel_mass_kg = tank.liquid_mass_kg, fuel_mode = "prescribed"}
	statistics_service.begin_activity(scene.session, id, str(Catalog.entry(id).get("name", id)), metadata)
	if scene.get("_overlays") != null:
		scene._overlays.statistics_service = statistics_service
		scene._overlays.statistics_aircraft_id = id


func open_statistics(from: Control = null, aircraft_id: String = "") -> void:
	if statistics_service == null or not (screens.is_top("home") or screens.is_top("pause")):
		return
	var screen: CanvasLayer = load("res://ui/statistics_screen.gd").new()
	screen.configure(statistics_service, aircraft_id, str(preferences.get("hud", {}).get("units", "auto")))
	screen.back_requested.connect(func() -> void:
		if screens.is_top("statistics"): screens.pop())
	if not screens.push("statistics", screen, from):
		screen.free()


func _statistics_save_failed(retry: Callable) -> void:
	if is_instance_valid(_statistics_save_dialog) or _statistics_decision_pending:
		return
	var request_generation := _exit_request_generation if _exit_request_active else -1
	_statistics_dialog_generation += 1
	var dialog_generation := _statistics_dialog_generation
	_statistics_save_dialog = ConfirmationDialog.new()
	var dialog := _statistics_save_dialog
	dialog.exclusive = true
	dialog.theme = UiTheme.build()
	dialog.dialog_autowrap = true
	# Coordinated departures keep their original holds across every save decision.
	# The standalone helper remains usable by callers with no active departure.
	var held_session: Node = flight.get("session") if request_generation < 0 and is_instance_valid(flight) else null
	var resume_after := false
	if is_instance_valid(held_session):
		resume_after = not held_session.sim.paused and held_session.holds.is_empty()
		held_session.hold("statistics_save")
	var release_hold := func() -> void:
		if is_instance_valid(held_session):
			held_session.release("statistics_save")
			if resume_after and held_session.holds.is_empty(): held_session.resume()
	_statistics_release_hold = release_hold
	_statistics_save_dialog.title = tr("Flight statistics could not be saved")
	_statistics_save_dialog.dialog_text = tr("The current flight has unsaved statistics. Retry saving, cancel, or leave without the unsaved changes.")
	_statistics_save_dialog.ok_button_text = tr("Retry")
	_statistics_save_dialog.add_button(tr("Leave without saving"), true, "discard")
	add_child(_statistics_save_dialog)
	_statistics_save_dialog.confirmed.connect(func() -> void:
		_on_statistics_recovery_action("retry", dialog, retry, request_generation, dialog_generation))
	_statistics_save_dialog.custom_action.connect(func(action: StringName) -> void:
		if action == &"discard":
			_on_statistics_recovery_action("discard", dialog, retry, request_generation, dialog_generation))
	_statistics_save_dialog.canceled.connect(func() -> void:
		_on_statistics_recovery_action("cancel", dialog, retry, request_generation, dialog_generation))
	_statistics_save_dialog.popup_centered_clamped(Vector2i(560, 240), 0.9)
	_statistics_save_dialog.get_cancel_button().grab_focus()


func _on_statistics_recovery_action(action: String, dialog: ConfirmationDialog, retry: Callable,
		request_generation: int, dialog_generation: int) -> void:
	if dialog != _statistics_save_dialog or dialog_generation != _statistics_dialog_generation:
		return
	if request_generation >= 0 and (not _exit_request_active or request_generation != _exit_request_generation):
		return
	_statistics_save_dialog = null
	_statistics_decision_pending = true
	_retire_exit_dialog(dialog)
	if action == "cancel":
		_release_statistics_hold()
		_statistics_decision_pending = false
		if request_generation >= 0: _cancel_exit_request()
		return
	if action == "discard": _statistics_discard_exit = true
	await get_tree().process_frame
	if not is_inside_tree() or dialog_generation != _statistics_dialog_generation:
		return
	if request_generation >= 0 and (not _exit_request_active or request_generation != _exit_request_generation):
		return
	_statistics_decision_pending = false
	_release_statistics_hold()
	if retry.is_valid(): retry.call()


func _release_statistics_hold() -> void:
	var release_hold := _statistics_release_hold
	_statistics_release_hold = Callable()
	if release_hold.is_valid(): release_hold.call()


static func _retire_exit_dialog(dialog: Window) -> void:
	if is_instance_valid(dialog):
		dialog.hide() # release the exclusive child before its successor can open
		dialog.queue_free()


func close_overlays() -> void:
	if screens.is_top("overlays"):
		if pause_menu != null:
			pause_menu.visible = true # before the pop: focus returns to its Flight overlays button
		screens.pop()
		if flight != null and flight.get("_overlays") != null:
			flight.get("_overlays").preview(false) # back under the pause menu, hidden like the other overlays


func close_help() -> void:
	if screens.is_top("help"):
		screens.pop()


## Opens a lighting draft over the paused production flight. It has no weather or Home-world side effects.
func open_time_of_day(from: Control = null) -> void:
	if not screens.is_top("pause") or flight == null or flight.session == null:
		return
	if Catalog.is_rotorcraft(str(flight.get("aircraft_id"))):
		return
	if not flight.session.sim.paused:
		return
	from = from if from != null else pause_menu.time_of_day_button
	var time_of_day_dialog: CanvasLayer = TimeOfDayDialog.new(
		flight.lighting_config.duplicate(true),
		flight.get("night_options"),
		bool(flight.get("_field_world_lighting")),
		flight.sky_config,
		has_home and flight.remember_lighting_selection,
	)
	if time_of_day_dialog.night_only and has_home and _workshop_screens.is_empty():
		time_of_day_dialog.home_time_button.visible = true
		time_of_day_dialog.home_time_requested.connect(_choose_time_on_home)
	if has_home and flight.remember_lighting_selection:
		time_of_day_dialog.sky_controls.show_startup_choice(preferences.random_sky_on_start)
	time_of_day_dialog.applied.connect(_on_time_of_day_applied)
	time_of_day_dialog.cancelled.connect(close_time_of_day)
	screens.push("time_of_day", time_of_day_dialog, from)


## Field-world clocks are launch choices. Keep the draft and both holds until departure commits.
func _choose_time_on_home() -> void:
	if not screens.is_top("time_of_day") or flight == null or not has_home or not _workshop_screens.is_empty():
		return
	_begin_exit_request("end_flight", [_flight_recorder(flight)], _commit_end_flight.bind(FlightDestination.TIME_OF_DAY))


func _paused_light_checkpoint(dialog: CanvasLayer, held: Node, tick: int) -> bool:
	await get_tree().process_frame
	return is_inside_tree() and is_instance_valid(dialog) and time_of_day_dialog == dialog \
		and not _home_preparation_quit_pending and not _quit_audio_pending and screens.is_top("time_of_day") \
		and is_instance_valid(held) and flight != null and flight.session == held \
		and held.sim.paused and held.sim.tick == tick


## The flight owner validates and commits its visual snapshot/timeline atomically. Failures leave the draft open.
func _on_time_of_day_applied(raw: Dictionary) -> void:
	if time_of_day_dialog == null or pause_menu == null or flight == null or flight.session == null:
		return
	if time_of_day_dialog.preparing_lighting:
		return
	if not flight.session.sim.paused:
		time_of_day_dialog.show_apply_error(["pause the flight before editing lighting"])
		return
	var layout := {}
	var hour: Dictionary = flight.lighting_config if time_of_day_dialog.night_only else raw
	var model: Node3D = flight.paused_light_fit_target(hour, time_of_day_dialog.applied_sky_config)
	if model != null:
		# Capture the paused pose in small slices. Only private arrays reach the worker.
		# Cancel can close the draft at any point, even while the worker finishes.
		var dialog := time_of_day_dialog
		var held: Node = flight.session
		var tick: int = held.sim.tick
		dialog.set_preparing_lighting(true)
		var receipt: Dictionary = await _light_geometry_worker().fit_staged(model,
			_paused_light_checkpoint.bind(dialog, held, tick))
		if not is_inside_tree() or not is_instance_valid(dialog) or time_of_day_dialog != dialog:
			return
		dialog.set_preparing_lighting(false)
		if receipt.get("cancelled", false) or flight.paused_light_fit_target(hour, time_of_day_dialog.applied_sky_config) != model:
			dialog.show_apply_error(["paused flight changed while preparing lights"])
			return
		layout = receipt.get("layout", {})
	var result: Dictionary = flight.apply_visual_conditions(raw, time_of_day_dialog.applied_sky_config,
		time_of_day_dialog.applied_night_options, time_of_day_dialog.applied_moon_config, time_of_day_dialog.night_only, layout)
	if not result.get("ok", false):
		time_of_day_dialog.show_apply_error(result.get("errors", []))
		return
	if has_home and flight.remember_lighting_selection:
		var before := preferences.duplicate(true)
		preferences.moon_config = time_of_day_dialog.applied_moon_config.duplicate(true)
		preferences.sky_config = flight.sky_config.duplicate(true)
		preferences.random_sky_on_start = time_of_day_dialog.sky_controls.random_on_start.button_pressed
		preferences.night_field_lighting = flight.night_options.field_lighting
		preferences.night_campfire = flight.night_options.campfire
		preferences.night_field_activation = flight.night_options.field_activation
		if not time_of_day_dialog.night_only:
			preferences.lighting_config = flight.lighting_config.duplicate(true)
			preferences.lighting_invalid = false
			preferences.time_of_day = "day"
			Conditions.session_preset = "day"
		if preferences != before:
			var err: Error = Preferences.save_to(preferences_path, preferences)
			_settings_note = "" if err == OK else _settings_save_error(err)
			pause_menu.set_note(_settings_note)
	else:
		pause_menu.set_note(tr("Applied to this flight and its restarts. Flight defaults are unchanged."))
	close_time_of_day()


func _apply_flight_night_options(options: Dictionary) -> bool:
	if flight == null or not flight.has_method("set_night_options"):
		return false
	var result: Variant = flight.call("set_night_options", options.field_lighting, options.campfire, options.field_activation)
	return typeof(result) != TYPE_BOOL or result


## Cancel and successful Apply both return focus to the pause button without releasing the menu hold.
func close_time_of_day() -> void:
	if screens.is_top("time_of_day"):
		screens.pop()


## Home and Pause share one draft screen. Probability and category edits are next-flight settings.
func open_failures_settings(from: Control = null) -> void:
	var opened_from_home := flight == null and screens.is_top("home")
	var opened_from_pause := flight != null and has_home and screens.is_top("pause") \
		and not Catalog.is_rotorcraft(str(flight.get("aircraft_id")))
	if not opened_from_home and not opened_from_pause:
		return
	if from == null:
		from = home.failures_button if opened_from_home else pause_menu.failure_settings_button
	var checked: Dictionary = FailureConfig.validate(
		preferences.get("failure_config", FailureConfig.defaults())
	)
	var current: Dictionary = checked.config if checked.get("ok", false) else FailureConfig.defaults()
	var menu: CanvasLayer = FailureMenu.new(current, _failure_availability())
	menu.current_flight_settings = opened_from_pause
	menu.applied.connect(_on_failures_applied)
	menu.cancelled.connect(close_failures_settings)
	screens.push("failures", menu, from)


## Home saves the next-flight choice; Pause sends it to the current flight for its next restart.
func open_companions_settings(from: Control = null) -> void:
	var opened_from_home: bool = flight == null and screens.is_top("home") and home != null \
		and not home.companions_button.disabled
	var opened_from_pause: bool = flight != null and screens.is_top("pause") and _flight_companions_available \
		and pause_menu != null and pause_menu.companions_button.visible
	if not opened_from_home and not opened_from_pause:
		return
	if from == null:
		from = home.companions_button if opened_from_home else pause_menu.companions_button
	var config: Dictionary = _home_companion_config() if opened_from_home else _flight_companion_config()
	var status: Dictionary = _companion_status() if opened_from_pause else {}
	var dialog := CompanionsDialog.new()
	dialog.configure(config, status)
	if opened_from_pause and (not has_home or not bool(preferences.get("writable", true))):
		dialog.save_default_check.visible = false
		dialog.save_default_check.focus_mode = Control.FOCUS_NONE
		dialog.save_as_default = false
		dialog.call("_sync_focus_order")
	dialog.applied.connect(_on_companions_applied)
	dialog.removed.connect(_on_companions_removed)
	dialog.close_requested.connect(close_companions)
	if not screens.push("companions", dialog, from):
		dialog.free()


func close_companions() -> void:
	if screens.is_top("companions"):
		screens.pop()


func _home_companion_config() -> Dictionary:
	var checked: Dictionary = CompanionConfig.validate(
		preferences.get("companion_config", CompanionConfig.defaults())
	)
	return checked.config if checked.get("ok", false) else CompanionConfig.defaults()


func _flight_companion_config() -> Dictionary:
	var raw: Variant = flight.get("companion_config") if flight != null and _has_property(flight, "companion_config") \
		else CompanionConfig.defaults()
	var checked: Dictionary = CompanionConfig.validate(raw)
	return checked.config if checked.get("ok", false) else CompanionConfig.defaults()


func _companion_status() -> Dictionary:
	var status: Dictionary = {}
	if flight != null and flight.has_method("companion_status"):
		var raw_status: Variant = flight.call("companion_status")
		if raw_status is Dictionary:
			status = raw_status.duplicate(true)
	status.in_flight = flight != null
	status.save_as_default = false
	return status


func _on_companions_applied(raw: Dictionary) -> void:
	if companions_dialog == null:
		return
	var checked: Dictionary = CompanionConfig.validate(raw)
	if not checked.get("ok", false):
		var validation_errors: PackedStringArray = checked.get("errors", PackedStringArray())
		companions_dialog.set_error("; ".join(validation_errors))
		return
	if flight == null and screens.get_screen("home") != null:
		var candidate: Dictionary = preferences.duplicate(true)
		candidate.companion_config = checked.config.duplicate(true)
		var save_error: Error = Preferences.save_to(preferences_path, candidate)
		if save_error != OK:
			companions_dialog.set_error(_settings_save_error(save_error))
			_settings_note = _settings_save_error(save_error)
			home.set_note(_settings_note)
			return
		preferences = candidate
		_settings_note = ""
		home.set_companion_config(checked.config)
		home.set_note("")
		close_companions()
		return
	if flight == null or screens.get_screen("pause") == null or not flight.has_method("set_companion_config"):
		companions_dialog.set_error(tr("Companion settings are unavailable for this flight."))
		return
	var previous_config := _flight_companion_config()
	var result: Variant = flight.call("set_companion_config", checked.config)
	if not result is Dictionary or not bool(result.get("ok", false)):
		var errors := PackedStringArray()
		if result is Dictionary:
			for error: Variant in result.get("errors", []):
				errors.append(str(error))
		companions_dialog.set_error("; ".join(errors))
		return
	var applied: Dictionary = CompanionConfig.validate(result.get("config", checked.config))
	if not applied.get("ok", false):
		companions_dialog.set_error(tr("The flight returned invalid companion settings."))
		return
	pause_menu.set_companion_config(applied.config)
	if companions_dialog.save_as_default:
		var candidate: Dictionary = preferences.duplicate(true)
		candidate.companion_config = applied.config.duplicate(true)
		var save_error: Error = Preferences.save_to(preferences_path, candidate)
		if save_error != OK:
			var rollback: Dictionary = flight.call("set_companion_config", previous_config)
			pause_menu.set_companion_config(previous_config)
			companions_dialog.set_error(_settings_save_error(save_error))
			if not rollback.get("ok", false):
				var rollback_errors := PackedStringArray()
				for error: Variant in rollback.get("errors", []):
					rollback_errors.append(str(error))
				companions_dialog.set_error(tr("Could not save settings (error %d). %s") % [save_error, "; ".join(rollback_errors)])
			pause_menu.set_note(_settings_save_error(save_error))
			return
		preferences = candidate
		pause_menu.set_note("")
	close_companions()


func _on_companions_removed() -> void:
	if flight == null or not flight.has_method("remove_companions_now"):
		return
	flight.call("remove_companions_now")
	_refresh_companions_dialog_status()


func _refresh_companions_dialog_status() -> void:
	if companions_dialog == null or flight == null:
		return
	var dialog := companions_dialog as CompanionsDialog
	dialog.refresh_status(_companion_status())


## Inspect the accepted model in Pause (including Workshop variants), or validate
## the Home selection without creating a session, drawing an event or changing it.
func _failure_availability() -> Dictionary:
	if flight != null:
		var active_session: Variant = flight.get("session")
		if active_session == null:
			return {}
		var accepted: Dictionary = active_session.aircraft
		return FailureCatalog.availability(accepted.model) if accepted.get("ok", false) else {}
	if home == null or Catalog.is_rotorcraft(home.aircraft_id):
		return {}
	var entry: Dictionary = Catalog.entry(home.aircraft_id)
	if entry.is_empty() or not entry.has("data"):
		return {}
	var loaded: Dictionary = AircraftData.load_file(entry.data)
	if not loaded.get("ok", false) or str(loaded.model.get("id", "")) != home.aircraft_id:
		return {}
	return FailureCatalog.availability(loaded.model)


func close_failures_settings() -> void:
	if screens.is_top("failures"):
		screens.pop()


func _on_failures_applied(raw: Dictionary) -> void:
	if failure_menu == null:
		return
	var checked: Dictionary = FailureConfig.validate(raw)
	if not checked.get("ok", false):
		failure_menu.show_apply_error(checked.get("errors", PackedStringArray()))
		return
	var config: Dictionary = checked.config.duplicate(true)
	preferences.failure_config = config
	if home != null:
		home.set_failure_config(config)
	if flight != null and _has_property(flight, "failure_notifications"):
		flight.set("failure_notifications", bool(config.notify))
	if pause_menu != null:
		pause_menu.set_failure_context(config, bool(config.notify))
	var error: Error = Preferences.save_to(preferences_path, preferences)
	_settings_note = "" if error == OK else _settings_save_error(error)
	if screens.is_top("failures"):
		screens.pop()
	if home != null:
		home.set_note(_settings_note)
	if pause_menu != null:
		pause_menu.set_note(_settings_note)


## D6-TRIM-01: a Home draft for the next airplane flight; the flying airframe never changes until the next Fly.
func open_trim_practice_settings(from: Control = null) -> void:
	if flight != null or not screens.is_top("home") or Catalog.is_rotorcraft(home.aircraft_id):
		return
	var checked: Dictionary = OutOfTrim.validate(preferences.get("out_of_trim_config", OutOfTrim.defaults()))
	var menu := TrimPracticeMenu.new(checked.config if checked.ok else OutOfTrim.defaults())
	menu.applied.connect(_on_trim_practice_applied)
	menu.cancelled.connect(close_trim_practice_settings)
	screens.push("trim_practice", menu, from if from != null else home.trim_practice_button)


func close_trim_practice_settings() -> void:
	if screens.is_top("trim_practice"):
		screens.pop()


func _on_trim_practice_applied(raw: Dictionary) -> void:
	if trim_practice_menu == null:
		return
	var checked: Dictionary = OutOfTrim.validate(raw)
	if not checked.ok:
		trim_practice_menu.show_apply_error(checked.errors)
		return
	preferences.out_of_trim_config = checked.config.duplicate(true)
	if home != null:
		home.set_out_of_trim_config(checked.config)
	var error: Error = Preferences.save_to(preferences_path, preferences)
	_settings_note = "" if error == OK else _settings_save_error(error)
	close_trim_practice_settings()
	if home != null:
		home.set_note(_settings_note)


## Opens a draft over Home. Nothing is stored or used by a flight until Apply is pressed.
func open_weather(from: Control = null) -> void:
	if not screens.is_top("home"):
		return
	from = from if from != null else home.weather_button
	var weather_dialog: CanvasLayer = WeatherDialog.new(
		weather_for_aircraft(home.aircraft_id, preferences.get("weather_config", WeatherSettings.defaults())),
		preferences.get("lighting_config", TimeOfDay.defaults()),
		_night_options_from_preferences(),
		preferences.get("sky_config", SkyConfig.defaults()),
		Catalog.is_rotorcraft(home.aircraft_id),
		home.time_of_day,
	)
	weather_dialog.sky_controls.show_startup_choice(preferences.random_sky_on_start)
	weather_dialog.applied.connect(_on_weather_applied)
	weather_dialog.cancelled.connect(close_weather)
	screens.push("weather", weather_dialog, from)


func _on_weather_applied(raw: Dictionary) -> void:
	var checked := WeatherSettings.validate(raw)
	if not checked.ok:
		return
	if weather_dialog == null:
		return
	var checked_moon: Dictionary = MoonConfig.validate(weather_dialog.get("applied_moon_config"))
	if not checked_moon.ok:
		return
	var lighting_raw: Variant = weather_dialog.get("applied_lighting_config")
	var checked_lighting: Dictionary = TimeOfDay.validate(lighting_raw)
	if not checked_lighting.get("ok", false):
		return
	var night_raw: Variant = weather_dialog.get("applied_night_options")
	var checked_night: Dictionary = Preferences.validate_night_options(night_raw)
	if not checked_night.get("ok", false):
		return
	var selected_aircraft := str(preferences.get("aircraft", Preferences.DEFAULTS.aircraft))
	var selected_weather: Dictionary = weather_for_aircraft(selected_aircraft, checked.config)
	var turbulence_removed: bool = selected_weather != checked.config
	var saved_weather: Dictionary = _weather_keeping_saved_turbulence(selected_aircraft, checked.config)
	# A quick Home choice and explicit Legacy daylight can have identical fixed-time data.
	var home_time: String = weather_dialog.time_of_day_controls.selected_home_time
	var lighting_changed: bool = preferences.get("lighting_config", TimeOfDay.defaults()) != checked_lighting.config \
		or preferences.get("time_of_day", "day") != home_time
	var checked_sky: Dictionary = SkyConfig.validate(weather_dialog.get("applied_sky_config"))
	if not checked_sky.ok:
		return
	var moon_changed: bool = _moon_config_from_preferences() != checked_moon.config
	_apply_moon_config(checked_moon.config)
	preferences.moon_config = checked_moon.config.duplicate(true)
	var sky_changed: bool = preferences.get("sky_config", SkyConfig.defaults()) != checked_sky.config
	preferences.sky_config = checked_sky.config
	preferences.random_sky_on_start = weather_dialog.sky_controls.random_on_start.button_pressed
	var night_changed: bool = _night_options_from_preferences() != checked_night.options
	preferences.weather_config = saved_weather.duplicate(true)
	preferences.lighting_config = checked_lighting.config.duplicate(true)
	preferences.lighting_invalid = false
	preferences.night_field_lighting = checked_night.options.field_lighting
	preferences.night_campfire = checked_night.options.campfire
	preferences.night_field_activation = checked_night.options.field_activation
	if lighting_changed:
		preferences.time_of_day = home_time
		Conditions.session_preset = home_time
	if home != null:
		home.set_weather_config(selected_weather)
		home.set_lighting_config(preferences.lighting_config)
		home.set_sky_config(preferences.sky_config)
		if lighting_changed:
			home.set_time_of_day(home_time)
	if lighting_changed or night_changed or sky_changed or moon_changed:
		_queue_home_scene_rebuild()
	var err: Error = Preferences.save_to(preferences_path, preferences)
	_settings_note = "" if err == OK else _settings_save_error(err)
	if err == OK and turbulence_removed:
		_settings_note = tr("Helicopter turbulence is not qualified; steady wind and gusts remain selected.")
	if home != null:
		home.set_note(_settings_note)
	close_weather()


## UI-32 (UI-30 AS-3): wind edits made while a rotorcraft is selected keep the airplane turbulence that rotorcraft
## cannot fly yet; an airplane selection saves the applied configuration as it is.
func _weather_keeping_saved_turbulence(aircraft_id: String, applied: Dictionary) -> Dictionary:
	if not Catalog.is_rotorcraft(aircraft_id):
		return applied
	var saved: Dictionary = WeatherSettings.validate(preferences.get("weather_config", WeatherSettings.defaults())).config
	var merged: Dictionary = weather_for_aircraft(aircraft_id, applied)
	if saved.has("turbulence_rms_mps") and merged.has("turbulence_rms_mps"):
		merged.turbulence_rms_mps = saved.turbulence_rms_mps.duplicate()
	elif WeatherSettings.has_turbulence(saved):
		# UI-40q: a v1 wind (Calm, Steady breeze…) has no turbulence fields; carry the airplane's over unchanged.
		merged.format = WeatherSettings.TURBULENCE_FORMAT
		merged.turbulence_rms_mps = saved.turbulence_rms_mps.duplicate()
		merged.turbulence_tau_s = saved.turbulence_tau_s
		merged.turbulence_seed = saved.turbulence_seed
	var checked := WeatherSettings.validate(merged)
	return checked.config if checked.ok else weather_for_aircraft(aircraft_id, applied)


## Apply the latest menu selection once per event batch. Rebuilding the complete
## backdrop for intermediate selections stalls input without displaying those worlds.
func _queue_home_scene_rebuild() -> void:
	if home_build_pending:
		_home_rebuild_after_build = true # UI-28-R5b: applied once the staged Home exists
		return
	if not is_instance_valid(home_scene):
		return
	_home_rebuild_source = weakref(home_scene)
	if _home_rebuild_queued:
		return
	_home_rebuild_queued = true
	_flush_home_scene_rebuild.call_deferred()


func _flush_home_scene_rebuild() -> void:
	if _home_scene_preparation_busy():
		return
	_home_rebuild_queued = false
	var source: Node = _home_rebuild_source.get_ref() if _home_rebuild_source != null else null
	_home_rebuild_source = null
	# A flight or landscape transition may have already replaced this world.
	if not _loading_active and source != null and source == home_scene and source.is_inside_tree():
		if flight_loading_enabled and screens.is_top("home") \
				and not source.can_refresh_presentation(field_path, landscape_id):
			_rebuild_home_scene_staged() # UI-28-R5b: a deferred landscape change is staged too
		else:
			_rebuild_home_scene()


## Rebuild Home's single still world with its applied lighting after the old world leaves the tree.
func _rebuild_home_scene() -> bool:
	if home_build_pending:
		_home_rebuild_after_build = true # UI-28-R5b: never replace a world that is being built
		return true
	if home_scene == null:
		return false
	var previous: Node3D = home_scene
	if previous.can_refresh_presentation(field_path, landscape_id):
		if previous.refresh_presentation(preferences.lighting_config, _night_options_from_preferences(), preferences.get("sky_config", SkyConfig.defaults())):
			return true
	previous.retain_resources_on_exit = is_instance_valid(_home_flight_preparation)
	remove_child(previous)
	var replacement: Node3D = HomeScene.new(_home_backdrop_vehicle(), field_path, preferences.lighting_config, _night_options_from_preferences(), preferences.get("sky_config", SkyConfig.defaults()), landscape_id, _home_backdrop_livery())
	if not replacement.field_errors.is_empty():
		replacement.free()
		add_child(previous)
		previous.retain_resources_on_exit = false
		previous.camera.make_current()
		if home != null:
			home.set_note(tr("Could not update Home lighting; the previous view remains active."))
		_menu_feedback(&"reject")
		return false
	home_scene = replacement
	_connect_home_preview(home_scene)
	add_child(home_scene)
	move_child(home_scene, 0) # keep the backdrop beneath the Home controls
	previous.queue_free()
	home_scene.camera.make_current()
	return true


## UI-28-R5b: the same rebuild for a landscape change on rendered routes, in World.build_staged stages
## under a see-through loading surface instead of one frozen frame. The selection is already accepted.
## The previous world stays visible (dimmed) until the replacement is ready; both were alive in the
## synchronous rebuild too, which kept the previous world until the replacement existed. Rebuild requests
## made meanwhile wait (_home_rebuild_after_build). If construction fails, the previous landscape is
## selected again.
func _rebuild_home_scene_staged() -> void:
	var previous: Node3D = home_scene
	if previous == null or home_build_pending or not is_inside_tree() or not screens.is_top("home"):
		return
	if previous.can_refresh_presentation(field_path, landscape_id):
		_rebuild_home_scene() # a lighting-only refresh is already immediate
		return
	var old_landscape: String = previous.get("_source_landscape")
	home_build_pending = true
	var surface: CanvasLayer = FlightLoading.new(home.theme if home != null else null)
	surface.name = "HomeLoading"
	surface.configure_home(tr(Landscapes.entry(landscape_id).get("name", "")), true)
	screens.push("loading", surface, null, false)
	var close_surface := func() -> void:
		if screens.is_top("loading") and ScreenStack._surface(screens.top()) == surface.surface:
			screens.pop(true, true) # Home's control (the landscape selector) gets its focus back
	_home_build_progress = surface.set_stage
	_home_build_yield_usec = Time.get_ticks_usec()
	await _flight_loading_draw() # the surface is visible before construction starts
	var vehicle := _home_backdrop_vehicle()
	var livery := _home_backdrop_livery()
	var replacement: Node3D = null
	var built: bool = is_inside_tree() and home_scene == previous
	if built:
		replacement = HomeScene.new(vehicle, field_path, preferences.lighting_config,
			_night_options_from_preferences(), preferences.get("sky_config", SkyConfig.defaults()), landscape_id,
			livery, true)
		built = replacement.field_errors.is_empty()
	if built:
		var outcome: Variant = await replacement.build_world_staged(_home_build_checkpoint)
		built = outcome is bool and outcome
	if built:
		var stage: Variant = await _home_build_checkpoint("Preparing aircraft", true) # before the indivisible build
		built = stage is bool and stage
	if built and home_scene == previous:
		var finished: Variant = await replacement.finish_staged_construction(_light_geometry_worker(),
			_home_build_checkpoint.bind("Preparing aircraft lighting", true))
		built = finished is bool and finished
	if not is_inside_tree() or home_scene != previous:
		if is_instance_valid(replacement):
			replacement.free()
		close_surface.call()
		_finish_home_build()
		return
	if not built:
		if is_instance_valid(replacement):
			replacement.free()
		close_surface.call()
		var cancelled := _home_build_cancelled
		_finish_home_build()
		if cancelled:
			quit_app() # the close request that stopped construction takes the normal quit route
			return
		if home != null:
			home.set_note(tr("Could not update Home lighting; the previous view remains active."))
		_menu_feedback(&"reject")
		if not old_landscape.is_empty() and old_landscape != landscape_id:
			set_landscape(old_landscape) # the selection follows the view that remains (a fast refresh)
		return
	previous.retain_resources_on_exit = is_instance_valid(_home_flight_preparation)
	remove_child(previous)
	home_scene = replacement
	_connect_home_preview(home_scene)
	add_child(home_scene)
	move_child(home_scene, 0) # keep the backdrop beneath the Home controls
	previous.queue_free()
	home_scene.camera.make_current()
	if home != null and (_home_backdrop_vehicle() != vehicle or _home_backdrop_livery() != livery):
		home_scene.request_aircraft(_home_backdrop_vehicle(), _home_backdrop_livery()) # changed meanwhile
	await _flight_loading_draw() # the new view's first draw stays behind the surface
	close_surface.call()
	var quit_requested := _home_build_cancelled
	_finish_home_build()
	if quit_requested:
		quit_app()


## Landscape changes create a fresh Home world; a running flight keeps its accepted field and contacts.
## Returns whether the requested value is now in effect: false for an unknown id, while loading, or when the
## app adjusted it (game findings #7). UI callers may ignore it; scripts and tools must not.
func set_landscape(id: String) -> bool:
	if Landscapes.is_phoenix(id):
		return false # imported runways are selected from the installed scenery library
	if id == landscape_id and Landscapes.has(id):
		return true
	if not screens.is_top("home") or flight != null or not Landscapes.has(id):
		return false
	var path: String = Landscapes.entry(id).field_path
	var checked: Dictionary = FieldLoader.load_from(path)
	if not checked.ok:
		home.set_note("; ".join(checked.errors))
		_menu_feedback(&"reject")
		return false
	var old_id: String = landscape_id
	var old_path: String = field_path
	landscape_id = id
	field_path = path
	if _home_scene_preparation_busy():
		# Accept the launch intent now; defer only resource-building the backdrop.
		_queue_home_scene_rebuild()
	elif flight_loading_enabled and not home_scene.can_refresh_presentation(field_path, landscape_id):
		_rebuild_home_scene_staged() # UI-28-R5b: accepted now; built in stages under the loading surface
	elif not _rebuild_home_scene():
		landscape_id = old_id
		field_path = old_path
		return false
	_home_activity_revision += 1
	home.runway_available = Landscapes.has_bundled_runway(id, checked.field.id)
	home.rotorcraft_pad_available = not checked.field.get("rotorcraft_pad", {}).is_empty()
	home.set_landscape(id)
	home.reapply_start_preference()
	preferences.landscape = id
	_save_home_selection()
	return true


func close_weather() -> void:
	if screens.is_top("weather"):
		screens.pop()


func _radio_menu_flight_centered() -> bool:
	if _radio_menu_input == null or controllers == null: return true
	if controllers.registry.selected_device_id("flight") != int(_radio_menu_identity.get("id", -1)): return true
	return _radio_menu_input.sticks_centered()


func continue_flight() -> void:
	if not screens.is_top("pause"):
		return
	var session: Node = flight.session
	if _vr_pilot != null and not _vr_pilot.can_continue():
		return
	if not session.is_flyable():
		_menu_feedback(&"reject")
		return # nothing to go back to: the menu stays, Continue is disabled and says why
	if flight.get("landing_attempt") != null and session.sim.tick == 0:
		# Recheck the flight device at Resume, independently of menu routing.
		# Paused polling leaves the trimmed rate throttle staged.
		if session.radio.connected:
			session._poll_controller(false)
		if not pause_menu.landing_input_prompt(session).is_empty():
			pause_menu.refresh()
			_menu_feedback(&"reject")
			return
	if not _radio_menu_flight_centered():
		pause_menu.set_localized_note("Center roll and pitch before continuing the flight.")
		_menu_feedback(&"reject")
		return
	if controllers != null and (session._controller_lost or (session.radio.connected and not session.radio.armed)):
		pause_menu.set_note(pause_menu.status_text(flight.session))
		pause_menu.focus_controller_recovery()
		_menu_feedback(&"reject")
		return
	if Catalog.is_rotorcraft(str(flight.get("aircraft_id"))) and not session.switch_warning().is_empty():
		pause_menu.set_note(session.switch_warning())
		_menu_feedback(&"reject")
		return
	# UI-31 (UI-30 PS-4): closing Pause while another hold remains would leave a frozen flight without a menu.
	for reason: String in session.holds:
		if reason == "menu" or (_vr_pilot != null and reason == "vr_start"):
			continue
		pause_menu.set_note(tr("Close the other open window before continuing."))
		_menu_feedback(&"reject")
		return
	if _vr_pilot != null:
		session.release("vr_start")
	_close_pause()
	session.resume()
	if _vr_pilot != null:
		_vr_pilot.flight_resumed()
	_menu_feedback(&"resume")


## Keyboard, controller and accident-report restarts use the same shell transaction.
func _request_flight_restart() -> void:
	if flight == null or screens.top() != null:
		return
	open_pause()
	restart_flight()


func restart_flight() -> void:
	if not screens.is_top("pause") or (_vr_pilot != null and not _vr_pilot.can_operate()):
		return
	# UI-31 (UI-30 PS-11): an active manual trace is saved first; a failed save is the same explicit decision as End.
	_begin_exit_request("restart", [_flight_recorder(flight)], Callable(self, "_commit_restart_flight"))


func _commit_restart_flight() -> void:
	if flight == null or not screens.is_top("pause"):
		return
	if _vr_pilot != null and not _vr_pilot.can_operate():
		_cancel_exit_request()
		return
	# Keep the menu hold until reset succeeds; rejected starts remain reviewable and frozen.
	var helicopter_route := Catalog.is_rotorcraft(str(flight.get("aircraft_id")))
	if helicopter_route:
		flight.session.reset()
	else:
		flight.session.reset(flight.get("landing_attempt") == null) # practice requires fresh neutral input
	var session: Node = flight.session
	if not session.start_error.is_empty() or not session.is_flyable():
		_cancel_exit_request()
		pause_menu.refresh()
		pause_menu.set_note(tr("Could not restart flight: %s") % (session.start_error if not session.start_error.is_empty() else session.pause_reason))
		_menu_feedback(&"reject")
		return
	_menu_feedback(&"restart")
	if _vr_pilot != null:
		print("VR_PILOT restarted tick=", session.sim.tick, " paused=", session.sim.paused)
	if controllers != null and session.radio.connected and not helicopter_route:
		# Refresh readiness after reset without advancing the flight or incremental throttle.
		session._poll_controller(false)
	# Reset has committed. Release this guard before the explicit Resume below;
	# the menu/controller holds still own sessions that are not ready to resume.
	_complete_exit_request()
	if _vr_pilot != null or flight.get("landing_attempt") != null or not _radio_menu_flight_centered() or (controllers != null and (session._controller_lost or (session.radio.connected and (helicopter_route or session.radio.recovery_center_required or not session.radio.armed)))):
		pause_menu.refresh()
		pause_menu.set_note(tr("Flight restarted. Select Resume when the controls are ready."))
		pause_menu.continue_button.grab_focus()
	else:
		_close_pause()
		_resume_launch(session)


## UI-34a (UI-30 AS-1): the End-flight transaction (trace save or explicit decision), then the aircraft catalog.
func change_aircraft() -> void:
	if flight == null or not has_home or not _workshop_screens.is_empty() or not screens.is_top("pause"):
		return
	_begin_exit_request("end_flight", [_flight_recorder(flight)], _commit_end_flight.bind(FlightDestination.HANGAR))


func _flight_field_name(scene: Node) -> String:
	if scene.has_meta("installed_field_name"):
		return str(scene.get_meta("installed_field_name"))
	var id := str(scene.landscape_id)
	return str(Landscapes.entry(id).get("name", id))


## "Aircraft · field" for the Pause header; a Workshop trial names itself first.
func _flight_identity(trial: bool) -> String:
	var aircraft_id := str(flight.get("aircraft_id")) if flight != null else ""
	var parts: PackedStringArray = []
	if trial:
		parts.append(tr("Workshop trial"))
	if Catalog.has(aircraft_id):
		parts.append(tr(Catalog.entry(aircraft_id).name))
	if flight != null:
		parts.append(tr(_flight_field_name(flight)))
	return " · ".join(parts)


## End a flight or return from a trial only after a trace is saved or explicitly resolved.
func end_flight() -> void:
	_flush_preferences()
	if _loading_active:
		cancel_flight_loading()
		return
	if not _workshop_screens.is_empty():
		_return_to_workshop()
		return
	if flight == null or not has_home or (screens.top() != null and not screens.is_top("pause")):
		return
	_begin_exit_request("end_flight", [_flight_recorder(flight)], Callable(self, "_commit_end_flight"))


enum FlightDestination { HOME, HANGAR, FREE_FLIGHT, TIME_OF_DAY }


func _commit_end_flight(destination := FlightDestination.HOME) -> void:
	RTSmoke.record("flight_end", renderer_guard_path, flight)
	_menu_feedback(&"exit")
	var flown_id := str(flight.aircraft_id)
	var last_failure_status: Dictionary = {}
	var session: Node = flight.get("session")
	if session != null and session.has_method("failure_status"):
		var failure_status: Variant = session.call("failure_status")
		if failure_status is Dictionary:
			last_failure_status = failure_status.duplicate(true)
	screens.clear()
	screens.set_session(null)
	flight.recorder.detach()
	if controllers != null: controllers.attach_session(null)
	_departing_world_resources = WorldResourceHold.collect(flight) # Home reuses them instead of reloading
	remove_child(flight) # out of the tree now: its camera, sound and session stop this frame
	flight.queue_free()
	flight = null
	_flight_companions_available = false
	_complete_exit_request()
	_return_home(func() -> void:
		if home == null:
			return
		if not last_failure_status.is_empty():
			home.set_failure_debrief(last_failure_status)
		if destination == FlightDestination.HANGAR:
			home.open_aircraft_catalog.call_deferred(flown_id)
		elif destination == FlightDestination.FREE_FLIGHT:
			home._on_fly.call_deferred()
		elif destination == FlightDestination.TIME_OF_DAY:
			home.focus_time_of_day.call_deferred())


func quit_app() -> void:
	if online:
		online.request_end()
		return
	if home_build_pending:
		if _home_build_cancelled:
			# A second request can finish even if construction never reaches another checkpoint.
			_finish_app_quit(false)
			return
		_home_build_cancelled = true # the staged first Home stops at its next checkpoint, then quits
		return
	if _loading_active:
		_loading_quit_requested = true
		cancel_flight_loading()
		return
	if not is_inside_tree() or _quit_audio_pending:
		return
	_begin_exit_request("quit", _quit_recorders(), Callable(self, "_commit_app_quit"), true)


func _commit_app_quit() -> void:
	if _quit_audio_pending or _home_preparation_quit_pending:
		return
	if not renderer_guard_path.is_empty():
		RendererGuard.confirm(renderer_guard_path) # a clean quit proves the renderer survived
	_home_preparation_quit_pending = true
	if _vr_pilot != null:
		await _vr_pilot.request_stop()
	await shutdown_home_for_exit()
	if not is_inside_tree():
		return
	_finish_app_quit(true)


## Only for final exit. A launch or Home replacement still owns its queued preview.
func shutdown_home_for_exit() -> Dictionary:
	if is_instance_valid(_late_loader):
		_late_loader.cancel()
	if is_instance_valid(home_scene):
		home_scene.suspend_preview()
	await shutdown_home_flight_preparation()
	# Cancelling speculative delivery leaves outstanding ResourceLoader tokens.
	# Let the brokers poll them while the tree runs. Their exit hooks still own
	# the last join if the tree is paused or the grace period expires.
	var started := Time.get_ticks_usec()
	var pending := _preview_jobs_pending()
	var pending_at_start := pending
	while pending and is_inside_tree() and Time.get_ticks_usec() - started < QUIT_PREVIEW_DRAIN_USEC:
		await get_tree().process_frame
		pending = _preview_jobs_pending()
	return {pending_at_start = pending_at_start, complete = not pending, elapsed_usec = Time.get_ticks_usec() - started}


func _preview_jobs_pending() -> bool:
	return (is_instance_valid(_late_loader) and _late_loader.busy()) \
		or (is_instance_valid(_home_preview_resources) and _home_preview_resources.is_busy()) \
		or (is_instance_valid(_home_preview_geometry) and _home_preview_geometry.busy())


func _finish_app_quit(play_closing_cue: bool) -> void:
	if _quit_audio_pending:
		return
	_quit_audio_pending = true
	var delay := 0.0
	if play_closing_cue and is_instance_valid(menu_audio):
		menu_audio.play(&"quit")
		delay = menu_audio.shutdown_delay()
	if delay > 0.0:
		_freeze_quit_surface()
		# A timer's first delta can include work done before its creation. Use absolute wall time.
		var deadline_msec := Time.get_ticks_msec() + ceili(delay * 1000.0)
		while Time.get_ticks_msec() < deadline_msec:
			await get_tree().process_frame
			if not is_inside_tree(): return
	await retire_shutdown_audio(delay <= 0.0)
	if not is_inside_tree(): return
	_complete_exit_request()
	_request_app_quit()


## A supervised exit still needs the mixer drain. Its bridge must stay live to receive quit.
func retire_shutdown_audio(freeze_surface: bool) -> void:
	var playbacks: Array[WeakRef] = []
	if is_instance_valid(menu_audio):
		playbacks = menu_audio.retire_playbacks()
	# World and vehicle loops also retain mixer references after the last rendered frame.
	for player_type: String in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for player in find_children("*", player_type, true, false):
			if player.has_stream_playback():
				playbacks.append(weakref(player.get_stream_playback()))
				player.stop()
	if not playbacks.is_empty() and freeze_surface:
		_freeze_quit_surface()
	var drain_started_usec := Time.get_ticks_usec()
	var remaining := _remaining_quit_audio_playbacks(playbacks)
	while remaining > 0 and Time.get_ticks_usec() - drain_started_usec < QUIT_AUDIO_RETIRE_TIMEOUT_USEC:
		await get_tree().process_frame
		if not is_inside_tree(): return
		remaining = _remaining_quit_audio_playbacks(playbacks)
	last_quit_audio_retirement = {complete = remaining == 0, timed_out = remaining > 0,
		captured_playbacks = playbacks.size(), pending_playbacks = remaining,
		elapsed_usec = Time.get_ticks_usec() - drain_started_usec, timeout_usec = QUIT_AUDIO_RETIRE_TIMEOUT_USEC}
	if remaining > 0:
		printerr("Menu audio shutdown incomplete: %d playback(s) retained after %d usec" % [remaining, last_quit_audio_retirement.elapsed_usec])


func _freeze_quit_surface() -> void:
	# Decisions and recording recovery have finished. Block another action through the final tail/drain.
	for child: Node in get_children():
		if child != menu_audio:
			child.process_mode = Node.PROCESS_MODE_DISABLED
	var surface := ScreenStack._surface(screens.top()) if screens.top() != null else null
	if surface != null:
		surface.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	set_process_input(false)
	set_process_unhandled_input(false)


func _remaining_quit_audio_playbacks(playbacks: Array[WeakRef]) -> int:
	var remaining := 0
	for playback: WeakRef in playbacks:
		if playback.get_ref() != null:
			remaining += 1
	return remaining


func _request_app_quit() -> void:
	get_tree().quit()


func _close_pause() -> void:
	var session: Node = flight.session
	screens.pop() # releases only the menu hold; Continue/Restart decide what the flight does next
	flight.set_overlays_visible(true)
	HeldKeys.mask(session, _keyboard_reader)


func _begin_exit_request(kind: String, recorders: Array, commit: Callable, guard_workshop := false) -> void:
	if _exit_request_active or _quit_audio_pending or is_instance_valid(_statistics_save_dialog) or _statistics_decision_pending:
		return
	if kind == "quit":
		for editor: Node in _workshop_editors():
			if is_instance_valid(editor) and editor.has_method("dismiss_modal_for_exit") \
				and bool(editor.call("dismiss_modal_for_exit")):
				return
		if _dismiss_exit_modal():
			return
	_exit_request_active = true
	_exit_request_generation += 1
	_exit_request_phase = "drafts"
	_exit_request_focus = get_viewport().gui_get_focus_owner()
	_statistics_discard_exit = false
	_exit_request_kind = kind
	_exit_request_commit = commit
	_exit_request_recorders.clear()
	for recorder: Variant in recorders:
		if recorder is RefCounted and not _exit_request_recorders.has(recorder):
			_exit_request_recorders.append(recorder)
	_exit_request_recorder_index = 0
	_exit_authorized_editors.clear()
	_hold_exit_input()
	_hold_exit_sessions()
	if guard_workshop:
		_request_quit_draft_guard(0)
	else:
		_advance_trace_exit()


func _dismiss_exit_modal() -> bool:
	# A window close cancels the innermost existing decision first. Never open a
	# competing exclusive recovery Window over Statistics management or another editor.
	var windows := find_children("*", "Window", true, false)
	windows.reverse()
	for node: Node in windows:
		var window := node as Window
		if not window.visible or not window.exclusive: continue
		window.hide()
		if window is AcceptDialog:
			(window as AcceptDialog).canceled.emit()
		else:
			window.close_requested.emit()
		return true
	return false


func _request_quit_draft_guard(start_index: int) -> void:
	if not _exit_request_active or _exit_request_kind != "quit":
		return
	_exit_request_editors = _workshop_editors()
	for index in range(start_index, _exit_request_editors.size()):
		var editor: Node = _exit_request_editors[index]
		if _exit_authorized_editors.has(editor):
			continue
		if not is_instance_valid(editor) or not editor.has_method("has_unsaved_changes") \
			or not bool(editor.call("has_unsaved_changes")):
			continue
		var next_index := index + 1
		var generation := _exit_request_generation
		var proceed := func() -> void:
			if not _exit_request_active or generation != _exit_request_generation:
				return
			if not _exit_authorized_editors.has(editor):
				_exit_authorized_editors.append(editor)
			_request_quit_draft_guard(next_index)
		editor.call("request_navigation", "Quit", proceed, Callable(self, "_cancel_exit_request"), self, true)
		return
	_advance_trace_exit()


func _workshop_editors() -> Array[Node]:
	var editors: Array[Node] = []
	var live_editor: Node = screens.get_screen("workshop")
	if is_instance_valid(live_editor):
		editors.append(live_editor)
	for entry: Dictionary in _workshop_screens:
		var editor: Variant = entry.get("node")
		if editor is Node and is_instance_valid(editor) and not editors.has(editor):
			editors.append(editor)
	return editors


func _quit_recorders() -> Array[RefCounted]:
	var recorders: Array[RefCounted] = []
	for owner: Node in [flight, _workshop_previous_flight]:
		var recorder := _flight_recorder(owner)
		if recorder != null and not recorders.has(recorder):
			recorders.append(recorder)
	var ground_recorder := _ground_recorder()
	if ground_recorder != null and not recorders.has(ground_recorder):
		recorders.append(ground_recorder)
	return recorders


func _ground_recorder() -> RefCounted:
	if is_instance_valid(ground_vehicle) and ground_vehicle.has_method("get_departure_recorder"):
		return ground_vehicle.call("get_departure_recorder") as RefCounted
	return null


func _flight_recorder(flight_node: Node) -> RefCounted:
	if not is_instance_valid(flight_node) or not _has_property(flight_node, "recorder"):
		return null
	var recorder: Variant = flight_node.get("recorder")
	return recorder as RefCounted if recorder is RefCounted else null


func _hold_exit_sessions() -> void:
	_exit_request_holds.clear()
	_exit_request_ground = ground_vehicle
	if is_instance_valid(_exit_request_ground) and _exit_request_ground.has_method("begin_exit_guard"):
		_exit_request_ground.call("begin_exit_guard")
	for owner: Node in [flight, _workshop_previous_flight]:
		if not is_instance_valid(owner) or not _has_property(owner, "session"):
			continue
		var session: Variant = owner.get("session")
		if not session is Node or not session.has_method("hold"):
			continue
		if _exit_request_holds.any(func(entry: Dictionary) -> bool: return entry.session == session):
			continue
		var simulation: Variant = session.get("sim") if _has_property(session, "sim") else null
		var holds_before: Variant = session.get("holds") if _has_property(session, "holds") else {}
		_exit_request_holds.append({
			session = session,
			was_paused = bool(simulation.get("paused")) if simulation != null else false,
			had_holds = holds_before is Dictionary and not holds_before.is_empty(),
		})
		session.call("hold", "exit_guard")
		var reader := _keyboard_reader_for(session)
		if reader.is_valid():
			HeldKeys.mask(session, reader)


func _hold_exit_input() -> void:
	# Exclusive dialogs have frame gaps between them. Keep record/reset shortcuts and
	# the underlying screen actions closed for the entire request, including those gaps.
	# Ground owns its shortcut edge observer and suppresses actions in begin_exit_guard.
	for owner: Node in [flight, _workshop_previous_flight, screens.top()]:
		if not is_instance_valid(owner): continue
		if _exit_request_input.any(func(entry: Dictionary) -> bool: return entry.owner == owner): continue
		_exit_request_input.append({owner = owner, unhandled = owner.is_processing_unhandled_input()})
		owner.set_process_unhandled_input(false)
	for node: Node in find_children("*", "Control", true, false):
		if node.get_parent() is Control: continue
		var surface := node as Control
		_exit_request_surfaces.append({surface = surface, mouse = surface.mouse_behavior_recursive,
			focus = surface.focus_behavior_recursive, input = surface.is_processing_input(),
			unhandled = surface.is_processing_unhandled_input()})
		surface.set_process_input(false)
		surface.set_process_unhandled_input(false)
		surface.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		surface.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED


func _release_exit_input() -> void:
	for entry: Dictionary in _exit_request_surfaces:
		if not is_instance_valid(entry.surface): continue
		entry.surface.mouse_behavior_recursive = int(entry.mouse)
		entry.surface.focus_behavior_recursive = int(entry.focus)
		entry.surface.set_process_input(bool(entry.input))
		entry.surface.set_process_unhandled_input(bool(entry.unhandled))
	_exit_request_surfaces.clear()
	for entry: Dictionary in _exit_request_input:
		if is_instance_valid(entry.owner): entry.owner.set_process_unhandled_input(bool(entry.unhandled))
	_exit_request_input.clear()


func _keyboard_reader_for(session: Node) -> Callable:
	if is_instance_valid(flight) and _has_property(flight, "session") and flight.session == session:
		return _keyboard_reader
	if is_instance_valid(_workshop_previous_flight) and _has_property(_workshop_previous_flight, "session") \
		and _workshop_previous_flight.session == session:
		return _workshop_previous_keyboard
	return Callable()


func _release_exit_sessions(restore_running := true) -> void:
	if is_instance_valid(_exit_request_ground) and _exit_request_ground.has_method("end_exit_guard"):
		_exit_request_ground.call("end_exit_guard")
	_exit_request_ground = null
	for entry: Dictionary in _exit_request_holds:
		var session: Variant = entry.session
		if not is_instance_valid(session):
			continue
		session.call("release", "exit_guard")
		var holds: Variant = session.get("holds") if _has_property(session, "holds") else {}
		if restore_running and not bool(entry.was_paused) and not bool(entry.had_holds) \
			and holds is Dictionary and holds.is_empty() and session.has_method("resume"):
			session.call("resume")
	_exit_request_holds.clear()


func _advance_trace_exit() -> void:
	if not _exit_request_active or _trace_recovery_dialog != null or _exit_request_phase in ["statistics", "committing"]:
		return
	_exit_request_phase = "recordings"
	var generation := _exit_request_generation
	while _exit_request_recorder_index < _exit_request_recorders.size():
		var recorder: RefCounted = _exit_request_recorders[_exit_request_recorder_index]
		var result: Dictionary = _trace_recovery.save_if_recording(recorder)
		if not bool(result.get("ok", false)):
			var error_code := int(result.get("error", ERR_CANT_CREATE))
			var recording_generation := int(result.get("generation", -1))
			# A dirty-editor decision can have just closed its own native exclusive dialog.
			# Let Window release that child before presenting the next exclusive decision.
			await get_tree().process_frame
			if not is_inside_tree() or not _exit_request_active or generation != _exit_request_generation or _trace_recovery_dialog != null:
				return
			if recording_generation != _trace_recovery.generation_of(recorder):
				_advance_trace_exit()
				return
			_show_trace_recovery_dialog(error_code)
			return
		_exit_request_recorder_index += 1
	if is_instance_valid(_exit_request_ground) and _exit_request_ground.has_method("request_activity_departure"):
		_exit_request_ground.call("request_activity_departure", _finish_exit_request, _cancel_exit_request)
	else:
		_finish_exit_request()


func _show_trace_recovery_dialog(error_code: int) -> void:
	_menu_feedback(&"reject")
	_trace_recording_generation = _trace_recovery.generation_of(_exit_request_recorders[_exit_request_recorder_index])
	var dialog := ConfirmationDialog.new()
	dialog.title = tr("Recording not saved")
	var recovery_message := tr("The recording was not saved (error %d). Retry saving, discard this recording and continue, or stay.") % error_code
	# Keep the native AcceptDialog label empty: its full translated minimum height can
	# outgrow the clamped Window at enlarged text. Put the message in a bounded scroller.
	dialog.dialog_text = ""
	dialog.theme = UiTheme.build()
	dialog.exclusive = true
	dialog.get_ok_button().text = tr("Stay") # default action is the safe choice
	dialog.get_cancel_button().hide() # Escape and the window close still map to Stay
	_trace_retry_button = dialog.add_button(tr("Retry save"), false, "retry")
	_trace_discard_button = dialog.add_button(tr("Discard recording and continue"), true, "discard")
	var text_scale := clampf(UiTheme.text_scale, 1.0, 2.0)
	var scroll := ScrollContainer.new()
	scroll.name = "TraceRecoveryMessageScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size = Vector2(300.0, 100.0)
	dialog.add_child(scroll)
	var message := Label.new()
	message.name = "TraceRecoveryMessage"
	message.theme_type_variation = "SecondaryLabel"
	message.text = recovery_message
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(message)
	for button: Button in [dialog.get_ok_button(), _trace_retry_button, _trace_discard_button]:
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var visible_size: Vector2i = get_tree().root.size
	var desired_size := Vector2i(roundi(560.0 * text_scale), roundi(220.0 * text_scale))
	var viewport_limit := Vector2i(maxi(1, roundi(visible_size.x * 0.9)), maxi(1, roundi(visible_size.y * 0.9)))
	var dialog_minimum := Vector2i(mini(desired_size.x, viewport_limit.x), mini(desired_size.y, viewport_limit.y))
	dialog.add_theme_constant_override("buttons_min_width", maxi(1, roundi((dialog_minimum.x - 64.0) / 3.0)))
	dialog.add_theme_constant_override("buttons_min_height", roundi(44.0 * text_scale))
	dialog.min_size = dialog_minimum
	dialog.size = dialog_minimum
	dialog.custom_action.connect(func(action: StringName) -> void:
		if dialog == _trace_recovery_dialog: _on_trace_recovery_action(action))
	var stay := func() -> void:
		if dialog == _trace_recovery_dialog: _cancel_exit_request()
	dialog.confirmed.connect(stay)
	dialog.canceled.connect(stay)
	dialog.close_requested.connect(stay)
	_trace_recovery_dialog = dialog
	add_child(dialog)
	dialog.popup_centered_clamped(dialog_minimum, 0.9)
	dialog.get_ok_button().grab_focus.call_deferred()


func _on_trace_recovery_action(action: StringName) -> void:
	if not _exit_request_active or _trace_recovery_dialog == null \
		or _exit_request_recorder_index >= _exit_request_recorders.size():
		return
	var recorder: RefCounted = _exit_request_recorders[_exit_request_recorder_index]
	var dialog := _trace_recovery_dialog
	_trace_recovery_dialog = null
	_trace_retry_button = null
	_trace_discard_button = null
	_retire_exit_dialog(dialog)
	if action == "retry":
		var result: Dictionary = _trace_recovery.retry(recorder, _trace_recording_generation)
		if bool(result.get("ok", false)):
			_exit_request_recorder_index += 1
	elif action == "discard":
		if _trace_recovery.discard(recorder, _trace_recording_generation):
			_exit_request_recorder_index += 1
	else:
		_cancel_exit_request()
		return
	# A refused or stale decision rechecks this participant; it never authorizes departure.
	_advance_trace_exit()


func _finish_exit_request() -> void:
	if not _exit_request_active or _exit_request_phase == "committing":
		return
	if _exit_request_phase == "incomplete_log":
		return
	if _exit_request_phase != "statistics":
		var owners: Array = [flight]
		if _exit_request_kind == "quit":
			owners.append(_workshop_previous_flight)
		var messages := PackedStringArray()
		for owner: Variant in owners:
			if not is_instance_valid(owner) or not &"flight_log" in owner:
				continue
			var log_file: Variant = owner.get("flight_log")
			if log_file == null or not log_file.created_file:
				continue
			if log_file.stop("session reset or configuration change" if _exit_request_kind == "restart" else "flight closed") != OK:
				messages.append("%s\n%s" % [log_file.failure, ProjectSettings.globalize_path(log_file.path)])
		if not messages.is_empty():
			_show_incomplete_log_decision(messages)
			return
	_exit_request_phase = "statistics"
	if statistics_service != null:
		var saved := true
		if _exit_request_kind == "quit":
			saved = statistics_service.finish(_statistics_discard_exit)
		elif _exit_request_kind == "end_flight":
			saved = statistics_service.end_activity("abandoned", _statistics_discard_exit)
		if not saved:
			_statistics_save_failed(Callable(self, "_finish_exit_request"))
			return
	var commit := _exit_request_commit
	if not commit.is_valid():
		_cancel_exit_request()
		return
	_exit_request_phase = "committing"
	commit.call()


## A failed ORFL close retains the file on disk. Only complete packets can be recovered.
func _show_incomplete_log_decision(messages: PackedStringArray) -> void:
	_exit_request_phase = "incomplete_log"
	var dialog := ConfirmationDialog.new()
	_incomplete_log_dialog = dialog
	dialog.title = tr("Flight log incomplete")
	dialog.dialog_text = tr("Recording stopped. The file remains on disk. Complete packets may be recoverable.") + "\n\n" + "\n".join(messages)
	dialog.exclusive = true
	dialog.get_ok_button().text = tr("Stay")
	dialog.get_cancel_button().hide()
	dialog.add_button(tr("Continue"), true, "continue")
	var stay := func() -> void:
		if dialog == _incomplete_log_dialog:
			_cancel_exit_request()
	dialog.confirmed.connect(stay)
	dialog.canceled.connect(stay)
	dialog.close_requested.connect(stay)
	dialog.custom_action.connect(func(action: StringName) -> void:
		if dialog == _incomplete_log_dialog and action == &"continue":
			_incomplete_log_dialog = null
			_retire_exit_dialog(dialog)
			_exit_request_phase = "statistics"
			_finish_exit_request())
	add_child(dialog)
	dialog.popup_centered_clamped(Vector2i(540, 200), 0.9)
	dialog.get_ok_button().grab_focus.call_deferred()


func _complete_exit_request() -> void:
	if not _exit_request_active:
		return
	if _exit_request_kind == "quit":
		for editor: Node in _exit_authorized_editors:
			if is_instance_valid(editor) and editor.has_method("commit_navigation"):
				editor.call("commit_navigation")
	# Quit tears down the recovery owner with the tree; its discard markers are weak
	# and can still protect a later route if a host overrides the quit seam.
	if _exit_request_kind != "quit":
		for recorder: RefCounted in _exit_request_recorders:
			_trace_recovery.forget_completed(recorder)
	_clear_exit_request(false)


func _cancel_exit_request() -> void:
	if _exit_request_active:
		_menu_feedback(&"cancel")
	_clear_exit_request()


func _clear_exit_request(restore_running := true) -> void:
	var incomplete := _incomplete_log_dialog
	_incomplete_log_dialog = null
	_retire_exit_dialog(incomplete)
	var focus := _exit_request_focus
	var dialog := _trace_recovery_dialog
	_trace_recovery_dialog = null
	_trace_retry_button = null
	_trace_discard_button = null
	_retire_exit_dialog(dialog)
	var statistics_dialog := _statistics_save_dialog
	_statistics_save_dialog = null
	_retire_exit_dialog(statistics_dialog)
	_statistics_dialog_generation += 1
	_statistics_decision_pending = false
	_statistics_discard_exit = false
	_release_statistics_hold()
	_release_exit_sessions(restore_running)
	_release_exit_input()
	_exit_request_active = false
	_exit_request_phase = ""
	_exit_request_focus = null
	_exit_request_kind = ""
	_exit_request_commit = Callable()
	_exit_request_recorders.clear()
	_exit_request_recorder_index = 0
	_exit_request_editors.clear()
	_exit_authorized_editors.clear()
	if restore_running:
		if not ScreenStack.Screen.can_focus(get_viewport().gui_get_focus_owner()) and ScreenStack.Screen.can_focus(focus):
			focus.grab_focus()
		# An immediate restart can open Pause and enter recovery before its first
		# focus callback runs. Restore the active surface after releasing the guard.
		var surface: Control = ScreenStack._surface(screens.top()) if screens.top() != null else null
		if surface != null and surface.has_method("ensure_focus"):
			surface.call_deferred("ensure_focus")


func _has_property(object: Object, property_name: String) -> bool:
	for property: Dictionary in object.get_property_list():
		if str(property.get("name", "")) == property_name:
			return true
	return false
