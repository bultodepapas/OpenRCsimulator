extends Node
## GOD: opt-in source/debug benchmark, attached beside Startup, never a new solver.
## OPENRC_GODTEST_CONFIG names a runner-owned manifest and its optional rendering experiment.

const PILOT_PHASES := ["club_pass", "takeoff", "climb_right", "farmhouse", "flag", "right_circuit", "runway_circuit", "roll", "recover", "large_loop", "approach", "landing", "stop", "rotor_takeoff", "rotor_hover", "car_drive", "airship_cruise", "boat_oval", "glider_glide", "floatplane_taxi",
	"full_throttle", "high_climb", "stunts"]
const CARS := preload("res://vehicles/ground/vehicle_catalog.gd").IDS
const CAR_SPAWNS := {"runway": "start", "track": "track_start"}
const Manta := preload("res://data/boats/manta_720.gd")
const BOATS := {Manta.SPRINT: "sprint", Manta.ELECTRIC: "manta-electric", Manta.NITRO: "manta-nitro"}
const BOAT_VIEWS := ["pilot", "chase", "fpv"]
const AIRSHIP := "rc-blimp-5m"
## Activities that fly an ordinary FlightSession in a scene of their own.
const GLIDER := "glider_trainer"
const FLOATPLANES := ["heron-110-g30", "heron-110-n120", "heron-110-e6s"]
const HELI := "xcell-60-research"
const DRONE := "openrc-fpv5-x1"
const MAX_PHASE_FRAMES := 1000000
const MAX_EVENTS := 20000
const MAX_TRAJECTORY := 200000
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const AutoGraphicsPolicy := preload("res://render/auto_graphics_policy.gd")
const GodTestGraphics := preload("res://debug/godtest_graphics.gd")
const RcTrack := preload("res://physics/ground_vehicle/airfield_track.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const ProjectedShadow := preload("res://render/projected_shadow.gd")
const CueShadow := preload("res://render/shadow.gd")
const FieldPolicy := preload("res://render/shadow_field_policy.gd")
const FieldShadows := preload("res://render/field_projected_shadows.gd")
const FlightDynamicResolution := preload("res://render/flight_dynamic_resolution.gd")
const RendererPreference := preload("res://app_state/renderer_preference.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")

var config: Dictionary = {}
## GFX-IGPU-01: "fixed" keeps the comparison workload; "automatic" records the product recommendation it applied.
var graphics_profile: Dictionary = {mode = "fixed"}
var paint_favorites := {}
var output_dir := ""
var app: Node
var club_views: RefCounted
var fireworks_script: Script
var fireworks: Node
var pilot: RefCounted
var collector: RefCounted
var diagnostics: RefCounted
var frame_phases: RefCounted
var original_reader: Callable
var original_shell_reader: Callable
var bound_session: Node
var bound_activity: Node
var car_damage_stage := ""
var phases: Array[Dictionary] = []
var phase: Dictionary = {}
var phase_frames := PackedFloat64Array()
var phase_frame_count := 0
var phase_has_draw_interval := false
var events: FileAccess
var trajectory: FileAccess
var running := false
var sealed := false
var failure := ""
var flight_outcome := "not_run"
var flight_lost := false
var requested_phases: Array = []
var started_usec := 0
var previous_usec := 0
var previous_drawn := 0
var last_progress_usec := 0
var _progress_writer := JsonWriter.new()
var _progress_task := -1
var _pending_progress := {}
var _flush_task := -1
var _queued_rows: Array[PackedStringArray] = []
var last_telemetry_usec := 0
var last_telemetry_tick := -1
var event_count := 0
var trajectory_count := 0
var drawable_intervals := 0
var undrawable_intervals := 0
var last_window_mode := -1
var window_mode_events := 0
var window_mode_changed_usec := 0
var transition_undrawable_intervals := 0
var window_focused_before_selection := false
const WINDOW_MODE_TRANSITION_USEC := 2000000
var no_draw_intervals := 0
var focus_losses := 0
var observer_usec := 0
var metrics: Dictionary = {}
var identity: Dictionary = {}
var frame_report: Dictionary = {}
var cycle := 0
var profile_prepared := false
var dynamic_resolution_fps := 0
var cadence_requested := false
var last_dynamic_resolution: Dictionary = {}
var finishing := false
var last_flight_problem := ""
var failure_snapshot: Dictionary = {}
var engine_errors: Dictionary = {count = 0, by_level = {}, first = {}, records = []}
var error_logger: Logger
const MAX_ENGINE_ERROR_RECORDS := 50


## Godot may call a Logger from any thread: the callback only appends bounded records under a lock.
## The driver drains them on the main thread and annotates each with the current phase and tick.
class EngineErrorLogger extends Logger:
	var _mutex := Mutex.new()
	var _pending: Array[Dictionary] = []
	var _dropped := 0
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		var record := {level = ["error", "warning", "script_error", "shader_error"][clampi(error_type, 0, 3)],
			message = (rationale if not rationale.is_empty() else code).left(1000), code = code.left(1000),
			function = function, file = file, line = line, monotonic_usec = Time.get_ticks_usec()}
		for backtrace: ScriptBacktrace in script_backtraces:
			if backtrace != null and backtrace.get_frame_count() > 0:
				record.script = "%s:%d in %s" % [backtrace.get_frame_file(0), backtrace.get_frame_line(0), backtrace.get_frame_function(0)]
				break
		_mutex.lock()
		if _pending.size() < 256: _pending.append(record)
		else: _dropped += 1
		_mutex.unlock()
	func take() -> Array[Dictionary]:
		_mutex.lock()
		var out := _pending
		_pending = []
		_mutex.unlock()
		return out


## Called synchronously by Startup before it queues the headless handoff or loads Home.
func prepare_startup() -> bool:
	started_usec = Time.get_ticks_usec()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("OPENRC_GODTEST_CONFIG")))
	if not parsed is Dictionary: return false
	config = parsed
	var target: Variant = config.get("dynamic_resolution_fps", 0)
	if typeof(target) not in [TYPE_INT, TYPE_FLOAT] or target not in DisplayPreferences.DYNAMIC_RESOLUTION_FPS_VALUES:
		return false
	dynamic_resolution_fps = int(target)
	cadence_requested = config.get("dynamic_resolution_source") == "rendered_frame_interval"
	output_dir = str(config.get("output_dir", "")).replace("\\", "/").simplify_path()
	var user_dir := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if not output_dir.is_absolute_path() or not DirAccess.dir_exists_absolute(output_dir):
		return false
	if not _profile_is_owned(user_dir):
		_refuse("user profile does not match the isolated run")
		return false
	_prepare_profile()
	profile_prepared = failure.is_empty()
	if not profile_prepared:
		_write_json("runtime.json", {format = "openrc-godtest-runtime-v1", complete = false,
			execution = "refused", coverage = "none", flight = "not_run", reason = failure, phases = []})
	return profile_prepared


func _ready() -> void:
	name = "GodTest"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	_run.call_deferred()


func _run() -> void:
	if started_usec == 0: started_usec = Time.get_ticks_usec()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("OPENRC_GODTEST_CONFIG")))
	if not parsed is Dictionary:
		_refuse("invalid manifest")
		return
	config = parsed
	output_dir = str(config.get("output_dir", "")).replace("\\", "/").simplify_path()
	if not output_dir.is_absolute_path() or not DirAccess.dir_exists_absolute(output_dir):
		_refuse("output_dir must be an existing absolute directory")
		return
	# The launcher must redirect user:// beneath this fresh run. Refuse player profiles.
	var user_dir := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	if not _profile_is_owned(user_dir):
		_write_json("runtime.json", {format = "openrc-godtest-runtime-v1", complete = false,
			execution = "refused", coverage = "none", flight = "not_run", reason = "user profile does not match the isolated run", phases = []})
		return
	for filename: String in ["runtime.json", "events.jsonl", "trajectory.csv", "frametimes.json", "frametimes.json.frames.jsonl"]:
		if FileAccess.file_exists(output_dir.path_join(filename)):
			_refuse("refusing existing artifact " + filename)
			return
	var expected_arguments := PackedStringArray([FlightDynamicResolution.EXPERIMENT_FLAG]) \
		if config.has("dynamic_resolution_fps") else PackedStringArray()
	if config.get("schema") != "openrc-godtest-scenario-v1" or OS.get_cmdline_user_args() != expected_arguments:
		_fail("startup arguments differ from the benchmark manifest")
		return
	requested_phases = config.get("phases", [])
	if requested_phases.is_empty() or requested_phases.size() > 64:
		_fail("provide 1..64 phases")
		return
	if Engine.physics_ticks_per_second != 240 or Engine.time_scale != 1.0:
		_fail("normal 240 Hz physics and time_scale=1 are required")
		return
	if not profile_prepared: _prepare_profile()
	if not failure.is_empty(): return
	var research := ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().path_join("research/performance/godtest")
	var frames_script: Script = load(research.path_join("frames.gd"))
	var diagnostic_script: Script = load("res://render/frame_diagnostics.gd")
	var phases_script: Script = load("res://render/frame_phases.gd")
	if frames_script == null or diagnostic_script == null or phases_script == null:
		_fail("benchmark source helpers unavailable")
		return
	collector = frames_script.new()
	if not collector.configure(0.0, minf(float(config.get("timeout_s", 900)), 3600.0), 1000000, output_dir.path_join("frametimes.json.frames.jsonl")):
		_fail(str(collector.failure))
		return
	diagnostics = diagnostic_script.new()
	diagnostics.start(get_tree().root)
	frame_phases = phases_script.acquire(get_tree().root) # shared with the debug bridge's stutter records
	if frame_phases == null:
		_fail("frame phase probe unavailable")
		return
	events = FileAccess.open(output_dir.path_join("events.jsonl"), FileAccess.WRITE)
	trajectory = FileAccess.open(output_dir.path_join("trajectory.csv"), FileAccess.WRITE)
	if events == null or trajectory == null:
		_fail("cannot create event/trajectory artifacts")
		return
	trajectory.store_csv_line(PackedStringArray(["wall_usec", "cycle", "phase", "tick", "sim_s", "north_m", "east_m", "down_m", "u_mps", "v_mps", "w_mps", "paused", "crashed"]))
	previous_usec = started_usec
	previous_drawn = Engine.get_frames_drawn()
	error_logger = EngineErrorLogger.new()
	OS.add_logger(error_logger)
	running = true
	identity = {engine = Engine.get_version_info(), user_dir = user_dir,
		application_user_args = Array(OS.get_cmdline_user_args()),
		startup_route = "technical_render_experiment" if config.has("dynamic_resolution_fps") else "normal_startup",
		cache_state = "fresh_process_os_cache_unknown", physics_hz = Engine.physics_ticks_per_second,
		instrumentation = "frames_diagnostics_pilot_v1", physical_presentation = "not_observed",
		profile_overrides = {first_flight_hint_seen = true, update_checks = false,
			window_mode = str(config.get("window_mode", "windowed")), master_volume = 0.0}}
	for key: String in ["max_fps", "vsync_mode", "render_scale", "dynamic_resolution_fps", "rc_track"]:
		if config.has(key): identity.profile_overrides[key] = config[key]
	identity.profile_overrides.merge(GodTestGraphics.select(DisplayPreferences.SHADOW_FILE_KEYS, config))
	if not paint_favorites.is_empty():
		identity.profile_overrides.paint_favorites = paint_favorites.duplicate()
		identity.profile_overrides.random_sky_on_start = false
	identity.graphics = graphics_profile.duplicate(true)
	if config.has("dynamic_resolution_fps"):
		identity.renderer_profile = RendererPreference.load_state().mode
	_event("startup_entered", {internal_scope = "after opt-in driver load; parent launch measured externally"})
	_begin("startup")
	phase.start_usec = started_usec
	if not await _wait_home(): return
	identity.effective_display = app.display_preferences.config.duplicate(true)
	if not _check_graphics("Home"): return
	if dynamic_resolution_fps > 0:
		var gpu := FlightDynamicResolution.supports(get_tree().root)
		if cadence_requested and (gpu or not FlightDynamicResolution.supports_compatibility(get_tree().root)):
			_fail("requested cadence requires an eligible Compatibility viewport without GPU completion feedback")
			return
		if not cadence_requested and not gpu:
			_fail("requested dynamic resolution needs completed GPU frames from the patched renderer")
			return
	_event("home_ready", {})
	await get_tree().process_frame
	if not running: return
	_event("home_draw_observed", {drawn = Engine.get_frames_drawn()})
	identity.runtime_display = _runtime_display()
	_end()
	if config.get("watch_frames", false):
		_begin("monitor_arm")
		if not await _wait_frame_watch(): return
		_end()
	if requested_phases == ["startup"] or requested_phases == ["startup", "shutdown"]:
		_finish(true)
		return
	if not await _observe_window_focus(): return
	var catalog: Script = load("res://app_state/aircraft_catalog.gd")
	var aircraft := str(config.aircraft)
	var rotor := aircraft in [HELI, DRONE]
	var activity_pilot := aircraft in CARS or aircraft == AIRSHIP or aircraft in BOATS or _is_flight_activity()
	if not rotor and not activity_pilot and (not catalog.is_player_selectable(aircraft) or not catalog.can_fly(aircraft) or catalog.is_rotorcraft(aircraft)):
		_fail("this runtime requires a supported player-selectable vehicle")
		return
	if rotor:
		var flight_phases := requested_phases.filter(func(value: Variant) -> bool: return str(value) not in ["startup", "selection", "home", "loading", "shutdown"])
		var camera := str(config.get("camera", "pilot"))
		if str(config.get("start", "")) != "runway" or str(config.get("landscape", "")) != "club_field" \
				or str(config.get("weather", "")) != "calm" or str(config.get("sky", "")) != "clear" \
				or str(config.get("time", "")) != "day" or config.has("dynamic_resolution_fps") \
				or str(config.get("entry", "")) != "continuous" \
				or flight_phases not in [[], ["rotor_takeoff"], ["rotor_takeoff", "rotor_hover"]] \
				or camera not in (["pilot", "fpv"] if aircraft == DRONE else ["pilot"]):
			_fail("rotor flight requires continuous Club Field pad takeoff then hover, calm/clear and a supported camera")
			return
	if activity_pilot:
		var maneuver := "car_drive" if aircraft in CARS else "airship_cruise"
		var valid_start := CAR_SPAWNS.has(config.start) if aircraft in CARS else str(config.start) == "airborne"
		var cameras := ["chase", "pilot", "orbit"]
		if aircraft in BOATS:
			var route: String = BOATS[aircraft]
			valid_start = config.start == "lake" and config.id in [route + "-oval", route + "-waves"]
			cameras = BOAT_VIEWS
			maneuver = "boat_oval"
		elif aircraft == GLIDER:
			cameras = ["pilot", "closeup"]
			maneuver = "glider_glide"
		elif aircraft in FLOATPLANES:
			valid_start = config.start == "lake"
			cameras = ["pilot", "chase"]
			maneuver = "floatplane_taxi"
		var allowed := ["startup", "selection", "loading", maneuver, "home", "shutdown"]
		if requested_phases.any(func(value: Variant) -> bool: return value not in allowed) \
				or not valid_start or config.landscape != "club_field" \
				or config.weather != "calm" or config.entry != "continuous" \
				or (config.has("dynamic_resolution_fps") and not cadence_requested) \
				or config.camera not in cameras or (aircraft == AIRSHIP and config.get("require_native", false)) \
				or (_is_flight_activity() and (config.time != "day" or config.sky != "clear" or config.get("require_native", false) \
					or config.has("dynamic_resolution_fps"))):
			_fail("incompatible vehicle activity profile")
			return
	if config.id == "corsair-fireworks":
		var route := ["startup", "selection", "loading"]
		if aircraft == HELI: route.append_array(["rotor_takeoff", "rotor_hover"])
		else: route.append("airship_cruise" if aircraft == AIRSHIP else "recover")
		route.append_array(["home", "shutdown"])
		if aircraft == DRONE or aircraft in CARS or config.start != ("runway" if aircraft == HELI else "airborne") \
				or config.entry != "continuous" or config.cycles != 1 or requested_phases != route \
				or config.get("fireworks") not in ["both", "bombs", "rockets"] or typeof(config.get("salvo")) != TYPE_BOOL \
				or config.get("firework_vfx") not in ["standard", "high", "reduced", "off"] or typeof(config.get("captures")) != TYPE_BOOL \
				or (config.captures and (DisplayServer.get_name() == "headless" or config.firework_vfx in ["reduced", "off"])):
			_fail("incompatible fireworks profile")
			return
		fireworks_script = load(research.path_join("fireworks.gd"))
		if fireworks_script == null:
			_fail("fireworks observer unavailable")
			return
	elif config.has("captures") and (not config.has("views") or typeof(config.captures) != TYPE_BOOL
			or (config.captures and ("club_pass" not in requested_phases or DisplayServer.get_name() == "headless"))):
		_fail("invalid club capture request")
		return
	if "club_pass" in requested_phases or config.has("views") or config.id == "stik-club":
		if config.id != "stik-club" or aircraft != "jensen-das-ugly-stik-60" or config.start != "runway" \
				or config.landscape != "club_field" or config.weather != "calm" or config.entry != "continuous" \
				or config.cycles != 1 or requested_phases not in [["startup", "selection", "home", "shutdown"],
					["startup", "selection", "loading", "home", "shutdown"],
					["startup", "selection", "loading", "club_pass", "home", "shutdown"]] \
				or (config.has("views") and (config.views != "club" or config.camera != "pilot")):
			_fail("incompatible club flight profile")
			return
	var pilot_path := "activity_pilot.gd" if activity_pilot else ("rotor_pilot.gd" if rotor else "pilot.gd")
	var pilot_script: Script = load(research.path_join(pilot_path))
	if pilot_script == null:
		_fail("benchmark pilot unavailable")
		return
	for index: int in int(config.get("cycles", 1)):
		cycle = index
		flight_lost = false
		_begin("selection")
		if not await _configure_home(): return
		_end()
		_begin("home")
		await _dwell(minf(2.0, float(config.get("sample_s", 10.0))))
		if not running: return
		_end()
		if requested_phases.all(func(value: Variant) -> bool: return str(value) in ["startup", "selection", "home", "shutdown"]):
			continue
		_begin("loading")
		if not await _load_flight(pilot_script): return
		_end()
		for raw_name: Variant in requested_phases:
			var name_value := str(raw_name)
			if name_value in ["startup", "home", "selection", "loading", "shutdown", "settings", "environment"]:
				continue
			_begin(name_value)
			if name_value in PILOT_PHASES:
				await _fly_phase(name_value)
			elif name_value == "pause":
				await _pause_phase()
			elif name_value in ["menu_settings", "menu_controls"]:
				await _menu_phase(name_value.trim_prefix("menu_"))
			else:
				_end("unsupported", "phase not implemented")
			if not running: return
			if not phase.is_empty(): _end()
		if requested_phases.has("settings"):
			_begin("settings")
			await _settings_phase()
			if not phase.is_empty(): _end()
		_begin("home")
		if not await _end_home(): return
		await _dwell(minf(2.0, float(config.get("sample_s", 10.0))))
		if not running: return
		_end()
		if requested_phases.has("environment"):
			_begin("environment")
			var previous_weather: String = str(config.get("weather", "calm"))
			var previous_time: String = str(config.get("time", "day"))
			config.weather = "steady" if previous_weather == "calm" else "calm"
			config.time = "night" if previous_time == "day" else "day"
			if not await _configure_home(): return
			_event("environment_next_flight", {weather = config.weather, time = config.time})
			if not await _load_flight(pilot_script): return
			await _dwell(minf(2.0, float(config.get("sample_s", 10.0))))
			if not running: return
			if not await _end_home(): return
			config.weather = previous_weather
			config.time = previous_time
			_end()
	_finish(true)


func _profile_is_owned(user_dir: String) -> bool:
	if config.has("isolated_user_dir"):
		# macOS ignores APPDATA/XDG_DATA_HOME. The external owner changes only the
		# name in a private frozen launch copy and records the exact fresh profile.
		var project_name := str(config.get("isolated_project_name", ""))
		var suffix := project_name.trim_prefix("OpenRC-GodTest-")
		if OS.get_name() != "macOS" or not project_name.begins_with("OpenRC-GodTest-") or suffix.length() != 32 or not suffix.is_valid_hex_number():
			return false
		if str(ProjectSettings.get_setting("application/config/name", "")) != project_name or bool(ProjectSettings.get_setting("application/config/use_custom_user_dir", false)):
			return false
		var expected := OS.get_data_dir().path_join("Godot/app_userdata").path_join(project_name).replace("\\", "/").simplify_path()
		return user_dir == expected and str(config.isolated_user_dir).replace("\\", "/").simplify_path() == expected
	var prefix := output_dir.trim_suffix("/") + "/"
	return user_dir.to_lower().begins_with(prefix.to_lower()) if OS.get_name() == "Windows" else user_dir.begins_with(prefix)


func _prepare_profile(profile_root: String = "user://") -> void:
	# Fresh isolated settings only. Product validators still load/apply these files.
	var settings_path := profile_root.path_join("settings.cfg")
	var display_path := profile_root.path_join("settings.cfg.display")
	if FileAccess.file_exists(settings_path) or FileAccess.file_exists(display_path):
		failure = "benchmark requires fresh run-owned settings"
		return
	if config.has("dynamic_resolution_fps") and config.get("graphics", "fixed") == "fixed":
		# Explicit fixed and adaptive controls share a deliberate renderer choice.
		# An Automatic High first-flight calibration otherwise owns the viewport before DRS.
		var mode := "high" if RenderingServer.get_current_rendering_method() == "forward_plus" else "standard"
		if FileAccess.file_exists(RendererPreference.OVERRIDE_PATH) or not RendererPreference.save_state({mode = mode}):
			failure = "cannot prepare the isolated renderer choice"
			return
	var settings := ConfigFile.new()
	settings.set_value("meta", "schema", 1)
	settings.set_value("ui", "language", "en")
	settings.set_value("ui", "first_flight_hint_seen", true)
	settings.set_value("updates", "check", false)
	# Use the saved Home choice. Opening the compact options window transfers
	# keyboard focus away from the monitored viewport on a headless display.
	if config.get("id") == "corsair-fireworks":
		settings.set_value("fireworks", str(config.aircraft), config.get("fireworks", ""))
	# A fresh Home picks a random livery before the pilot makes its selection.
	# Parked previews can keep those maps through the whole measurement.
	if config.has("paint"):
		# Switching a random Home sky back to Classic preserves the previous cloud motion.
		# Start with the stock sky and let the normal dialog apply the manifest preset and seed.
		settings.set_value("sky", "config", SkyConfig.defaults())
		settings.set_value("sky", "random_on_start", false)
		paint_favorites[Catalog.DEFAULT_ID] = ""
		paint_favorites[str(config.aircraft)] = str(config.paint)
		for vehicle: String in paint_favorites:
			settings.set_value("paint_favorites", vehicle, paint_favorites[vehicle])
	if settings.save(settings_path) != OK:
		failure = "cannot prepare isolated settings"
		return
	var display := ConfigFile.new()
	display.set_value("meta", "schema", 1)
	display.set_value("meta", "reconstruction_auto", true)
	var window_mode := str(config.get("window_mode", "windowed"))
	display.set_value("display", "window_mode", window_mode)
	var size_value: Array = config.get("resolution", [1920, 1080])
	var window_resolution := "auto" if window_mode == "borderless" else "%dx%d" % [int(size_value[0]), int(size_value[1])]
	display.set_value("display", "window_resolution", window_resolution)
	display.set_value("graphics", "scene_detail", str(config.get("scene_detail", "medium")))
	display.set_value("graphics", "reconstruction", "native")
	for key: String in DisplayPreferences.SHADOW_FILE_KEYS:
		if not config.has(key): continue
		if config[key] not in ShadowSettings.CHOICES[key]:
			failure = "invalid shadow override: " + key
			return
		display.set_value("shadows", DisplayPreferences.SHADOW_FILE_KEYS[key], config[key])
	if config.has("render_scale"):
		display.set_value("graphics", "render_scale", int(config.render_scale))
	elif dynamic_resolution_fps > 0:
		display.set_value("graphics", "render_scale", 100)
	if config.has("dynamic_resolution_fps"):
		display.set_value("graphics", "dynamic_resolution_fps", dynamic_resolution_fps)
	if config.has("rc_track"): display.set_value("graphics", "rc_track", str(config.rc_track))
	if config.has("max_fps"): display.set_value("graphics", "max_fps", int(config.max_fps))
	if config.has("vsync_mode"): display.set_value("graphics", "vsync_mode", str(config.vsync_mode))
	display.set_value("camera", "view", str(config.get("camera", "pilot")))
	display.set_value("camera", "auto_zoom", false)
	if config.get("id") == "corsair-fireworks":
		var mode := str(config.get("firework_vfx"))
		display.set_value("aircraft_lighting", "quality_source", "explicit")
		display.set_value("aircraft_lighting", "quality", "high" if mode == "high" else "standard")
		display.set_value("aircraft_lighting", "reduced_flashes", mode == "reduced")
		display.set_value("aircraft_lighting", "show_vfx", mode != "off")
	# Silent desk runs: mute the Master bus only; streams and mixing still run.
	display.set_value("audio", "master_volume", 0.0)
	if display.save(display_path) != OK:
		failure = "cannot prepare isolated display settings"
	elif str(config.get("graphics", "fixed")) == "automatic":
		_apply_automatic_graphics(display_path)
	OS.set_environment("OPENRC_SCENE_DETAIL", str(config.get("scene_detail", "medium")))


## GOD-13: use the complete policy; ownership/migration lists are not recommendation filters.
func _apply_automatic_graphics(path: String) -> void:
	var policy := _automatic_graphics_policy()
	var prepared := GodTestGraphics.prepare(path, config, policy.recommendation, policy.inputs)
	if not prepared.ok:
		failure = prepared.reason
		return
	graphics_profile = prepared.receipt
	graphics_profile.adapter = policy.inputs.adapter


func _automatic_graphics_policy() -> Dictionary:
	var adapter := RenderingServer.get_video_adapter_name()
	var viewport: Window = (Engine.get_main_loop() as SceneTree).root
	var screen := viewport.current_screen
	var size := DisplayServer.screen_get_size(screen)
	var usable := DisplayServer.screen_get_usable_rect(screen).size
	var requested_size: Array = config.get("resolution", [1920, 1080])
	var facts := {screen = size, usable = usable, cpu_threads = OS.get_processor_count(),
		arm64 = OS.has_feature("arm64"), forward_plus = RenderingServer.get_current_rendering_method() == "forward_plus",
		output_pixels = int(requested_size[0]) * int(requested_size[1]),
		dynamic_resolution_supported = FlightDynamicResolution.supports(viewport),
		compatibility_adaptation_supported = FlightDynamicResolution.supports_compatibility(viewport),
		metalfx_spatial_available = OS.get_name() == "macOS" and FlightDynamicResolution.Reconstruction.runtime_capabilities().metalfx_spatial}
	var bundle := AutoGraphicsPolicy.first_run(adapter, OS.get_name(), DisplayServer.screen_get_scale(screen),
		DisplayServer.screen_get_refresh_rate(screen), facts)
	var inputs := facts.duplicate(true)
	inputs.screen = [size.x, size.y]
	inputs.usable = [usable.x, usable.y]
	inputs.adapter = adapter
	inputs.os_name = OS.get_name()
	inputs.screen_scale = DisplayServer.screen_get_scale(screen)
	inputs.refresh_hz = DisplayServer.screen_get_refresh_rate(screen)
	return {recommendation = bundle, inputs = inputs}


func _check_graphics(context: String) -> bool:
	var overrides := GodTestGraphics.select(DisplayPreferences.SHADOW_FILE_KEYS, config)
	var mismatch := GodTestGraphics.mismatch(overrides, app.display_preferences.config)
	if not mismatch.is_empty():
		_fail("shadow settings differ at " + context + ": " + mismatch)
		return false
	if config.get("graphics", "fixed") != "automatic": return true
	var problem := GodTestGraphics.mismatch(graphics_profile.get("expected", {}), app.display_preferences.config)
	if not problem.is_empty():
		_fail("automatic graphics differ at " + context + ": " + problem)
		return false
	return true


func _wait_frame_watch() -> bool:
	var ready_path := output_dir.path_join("frame-watch.ready.json")
	var deadline := Time.get_ticks_usec() + 30000000
	while running and not FileAccess.file_exists(ready_path):
		if Time.get_ticks_usec() > deadline:
			_fail("frame watcher did not arm before aircraft selection")
			return false
		await get_tree().process_frame
	if not running: return false
	var ready: Variant = JSON.parse_string(FileAccess.get_file_as_string(ready_path))
	if not ready is Dictionary or ready.get("format") != "openrc-godtest-watch-ready-v1" or ready.get("run_id") != output_dir.get_file():
		_fail("frame watcher readiness does not match this owned run")
		return false
	identity.frame_watch = ready.duplicate(true)
	_event("frame_watch_armed", ready)
	return true


func _configure_home() -> bool:
	if not await _wait_home(): return false
	if not app.controllers.select_devices(-1, -1):
		_fail("ordinary keyboard selection was refused")
		return false
	var landscape := str(config.landscape)
	if not app.set_vehicle(str(config.aircraft)) or not app.set_landscape(landscape):
		_fail("Home refused aircraft or landscape; no fallback credited")
		return false
	# Changing landscapes can rebuild the Home backdrop under the loading screen.
	if not await _wait_home(true): return false
	if app.landscape_id != landscape or not is_instance_valid(app.home_scene) \
			or not app.home_scene.can_refresh_presentation(app.field_path, landscape):
		_fail("Home did not build the requested landscape")
		return false
	if config.has("paint"):
		var paint := str(config.paint)
		if not preload("res://render/vehicle_paint.gd").contains(str(config.aircraft), paint):
			_fail("unknown stock paint for the selected vehicle")
			return false
		app.set_livery(paint)
		if app.home.livery_id != paint:
			_fail("Home refused the requested paint")
			return false
	if config.aircraft != DRONE and config.aircraft not in BOATS and config.aircraft not in CARS and not _is_flight_activity() and not app.set_start_choice(str(config.start)):
		_fail("Home refused the requested start")
		return false
	var weather_id := str(config.get("weather", "calm"))
	var entries: Array = preload("res://environment/weather_presets.gd").entries()
	var preset_index := -1
	for index: int in entries.size():
		if str(entries[index].id) == weather_id: preset_index = index + 1
	if preset_index < 0:
		_fail("unknown weather preset")
		return false
	app.open_weather()
	await get_tree().process_frame
	if not running: return false
	var dialog: Node = app.weather_dialog
	if dialog == null:
		_fail("Home weather dialog was not opened")
		return false
	dialog.preset_picker.select(preset_index)
	dialog.preset_picker.item_selected.emit(preset_index)
	# Keep the preset's own turbulence seed: an edited seed is no longer an exact
	# preset, and the Mac native domain then refuses it (reference fallback).
	# The manifest seed drives the sky; identity.selection records both.
	dialog.sky_controls.select_preset(str(config.get("sky", "clear")))
	dialog.sky_controls.draft.seed = int(config.get("seed", 20261110))
	dialog.apply_button.pressed.emit()
	await get_tree().process_frame
	if not running: return false
	if app.weather_dialog != null or str(app.preferences.sky_config.preset) != str(config.get("sky", "clear")):
		_fail("weather/sky draft was refused")
		return false
	if not app.set_time_of_day(str(config.get("time", "day"))):
		_fail("Home time selection refused")
		return false
	var start := str(app.home.start_choice)
	if str(config.aircraft) == DRONE: start = "pad"
	if config.aircraft in CARS or config.aircraft in BOATS or _is_flight_activity(): start = str(config.start)
	identity.selection = {aircraft = str(app.home.selected_id()), start = start,
		landscape = str(app.landscape_id), time = str(app.preferences.time_of_day),
		weather = app.preferences.weather_config.duplicate(true), sky = app.preferences.sky_config.duplicate(true),
		home_preparation = app.home_flight_prefetch_mode}
	if fireworks_script != null:
		if not app.home.fireworks.offered() or app.home.fireworks.launch_choice() != config.fireworks:
			_fail("Home refused the requested firework load")
			return false
		identity.selection.fireworks = app.home.fireworks.launch_choice()
	_event("selection_accepted", identity.selection)
	return true


func _load_flight(pilot_script: Script) -> bool:
	if _is_vehicle_activity():
		return await _load_activity(pilot_script)
	_event("fly_requested", {})
	app.home.fly_button.pressed.emit()
	var deadline := Time.get_ticks_usec() + int(float(config.get("phase_timeout_s", 180)) * 1000000)
	while running:
		if is_instance_valid(app.flight) and app.flight.session != null and not app._loading_active:
			break
		if Time.get_ticks_usec() > deadline:
			_fail("Home-to-flight loading timed out")
			return false
		await get_tree().process_frame
	if not running: return false
	var session: Node = app.flight.session
	if not _check_graphics("flight ready"): return false
	if not session.is_flyable() or session.radio.connected:
		_fail("flight is not flyable through the selected keyboard")
		return false
	var selected_aircraft := str(config.aircraft)
	var flight_aircraft := str(app.flight.aircraft_id)
	var model_aircraft := str(session.aircraft.get("id", "")) if selected_aircraft == HELI else str(session.aircraft.get("model", {}).get("id", ""))
	if flight_aircraft != selected_aircraft or model_aircraft != selected_aircraft:
		_fail("loaded flight/model aircraft does not match the selected aircraft")
		return false
	identity.flight_aircraft = {requested = selected_aircraft, flight = flight_aircraft, model = model_aircraft}
	if config.has("paint"):
		var model: Node = app.flight._airplane.get("root")
		if not is_instance_valid(model) or model.get_meta("vehicle_paint", "") != config.paint or app.flight.livery != config.paint:
			_fail("loaded aircraft paint differs from the requested stock paint")
			return false
		identity.flight_aircraft.paint = str(model.get_meta("vehicle_paint"))
	var ready := {tick = session.sim.tick, paused = session.sim.paused, holds = session.holds.keys()}
	var loading: Dictionary = app.last_flight_loading
	if loading.get("status") == "ready" and int(loading.get("accepted_usec", -1)) >= int(phase.start_usec):
		ready.loading = loading
	_event("flight_ready", ready)
	# Staged helicopter launches open the normal flight menu before the first tick.
	if selected_aircraft == HELI and session.sim.tick == 0 and session.holds.keys() == ["menu"] \
			and app.screens.is_top("pause") and app.pause_menu != null and not app._loading_focus_lost \
			and app.window_focus_probe.call() and _usable_menu_button(app.pause_menu.continue_button):
		app.pause_menu.continue_button.pressed.emit()
		_event("helicopter_continue_requested", {tick = session.sim.tick})
	if session.sim.paused or not session.holds.is_empty():
		if not DisplayServer.window_is_focused(get_window().get_window_id()):
			_fail("flight became ready paused: the app window is not focused; unlock the desktop and keep the app in front")
		else:
			_fail("flight became ready with an unexpected pause or hold")
		return false
	if str(config.get("entry", "continuous")) == "isolated" and requested_phases.any(func(value: Variant) -> bool: return str(value) in ["approach", "landing", "stop"]):
		if not _prepare_isolated_approach(session): return false
	pilot = pilot_script.new()
	var scenery: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/scenery/default.json"))
	var configured: Variant = pilot.configure(session, app.flight.field, scenery if scenery is Dictionary else {}, config)
	if not configured is Dictionary or not configured.get("ok", false):
		_fail("pilot configuration refused: " + str(configured))
		return false
	identity.pilot = {source_sha256 = FileAccess.get_sha256(pilot.get_script().resource_path), profile = configured.duplicate(true)}
	if "club_pass" in requested_phases:
		var directory: String = pilot.get_script().resource_path.get_base_dir()
		identity.pilot.club_sha256 = FileAccess.get_sha256(directory.path_join("club_pass.gd"))
		if config.has("views"):
			identity.pilot.views_sha256 = FileAccess.get_sha256(directory.path_join("club_views.gd"))
			if config.get("captures", true):
				identity.pilot.capture_sha256 = FileAccess.get_sha256(directory.path_join("club_capture.gd"))
	bound_session = session
	bound_activity = app.flight
	original_reader = session.read_raw
	original_shell_reader = app._keyboard_reader
	app._keyboard_reader = pilot.read_raw
	session.read_raw = pilot.read_raw
	session.crash_auto_restart = false
	if app.flight._rig != null and not app.flight._rig.set_view(str(config.get("camera", "pilot"))):
		_fail("requested flight camera refused")
		return false
	identity.backend = session.stage_backend_identity()
	identity.physics = session.stage_backend_status() if session.has_method("stage_backend_status") else identity.backend
	if not _check_rc_track(session): return false
	identity.field = {path = str(app.field_path), sha256 = FileAccess.get_sha256(str(app.field_path))}
	identity.scenery_sha256 = FileAccess.get_sha256("res://data/scenery/default.json")
	identity.initial_state = Array(session.sim.state)
	identity.effective_weather = session.weather_configuration()
	identity.effective_lighting = app.flight.lighting_config.duplicate(true)
	identity.effective_sky = app.flight.sky_config.duplicate(true) if "sky_config" in app.flight else {source = "rotorcraft_default", requested = str(config.get("sky", "clear"))}
	identity.camera = {view = str(app.flight._rig.view), auto_zoom = app.flight._rig.auto_zoom,
		fov_deg = app.flight.get_viewport().get_camera_3d().fov if app.flight.get_viewport().get_camera_3d() != null else null}
	flight_outcome = "in_progress"
	_event("flight_interactive", {tick = session.sim.tick})
	await get_tree().process_frame
	if not running: return false
	_event("flight_draw_observed", {drawn = Engine.get_frames_drawn()})
	return true


## NK-15b: which terrain the flight really has. A default menu flight at Club carries the RC circuit.
func _check_rc_track(session: Node) -> bool:
	var installed := ""
	if session.has_method("rc_track_identity"): installed = str(session.rc_track_identity())
	elif config.aircraft == DRONE: installed = RcTrack.identity(session.options.get("rc_track", {}))
	else: return true
	identity.rc_track = {requested = str(config.get("rc_track", "default")), identity = installed}
	if config.has("rc_track") and (config.rc_track != "off") == installed.is_empty():
		_fail("the RC circuit differs from the requested rc_track=" + str(config.rc_track))
		return false
	return true


## Home owns the exclusive activity slot, simulator and physics process for all activity families.
func _is_vehicle_activity() -> bool:
	var vehicle := str(config.get("aircraft", ""))
	return vehicle in CARS or vehicle in BOATS or vehicle in [AIRSHIP, DRONE] or _is_flight_activity()


func _is_flight_activity() -> bool:
	var vehicle := str(config.get("aircraft", ""))
	return vehicle == GLIDER or vehicle in FLOATPLANES


func _activity_menu(activity: Node) -> bool:
	if config.aircraft in BOATS: return activity.session.paused
	return activity.dashboard.menu_visible if config.aircraft in CARS else activity.hud.menu_visible


func _load_activity(pilot_script: Script) -> bool:
	_event("fly_requested", {})
	if config.aircraft in BOATS:
		if app.home.boat_waves != str(config.id).ends_with("-waves"):
			app.home.start_button.pressed.emit()
		if app.home.fly_button.disabled or app.home.boat_waves != str(config.id).ends_with("-waves"):
			_fail("Home did not offer the requested Club lake setup")
			return false
	app.home.fly_button.pressed.emit()
	while running:
		if is_instance_valid(app.ground_vehicle) and app.ground_vehicle.session != null and not app._loading_active:
			break
		if _phase_expired():
			_fail("Home-to-activity loading timed out for " + str(config.aircraft))
			return false
		await get_tree().process_frame
	if not running: return false
	var activity: Node = app.ground_vehicle
	var session: Node = activity.session
	if not _check_graphics("activity ready"): return false
	if _is_flight_activity(): return await _load_flight_activity(pilot_script, activity, session)
	if not session.prepared or not str(session.error if config.aircraft in BOATS else session.fault_reason).is_empty():
		_fail("activity session failed to prepare")
		return false
	var start: String
	if config.aircraft in BOATS:
		if not _prepare_boat(activity, session): return false
		start = "lake"
	elif config.aircraft in CARS:
		if not _prepare_car(activity, session): return false
		start = str(session.spawn_id)
	elif config.aircraft == AIRSHIP:
		if not _prepare_airship(activity, session): return false
		start = str(session.options.start)
	else:
		if str(activity.vehicle_id) != DRONE or str(session.options.get("data_path", "")) != "res://data/multirotors/openrc-fpv5-x1.json" \
				or activity.input.radio.connected or activity.scripted_pilot.is_valid():
			_fail("the selected drone did not reach its normal keyboard Ready menu")
			return false
		start = str(session.options.start)
		identity.flight_aircraft = {requested = DRONE, flight = str(activity.vehicle_id), model = DRONE,
			model_variant = str(session.data.identity.variant), data_sha256 = session.source_sha256}
		identity.backend = {backend = "gdscript_reference", source = "multirotor activity"}
		identity.physics = session.identity()
		if not _check_rc_track(session): return false
		identity.effective_weather = {source = "multirotor session", wind = identity.physics.wind}
		for _index: int in 3:
			if activity.view.view_name() == config.camera: break
			activity.view.cycle_view()
		identity.camera = {view = activity.view.view_name(), fov_deg = activity.camera.fov}
	if not session.paused or not _activity_menu(activity) or identity.camera.view != config.camera:
		_fail("activity Ready menu or selected camera did not match the request")
		return false
	if config.aircraft != DRONE and ((config.aircraft not in BOATS and activity.field_path != app.field_path) or activity.sky_config.preset != config.sky \
			or int(activity.sky_config.seed) != int(config.seed) or app.preferences.time_of_day != config.time):
		_fail("vehicle activity environment differs from the requested Home selection")
		return false
	if config.get("require_native", false) and identity.backend.get("backend") != "native":
		_fail("the selected vehicle session did not load a native physics backend")
		return false
	_event("flight_ready", {tick = session.sim.tick, paused = session.paused, start = start})
	pilot = pilot_script.new()
	var configured: Variant = pilot.configure(session, activity._field if config.aircraft in BOATS else activity.field, {}, config)
	if not configured is Dictionary or not configured.get("ok", false):
		_fail("pilot configuration refused: " + str(configured))
		return false
	identity.pilot = {source_sha256 = FileAccess.get_sha256(pilot.get_script().resource_path), profile = configured.duplicate(true)}
	bound_session = session
	bound_activity = activity
	if config.aircraft in CARS:
		car_damage_stage = str(session.damage_visual_state().get("stage", ""))
		session.event_added.connect(_on_car_event)
		activity.scripted_controls = pilot.car_controls
	elif config.aircraft == AIRSHIP:
		activity.scripted_sticks = pilot.airship_sticks
	elif config.aircraft in BOATS:
		activity.scripted_sticks = pilot.boat_sticks
	else:
		original_reader = activity.input.read_keys
		activity.input.read_keys = pilot.read_raw
	identity.field = {path = str(app.field_path), sha256 = FileAccess.get_sha256(str(app.field_path))}
	identity.scenery_sha256 = FileAccess.get_sha256("res://data/scenery/default.json")
	identity.initial_state = Array(session.sim.state)
	identity.effective_lighting = activity.lighting_config.duplicate(true)
	identity.effective_sky = activity.sky_config.duplicate(true)
	if config.aircraft != DRONE:
		var conditions: Script = load("res://render/world/conditions.gd")
		var resolved: Dictionary = conditions.resolve()
		var time_choice := str(config.time)
		var expected_preset := str(conditions.FLOWING.get(time_choice, {}).get("preset", time_choice))
		if bool(resolved.time_of_day) != (time_choice != "day") or (time_choice != "day" and resolved.preset != expected_preset):
			_fail("vehicle activity world conditions differ from the requested time")
			return false
		identity.world_conditions = resolved
	if DisplayServer.get_name() != "headless":
		var ready_drawn := Engine.get_frames_drawn()
		while running and Engine.get_frames_drawn() < ready_drawn + 2:
			if _phase_expired():
				_fail("activity Ready screen did not draw before the loading deadline")
				return false
			await get_tree().process_frame
		if not running: return false
		_event("drone_ready_draw_observed" if config.aircraft == DRONE else "activity_ready_draw_observed",
			{drawn = Engine.get_frames_drawn()})
	if config.aircraft in BOATS:
		session.set_pause(false)
		if not session.arm(0.0, 0.0):
			_fail("boat refused neutral arming")
			return false
	else:
		activity.handle_action("resume")
	if session.paused or _activity_menu(activity):
		_fail("activity Ready menu refused Continue")
		return false
	flight_outcome = "in_progress"
	_event("flight_interactive", {tick = session.sim.tick, start = start})
	await get_tree().process_frame
	if not running: return false
	identity.camera.fov_deg = activity.camera.fov
	_event("flight_draw_observed", {drawn = Engine.get_frames_drawn()})
	return true


## The glider and the Heron pause an ordinary FlightSession instead of showing a Ready menu.
func _load_flight_activity(pilot_script: Script, activity: Node, session: Node) -> bool:
	var vehicle := str(config.aircraft)
	var data_path := "res://data/aircraft/glider/glider_trainer.json" if vehicle == GLIDER \
		else "res://data/floatplanes/%s.json" % vehicle.replace("-", "_")
	if not session.sim.paused: session.sim.set_paused(true)
	if not str(activity.startup_error).is_empty() or activity.vehicle_id != vehicle or not session.is_flyable() \
			or session.sim.tick != 0 or session.radio.connected or not session.crash.is_empty():
		_fail("expected the selected vehicle paused before its first tick with keyboard input")
		return false
	identity.flight_aircraft = {requested = vehicle, flight = str(activity.vehicle_id),
		model = str(session.aircraft.model.id), data_sha256 = FileAccess.get_sha256(data_path)}
	if vehicle == GLIDER: activity.inspect = config.camera == "closeup"
	elif config.camera == "chase": activity._cycle_camera()
	var view: String = ("closeup" if activity.inspect else "pilot") if vehicle == GLIDER else ("chase" if activity._following else "pilot")
	identity.camera = {view = view, fov_deg = activity.camera.fov}
	identity.backend = session.stage_backend_identity()
	identity.physics = session.stage_backend_status()
	identity.physics.start = "airborne" if vehicle == GLIDER else "lake"
	identity.effective_weather = session.weather_configuration()
	identity.effective_lighting = {source = "glider training field" if vehicle == GLIDER else "Club lake", requested = str(config.time)}
	identity.effective_sky = {source = identity.effective_lighting.source, requested = str(config.sky)}
	identity.field = {path = str(app.field_path), sha256 = FileAccess.get_sha256(str(app.field_path))}
	identity.scenery_sha256 = FileAccess.get_sha256("res://data/scenery/default.json")
	identity.initial_state = Array(session.sim.state)
	_event("flight_ready", {tick = session.sim.tick, paused = true, start = config.start})
	pilot = pilot_script.new()
	var configured: Dictionary = pilot.configure(session, {}, {}, config)
	if not configured.get("ok", false):
		_fail("pilot configuration refused: " + str(configured))
		return false
	identity.pilot = {source_sha256 = FileAccess.get_sha256(pilot.get_script().resource_path), profile = configured.duplicate(true)}
	bound_session = session
	bound_activity = activity
	original_reader = session.read_raw
	session.read_raw = pilot.read_raw
	session.resume()
	if session.sim.paused:
		_fail("the selected vehicle refused to start: " + str(session.pause_reason))
		return false
	flight_outcome = "in_progress"
	_event("flight_interactive", {tick = session.sim.tick, start = config.start})
	await get_tree().process_frame
	if not running: return false
	_event("flight_draw_observed", {drawn = Engine.get_frames_drawn()})
	return true


func _prepare_boat(activity: Node, session: Node) -> bool:
	if activity.vehicle_id != config.aircraft or activity.energy_option != 0 or activity._pilot.radio.connected or activity.scripted_sticks.is_valid() \
			or activity.waves != str(config.id).ends_with("-waves") or activity.waves == session.lake.waves.is_empty() \
			or not session.launch(true):
		_fail("expected the selected boat on the requested Club oval with default energy and keyboard input")
		return false
	session.set_pause(true)
	activity._sync_lake()
	activity._view = BOAT_VIEWS.find(config.camera)
	var model: Dictionary = session.sim.model.identity
	identity.camera = {view = BOAT_VIEWS[activity._view], fov_deg = activity.camera.fov}
	identity.flight_aircraft = {requested = config.aircraft, flight = activity.vehicle_id, model = model.vehicle, data_sha256 = model.data}
	if config.has("paint"):
		var installed := str(activity.visual.get_meta("vehicle_paint", ""))
		if activity.vehicle_skin != config.paint or installed != config.paint or activity.visual.has_meta("vehicle_paint_fallbacks"):
			_fail("loaded boat paint differs from the requested finish or uses fallback textures")
			return false
		identity.flight_aircraft.paint = installed
	identity.backend = {backend = "native" if model.hull == "native" else "gdscript_reference", source = "boat hull"}
	identity.physics = model.duplicate(true)
	if Manta.is_manta(config.aircraft):
		if session.spec != Manta.configuration(config.aircraft) or model.vehicle != config.aircraft:
			_fail("loaded Manta drive or energy setup differs")
			return false
		if session.spec.nitro:
			identity.physics.tank_ml = session.spec.capacity
		else:
			identity.physics.pack_ah = session.spec.capacity
	identity.physics.waves = activity.waves
	identity.physics.effects = activity.enable_effects and activity.visual.effects_enabled
	identity.physics.spray = identity.physics.effects and activity.visual.spray_enabled
	identity.effective_weather = {source = "Club lake", waves = activity.waves}
	return true


func _prepare_car(activity: Node, session: Node) -> bool:
	if activity.name != &"GroundVehicleActivity" or activity.vehicle_id != config.aircraft or activity.use_practice_fixture \
			or activity.scripted_controls.is_valid() or not session.paused or not activity.dashboard.menu_visible:
		_fail("expected the selected stock car in its Club Field garage")
		return false
	if activity.controller_registry.selected_device_id("flight") != -1:
		activity.select_driving_device(-1)
	if activity.controller_registry.selected_device_id("flight") != -1:
		_fail("garage keyboard selection refused")
		return false
	var spawn := str(CAR_SPAWNS[config.start])
	activity.dashboard.spawn_selected.emit(spawn)
	var physics: Dictionary = session.identities_snapshot()
	var expected := "mt8-bisonte-electric-4wd-estimate-v1" if config.aircraft == "mt8-bisonte" else str(config.aircraft)
	if session.spawn_id != spawn or physics.vehicle_id != config.aircraft or physics.model.id != expected:
		_fail("garage did not prepare the requested car model at " + spawn)
		return false
	identity.flight_aircraft = {requested = str(config.aircraft), flight = str(activity.vehicle_id),
		model = str(physics.model.id), data_sha256 = str(physics.model.sha256)}
	physics.spawn_id = str(session.spawn_id)
	physics.solver = session._solver_identity()
	identity.physics = physics
	identity.backend = physics.solver.backend_identity.duplicate(true)
	identity.effective_weather = {source = "ground vehicle course", wind_model = "none"}
	for _index: int in 5:
		if activity._lens_view() == config.camera: break
		activity.handle_action("camera")
	identity.camera = {view = activity._lens_view(), fov_deg = activity.camera.fov}
	return true


func _prepare_airship(activity: Node, session: Node) -> bool:
	var flight_id := str(activity.DATA_PATH).get_file().get_basename()
	if activity.name != &"AirshipActivity" or flight_id != AIRSHIP or not activity.workshop_trial.is_empty() \
			or session.data.get("id") != AIRSHIP or session.options.start != "air" or float(session.options.wind_speed_mps) != 0.0 \
			or activity.input.radio.connected or activity.scripted_sticks.is_valid() or not session.crash.is_empty() or app._loading_focus_lost:
		_fail("expected a healthy stock blimp on its airborne release in calm air")
		return false
	# Focused Home launches resume the blimp automatically. Set up the run in its normal pause menu.
	if not session.paused: activity._open_menu("GOD TEST")
	var views: Array = activity._rig.available_views()
	var index := views.find(config.camera)
	if index >= 0:
		activity.hud.select_choice("camera", index)
		activity._option_selected("camera", index)
	identity.camera = {view = str(activity._rig.view), fov_deg = activity.camera.fov}
	identity.flight_aircraft = {requested = str(config.aircraft), flight = flight_id,
		model = str(session.data.id), data_sha256 = str(session.source_sha256)}
	identity.physics = session.identity()
	identity.backend = {backend = "gdscript_reference", source = "airship session", law = identity.physics.law}
	identity.effective_weather = {source = "airship session", wind_ned = identity.physics.wind_ned}
	return true


func _fly_phase(name_value: String) -> void:
	if flight_lost or not is_instance_valid(bound_session) or pilot == null:
		_end("failed", "earlier flight loss; phase was not flown")
		return
	if name_value == "club_pass" and config.get("views") == "club" and DisplayServer.get_name() != "headless":
		var script: Script = load(pilot.get_script().resource_path.get_base_dir().path_join("club_views.gd"))
		if script == null:
			_fail("club camera sequence unavailable")
			return
		club_views = script.new()
		club_views.start(bound_activity, output_dir, config.get("captures", true))
	var accepted: Dictionary = pilot.begin_phase(name_value)
	if not accepted.get("ok", false):
		_end("unsupported", str(accepted.get("reason", "pilot refused phase")))
		return
	if fireworks_script != null and name_value != "rotor_takeoff":
		fireworks = fireworks_script.new()
		add_child(fireworks)
		fireworks.start(bound_activity, config)
	while running:
		if fireworks != null and not fireworks.reason.is_empty():
			_end("failed", fireworks.reason)
			return
		if not _healthy_flight():
			phase.pilot = pilot.observe() if pilot != null else {}
			_end("failed", last_flight_problem)
			return
		var observation: Dictionary = pilot.observe()
		phase.pilot = observation
		if club_views != null:
			club_views.update(pilot.club.stage, bound_session.sim.tick, bound_session.sim.state[1] - pilot.club.east)
			if not club_views.reason.is_empty():
				_end("failed", club_views.reason)
				return
		if observation.get("done", false) and (fireworks == null or fireworks.done):
			var deadline := Time.get_ticks_msec() + 500
			while running and club_views != null and club_views.draining():
				if Time.get_ticks_msec() >= deadline or _phase_expired(): break
				await get_tree().process_frame
			if not running: return
			phase.pilot = observation
			return
		if _phase_expired():
			_end("failed", "phase wall deadline reached")
			return
		await get_tree().process_frame


func _menu_phase(screen_name: String) -> void:
	if flight_lost or not _healthy_flight():
		_end("failed", "no usable continuous flight for " + screen_name + ": " + (last_flight_problem if not last_flight_problem.is_empty() else "earlier flight loss"))
		return
	app.open_pause()
	await get_tree().process_frame
	if not running: return
	if not _same_bound_session() or app.pause_menu == null or not bound_session.sim.paused or not app.screens.is_top("pause"):
		_end("failed", "normal pause was not established before " + screen_name)
		return
	var tick: int = bound_session.sim.tick
	var state: PackedFloat64Array = bound_session.sim.state.duplicate()
	var aux: PackedFloat64Array = bound_session.sim.aux.duplicate()
	var continuous: PackedFloat64Array = bound_session.sim.continuous.duplicate()
	var modes: PackedInt64Array = bound_session.sim.modes.duplicate()
	_event("menu_open_requested", {screen = screen_name, tick = tick})
	if screen_name == "settings":
		if not _usable_menu_button(app.pause_menu.settings_button):
			_end("failed", "settings button is not available from pause")
			return
		app.pause_menu.settings_button.pressed.emit()
	else:
		if not _usable_menu_button(app.pause_menu.controls_button):
			_end("failed", "controls button is not available from pause")
			return
		app.pause_menu.controls_button.pressed.emit()
	await get_tree().process_frame
	if not running: return
	var screen: Node = app.screens.get_screen(screen_name)
	if screen == null or not app.screens.is_top(screen_name):
		_end("failed", "menu did not open: " + screen_name)
		return
	_event("menu_opened", {screen = screen_name, tick = bound_session.sim.tick})
	await _dwell(float(config.get("pause_s", 5)))
	if not running: return
	if not _same_bound_session():
		_end("failed", "flight session changed while menu was open")
		return
	phase.menu_screen = screen_name
	phase.pause_tick_invariant = bound_session.sim.tick == tick
	phase.pause_state_invariant = bound_session.sim.state == state and bound_session.sim.aux == aux and bound_session.sim.continuous == continuous and bound_session.sim.modes == modes
	if not phase.pause_tick_invariant or not phase.pause_state_invariant or not app.screens.is_top(screen_name):
		_end("failed", "paused state or menu ownership changed in " + screen_name)
		return
	if screen_name == "settings": screen.close()
	else: screen.request_close()
	await get_tree().process_frame
	if not running: return
	if not _same_bound_session() or not app.screens.is_top("pause") or app.pause_menu == null or not bound_session.sim.paused:
		_end("failed", "menu close did not restore pause: " + screen_name)
		return
	_event("menu_closed", {screen = screen_name, tick = bound_session.sim.tick})
	await _resume_after_pause(tick, minf(2.0, float(config.get("sample_s", 10))), "menu_resume_tick_observed", {screen = screen_name})


func _pause_phase() -> void:
	if flight_lost or not _healthy_flight():
		_end("failed", "no usable continuous flight for pause: " + (last_flight_problem if not last_flight_problem.is_empty() else "earlier flight loss"))
		return
	_event("pause_requested", {})
	app.open_pause()
	await get_tree().process_frame
	if not running: return
	if not _same_bound_session() or app.pause_menu == null or not app.screens.is_top("pause") or not bound_session.sim.paused:
		_end("failed", "normal pause menu did not pause")
		return
	var tick: int = bound_session.sim.tick
	var state: PackedFloat64Array = bound_session.sim.state.duplicate()
	var aux: PackedFloat64Array = bound_session.sim.aux.duplicate()
	var continuous: PackedFloat64Array = bound_session.sim.continuous.duplicate()
	var modes: PackedInt64Array = bound_session.sim.modes.duplicate()
	var acknowledged := Time.get_ticks_usec()
	_event("pause_acknowledged", {tick = tick})
	await _dwell(float(config.get("pause_s", 5)))
	if not running: return
	if not _same_bound_session() or app.pause_menu == null or not app.screens.is_top("pause") or not bound_session.sim.paused:
		_end("failed", "pause or flight ownership changed while paused")
		return
	phase.pause_hold_seconds = float(Time.get_ticks_usec() - acknowledged) / 1000000.0
	phase.pause_tick_invariant = bound_session.sim.tick == tick
	phase.pause_state_invariant = bound_session.sim.state == state and bound_session.sim.aux == aux and bound_session.sim.continuous == continuous and bound_session.sim.modes == modes
	if not phase.pause_tick_invariant or not phase.pause_state_invariant:
		_end("failed", "physical state advanced during expected pause")
		return
	_event("resume_requested", {tick = tick})
	await _resume_after_pause(tick, minf(5.0, float(config.get("sample_s", 10))), "resume_tick_observed")


func _wait_for_lighting(dialog: Node) -> bool:
	while running and is_instance_valid(dialog) and app.time_of_day_dialog == dialog and dialog.preparing_lighting:
		if _phase_expired():
			# Withdraw the draft before returning Home. A late worker result
			# must not commit after this phase has been recorded as failed.
			app.close_time_of_day()
			_end("failed", "paused aircraft lighting preparation timed out")
			return false
		await get_tree().process_frame
	return running


func _settings_phase() -> void:
	if flight_lost or not _healthy_flight():
		_end("failed", "no usable flight for paused lighting transition: " + (last_flight_problem if not last_flight_problem.is_empty() else "earlier flight loss"))
		return
	app.open_pause()
	await get_tree().process_frame
	if not running: return
	if not _same_bound_session() or app.pause_menu == null or not app.screens.is_top("pause") or not bound_session.sim.paused:
		_end("failed", "normal pause was not established before lighting settings")
		return
	var tick: int = bound_session.sim.tick
	var state: PackedFloat64Array = bound_session.sim.state.duplicate()
	var aux: PackedFloat64Array = bound_session.sim.aux.duplicate()
	var continuous: PackedFloat64Array = bound_session.sim.continuous.duplicate()
	var modes: PackedInt64Array = bound_session.sim.modes.duplicate()
	app.open_time_of_day()
	await get_tree().process_frame
	if not running: return
	var dialog: Node = app.time_of_day_dialog
	if dialog == null:
		_end("failed", "paused visual settings unavailable")
		return
	# Exercise the real preset picker and Apply signal, retaining product validation.
	var night_only: bool = dialog.night_only
	if night_only:
		dialog.controls.field_lighting_picker.select(1)
		dialog.controls.field_activation_picker.select(1)
	else:
		dialog.controls.preset_picker.select(5)
		dialog.controls.preset_picker.item_selected.emit(5)
	dialog.sky_controls.select_preset("overcast")
	dialog.apply_button.pressed.emit()
	if not await _wait_for_lighting(dialog): return
	await get_tree().process_frame
	if not running: return
	if not _same_bound_session() or app.time_of_day_dialog != null or str(app.flight.sky_config.preset) != "overcast":
		if is_instance_valid(dialog) and app.time_of_day_dialog == dialog:
			app.close_time_of_day()
		_end("failed", "paused lighting transition was refused")
		return
	_event("lighting_applied", {lighting = app.flight.lighting_config, sky = app.flight.sky_config,
		night_options = app.flight.night_options, night_only = night_only})
	await _dwell(1.0)
	if not running: return
	if not _same_bound_session():
		_end("failed", "flight session changed while lighting settings were open")
		return
	phase.pause_tick_invariant = bound_session.sim.tick == tick
	phase.pause_state_invariant = bound_session.sim.state == state and bound_session.sim.aux == aux and bound_session.sim.continuous == continuous and bound_session.sim.modes == modes
	if app.pause_menu == null or not app.screens.is_top("pause") or not bound_session.sim.paused or not phase.pause_tick_invariant or not phase.pause_state_invariant:
		_end("failed", "lighting settings did not preserve the paused flight")
		return
	await _resume_after_pause(tick, minf(2.0, float(config.get("sample_s", 10))), "settings_resume_tick_observed")


func _usable_menu_button(button: BaseButton) -> bool:
	return is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled


func _resume_after_pause(tick: int, dwell_seconds: float, event_name: String, event_data: Dictionary = {}) -> bool:
	if app.pause_menu == null or not _usable_menu_button(app.pause_menu.continue_button):
		_end("failed", "pause Continue button is not available")
		return false
	pilot.release_for_menu()
	app.pause_menu.continue_button.pressed.emit()
	return await _observe_resumed_flight(tick, dwell_seconds, event_name, event_data)


func _observe_resumed_flight(pause_tick: int, dwell_seconds: float, event_name: String, event_data: Dictionary = {}) -> bool:
	var resumed := Time.get_ticks_usec()
	while running:
		if not _healthy_flight():
			_end("failed", "flight, pilot or screen ownership was lost after Continue: " + last_flight_problem)
			return false
		var tick: int = bound_session.sim.tick
		if tick < pause_tick:
			_end("failed", "simulation tick regressed after Continue")
			return false
		if tick > pause_tick: break
		if Time.get_ticks_usec() - resumed > 5000000:
			_end("failed", "Continue did not resume simulation")
			return false
		await get_tree().process_frame
	if not running: return false
	phase.resume_to_tick_ms = float(Time.get_ticks_usec() - resumed) / 1000.0
	var first_tick: int = bound_session.sim.tick
	var last_tick := first_tick
	var last_progress := Time.get_ticks_usec()
	var event := event_data.duplicate()
	event.tick = first_tick
	_event(event_name, event)
	var deadline := Time.get_ticks_usec() + int(maxf(0.0, dwell_seconds) * 1000000)
	while running and Time.get_ticks_usec() < deadline:
		if not _healthy_flight():
			_end("failed", "flight, pilot or screen ownership was lost during resumed flight: " + last_flight_problem)
			return false
		var tick: int = bound_session.sim.tick
		if tick < last_tick:
			_end("failed", "simulation tick regressed during resumed flight")
			return false
		if tick > last_tick:
			last_tick = tick
			last_progress = Time.get_ticks_usec()
		elif Time.get_ticks_usec() - last_progress > 5000000:
			_end("failed", "simulation stopped advancing during resumed flight")
			return false
		await get_tree().process_frame
	if not running: return false
	if not _healthy_flight():
		_end("failed", "flight, pilot or screen ownership was lost at the end of resumed flight: " + last_flight_problem)
		return false
	if bound_session.sim.tick <= first_tick or bound_session.sim.tick < last_tick:
		_end("failed", "simulation did not advance continuously after Continue")
		return false
	phase.resume_observed_ticks = bound_session.sim.tick - first_tick
	return true


func _end_home() -> bool:
	var healthy := _healthy_flight()
	if not running: return false
	var accident := flight_lost
	if not healthy:
		# A flight outcome (accident, pilot deadline, pause) is recorded on its phase;
		# the Home return and later cycles still run. Instrumentation faults sealed above.
		phase.flight_problem_before_home = last_flight_problem
		_event("home_requested_after_problem", {problem = last_flight_problem, accident = accident})
	var activity := bound_activity
	_unbind()
	if config.aircraft in BOATS and is_instance_valid(activity):
		activity.session.set_pause(true)
		activity.home_requested.emit()
	elif _is_flight_activity() and is_instance_valid(activity):
		activity.session.sim.set_paused(true)
		activity.home_requested.emit()
	elif _is_vehicle_activity() and is_instance_valid(activity):
		if config.aircraft in CARS:
			activity.open_garage()
		else:
			activity._open_menu("Returning Home")
		# The normal menu assigns keyboard focus on the deferred queue.
		await get_tree().process_frame
		if not running: return false
		if not is_instance_valid(activity) or not _activity_menu(activity):
			_fail("activity pause menu was unavailable before returning Home")
			return false
		activity.handle_action("home")
	elif app.flight != null:
		if app.pause_menu == null: app.open_pause()
		app.end_flight()
	var ok := await _wait_home()
	if ok and config.aircraft in BOATS and config.has("paint"):
		if app.home.selected_id() != config.aircraft or app.home.livery_id != config.paint:
			_fail("Home lost the selected boat or paint after the lake run")
			return false
		identity.returned_paint = app.home.livery_id
	if ok: _event("home_returned", {cycle = cycle, after_accident = accident})
	return ok


func _prepare_isolated_approach(session: Node) -> bool:
	if str(config.aircraft) != "jensen-das-ugly-stik-60" or str(config.start) != "airborne" or not session.weather_is_calm():
		_fail("isolated approach fixture requires the stock Stik, airborne start and calm weather")
		return false
	var runway: Dictionary = {}
	for surface: Dictionary in app.flight.field.get("surfaces", []):
		if str(surface.get("id", "")) == str(app.flight.field.get("runway", "")): runway = surface
	if runway.is_empty():
		_fail("isolated approach requires a runway")
		return false
	# Existing approach fixture pipeline: declared setup reset, then automatic normal input.
	var flight_trim: Script = load("res://physics/trim.gd")
	var math3d: Script = load("res://physics/math3d.gd")
	session.trim_throttle = NAN
	session.set_start_altitude(9.0)
	var trim: Dictionary = session.trim_at(12.0)
	if not trim.get("ok", false):
		_fail("isolated approach trim refused")
		return false
	var initial: PackedFloat64Array = flight_trim.state_for(12.0, float(trim.alpha), 0.0, PI / 2.0,
		math3d.v3(float(runway.center_north), float(runway.center_east) - float(runway.length_east_west) / 2.0 - 140.0, -9.0), float(trim.beta))
	session.start.state = initial
	session.reset()
	if session.sim.state != initial or not session.is_flyable() or session.sim.paused:
		_fail("isolated approach reset did not preserve declared state")
		return false
	identity.fixture = {kind = "synthetic_approach_entry", continuous_from_runway = false,
		initial_state = Array(initial), speed_mps = 12.0, body_datum_altitude_m = 9.0,
		reset_tick = session.sim.tick, wash_enabled = not session.aircraft.model.propulsion.get("slipstream", {}).is_empty()}
	_event("isolated_fixture_prepared", identity.fixture)
	return true


## Record OS window focus before selection (up to 10 s). A flight pauses on a
## focus loss (a locked screen keeps the window unfocused); a seatless headless
## compositor never focuses it but sends no loss either, so this only observes.
## A paused flight later fails with this cause instead of a bare "unexpected pause".
func _observe_window_focus() -> bool:
	if DisplayServer.get_name() == "headless": return true
	var deadline := Time.get_ticks_usec() + 10000000
	while running and not DisplayServer.window_is_focused(get_window().get_window_id()) and Time.get_ticks_usec() <= deadline:
		await get_tree().process_frame
	window_focused_before_selection = DisplayServer.window_is_focused(get_window().get_window_id())
	identity.window_focused_before_selection = window_focused_before_selection
	_event("window_focused" if window_focused_before_selection else "window_unfocused", {display_server = DisplayServer.get_name()})
	# A headless Wayland compositor without a keyboard seat (Weston headless on a
	# test host) never focuses any window, so AppRoot would open Pause at flight
	# start. Treat the window as in front there, and record it. Real focus-loss
	# notifications still pause; Windows, macOS and X11 keep the product probe.
	if not window_focused_before_selection and DisplayServer.get_name() == "Wayland" and "window_focus_probe" in app:
		app.window_focus_probe = func() -> bool: return true
		identity.window_focus_probe_override = "wayland_without_keyboard_focus"
		_event("window_focus_probe_override", {reason = "wayland_without_keyboard_focus"})
	return running


func _wait_home(wait_for_rebuild: bool = false) -> bool:
	var deadline := Time.get_ticks_usec() + int(float(config.get("phase_timeout_s", 180)) * 1000000)
	while running:
		var candidate: Node = get_tree().root.get_node_or_null("AppRoot")
		if candidate != null and candidate.is_node_ready() and candidate.process_mode != Node.PROCESS_MODE_DISABLED:
			app = candidate
			if app.home != null and app.screens.is_top("home") and app.flight == null and app.ground_vehicle == null and not app.home_build_pending \
					and (not wait_for_rebuild or not app._home_rebuild_queued):
				return true
		if Time.get_ticks_usec() > deadline:
			_fail("Home readiness deadline reached")
			return false
		await get_tree().process_frame
	return false


func _dwell(seconds: float) -> void:
	var deadline := Time.get_ticks_usec() + int(maxf(0.0, seconds) * 1000000)
	# The first callback can span selection and Home. A long load can consume
	# the entire dwell in that one frame. Observe a draw wholly inside Home.
	var needs_home_draw: bool = phase.get("name") == "home" and DisplayServer.get_name() != "headless"
	while running and (Time.get_ticks_usec() < deadline or (needs_home_draw and not phase_has_draw_interval)):
		if needs_home_draw and _phase_expired():
			_fail("phase dwell deadline reached")
			return
		await get_tree().process_frame


func _same_bound_session() -> bool:
	if not is_instance_valid(bound_session) or bound_session.sim == null or not is_instance_valid(app) or not is_instance_valid(bound_activity):
		return false
	return (app.ground_vehicle == bound_activity if _is_vehicle_activity() else app.flight == bound_activity) \
		and bound_activity.session == bound_session


func _session_paused() -> bool:
	return bool(bound_session.paused) if _is_vehicle_activity() and not _is_flight_activity() else bool(bound_session.sim.paused)


func _on_car_event(event: Dictionary) -> void:
	if event.get("type") == "damage":
		car_damage_stage = str(event.get("stage", ""))
		_event("car_damage", event)


func _car_disabled_flag() -> int:
	match car_damage_stage:
		"intact", "scuffed", "damaged": return 0
		"disabled": return 1
		_: return -1


## True when the bound flight is continuous, owned and unpaused. Instrumentation faults
## (lost session, simulation fault, lost input ownership) seal the run; flight outcomes
## (accident, pilot deadline, pause) only end the phase, with the reason in last_flight_problem.
func _healthy_flight() -> bool:
	last_flight_problem = _flight_problem()
	return last_flight_problem.is_empty()


func _flight_problem() -> String:
	if not _same_bound_session():
		_fail("bound flight session was replaced or removed")
		return failure
	if config.aircraft in BOATS:
		if pilot == null or bound_activity.scripted_sticks != pilot.boat_sticks or bound_activity._pilot.radio.connected \
				or bound_activity._view != BOAT_VIEWS.find(config.camera) or bound_session.replaying \
				or bound_session.sim.model.identity.lake != identity.physics.lake or not bound_session.error.is_empty():
			_fail("boat input, view or simulation changed")
			return failure
		if bound_session.paused or not bound_session.armed: return "boat paused or disarmed"
		if bound_session.course == null or bound_session.course.invalid or bound_session.sim.modes[0] != 0:
			return "boat disabled or oval invalid"
		return pilot.reason
	var car: bool = config.aircraft in CARS
	if car and _car_disabled_flag() < 0:
		_fail("ground vehicle damage state unavailable")
		return failure
	if (_car_disabled_flag() == 1 if car else not bound_session.crash.is_empty()):
		var accident := {damage_stage = car_damage_stage} if car else {crash = bound_session.crash}
		if not flight_lost:
			_event("aircraft_accident", accident)
			_capture_failure_snapshot("aircraft accident", accident)
		flight_lost = true
		flight_outcome = "accident"
		return "aircraft accident: " + (str(car_damage_stage) if car else str(bound_session.crash.get("reason", bound_session.crash.get("kind", "crash"))))
	if not str(bound_session.sim.fault_reason).is_empty():
		_fail("simulation fault: " + str(bound_session.sim.fault_reason))
		return failure
	if pilot == null:
		_fail("benchmark pilot unavailable during flight")
		return failure
	var observation: Dictionary = pilot.observe()
	if observation.get("failed", false):
		return "benchmark pilot failed: " + str(observation.get("reason", "unknown"))
	if config.aircraft in CARS or config.aircraft == AIRSHIP:
		var hooked: bool
		if config.aircraft in CARS:
			hooked = bound_activity.scripted_controls == pilot.car_controls and bound_session.run_valid \
				and bound_activity.controller_registry.selected_device_id("flight") == -1
		else:
			hooked = bound_activity.scripted_sticks == pilot.airship_sticks and not bound_activity.input.radio.connected
		if not hooked or not bound_session.prepared or not bound_session.fault_reason.is_empty():
			_fail("activity input ownership or accepted simulation state changed")
			return failure
		if _session_paused(): return "activity paused"
		if _activity_menu(bound_activity): return "activity menu open"
		return ""
	if _is_flight_activity():
		if bound_session.read_raw != pilot.read_raw or bound_session.radio.connected or not bound_session.is_flyable():
			_fail("activity input ownership or accepted simulation state changed")
			return failure
		return "activity paused" if _session_paused() else ""
	if str(config.aircraft) == DRONE:
		if bound_activity.input.read_keys != pilot.read_raw or bound_activity.input.radio.connected or bound_activity.scripted_pilot.is_valid() \
				or not bound_session.prepared or not bound_session.fault_reason.is_empty():
			_fail("normal drone input/physics ownership changed")
			return failure
		if _session_paused(): return "drone paused"
		if bound_activity.hud.menu_visible: return "drone menu open"
		return ""
	if bound_session.read_raw != pilot.read_raw or bound_session.radio.connected or not bound_session.physics_enabled \
			or ("external_driver_enabled" in bound_session and bound_session.external_driver_enabled):
		_fail("normal input/physics ownership changed")
		return failure
	if _session_paused(): return "simulation paused"
	if not bound_session.holds.is_empty(): return "flight holds active: " + ",".join(PackedStringArray(bound_session.holds.keys().map(func(k: Variant) -> String: return str(k))))
	if app.pause_menu != null: return "pause menu open"
	if app.screens == null: return "screen stack unavailable"
	var top: Node = app.screens.top()
	if top != null: return "screen open: " + str(top.name)
	return ""


## State at the first failure, for diagnosis without replaying the run.
func _capture_failure_snapshot(reason: String, detail: Dictionary = {}) -> void:
	if not failure_snapshot.is_empty(): return
	var snapshot := {reason = reason, phase = phase.get("name", ""), phase_id = phase.get("id", ""), cycle = cycle,
		monotonic_usec = Time.get_ticks_usec(), wall_s = float(Time.get_ticks_usec() - started_usec) / 1000000.0,
		detail = detail.duplicate(true), pilot = phase.get("pilot", {}).duplicate(true) if phase.get("pilot") is Dictionary else {}}
	if is_instance_valid(bound_session) and bound_session.sim != null:
		var sim: Object = bound_session.sim
		snapshot.tick = sim.tick if "tick" in sim else -1
		snapshot.sim_s = sim.time() if sim.has_method("time") else 0.0
		snapshot.paused = _session_paused()
		if "state" in sim and sim.state is PackedFloat64Array:
			var s: PackedFloat64Array = sim.state
			snapshot.state = Array(s.slice(0, mini(13, s.size())))
		if not _is_vehicle_activity():
			if "holds" in bound_session: snapshot.holds = bound_session.holds.keys()
			if "crash" in bound_session: snapshot.crash = bound_session.crash.duplicate(true)
	if is_instance_valid(app) and "screens" in app and app.screens != null:
		var top: Node = app.screens.top()
		snapshot.top_screen = str(top.name) if top != null else ""
	snapshot.engine_errors = engine_errors.count
	failure_snapshot = snapshot
	_event("failure_snapshot", snapshot)


func _process(delta: float) -> void:
	if not _pending_progress.is_empty():
		_dispatch_progress()
	if finishing and Time.get_ticks_usec() - last_progress_usec >= 1000000:
		last_progress_usec = Time.get_ticks_usec()
		_progress("finishing")
	if not running or sealed: return
	_drain_engine_errors()
	var began := Time.get_ticks_usec()
	var wall_usec := began - previous_usec
	if wall_usec <= 0: return
	previous_usec = began
	var drawn := Engine.get_frames_drawn()
	var native_display := DisplayServer.get_name() != "headless"
	var drawable := native_display and DisplayServer.window_can_draw()
	if native_display:
		var mode := DisplayServer.window_get_mode()
		if mode != last_window_mode:
			# Arm once, only for the startup switch into fullscreen.
			if last_window_mode != -1 and window_mode_changed_usec == 0 and phase.get("name", "") == "startup" \
					and mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
				window_mode_changed_usec = began
			if window_mode_events < 20:
				window_mode_events += 1
				_event("window_mode_changed", {previous = last_window_mode, mode = mode, drawable = drawable})
		last_window_mode = mode
	var interval_draws := drawn - previous_drawn
	previous_drawn = drawn
	# macOS reports the window undrawable during its fullscreen Space animation
	# (~0.5 s) although frames keep drawing. Only startup intervals that still draw,
	# within 2 s after the observed switch into fullscreen, are labeled as that
	# transition; any other undrawable interval still invalidates rendered evidence.
	var mode_transition: bool = native_display and not drawable and interval_draws > 0 \
		and phase.get("name", "") == "startup" and window_mode_changed_usec > 0 \
		and began - window_mode_changed_usec <= WINDOW_MODE_TRANSITION_USEC
	if drawable: drawable_intervals += 1
	elif mode_transition: transition_undrawable_intervals += 1
	elif native_display:
		undrawable_intervals += 1
		if undrawable_intervals <= 20:
			_event("window_undrawable", {interval = undrawable_intervals, drawable_before = drawable_intervals,
				drawn = drawn, mode = DisplayServer.window_get_mode(), focused = DisplayServer.window_is_focused()})
	if native_display and interval_draws <= 0: no_draw_intervals += 1
	var tick := -1
	var sim_s := 0.0
	var paused := 0
	var crashed := -1 if config.aircraft in CARS else 0
	if is_instance_valid(bound_session) and bound_session.sim != null:
		tick = bound_session.sim.tick
		sim_s = bound_session.sim.time()
		paused = int(_session_paused())
		if config.aircraft in BOATS:
			crashed = int(bound_session.sim.modes[0] != 0)
		else:
			crashed = _car_disabled_flag() if config.aircraft in CARS else int(not bound_session.crash.is_empty())
	var sample: Dictionary = diagnostics.sample()
	if config.has("render_thread"):
		# The comparison disables synchronous viewport timers in both arms.
		# Omit unavailable durations so exporters cannot plot them as measured zeroes.
		sample.erase("render_cpu_ms")
		sample.erase("render_gpu_ms")
		sample.erase("render_gpu_status")
		sample.erase("frame_setup_cpu_ms")
	sample.merge(frame_phases.split(began - wall_usec, began))
	sample.merge({phase_index = phases.size(), cycle = cycle, sim_tick = tick, sim_time_s = sim_s,
		paused = paused, crashed = crashed, render_frames_drawn = drawn, render_interval_draws = interval_draws,
		render_window_drawable = int(drawable), render_window_transition = int(mode_transition), window_focused = int(get_tree().root.has_focus()),
		draw_calls = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		primitives = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)})
	if not collector.record_frame(delta, wall_usec, began, sample):
		_fail("frame collection: " + str(collector.failure))
		return
	if not phase.is_empty():
		if phase_frame_count >= MAX_PHASE_FRAMES:
			_fail("phase frame bound reached")
			return
		if phase_frame_count > 0 and drawable and interval_draws > 0:
			phase_has_draw_interval = true
		phase_frame_count += 1
		if phase.has("dynamic_resolution"):
			_observe_dynamic_resolution(began)
	if _trajectory_due(began, tick):
		last_telemetry_usec = began
		last_telemetry_tick = tick
		if is_instance_valid(bound_session) and bound_session.sim != null and bound_session.sim.state.size() >= 13:
			if trajectory_count >= MAX_TRAJECTORY:
				_fail("trajectory row bound reached")
				return
			var s: PackedFloat64Array = bound_session.sim.state
			_record_row(PackedStringArray([str(began), str(cycle), str(phase.get("name", "")), str(tick), str(sim_s), str(s[0]), str(s[1]), str(s[2]), str(s[3]), str(s[4]), str(s[5]), str(paused), str(crashed)]))
			trajectory_count += 1
	if began - last_progress_usec >= 1000000:
		last_progress_usec = began
		_progress("running")
		_flush_logs()

	if float(began - started_usec) / 1000000.0 > float(config.get("timeout_s", 900)):
		_fail("scenario wall deadline reached")
	observer_usec += Time.get_ticks_usec() - began


## The car pilot holds its stop for 60 ticks. Waiting 100 ms plus a slow frame
## can leave only one sample in that window. Also sample every 12 simulated
## ticks, rounded up to the next process callback, during the drive.
func _trajectory_due(now: int, tick: int) -> bool:
	return now - last_telemetry_usec >= 100000 or (phase.get("name") == "car_drive" \
		and tick >= 0 and (last_telemetry_tick < 0 or tick - last_telemetry_tick >= 12))


func _notification(what: int) -> void:
	if running and what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		focus_losses += 1
		_event("focus_lost", {})


func _begin(name_value: String) -> void:
	if sealed and not finishing: return
	if not phase.is_empty(): _end()
	last_telemetry_tick = -1
	phase = {name = name_value, id = "%d-%d-%s" % [cycle, phases.size(), name_value], index = phases.size(),
		cycle = cycle, requested = requested_phases.has(name_value), start_usec = Time.get_ticks_usec(),
		start_tick = bound_session.sim.tick if is_instance_valid(bound_session) else -1,
		start_sim_s = bound_session.sim.time() if is_instance_valid(bound_session) else 0.0,
		start_drawn = Engine.get_frames_drawn(), start_undrawable = undrawable_intervals, start_focus_losses = focus_losses}
	phase_frames.clear()
	phase_frame_count = 0
	phase_has_draw_interval = false
	if name_value in PILOT_PHASES:
		if config.has("render_scale") or config.get("graphics", "fixed") == "automatic":
			phase.start_flight_3d_scaling = _flight_3d_scaling()
		if dynamic_resolution_fps > 0:
			phase.dynamic_resolution = []
			last_dynamic_resolution = {}
			if cadence_requested and _same_bound_session():
				phase.dynamic_resolution_session_id = bound_session.get_instance_id()
	_event("phase_start", {name = name_value, id = phase.id, requested = phase.requested})
	_progress("running")


func _flight_3d_scaling() -> Dictionary:
	if not _same_bound_session():
		return {}
	var viewport := get_tree().root
	return {bilinear = viewport.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR,
		scale = viewport.scaling_3d_scale}


func _observe_dynamic_resolution(now: int) -> void:
	var status: Dictionary = get_tree().root.get_meta(FlightDynamicResolution.STATUS_META, {})
	if status.is_empty():
		status = {state = "awaiting_controller", target_fps = dynamic_resolution_fps}
	if status == last_dynamic_resolution:
		return
	last_dynamic_resolution = status
	var observation := {phase_id = phase.id, observed_usec = now, status = status}
	if cadence_requested:
		observation.flight_3d_scaling = _flight_3d_scaling()
	phase.dynamic_resolution.append(observation)
	_event("dynamic_resolution", observation)


func _closing_dynamic_frame() -> Dictionary:
	var viewport := get_tree().root
	if cadence_requested:
		if not _same_bound_session() or bound_session.get_instance_id() != phase.get("dynamic_resolution_session_id"):
			return {}
		var controller: RefCounted = app._flight_dynamic_resolution
		if controller == null or not controller.has_method("last_draw_receipt"):
			return {}
		# Status changes only at decision boundaries. Sample the controller once at phase end.
		var receipt: Dictionary = controller.last_draw_receipt()
		receipt.engine_draw_count = Engine.get_frames_drawn()
		receipt.flight_3d_scaling = _flight_3d_scaling()
		return receipt
	var status: Dictionary = viewport.get_meta(FlightDynamicResolution.STATUS_META, {})
	var confirmed: Dictionary = status.get("completed_frame", {})
	if status.get("state") != "observing" or confirmed.is_empty():
		return {}
	var sample: Dictionary = RenderingServer.call(FlightDynamicResolution.SAMPLE_METHOD, viewport.get_viewport_rid())
	if sample.is_empty() or sample.get("generation") != confirmed.generation:
		return {}
	var input: Vector2i = sample.input_size
	var output: Vector2i = sample.output_size
	return {frame_id = sample.frame_id, generation = sample.generation, recorded_usec = sample.recorded_usec,
		input_size = [input.x, input.y], output_size = [output.x, output.y]}


func _runtime_display() -> Dictionary:
	# Read after preferences have been applied, rather than reusing startup diagnostics.
	# Window/viewport coordinates do not establish native drawable pixel dimensions.
	var window: Window = get_tree().root
	var result := {status = "unavailable_headless", monotonic_usec = Time.get_ticks_usec(),
		max_fps = Engine.max_fps, window_size = [window.size.x, window.size.y],
		viewport_size = [window.get_visible_rect().size.x, window.get_visible_rect().size.y],
		scope = "window and viewport coordinates; physical presentation and native drawable pixels not observed"}
	if DisplayServer.get_name() == "headless": return result
	var window_id := window.get_window_id()
	var mode := DisplayServer.window_get_mode(window_id)
	var vsync := DisplayServer.window_get_vsync_mode(window_id)
	result.status = "observed"
	result.window_mode_code = mode
	result.window_mode = "windowed" if mode == DisplayServer.WINDOW_MODE_WINDOWED \
		else "borderless" if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else "other"
	result.vsync_mode_code = vsync
	result.vsync_mode = "disabled" if vsync == DisplayServer.VSYNC_DISABLED \
		else "enabled" if vsync == DisplayServer.VSYNC_ENABLED else "other"
	return result


# Sample after closing the phase clock. A loaded fitter does not establish
# depth coverage. Count installed projectors in the active world separately.
func _shadow_receipt() -> Dictionary:
	var receipt := ShadowSettings.describe()
	receipt["display"] = GodTestGraphics.select(DisplayPreferences.SHADOW_FILE_KEYS, app.display_preferences.config)
	receipt["lights"] = ShadowSettings.light_receipts()
	receipt["atlas"] = ShadowSettings.applied_global()
	var world: Node = app.flight if is_instance_valid(app.flight) else app.ground_vehicle
	if not is_instance_valid(world): world = app.home_scene
	var coverage := {depth_projectors = 0, native_projectors = 0, field_maps = 0}
	# Inspect the same small policy group for every technique. Never traverse
	# the scenery tree at a frame boundary or count cached, detached worlds.
	if is_instance_valid(world) and world.is_inside_tree():
		for consumer: Node in world.get_tree().get_nodes_in_group(&"shadow_policy_consumers"):
			if not world.is_ancestor_of(consumer): continue
			if consumer is CueShadow._CuePolicy and is_instance_valid(consumer.carrier):
				var projector := consumer.carrier.get_node_or_null(^"ProjectedShadow") as ProjectedShadow
				if projector != null and projector.depth_shadow and projector.shadow_core != null:
					coverage.depth_projectors += 1
					if projector.shadow_core.native_fit(): coverage.native_projectors += 1
			elif consumer is FieldPolicy:
				var field := consumer.get_parent().get_node_or_null(^"ProjectedFieldShadows") as FieldShadows
				if field != null and is_instance_valid(field.club_map): coverage.field_maps += 1
	receipt["installed"] = coverage
	return receipt


func _end(status: String = "complete", reason: String = "") -> void:
	if phase.is_empty() or (sealed and not finishing): return
	if status == "failed": _capture_failure_snapshot(reason)
	if fireworks != null:
		phase.fireworks = fireworks.receipt
		fireworks.stop()
		fireworks = null
	if club_views != null:
		club_views.stop()
		if status == "complete" and not club_views.reason.is_empty():
			status = "failed"
			reason = club_views.reason
			_capture_failure_snapshot(reason)
		phase.club_views = {captures = club_views.captures, cuts = club_views.cuts,
			samples = club_views.samples, detail_ticks = club_views.longest_detail,
			visual = "review_required" if club_views.captures else "not_collected"}
		club_views = null
	if phase.name == "car_drive" and is_instance_valid(bound_session):
		phase.damage_stage_end = str(bound_session.damage_visual_state().get("stage", ""))
		if phase.damage_stage_end not in ["intact", "scuffed", "damaged"] and status == "complete":
			status = "failed"
			reason = "car disabled or final damage state unavailable"
	phase.end_usec = Time.get_ticks_usec()
	phase.end_tick = bound_session.sim.tick if is_instance_valid(bound_session) else -1
	phase.end_sim_s = bound_session.sim.time() if is_instance_valid(bound_session) else float(phase.start_sim_s)
	phase.wall_seconds = float(int(phase.end_usec) - int(phase.start_usec)) / 1000000.0
	phase.sim_seconds = maxf(0.0, float(phase.end_sim_s) - float(phase.start_sim_s))
	phase.status = status
	phase.reason = reason
	phase.frames = phase_frame_count
	phase.frame_ms = {}
	phase.frame_statistics = "offline_from_verified_stream"
	phase.rendered = DisplayServer.get_name() != "headless" and Engine.get_frames_drawn() > int(phase.start_drawn) and undrawable_intervals == int(phase.start_undrawable)
	phase.focus_losses = focus_losses - int(phase.start_focus_losses)
	phase.runtime_display = _runtime_display()
	if is_instance_valid(app) and "display_preferences" in app and app.display_preferences != null:
		phase.shadows = _shadow_receipt()
	if config.get("graphics", "fixed") == "automatic" and is_instance_valid(app):
		phase.graphics_preferences = GodTestGraphics.select(graphics_profile.expected, app.display_preferences.config)
	if phase.has("start_flight_3d_scaling"):
		phase.end_flight_3d_scaling = _flight_3d_scaling()
	if phase.has("dynamic_resolution"):
		_observe_dynamic_resolution(phase.end_usec)
		phase.dynamic_resolution_end = _closing_dynamic_frame()
	_event("phase_end", phase)
	phases.append(phase.duplicate(true))
	phase.clear()
	phase_frames.clear()


func _phase_expired() -> bool:
	return Time.get_ticks_usec() - int(phase.start_usec) > int(float(config.get("phase_timeout_s", 180)) * 1000000)


## The worker owns both file handles during the periodic flush. Telemetry
## continues even when a storage write takes longer than a sample.
func _record_row(row: PackedStringArray) -> void:
	if _flush_task >= 0 and not WorkerThreadPool.is_task_completed(_flush_task):
		_queued_rows.append(row)
		return
	_join_logs()
	trajectory.store_csv_line(row)


func _flush_logs() -> void:
	if _flush_task >= 0 and not WorkerThreadPool.is_task_completed(_flush_task):
		return
	_join_logs()
	_flush_task = WorkerThreadPool.add_task(_progress_writer.flush_logs.bind(events, trajectory), true, "God Test log flush")
	if _flush_task < 0:
		_progress_writer.flush_logs(events, trajectory)


func _join_logs() -> void:
	if _flush_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_flush_task)
		_flush_task = -1
	for row in _queued_rows:
		trajectory.store_csv_line(row)
	_queued_rows.clear()


func _event(name_value: String, data: Dictionary) -> void:
	_join_logs() # retain immediate publication for phase boundaries and accidents
	if events == null or not events.is_open() or (sealed and not finishing): return
	if event_count >= MAX_EVENTS:
		_fail("event bound reached")
		return
	events.store_line(JSON.stringify({event = name_value, monotonic_usec = Time.get_ticks_usec(),
		phase = phase.get("name", ""), cycle = cycle, data = data}, "", true, true))
	event_count += 1
	if name_value in ["phase_end", "phase_start", "aircraft_accident"]: events.flush()
	if events.get_error() != OK: failure = "event write failed"


func _progress(state: String) -> void:
	if output_dir.is_empty() or (sealed and not finishing): return
	var live: bool = is_instance_valid(bound_session) and bound_session.sim != null and bound_session.sim.has_method("time")
	var snapshot := {state = state, phase = phase.get("name", ""), cycle = cycle,
		reason = failure, elapsed_s = float(Time.get_ticks_usec() - started_usec) / 1000000.0,
		tick = bound_session.sim.tick if live else -1, sim_s = bound_session.sim.time() if live else 0.0,
		engine_errors = engine_errors.count}
	if state in ["completed", "failed"]:
		_pending_progress = {}
		_join_progress()
		_write_json("progress.json", snapshot)
		return
	# Keep only the latest advisory snapshot behind one atomic replacement. Only
	# a live main thread can submit a heartbeat. The worker never reads the scene.
	_pending_progress = snapshot
	_dispatch_progress()


func _dispatch_progress() -> void:
	if _progress_task >= 0 and not WorkerThreadPool.is_task_completed(_progress_task):
		return
	_join_progress()
	var snapshot := _pending_progress
	_pending_progress = {}
	var path := output_dir.path_join("progress.json")
	_progress_task = WorkerThreadPool.add_task(_progress_writer.heartbeat.bind(path, snapshot), true, "God Test progress")
	if _progress_task < 0:
		_progress_writer.heartbeat(path, snapshot)


func _join_progress() -> void:
	if _progress_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_progress_task)
		_progress_task = -1


## Early refusal with a durable reason: the supervisor stops polling as soon as runtime.json exists.
func _refuse(reason: String) -> void:
	failure = reason
	printerr("GOD TEST: ", reason)
	if output_dir.is_empty() or not output_dir.is_absolute_path() or not DirAccess.dir_exists_absolute(output_dir): return
	if FileAccess.file_exists(output_dir.path_join("runtime.json")): return
	_write_json("runtime.json", {format = "openrc-godtest-runtime-v1", complete = false,
		execution = "refused", coverage = "none", flight = "not_run", reason = reason, phases = []})


func _drain_engine_errors() -> void:
	if error_logger == null: return
	for record: Dictionary in error_logger.take():
		engine_errors.count += 1
		engine_errors.by_level[record.level] = int(engine_errors.by_level.get(record.level, 0)) + 1
		if record.level == "warning": continue
		record.phase = phase.get("name", "")
		record.phase_id = phase.get("id", "")
		record.cycle = cycle
		record.tick = bound_session.sim.tick if is_instance_valid(bound_session) and bound_session.sim != null else -1
		if engine_errors.first.is_empty(): engine_errors.first = record
		if engine_errors.records.size() < MAX_ENGINE_ERROR_RECORDS:
			engine_errors.records.append(record)
			_event("engine_error", record)


func _fail(reason: String) -> void:
	if sealed: return
	if failure.is_empty(): failure = reason
	printerr("GOD TEST: ", failure)
	_capture_failure_snapshot(failure)
	_finish(false)


func _finish(success: bool) -> void:
	if sealed: return
	sealed = true
	finishing = true
	running = false
	_drain_engine_errors()
	if not phase.is_empty(): _end("complete" if success else "failed", failure)
	_unbind()
	var coverage_complete := success
	for record: Dictionary in phases:
		if record.requested and record.status != "complete": coverage_complete = false
	for raw_name: Variant in requested_phases:
		if str(raw_name) == "shutdown": continue # Actual exit is supervised by the external owner.
		if not phases.any(func(record: Dictionary) -> bool: return record.name == str(raw_name) and record.requested): coverage_complete = false
	if collector != null:
		frame_report = collector.seal_event(success and failure.is_empty(), "scenario_finished" if success else failure)
		frame_report.route = "godtest-" + str(identity.startup_route).replace("_", "-")
		frame_report.render_progress = {drawable_intervals = drawable_intervals, undrawable_intervals = undrawable_intervals,
			window_mode_transition_intervals = transition_undrawable_intervals, no_draw_intervals = no_draw_intervals}
		_write_json("frametimes.json", frame_report)
	if diagnostics != null:
		diagnostics.stop()
		identity.diagnostics = diagnostics.metadata()
	if frame_phases != null:
		identity.frame_phases = frame_phases.metadata()
		frame_phases.get_script().release(frame_phases)
		frame_phases = null
	identity.actual_resolution = [get_tree().root.size.x, get_tree().root.size.y]
	identity.final_display = _runtime_display()
	identity.viewport_size = [get_tree().root.get_visible_rect().size.x, get_tree().root.get_visible_rect().size.y]
	var expected: Array = config.get("resolution", [1920, 1080])
	var resolution_match := int(expected[0]) == get_tree().root.size.x and int(expected[1]) == get_tree().root.size.y
	if flight_outcome == "in_progress": flight_outcome = "completed" if coverage_complete else "partial"
	metrics = {wall_seconds = float(Time.get_ticks_usec() - started_usec) / 1000000.0,
		frames = frame_report.get("frames", 0), frame_ms = frame_report.get("wall_frame_ms", {}),
		observer_usec = observer_usec, focus_losses = focus_losses, requested_resolution_match = resolution_match,
		rendered = DisplayServer.get_name() != "headless" and drawable_intervals > 0 and undrawable_intervals == 0,
		performance_qualified = false, qualification_reason = "single instrumented run; host and repeat qualification remain separate"}
	# Publishing runtime.json lets the supervisor quit the engine immediately.
	# Home may still be loading main.tscn on a worker that needs the main loop.
	if success and is_instance_valid(app):
		identity.preview_retirement = await app.shutdown_home_for_exit()
		# The supervisor quits through the bridge, bypassing the normal menu audio drain.
		if is_instance_valid(app) and app.is_inside_tree():
			await app.retire_shutdown_audio(false)
			if is_instance_valid(app):
				identity.audio_retirement = app.last_quit_audio_retirement.duplicate()
		_drain_engine_errors()
	# Close the streams before publishing the final report: its existence ends supervision.
	_join_logs()
	if events != null:
		events.flush()
		events.close()
	if trajectory != null:
		trajectory.flush()
		trajectory.close()
	_join_progress()
	metrics.heartbeat_io = {publish_max_usec = _progress_writer.max_usec,
		publish_over_20ms = _progress_writer.over_20ms, log_flush_max_usec = _progress_writer.log_flush_max_usec}
	if error_logger != null:
		OS.remove_logger(error_logger)
		error_logger = null
	_write_json("runtime.json", {format = "openrc-godtest-runtime-v1", complete = success and failure.is_empty(),
		execution = "completed" if success and failure.is_empty() else "failed", coverage = "complete" if coverage_complete else "partial",
		flight = flight_outcome, phases = phases, reason = failure, metrics = metrics, identity = identity,
		data = "complete" if frame_report.get("complete", false) else "partial", shutdown = "external_supervisor_pending",
		failure_snapshot = failure_snapshot, engine_errors = engine_errors})
	_progress("completed" if success and failure.is_empty() else "failed")
	finishing = false
	print("GOD_TEST_FINISHED complete=", success and failure.is_empty(), " coverage=", "complete" if coverage_complete else "partial", " output=", output_dir)


func _unbind() -> void:
	if original_shell_reader.is_valid() and is_instance_valid(app) and pilot != null and not _is_vehicle_activity() and app._keyboard_reader == pilot.read_raw:
		app._keyboard_reader = original_shell_reader
	if config.get("aircraft", "") in CARS:
		if is_instance_valid(bound_session) and bound_session.event_added.is_connected(_on_car_event):
			bound_session.event_added.disconnect(_on_car_event)
			identity.final_damage_stage = str(bound_session.damage_visual_state().get("stage", ""))
		car_damage_stage = ""
		if is_instance_valid(bound_activity) and pilot != null and bound_activity.scripted_controls == pilot.car_controls:
			bound_activity.scripted_controls = Callable()
	elif config.get("aircraft", "") in BOATS:
		if is_instance_valid(bound_activity) and pilot != null and bound_activity.scripted_sticks == pilot.boat_sticks:
			bound_activity.scripted_sticks = Callable()
	elif config.get("aircraft", "") == AIRSHIP:
		if is_instance_valid(bound_activity) and pilot != null and bound_activity.scripted_sticks == pilot.airship_sticks:
			bound_activity.scripted_sticks = Callable()
	elif str(config.get("aircraft", "")) == DRONE:
		if is_instance_valid(bound_activity) and pilot != null and bound_activity.input.read_keys == pilot.read_raw and original_reader.is_valid():
			bound_activity.input.read_keys = original_reader
	elif is_instance_valid(bound_session) and pilot != null and bound_session.read_raw == pilot.read_raw and original_reader.is_valid():
		bound_session.read_raw = original_reader
	bound_session = null
	bound_activity = null
	pilot = null


class JsonWriter:
	var max_usec := 0
	var over_20ms := 0
	var log_flush_max_usec := 0

	func flush_logs(event_file: FileAccess, csv_file: FileAccess) -> void:
		var started := Time.get_ticks_usec()
		if event_file != null: event_file.flush()
		if csv_file != null: csv_file.flush()
		log_flush_max_usec = maxi(log_flush_max_usec, Time.get_ticks_usec() - started)

	func heartbeat(path: String, value: Dictionary) -> void:
		var started := Time.get_ticks_usec()
		publish(path, value)
		var elapsed := Time.get_ticks_usec() - started
		max_usec = maxi(max_usec, elapsed)
		if elapsed > 20000: over_20ms += 1

	static func publish(path: String, value: Dictionary) -> String:
		var staged := path + ".pending"
		var file := FileAccess.open(staged, FileAccess.WRITE)
		if file == null: return "cannot write " + path.get_file()
		file.store_string(JSON.stringify(value, "  ", true, true) + "\n")
		file.flush()
		var error := file.get_error()
		file.close()
		if error != OK or DirAccess.rename_absolute(staged, path) != OK:
			return "cannot publish " + path.get_file()
		return ""


func _write_json(filename: String, value: Dictionary) -> void:
	if output_dir.is_empty(): return
	var problem := JsonWriter.publish(output_dir.path_join(filename), value)
	# Advisory progress may be briefly locked by a Windows reader.
	if not problem.is_empty() and filename != "progress.json": failure = problem


func _exit_tree() -> void:
	if running and not sealed:
		_fail("application exited before scenario completion")
	_join_logs()
	_join_progress()
	if error_logger != null:
		OS.remove_logger(error_logger)
		error_logger = null
