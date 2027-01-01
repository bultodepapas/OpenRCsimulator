# UI-24/UI-28: display, accessibility and menu audio use their own versioned file so settings.cfg's
# flight/profile contents and controller calibration remain untouched.
extends RefCounted

const BadSettingsBackup := preload("res://app_state/bad_settings_backup.gd")
const PreferencesFile := preload("res://app_state/preferences_file.gd")
const CameraSettings := preload("res://render/camera/camera_settings.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const LensSettings := preload("res://render/lens/lens_settings.gd")
const RayTracingSettings := preload("res://render/ray_tracing/settings.gd")
const BuildInfo := preload("res://app_state/build_info.gd")

const DEFAULT_PATH := "user://display.cfg"
const SCHEMA := 1
## DT-MAC-07b: every save writes this flag. Without it, "native" is the old only-possible default and is read as
## "auto" (behavior-identical except MetalFX Spatial on large Apple Silicon Metal outputs); with it, Native is kept.
const RECONSTRUCTION_AUTO_KEY := "reconstruction_auto"
const GPU_DEFAULTS_KEY := "gpu_defaults"
const GPU_MANAGED_KEYS: Array[String] = ["msaa_3d", "shadow_quality", "shadow_technique", "shadow_distance",
	"shadow_cloud", "birds", "runway_meadow", "aircraft_detail", "aircraft_lighting_quality", "max_fps", "render_scale"]
## These settings follow a different adapter only after the player previews and keeps its recommendation.
const GPU_REVIEW_ONLY_KEYS := ["scene_detail", "tree_detail", "ground_detail", "interactive_grass", "mountain_rainbow",
	"advanced_glass", "dynamic_resolution_fps", "shadow_softness", "aircraft_lighting_show_vfx", "lens_effects",
	"lens_rain", "lens_grime", "impact_effects"]
const WINDOW_MODES: Array[String] = ["windowed", "borderless"]
const WINDOW_RESOLUTIONS: Array[String] = [
	"auto", "1280x720", "1280x800", "1600x900", "1920x1080", "1920x1200",
	"2560x1440", "2560x1600", "3440x1440", "3840x2160",
]
const MAX_FPS_VALUES: Array[int] = [0, 30, 60, 90, 120, 144, 165, 240]
const VSYNC_MODES: Array[String] = ["enabled", "disabled"]
const MSAA_3D_VALUES: Array[int] = [0, 1, 2, 3]
## GFX-IGPU-01: 3D render scale in percent for Native reconstruction (bilinear). FSR, DLSS and MetalFX keep their
## own mode scales. On a UHD 630, 75 % took a minimal flight from 25 to 39 FPS (docs/research/god-test/
## 2026-11-22-linux-uhd630-comparison.md).
const RENDER_SCALES: Array[int] = [100, 85, 75, 67, 50]
const DYNAMIC_RESOLUTION_FPS_VALUES: Array[int] = [0, 30, 60, 90, 120]
const NVIDIA_REFLEX_MODES: Array[String] = ["off", "on", "boost"]
const RECONSTRUCTION_MODES: Array[String] = [
	"auto", "native",
	"fsr2_native", "fsr2_85", "fsr2_quality", "fsr2_balanced", "fsr2_performance",
	"fsr3_native", "fsr3_85", "fsr3_quality", "fsr3_balanced", "fsr3_performance",
	"dlss_native", "dlss_quality", "dlss_balanced", "dlss_performance",
	"metalfx_spatial_85", "metalfx_spatial_quality",
	"metalfx_temporal_native", "metalfx_temporal_85", "metalfx_temporal_quality",
]
# VQ-06b: mirrors render/scene_detail.gd LEVELS (test_scene_detail.gd keeps them equal).
const SCENE_LIGHT_LEVELS: Array[String] = ["auto", "1", "2", "3", "4", "5"]
const SCENE_DETAILS: Array[String] = ["auto", "low", "medium", "high", "extreme"]
const AIRCRAFT_DETAILS: Array[String] = ["low", "balanced", "full"]
const DAYLIGHT_MODES: Array[String] = ["off", "on", "bounce"]
const SKIN_QUALITIES: Array[String] = ["scene", "low", "medium", "high"]
# L15c-F07: mirrors render/flag_quality.gd PREFERENCES.
const FLAG_ANIMATIONS: Array[String] = ["auto", "static", "basic", "detailed"]
# SC-BIRD (birds-sky-life plan D2): mirrors scenery/birds/bird_director.gd PREFERENCES (test_birds.gd keeps them equal).
const BIRD_LEVELS: Array[String] = ["off", "few", "normal", "many"]
# LGT-33: mirrors render/world/air.gd MIST_CHOICES (test_air.gd keeps them equal).
const MORNING_MIST_LEVELS: Array[String] = ["off", "light", "full"]
const NIGHT_VISION_LEVELS: Array[String] = ["off", "light", "full"]
const PARKED_DETAILS: Array[String] = ["auto", "lightweight", "standard", "detailed"]
const BALLOON_MODELS: Array[String] = ["off", "auto", "classic", "detailed"]
const TREE_DETAILS: Array[String] = ["off", "simple", "full"]
const GRASS_LEVELS: Array[String] = ["off", "low", "medium", "high"]
const GROUND_DETAILS: Array[String] = ["simple", "full", "ultra"]
const VEHICLE_DIRT_LEVELS: Array[String] = ["off", "low", "medium", "high"]
const LIGHTING_QUALITY_LEVELS: Array[String] = ["low", "standard", "high"]
# L11a-R3: runway meadow plant colonies; mirrors scenery/runway_meadow.gd PREFERENCES.
const RUNWAY_MEADOW_LEVELS: Array[String] = ["off", "on"]
# RC-TRACK: the RC car circuit on the airplane field; mirrors scenery/rc_track_option.gd PREFERENCES.
const RC_TRACK_LEVELS: Array[String] = ["auto", "on", "off"]
const DEFAULTS := {
	"window_mode": "windowed",
	"window_resolution": "auto",
	"max_fps": 0,
	"vsync_mode": "enabled",
	"msaa_3d": 2,
	"reconstruction": "auto", # DT-MAC-07b: MetalFX Spatial on large Metal outputs, else Native
	"render_scale": 100,
	"dynamic_resolution_fps": 0,
	"nvidia_reflex": "on",
	"fsr2_sharpness": 0.9,
	"scene_detail": "auto",
	"scene_lights": "auto",
	"aircraft_detail": "balanced",
	"skin_quality": "scene",
	"daylight": "off",
	"tree_detail": "full",
	"ground_detail": "full",
	"interactive_grass": "off",
	"vehicle_dirt": "off",
	"flag_animation": "auto",
	"birds": "normal",
	"parked_enabled": true,
	"parked_detail": "auto",
	"balloon_model": "auto",
	"mountain_rainbow": true,
	"morning_mist": "full",
	"night_vision": "full",
	"advanced_glass": true,
	"runway_meadow": "on",
	"rc_track": "auto",
	"shadow_quality": ShadowSettings.DEFAULTS.shadow_quality,
	"shadow_technique": ShadowSettings.DEFAULTS.shadow_technique,
	"shadow_aircraft_cue": ShadowSettings.DEFAULTS.shadow_aircraft_cue,
	"shadow_distance": ShadowSettings.DEFAULTS.shadow_distance,
	"shadow_softness": ShadowSettings.DEFAULTS.shadow_softness,
	"shadow_cloud": ShadowSettings.DEFAULTS.shadow_cloud,
	# VQ-RT-F4: experimental ray tracing ([graphics] in display.cfg); never chosen by Automatic graphics. These are
	# the official engine's values; `defaults()` gives the running engine's (the ray-tracing lane starts on "full").
	"ray_tracing": RayTracingSettings.DEFAULTS.ray_tracing,
	"ray_tracing_quality": RayTracingSettings.DEFAULTS.ray_tracing_quality,
	"ui_scale": 1.0,
	"opaque_panels": false,
	"reduced_motion": false,
	"home_camera_motion": true,
	"menu_volume": 0.35,
	"master_volume": 1.0, # AUD-12b: whole-game level on the Master bus (flight, scenery, crash, menu)
	# FW-RGB-13: global aircraft-lighting controls ([aircraft_lighting] in display.cfg).
	"aircraft_lighting_quality": "standard",
	"aircraft_lighting_quality_source": "inherited",
	"aircraft_lighting_reduced_flashes": false,
	"aircraft_lighting_show_vfx": true,
	# CAM-17: camera preferences ([camera] section), validated by render/camera/camera_settings.gd.
	"camera_view": CameraSettings.DEFAULTS.camera_view,
	"camera_fov": CameraSettings.DEFAULTS.camera_fov,
	"camera_auto_zoom": CameraSettings.DEFAULTS.camera_auto_zoom,
	"camera_zoom_law": CameraSettings.DEFAULTS.camera_zoom_law,
	"camera_horizon_bias": CameraSettings.DEFAULTS.camera_horizon_bias,
	"camera_overhead_smoothing": CameraSettings.DEFAULTS.camera_overhead_smoothing,
	"camera_magnifier": CameraSettings.DEFAULTS.camera_magnifier,
	"camera_sun_afterimage": CameraSettings.DEFAULTS.camera_sun_afterimage,
	"camera_chase_distance": CameraSettings.DEFAULTS.camera_chase_distance,
	"camera_sensitivity": CameraSettings.DEFAULTS.camera_sensitivity,
	"camera_invert_y": CameraSettings.DEFAULTS.camera_invert_y,
	# LENS-01: lens and screen effects ([lens] section), validated by render/lens/lens_settings.gd.
	"lens_effects": LensSettings.DEFAULTS.lens_effects,
	"impact_effects": LensSettings.DEFAULTS.impact_effects,
	"impact_colour": LensSettings.DEFAULTS.impact_colour,
	"lens_rain": LensSettings.DEFAULTS.lens_rain,
	"lens_glasses": LensSettings.DEFAULTS.lens_glasses,
	"lens_grime": LensSettings.DEFAULTS.lens_grime,
	"lens_clear_centre": LensSettings.DEFAULTS.lens_clear_centre,
}
const OPTIONAL_KEYS: Array[String] = [
	"home_camera_motion", "vehicle_dirt",
	"menu_volume", "master_volume", "window_resolution", "max_fps", "vsync_mode", "msaa_3d", "scene_detail", "scene_lights", "aircraft_detail", "skin_quality", "daylight", "tree_detail", "ground_detail", "interactive_grass", "flag_animation", "birds", "balloon_model", "mountain_rainbow", "morning_mist", "night_vision", "advanced_glass", "parked_enabled", "parked_detail", "runway_meadow", "rc_track", "reconstruction", "render_scale",
	"camera_view", "camera_fov", "camera_auto_zoom", "camera_chase_distance", "camera_sensitivity", "camera_invert_y",
	"fsr2_sharpness", "nvidia_reflex", "dynamic_resolution_fps",
	"camera_zoom_law", "camera_horizon_bias", "camera_overhead_smoothing", "camera_magnifier", "camera_sun_afterimage",
	"aircraft_lighting_quality", "aircraft_lighting_quality_source", "aircraft_lighting_reduced_flashes", "aircraft_lighting_show_vfx",
	"shadow_quality", "shadow_technique", "shadow_aircraft_cue", "shadow_distance", "shadow_softness", "shadow_cloud",
	"lens_effects", "impact_effects", "impact_colour", "lens_rain", "lens_glasses", "lens_grime", "lens_clear_centre",
	"ray_tracing", "ray_tracing_quality",
] # schema-1 extensions; older files and callers keep defaults
## CAM-17: display.cfg [camera] key for each preference.
const CAMERA_FILE_KEYS := {
	"camera_view": "view", "camera_fov": "fov", "camera_auto_zoom": "auto_zoom",
	"camera_chase_distance": "chase_distance", "camera_sensitivity": "sensitivity", "camera_invert_y": "invert_y",
	"camera_zoom_law": "zoom_law", "camera_horizon_bias": "horizon_bias", "camera_overhead_smoothing": "overhead_smoothing",
	"camera_magnifier": "magnifier",
	"camera_sun_afterimage": "sun_afterimage",
}
## FW-RGB-13: display.cfg [aircraft_lighting] key for each global aircraft-lighting preference.
const AIRCRAFT_LIGHTING_FILE_KEYS := {
	"aircraft_lighting_quality": "quality",
	"aircraft_lighting_quality_source": "quality_source",
	"aircraft_lighting_reduced_flashes": "reduced_flashes",
	"aircraft_lighting_show_vfx": "show_vfx",
}
## VQ-04b: additive choices retain old behavior when absent from a schema-1 file.
const SHADOW_FILE_KEYS := {
	"shadow_quality": "quality",
	"shadow_technique": "technique",
	"shadow_aircraft_cue": "aircraft_cue",
	"shadow_distance": "distance",
	"shadow_softness": "softness",
	"shadow_cloud": "clouds", # SA-15; absent in older files, which keep the default (on)
}
## LENS-01: additive choices retain the defaults when absent from a schema-1 file.
const LENS_FILE_KEYS := {
	"lens_effects": "quality",
	"impact_effects": "impact",
	"impact_colour": "impact_colour",
	"lens_rain": "rain",
	"lens_glasses": "glasses",
	"lens_grime": "grime",
	"lens_clear_centre": "clear_centre",
}
const AUDIO_LEVEL_KEYS: Array[String] = ["menu_volume", "master_volume"]

static var _private_rt_profile := OS.has_feature(BuildInfo.RT_VARIANT)

var path: String
var config: Dictionary
var writable := true
var note := ""
var _revision := ""
var _gpu_defaults: Dictionary = {}
var _gpu_review := {} # persisted adapter key and values replaced in the most recent kept review
var _running_adapter := ""


func _init(file_path: String = DEFAULT_PATH) -> void:
	path = file_path
	reload()


func reload() -> Dictionary:
	var loaded := load_from(path, _gpu_defaults, _gpu_review)
	_revision = loaded.get("_revision", "")
	config = _config_only(loaded)
	writable = bool(loaded.get("writable", true))
	note = str(loaded.get("note", ""))
	return loaded


func save(candidate: Dictionary) -> Error:
	if not writable:
		return ERR_FILE_NO_PERMISSION
	var checked := validate(candidate)
	if not checked.ok:
		return ERR_INVALID_DATA
	# A kept manual edit releases ownership permanently, even if a later recommendation happens to match it.
	var owned := _matching_gpu_defaults(checked.config, _gpu_defaults)
	if config.get("aircraft_lighting_quality_source") != "inherited" and checked.config.aircraft_lighting_quality_source == "inherited":
		owned.aircraft_lighting_quality = checked.config.aircraft_lighting_quality
	var snapshot: Dictionary = checked.config.duplicate()
	snapshot._revision = _revision
	var err := save_to(path, snapshot, owned, _gpu_review)
	if err == OK:
		_revision = snapshot._revision
		config = checked.config.duplicate(true)
		_gpu_defaults = owned
		note = ""
	return err


## Kept Restore also opts an older profile back into automatic recommendations. Save through the normal store
## so a protected or unavailable profile can reject the whole display transaction.
func save_gpu_defaults(candidate: Dictionary) -> Error:
	var previous := _gpu_defaults
	var previous_review := _gpu_review
	_gpu_review = {"adapter": _running_adapter} if not _running_adapter.is_empty() else {}
	_gpu_defaults = _matching_gpu_defaults(candidate, recommended_defaults())
	var err := save(candidate)
	if err != OK:
		_gpu_defaults = previous
		_gpu_review = previous_review
	return err


## Called after renderer selection. The window uses its first-launch recommendation only on a fresh install.
## A changed recommendation is used this session even when the file cannot be updated.
func apply_gpu_defaults(fresh_install: bool, adapter_key := "", refresh_existing := true) -> Error:
	_running_adapter = adapter_key
	var last_adapter := str(_gpu_review.get("adapter", ""))
	if not fresh_install and not adapter_review_changes().is_empty():
		return OK # Different hardware: the explicit preview owns the migration.
	var record_adapter := not adapter_key.is_empty() and last_adapter != adapter_key and (fresh_install or not _gpu_defaults.is_empty())
	if not fresh_install and not refresh_existing and not record_adapter:
		return OK
	var recommended := recommended_defaults()
	var updated := recommended.duplicate() if fresh_install else config.duplicate()
	var owned := _matching_gpu_defaults(config, _gpu_defaults)
	if fresh_install:
		owned = _matching_gpu_defaults(recommended, recommended)
	elif refresh_existing and (last_adapter.is_empty() or adapter_key.is_empty() or last_adapter == adapter_key):
		var adaptive_ceiling := int(recommended.dynamic_resolution_fps) > 0 or int(config.dynamic_resolution_fps) > 0
		for key: String in GPU_MANAGED_KEYS:
			if not owned.has(key):
				continue
			# Preserve the adaptive ceiling with its saved target, across renderer changes.
			if key == "render_scale" and adaptive_ceiling:
				continue
			updated[key] = recommended[key]
			owned[key] = recommended[key]
	if not fresh_install and updated == config and not record_adapter:
		return OK
	if record_adapter:
		_gpu_review = {"adapter": adapter_key}
	config = updated
	_gpu_defaults = owned
	return save(config)


## Only keys still owned by the previous recommendation can move. A manual Keep releases ownership.
func adapter_review_changes(undo := false) -> Dictionary:
	var previous := str(_gpu_review.get("adapter", ""))
	if _running_adapter.is_empty() or previous.is_empty() or (previous == _running_adapter) != undo:
		return {}
	var target: Dictionary = _gpu_review.get("undo", {}) if undo else recommended_defaults()
	var changes := {}
	for key: String in _matching_gpu_defaults(config, _gpu_defaults):
		if target.has(key) and target[key] != config[key]:
			changes[key] = target[key]
	return changes


## Commit the preview and its reversible per-key history together. A failed Keep remains retryable.
func save_adapter_review(candidate: Dictionary, undo: bool) -> Error:
	var changes := adapter_review_changes(undo)
	if changes.is_empty():
		return ERR_INVALID_DATA
	var previous_owned := _gpu_defaults
	var previous_review := _gpu_review
	var original_values := {}
	_gpu_defaults = _gpu_defaults.duplicate()
	for key: String in changes:
		if candidate.get(key) == changes[key]:
			original_values[key] = config[key]
			if undo:
				_gpu_defaults.erase(key) # A kept undo chooses the old setting on the new adapter.
			else:
				_gpu_defaults[key] = changes[key]
		else:
			_gpu_defaults.erase(key)
	_gpu_review = {"adapter": _running_adapter}
	if not undo and not original_values.is_empty():
		_gpu_review.undo = original_values
	var err := save(candidate)
	if err != OK:
		_gpu_defaults = previous_owned
		_gpu_review = previous_review
	return err


# Old profiles stored a switch, including in the GPU ownership and undo records.
static func _upgrade_grass(values: Variant) -> void:
	if values is Dictionary and values.get("interactive_grass") is bool:
		values.interactive_grass = "high" if values.interactive_grass else "off"


static func _matching_gpu_defaults(candidate: Dictionary, previous: Variant) -> Dictionary:
	var owned := {}
	if previous is Dictionary:
		for key: String in GPU_MANAGED_KEYS + GPU_REVIEW_ONLY_KEYS:
			if key == "aircraft_lighting_quality" and candidate.get("aircraft_lighting_quality_source") != "inherited":
				continue
			if candidate.has(key) and previous.has(key) and typeof(previous[key]) == typeof(candidate[key]) \
					and previous[key] == candidate[key]:
				owned[key] = candidate[key]
	return owned


## DEFAULTS for the running engine: the ray-tracing keys follow RayTracingSettings.default_request(), which is
## "full" on the ray-tracing engine lane and DEFAULTS' "off" on the official engine.
static func defaults() -> Dictionary:
	var result := DEFAULTS.duplicate(true)
	result.merge(RayTracingSettings.default_request(), true)
	return result


## Return validated values plus file status. Invalid files are preserved as `.bad` for inspection.
static func load_from(file_path: String, owned_gpu_defaults: Dictionary = {}, gpu_review: Dictionary = {}) -> Dictionary:
	gpu_review.clear()
	owned_gpu_defaults.clear()
	var result := defaults()
	# A profile predating the checkbox takes the hardware default when no value was saved.
	var rainbow: Variant = first_run_defaults.get("mountain_rainbow")
	if rainbow is bool:
		result.mountain_rainbow = rainbow
	var glass_default: Variant = first_run_defaults.get("advanced_glass")
	if glass_default is bool:
		result.advanced_glass = glass_default
	result.writable = true
	result.note = ""
	var error := PreferencesFile._acquire(file_path)
	if error == OK:
		error = PreferencesFile._recover_locked(file_path, _check_schema)
		if error == OK:
			if FileAccess.file_exists(file_path):
				result = _load_existing(file_path, result, owned_gpu_defaults, gpu_review)
			elif first_run_applies:
				result = _with_first_run_defaults(result)
			result._revision = PreferencesFile.revision_locked(file_path)
		PreferencesFile._release(file_path)
	if error != OK:
		result.writable = false
		result.note = "Display settings are in use or unavailable. Saved settings were kept."
	return result


## VQ-07h: per-GPU recommendations (render/gpu_capability.gd first_run_settings). They replace DEFAULTS when no
## display file exists only if `first_run_applies` (a fresh install, decided by AppRoot, which then stores them),
## and always seed recommended_defaults() for "Restore graphics defaults". Tools and private profiles keep DEFAULTS.
static var first_run_defaults: Dictionary = {}
static var first_run_applies := false


static func recommended_defaults() -> Dictionary:
	return _with_first_run_defaults(defaults())


## The graphics choices Settings → "Restore graphics defaults" resets. TELEM-04 telemetry reports whether they all
## still equal recommended_defaults() (graphics_profile), so both use this one list. The RC circuit and parked aircraft
## are field layout choices and keep their terrain and collision settings when graphics defaults are restored.
static func graphics_default_keys() -> Array[String]:
	var keys: Array[String] = ["max_fps", "vsync_mode", "msaa_3d", "scene_detail", "scene_lights", "aircraft_detail", "skin_quality", "daylight", "tree_detail", "ground_detail", "flag_animation", "birds", "balloon_model", "mountain_rainbow", "morning_mist", "night_vision", "advanced_glass", "parked_detail",
		"interactive_grass", "vehicle_dirt", "runway_meadow", "reconstruction", "render_scale", "dynamic_resolution_fps", "fsr2_sharpness", "nvidia_reflex", "aircraft_lighting_quality", "aircraft_lighting_quality_source"]
	for key: String in SHADOW_FILE_KEYS:
		keys.append(key)
	keys.append_array(["ray_tracing", "ray_tracing_quality"]) # VQ-RT-F4: Restore returns ray tracing to defaults()
	keys.append_array(["lens_effects", "lens_rain", "lens_grime", "impact_effects", "aircraft_lighting_show_vfx"])
	return keys


## TELEM-04: "current_default" when every graphics_default_keys() value equals this GPU's recommended_defaults(),
## "custom" when any differs, "unknown" when `candidate` cannot be compared. Not a settings snapshot.
static func graphics_profile(candidate: Variant) -> String:
	if not candidate is Dictionary:
		return "unknown"
	var recommended := recommended_defaults()
	for key: String in graphics_default_keys():
		if not candidate.has(key) or not recommended.has(key):
			return "unknown"
		var value: Variant = candidate[key]
		var expected: Variant = recommended[key]
		if typeof(value) in [TYPE_INT, TYPE_FLOAT] and typeof(expected) in [TYPE_INT, TYPE_FLOAT]:
			if not is_equal_approx(float(value), float(expected)):
				return "custom"
		elif typeof(value) != typeof(expected) or value != expected:
			return "custom"
	return "current_default"


static func _with_first_run_defaults(result: Dictionary) -> Dictionary:
	for key: String in first_run_defaults:
		var value: Variant = first_run_defaults[key]
		if key in ["msaa_3d", "max_fps", "render_scale"] and typeof(value) == TYPE_INT \
				and int(value) in {"msaa_3d": MSAA_3D_VALUES, "max_fps": MAX_FPS_VALUES, "render_scale": RENDER_SCALES}[key]:
			result[key] = int(value)
		elif key in SHADOW_FILE_KEYS and value in ShadowSettings.CHOICES[key]:
			result[key] = value
		elif key == "scene_detail" and value in SCENE_DETAILS:
			result[key] = value
		elif key == "aircraft_detail" and value in AIRCRAFT_DETAILS:
			result[key] = value
		elif key == "tree_detail" and value in TREE_DETAILS:
			result[key] = value
		elif key == "ground_detail" and value in GROUND_DETAILS:
			result[key] = value
		elif key == "flag_animation" and value in FLAG_ANIMATIONS:
			result[key] = value
		elif key in LENS_FILE_KEYS and _valid_lens_value(key, value):
			result[key] = value
		elif key in ["aircraft_lighting_show_vfx", "mountain_rainbow", "advanced_glass"] and value is bool:
			result[key] = value
		elif key == "interactive_grass" and value is String and value in GRASS_LEVELS:
			result[key] = value
		elif key == "birds" and value in BIRD_LEVELS:
			result[key] = value
		elif key == "runway_meadow" and value in RUNWAY_MEADOW_LEVELS:
			result[key] = value
		elif key == "aircraft_lighting_quality" and value in LIGHTING_QUALITY_LEVELS:
			result[key] = value
		elif key == "window_resolution" and value in WINDOW_RESOLUTIONS:
			result[key] = value
		elif key == "window_mode" and value in WINDOW_MODES:
			result[key] = value
		elif key == "dynamic_resolution_fps" and typeof(value) == TYPE_INT and value in DYNAMIC_RESOLUTION_FPS_VALUES:
			result[key] = value
	return result


static func _load_existing(file_path: String, result: Dictionary, owned_gpu_defaults: Dictionary, gpu_review: Dictionary) -> Dictionary:

	var cfg := ConfigFile.new()
	var load_error := cfg.load(file_path)
	if load_error != OK:
		return _preserve_bad_file(file_path, result, "display settings could not be read")
	var schema: Variant = cfg.get_value("meta", "schema", -1)
	if typeof(schema) != TYPE_INT or schema < 1:
		return _preserve_bad_file(file_path, result, "display settings have an invalid schema")
	if schema > SCHEMA:
		result.writable = false
		result.note = "display settings use a newer version and will not be overwritten"

	var raw := defaults()
	raw.window_mode = cfg.get_value("display", "window_mode", DEFAULTS.window_mode)
	raw.window_resolution = cfg.get_value("display", "window_resolution", DEFAULTS.window_resolution)
	raw.ui_scale = cfg.get_value("display", "ui_scale", DEFAULTS.ui_scale)
	raw.max_fps = cfg.get_value("graphics", "max_fps", DEFAULTS.max_fps)
	raw.vsync_mode = cfg.get_value("graphics", "vsync_mode", DEFAULTS.vsync_mode)
	raw.msaa_3d = cfg.get_value("graphics", "msaa_3d", DEFAULTS.msaa_3d)
	raw.reconstruction = cfg.get_value("graphics", "reconstruction", DEFAULTS.reconstruction)
	if raw.reconstruction == "native" and cfg.get_value("meta", RECONSTRUCTION_AUTO_KEY, false) != true:
		raw.reconstruction = "auto"
	raw.render_scale = cfg.get_value("graphics", "render_scale", DEFAULTS.render_scale)
	raw.dynamic_resolution_fps = cfg.get_value("graphics", "dynamic_resolution_fps", DEFAULTS.dynamic_resolution_fps)
	raw.nvidia_reflex = cfg.get_value("graphics", "nvidia_reflex", DEFAULTS.nvidia_reflex)
	raw.fsr2_sharpness = cfg.get_value("graphics", "fsr2_sharpness", DEFAULTS.fsr2_sharpness)
	raw.scene_lights = cfg.get_value("graphics", "scene_lights", DEFAULTS.scene_lights)
	raw.scene_detail = cfg.get_value("graphics", "scene_detail", DEFAULTS.scene_detail)
	raw.aircraft_detail = cfg.get_value("graphics", "aircraft_detail", DEFAULTS.aircraft_detail)
	raw.daylight = cfg.get_value("graphics", "daylight", DEFAULTS.daylight)
	raw.skin_quality = cfg.get_value("graphics", "skin_quality", DEFAULTS.skin_quality)
	raw.tree_detail = cfg.get_value("graphics", "tree_detail", DEFAULTS.tree_detail)
	raw.ground_detail = cfg.get_value("graphics", "ground_detail", DEFAULTS.ground_detail)
	raw.interactive_grass = cfg.get_value("graphics", "interactive_grass", DEFAULTS.interactive_grass)
	_upgrade_grass(raw)
	raw.vehicle_dirt = cfg.get_value("graphics", "vehicle_dirt", DEFAULTS.vehicle_dirt)
	raw.flag_animation = cfg.get_value("graphics", "flag_animation", DEFAULTS.flag_animation)
	raw.mountain_rainbow = cfg.get_value("graphics", "mountain_rainbow", result.mountain_rainbow)
	raw.morning_mist = cfg.get_value("graphics", "morning_mist", DEFAULTS.morning_mist)
	raw.night_vision = cfg.get_value("graphics", "night_vision", DEFAULTS.night_vision)
	raw.advanced_glass = cfg.get_value("graphics", "advanced_glass", result.advanced_glass)
	raw.parked_enabled = cfg.get_value("field", "parked_enabled", DEFAULTS.parked_enabled)
	raw.parked_detail = cfg.get_value("graphics", "parked_detail", DEFAULTS.parked_detail)
	raw.balloon_model = cfg.get_value("graphics", "balloon_model", DEFAULTS.balloon_model)
	raw.birds = cfg.get_value("graphics", "birds", DEFAULTS.birds)
	raw.runway_meadow = cfg.get_value("graphics", "runway_meadow", DEFAULTS.runway_meadow)
	raw.rc_track = cfg.get_value("graphics", "rc_track", DEFAULTS.rc_track)
	raw.ray_tracing = cfg.get_value("graphics", "ray_tracing", raw.ray_tracing) # a missing key keeps defaults()
	raw.ray_tracing_quality = cfg.get_value("graphics", "ray_tracing_quality", raw.ray_tracing_quality)
	raw.opaque_panels = cfg.get_value("accessibility", "opaque_panels", DEFAULTS.opaque_panels)
	raw.reduced_motion = cfg.get_value("accessibility", "reduced_motion", DEFAULTS.reduced_motion)
	raw.home_camera_motion = cfg.get_value("accessibility", "home_camera_motion", DEFAULTS.home_camera_motion)
	raw.menu_volume = cfg.get_value("audio", "menu_volume", DEFAULTS.menu_volume)
	raw.master_volume = cfg.get_value("audio", "master_volume", DEFAULTS.master_volume)
	for key: String in CAMERA_FILE_KEYS:
		raw[key] = cfg.get_value("camera", CAMERA_FILE_KEYS[key], DEFAULTS[key])
		# Per key, like [hud]: one bad camera value falls back alone instead of resetting every display setting.
		if not CameraSettings.errors({key: raw[key]}).is_empty():
			raw[key] = DEFAULTS[key]
			result.note = _append_note(result.note, "invalid camera %s replaced with its default" % CAMERA_FILE_KEYS[key])
	for key: String in AIRCRAFT_LIGHTING_FILE_KEYS:
		var fallback: Variant = DEFAULTS[key]
		if key == "aircraft_lighting_quality_source" and cfg.has_section_key("aircraft_lighting", "quality"):
			fallback = "legacy"
		raw[key] = cfg.get_value("aircraft_lighting", AIRCRAFT_LIGHTING_FILE_KEYS[key], fallback)
		# Treat each additive preference independently, so malformed values do not reset sibling choices.
		if not _valid_aircraft_lighting_value(key, raw[key]):
			raw[key] = fallback
			result.note = _append_note(result.note, "invalid aircraft lighting %s replaced with its default" % AIRCRAFT_LIGHTING_FILE_KEYS[key])
	for key: String in SHADOW_FILE_KEYS:
		raw[key] = cfg.get_value("shadows", SHADOW_FILE_KEYS[key], DEFAULTS[key])
		if not _valid_shadow_value(key, raw[key]):
			raw[key] = DEFAULTS[key]
			result.note = _append_note(result.note, "invalid shadow %s replaced with its default" % SHADOW_FILE_KEYS[key])
	for key: String in LENS_FILE_KEYS:
		raw[key] = cfg.get_value("lens", LENS_FILE_KEYS[key], DEFAULTS[key])
		if not _valid_lens_value(key, raw[key]):
			raw[key] = DEFAULTS[key]
			result.note = _append_note(result.note, "invalid lens %s replaced with its default" % LENS_FILE_KEYS[key])
	# Apply the same isolation to base display, graphics, accessibility and audio
	# values. Reuse the save validator so the accepted values cannot drift apart.
	var recovered_base := false
	for key: String in raw:
		if CAMERA_FILE_KEYS.has(key) or AIRCRAFT_LIGHTING_FILE_KEYS.has(key) or SHADOW_FILE_KEYS.has(key) \
				or LENS_FILE_KEYS.has(key):
			continue
		var single := DEFAULTS.duplicate(true)
		single[key] = raw[key]
		if not validate(single).ok:
			raw[key] = result[key]
			recovered_base = true
	if recovered_base:
		result.note = _append_note(result.note, "invalid display values were replaced with defaults")
	var checked := validate(raw)
	if checked.ok:
		result.merge(checked.config, true)
		if result.writable:
			var stored_owned: Variant = cfg.get_value("meta", GPU_DEFAULTS_KEY, {})
			_upgrade_grass(stored_owned)
			# GFX-IGPU-01: a file that already follows recommendations but predates render_scale never chose it,
			# so the recommendation may adopt it. Files without ownership metadata keep their values.
			if stored_owned is Dictionary and not (stored_owned as Dictionary).is_empty() \
					and not cfg.has_section_key("graphics", "render_scale"):
				stored_owned = (stored_owned as Dictionary).duplicate()
				stored_owned["render_scale"] = DEFAULTS.render_scale
			owned_gpu_defaults.merge(_matching_gpu_defaults(checked.config, stored_owned))
			var review: Variant = cfg.get_value("meta", "gpu_review", {})
			if review is Dictionary and typeof(review.get("adapter")) == TYPE_STRING:
				gpu_review.adapter = review.adapter
				var undo: Variant = review.get("undo")
				_upgrade_grass(undo)
				if undo is Dictionary:
					var candidate: Dictionary = checked.config.duplicate()
					for key: String in owned_gpu_defaults:
						if undo.has(key):
							candidate[key] = undo[key]
					if validate(candidate).ok:
						gpu_review.undo = _matching_gpu_defaults(candidate, undo)

	else:
		result.note = _append_note(result.note, "invalid display values were replaced with defaults")
	return result


static func save_to(file_path: String, candidate: Dictionary, owned_gpu_defaults: Variant = null, gpu_review: Variant = null) -> Error:
	if not candidate.get("writable", true):
		return ERR_FILE_NO_PERMISSION
	var checked := validate(candidate)
	if not checked.ok:
		return ERR_INVALID_DATA
	var error := PreferencesFile._acquire(file_path)
	if error != OK:
		return error
	error = PreferencesFile._recover_locked(file_path, _check_schema)
	if error == OK:
		error = _save_locked(file_path, checked, owned_gpu_defaults, gpu_review, candidate)
	PreferencesFile._release(file_path)
	return error


static func _check_schema(cfg: ConfigFile) -> Error:
	var schema: Variant = cfg.get_value("meta", "schema", -1)
	if typeof(schema) != TYPE_INT or schema < 1:
		return ERR_FILE_CORRUPT
	return ERR_FILE_NO_PERMISSION if schema > SCHEMA else OK


static func _save_locked(file_path: String, checked: Dictionary, owned_gpu_defaults: Variant, gpu_review: Variant,
		snapshot: Dictionary) -> Error:
	# Preserve GPU metadata from the recovered file under the same lock as publication.
	if (owned_gpu_defaults == null or gpu_review == null) and FileAccess.file_exists(file_path):
		var existing := ConfigFile.new()
		if existing.load(file_path) == OK:
			if owned_gpu_defaults == null:
				owned_gpu_defaults = existing.get_value("meta", GPU_DEFAULTS_KEY, {})
				_upgrade_grass(owned_gpu_defaults)
			if gpu_review == null:
				gpu_review = existing.get_value("meta", "gpu_review", {})

	var cfg := ConfigFile.new()
	cfg.set_value("meta", "schema", SCHEMA)
	cfg.set_value("meta", RECONSTRUCTION_AUTO_KEY, true)
	if gpu_review is Dictionary and not gpu_review.is_empty():
		cfg.set_value("meta", "gpu_review", gpu_review)
	var owned := _matching_gpu_defaults(checked.config, owned_gpu_defaults)
	if not owned.is_empty():
		cfg.set_value("meta", GPU_DEFAULTS_KEY, owned)
	cfg.set_value("display", "window_mode", checked.config.window_mode)
	cfg.set_value("display", "window_resolution", checked.config.window_resolution)
	cfg.set_value("display", "ui_scale", checked.config.ui_scale)
	cfg.set_value("graphics", "max_fps", checked.config.max_fps)
	cfg.set_value("graphics", "vsync_mode", checked.config.vsync_mode)
	cfg.set_value("graphics", "msaa_3d", checked.config.msaa_3d)
	cfg.set_value("graphics", "reconstruction", checked.config.reconstruction)
	cfg.set_value("graphics", "render_scale", checked.config.render_scale)
	cfg.set_value("graphics", "dynamic_resolution_fps", checked.config.dynamic_resolution_fps)
	cfg.set_value("graphics", "nvidia_reflex", checked.config.nvidia_reflex)
	cfg.set_value("graphics", "fsr2_sharpness", checked.config.fsr2_sharpness)
	cfg.set_value("graphics", "scene_lights", checked.config.scene_lights)
	cfg.set_value("graphics", "scene_detail", checked.config.scene_detail)
	cfg.set_value("graphics", "aircraft_detail", checked.config.aircraft_detail)
	cfg.set_value("graphics", "daylight", checked.config.daylight)
	cfg.set_value("graphics", "skin_quality", checked.config.skin_quality)
	cfg.set_value("graphics", "tree_detail", checked.config.tree_detail)
	cfg.set_value("graphics", "ground_detail", checked.config.ground_detail)
	cfg.set_value("graphics", "interactive_grass", checked.config.interactive_grass)
	cfg.set_value("graphics", "vehicle_dirt", checked.config.vehicle_dirt)
	cfg.set_value("graphics", "flag_animation", checked.config.flag_animation)
	cfg.set_value("graphics", "birds", checked.config.birds)
	cfg.set_value("graphics", "mountain_rainbow", checked.config.mountain_rainbow)
	cfg.set_value("graphics", "morning_mist", checked.config.morning_mist)
	cfg.set_value("graphics", "night_vision", checked.config.night_vision)
	cfg.set_value("graphics", "advanced_glass", checked.config.advanced_glass)
	cfg.set_value("field", "parked_enabled", checked.config.parked_enabled)
	cfg.set_value("graphics", "parked_detail", checked.config.parked_detail)
	cfg.set_value("graphics", "balloon_model", checked.config.balloon_model)
	cfg.set_value("graphics", "runway_meadow", checked.config.runway_meadow)
	cfg.set_value("graphics", "rc_track", checked.config.rc_track)
	# Shared profiles omit defaults so a lane save cannot turn on Full in an official build.
	# The isolated RT package must remember the chosen mode across Standard and High.
	# In particular, Standard's default Off must survive a later switch back to Vulkan.
	var ray_tracing_defaults := RayTracingSettings.default_request()
	for key: String in ["ray_tracing", "ray_tracing_quality"]:
		if (_private_rt_profile and key == "ray_tracing") or checked.config[key] != ray_tracing_defaults[key]:
			cfg.set_value("graphics", key, checked.config[key])
	cfg.set_value("accessibility", "opaque_panels", checked.config.opaque_panels)
	cfg.set_value("accessibility", "reduced_motion", checked.config.reduced_motion)
	cfg.set_value("accessibility", "home_camera_motion", checked.config.home_camera_motion)
	cfg.set_value("audio", "menu_volume", checked.config.menu_volume)
	cfg.set_value("audio", "master_volume", checked.config.master_volume)
	for key: String in CAMERA_FILE_KEYS:
		cfg.set_value("camera", CAMERA_FILE_KEYS[key], checked.config[key])
	for key: String in AIRCRAFT_LIGHTING_FILE_KEYS:
		cfg.set_value("aircraft_lighting", AIRCRAFT_LIGHTING_FILE_KEYS[key], checked.config[key])
	for key: String in SHADOW_FILE_KEYS:
		cfg.set_value("shadows", SHADOW_FILE_KEYS[key], checked.config[key])
	for key: String in LENS_FILE_KEYS:
		cfg.set_value("lens", LENS_FILE_KEYS[key], checked.config[key])
	return PreferencesFile._save_locked(file_path, cfg, Callable(), _check_schema, snapshot)


## UI scale accepts any 5% increment from 100% through 200%.
static func validate(raw: Variant) -> Dictionary:
	var errors := PackedStringArray()
	if not raw is Dictionary:
		return {"ok": false, "config": {}, "errors": PackedStringArray(["display settings must be a dictionary"])}
	for key: String in DEFAULTS:
		if not raw.has(key) and key not in OPTIONAL_KEYS:
			errors.append("missing %s" % key)
	if typeof(raw.get("window_mode")) != TYPE_STRING or raw.get("window_mode") not in WINDOW_MODES:
		errors.append("window_mode must be windowed or borderless")
	var resolution: Variant = raw.get("window_resolution", DEFAULTS.window_resolution)
	if typeof(resolution) != TYPE_STRING or resolution not in WINDOW_RESOLUTIONS:
		errors.append("window_resolution must be auto or a supported resolution")
	var max_fps: Variant = raw.get("max_fps", DEFAULTS.max_fps)
	if typeof(max_fps) != TYPE_INT or max_fps not in MAX_FPS_VALUES:
		errors.append("max_fps must be one of the supported frame limits")
	var vsync_mode: Variant = raw.get("vsync_mode", DEFAULTS.vsync_mode)
	if typeof(vsync_mode) != TYPE_STRING or vsync_mode not in VSYNC_MODES:
		errors.append("vsync_mode must be enabled or disabled")
	var msaa_3d: Variant = raw.get("msaa_3d", DEFAULTS.msaa_3d)
	if typeof(msaa_3d) != TYPE_INT or msaa_3d not in MSAA_3D_VALUES:
		errors.append("msaa_3d must be an integer from 0 through 3")
	var scene_lights: Variant = raw.get("scene_lights", DEFAULTS.scene_lights)
	if typeof(scene_lights) != TYPE_STRING or scene_lights not in SCENE_LIGHT_LEVELS:
		errors.append("scene_lights must be auto or a level from 1 to 5")
	var scene_detail: Variant = raw.get("scene_detail", DEFAULTS.scene_detail)
	var aircraft_detail: Variant = raw.get("aircraft_detail", DEFAULTS.aircraft_detail)
	var reconstruction: Variant = raw.get("reconstruction", DEFAULTS.reconstruction)
	if typeof(reconstruction) != TYPE_STRING or reconstruction not in RECONSTRUCTION_MODES:
		errors.append("reconstruction must be a supported reconstruction mode")
	var render_scale: Variant = raw.get("render_scale", DEFAULTS.render_scale)
	if typeof(render_scale) != TYPE_INT or render_scale not in RENDER_SCALES:
		errors.append("render_scale must be 100, 85, 75, 67 or 50")
	var dynamic_resolution_fps: Variant = raw.get("dynamic_resolution_fps", DEFAULTS.dynamic_resolution_fps)
	if typeof(dynamic_resolution_fps) != TYPE_INT or dynamic_resolution_fps not in DYNAMIC_RESOLUTION_FPS_VALUES:
		errors.append("dynamic_resolution_fps must be Off or a supported frame target")
	var reflex: Variant = raw.get("nvidia_reflex", DEFAULTS.nvidia_reflex)
	if typeof(reflex) != TYPE_STRING or reflex not in NVIDIA_REFLEX_MODES:
		errors.append("nvidia_reflex must be off, on or boost")
	var sharpness: Variant = raw.get("fsr2_sharpness", DEFAULTS.fsr2_sharpness)
	if typeof(sharpness) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(sharpness)) \
			or float(sharpness) < 0.0 or float(sharpness) > 1.0:
		errors.append("fsr2_sharpness must be finite and between 0 and 1")
	if typeof(scene_detail) != TYPE_STRING or scene_detail not in SCENE_DETAILS:
		errors.append("scene_detail must be auto, low, medium, high or extreme")
	if typeof(aircraft_detail) != TYPE_STRING or aircraft_detail not in AIRCRAFT_DETAILS:
		errors.append("aircraft_detail must be low, balanced or full")
	var daylight: Variant = raw.get("daylight", DEFAULTS.daylight)
	if typeof(daylight) != TYPE_STRING or daylight not in DAYLIGHT_MODES:
		errors.append("daylight must be off, on or bounce")
	var skin_quality: Variant = raw.get("skin_quality", DEFAULTS.skin_quality)
	if typeof(skin_quality) != TYPE_STRING or skin_quality not in SKIN_QUALITIES:
		errors.append("skin_quality must be scene, low, medium or high")
	var tree_detail: Variant = raw.get("tree_detail", DEFAULTS.tree_detail)
	if typeof(tree_detail) != TYPE_STRING or tree_detail not in TREE_DETAILS:
		errors.append("tree_detail must be off, simple or full")
	var ground_detail: Variant = raw.get("ground_detail", DEFAULTS.ground_detail)
	if typeof(ground_detail) != TYPE_STRING or ground_detail not in GROUND_DETAILS:
		errors.append("ground_detail must be simple, full or ultra")
	var flag_animation: Variant = raw.get("flag_animation", DEFAULTS.flag_animation)
	if typeof(flag_animation) != TYPE_STRING or flag_animation not in FLAG_ANIMATIONS:
		errors.append("flag_animation must be auto, static, basic or detailed")
	var vehicle_dirt: Variant = raw.get("vehicle_dirt", DEFAULTS.vehicle_dirt)
	if typeof(vehicle_dirt) != TYPE_STRING or vehicle_dirt not in VEHICLE_DIRT_LEVELS:
		errors.append("vehicle_dirt must be off, low, medium or high")
	var interactive_grass: Variant = raw.get("interactive_grass", DEFAULTS.interactive_grass)
	if typeof(interactive_grass) != TYPE_STRING or interactive_grass not in GRASS_LEVELS:
		errors.append("interactive_grass must be off, low, medium or high")
	var mountain_rainbow: Variant = raw.get("mountain_rainbow", DEFAULTS.mountain_rainbow)
	if typeof(mountain_rainbow) != TYPE_BOOL:
		errors.append("mountain_rainbow must be boolean")
	var morning_mist: Variant = raw.get("morning_mist", DEFAULTS.morning_mist)
	if typeof(morning_mist) != TYPE_STRING or morning_mist not in MORNING_MIST_LEVELS:
		errors.append("morning_mist must be off, light or full")
	var night_vision: Variant = raw.get("night_vision", DEFAULTS.night_vision)
	if typeof(night_vision) != TYPE_STRING or night_vision not in NIGHT_VISION_LEVELS:
		errors.append("night_vision must be off, light or full")
	var advanced_glass: Variant = raw.get("advanced_glass", DEFAULTS.advanced_glass)
	if typeof(advanced_glass) != TYPE_BOOL:
		errors.append("advanced_glass must be boolean")
	var parked_enabled: Variant = raw.get("parked_enabled", DEFAULTS.parked_enabled)
	if typeof(parked_enabled) != TYPE_BOOL:
		errors.append("parked_enabled must be boolean")
	var parked_detail: Variant = raw.get("parked_detail", DEFAULTS.parked_detail)
	if typeof(parked_detail) != TYPE_STRING or parked_detail not in PARKED_DETAILS:
		errors.append("parked_detail must be auto, lightweight, standard or detailed")
	var balloon_model: Variant = raw.get("balloon_model", DEFAULTS.balloon_model)
	if typeof(balloon_model) != TYPE_STRING or balloon_model not in BALLOON_MODELS:
		errors.append("balloon_model must be off, auto, classic or detailed")
	var birds: Variant = raw.get("birds", DEFAULTS.birds)
	if typeof(birds) != TYPE_STRING or birds not in BIRD_LEVELS:
		errors.append("birds must be off, few, normal or many")
	var runway_meadow: Variant = raw.get("runway_meadow", DEFAULTS.runway_meadow)
	if typeof(runway_meadow) != TYPE_STRING or runway_meadow not in RUNWAY_MEADOW_LEVELS:
		errors.append("runway_meadow must be off or on")
	var rc_track: Variant = raw.get("rc_track", DEFAULTS.rc_track)
	if typeof(rc_track) != TYPE_STRING or rc_track not in RC_TRACK_LEVELS:
		errors.append("rc_track must be auto, on or off")
	var ray_tracing_defaults := RayTracingSettings.default_request()
	for key: String in RayTracingSettings.DEFAULTS:
		if not _valid_ray_tracing_value(key, raw.get(key, ray_tracing_defaults[key])):
			errors.append("%s must be one of %s" % [key, ", ".join(RayTracingSettings.CHOICES[key])])
	for key: String in AIRCRAFT_LIGHTING_FILE_KEYS:
		if not _valid_aircraft_lighting_value(key, raw.get(key, DEFAULTS[key])):
			errors.append("%s has an invalid aircraft lighting value" % key)
	for key: String in SHADOW_FILE_KEYS:
		if not _valid_shadow_value(key, raw.get(key, DEFAULTS[key])):
			errors.append("%s has an invalid shadow value" % key)
	for key: String in LENS_FILE_KEYS:
		if not _valid_lens_value(key, raw.get(key, DEFAULTS[key])):
			errors.append("%s has an invalid lens effect value" % key)
	var scale: Variant = raw.get("ui_scale")
	if typeof(scale) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(scale)) \
			or float(scale) < 1.0 or float(scale) > 2.0 \
			or not is_equal_approx((float(scale) - 1.0) * 20.0, round((float(scale) - 1.0) * 20.0)):
		errors.append("ui_scale must be a 5% increment from 1.0 through 2.0")
	for key: String in ["opaque_panels", "reduced_motion"]:
		if typeof(raw.get(key)) != TYPE_BOOL:
			errors.append("%s must be a boolean" % key)
	var home_camera_motion: Variant = raw.get("home_camera_motion", DEFAULTS.home_camera_motion)
	if typeof(home_camera_motion) != TYPE_BOOL:
		errors.append("home_camera_motion must be a boolean")
	for key: String in AUDIO_LEVEL_KEYS:
		var level: Variant = raw.get(key, DEFAULTS[key])
		if typeof(level) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(level)) \
				or float(level) < 0.0 or float(level) > 1.0:
			errors.append("%s must be finite and between 0 and 1" % key)
	errors.append_array(CameraSettings.errors(raw))
	if not errors.is_empty():
		return {"ok": false, "config": {}, "errors": errors}
	var normalized := {
		"window_mode": raw.window_mode,
		"window_resolution": resolution,
		"max_fps": max_fps,
		"vsync_mode": vsync_mode,
		"msaa_3d": msaa_3d,
		"reconstruction": reconstruction,
		"render_scale": render_scale,
		"dynamic_resolution_fps": dynamic_resolution_fps,
		"nvidia_reflex": reflex,
		"fsr2_sharpness": float(sharpness),
		"scene_detail": scene_detail,
		"scene_lights": scene_lights,
		"aircraft_detail": aircraft_detail,
		"skin_quality": skin_quality,
		"daylight": daylight,
		"tree_detail": tree_detail,
		"ground_detail": ground_detail,
		"interactive_grass": interactive_grass,
		"vehicle_dirt": vehicle_dirt,
		"flag_animation": flag_animation,
		"birds": birds,
		"parked_enabled": parked_enabled,
		"parked_detail": parked_detail,
		"balloon_model": balloon_model,
		"mountain_rainbow": mountain_rainbow,
		"morning_mist": morning_mist,
		"night_vision": night_vision,
		"advanced_glass": advanced_glass,
		"runway_meadow": runway_meadow,
		"rc_track": rc_track,
		"ui_scale": float(raw.ui_scale),
		"opaque_panels": raw.opaque_panels,
		"reduced_motion": raw.reduced_motion,
		"home_camera_motion": home_camera_motion,
		"menu_volume": float(raw.get("menu_volume", DEFAULTS.menu_volume)),
		"master_volume": float(raw.get("master_volume", DEFAULTS.master_volume)),
		"aircraft_lighting_quality_source": raw.get("aircraft_lighting_quality_source", DEFAULTS.aircraft_lighting_quality_source),
		"aircraft_lighting_quality": raw.get("aircraft_lighting_quality", DEFAULTS.aircraft_lighting_quality),
		"aircraft_lighting_reduced_flashes": raw.get("aircraft_lighting_reduced_flashes", DEFAULTS.aircraft_lighting_reduced_flashes),
		"aircraft_lighting_show_vfx": raw.get("aircraft_lighting_show_vfx", DEFAULTS.aircraft_lighting_show_vfx),
	}
	for key: String in SHADOW_FILE_KEYS:
		normalized[key] = raw.get(key, DEFAULTS[key])
	for key: String in LENS_FILE_KEYS:
		normalized[key] = raw.get(key, DEFAULTS[key])
	for key: String in RayTracingSettings.DEFAULTS:
		normalized[key] = raw.get(key, ray_tracing_defaults[key])
	normalized.merge(CameraSettings.normalized(raw))
	return {"ok": true, "config": normalized, "errors": errors}


static func _preserve_bad_file(file_path: String, result: Dictionary, reason: String) -> Dictionary:
	var preserved := BadSettingsBackup.preserve(file_path)
	var backup: String = preserved.backup
	var err: int = preserved.error
	if err != OK:
		result.writable = false
	result.note = "%s; %s" % [reason, "kept as " + backup.get_file() if err == OK else "could not keep a copy (error %d); original will not be overwritten" % err]
	return result


static func _append_note(existing: String, addition: String) -> String:
	return addition if existing.is_empty() else existing + "; " + addition


static func _valid_aircraft_lighting_value(key: String, value: Variant) -> bool:
	match key:
		"aircraft_lighting_quality_source":
			return value is String and value in ["inherited", "explicit", "legacy"]
		"aircraft_lighting_quality":
			return typeof(value) == TYPE_STRING and LIGHTING_QUALITY_LEVELS.has(value)
		"aircraft_lighting_reduced_flashes", "aircraft_lighting_show_vfx":
			return typeof(value) == TYPE_BOOL
		_:
			return false


static func _valid_lens_value(key: String, value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	match key:
		"lens_effects":
			return value in LensSettings.QUALITIES
		"impact_effects":
			return value in LensSettings.IMPACT_STYLES
		"impact_colour":
			return value in LensSettings.IMPACT_COLOURS
		"lens_rain", "lens_glasses", "lens_grime", "lens_clear_centre":
			return value in LensSettings.SWITCHES
		_:
			return false


## VQ-RT-F4: a saved value must be a String the ray-tracing normalizer keeps unchanged.
static func _valid_ray_tracing_value(key: String, value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and RayTracingSettings.normalize({key: value}).get(key) == value


static func _valid_shadow_value(key: String, value: Variant) -> bool:
	if typeof(value) != TYPE_STRING:
		return false
	match key:
		"shadow_quality": return value in ShadowSettings.QUALITY
		"shadow_technique": return value in ShadowSettings.TECHNIQUES
		"shadow_aircraft_cue": return value in ShadowSettings.AIRCRAFT_CUES
		"shadow_distance": return value in ShadowSettings.DISTANCES
		"shadow_softness": return value in ShadowSettings.SOFTNESS
		"shadow_cloud": return value in ShadowSettings.CLOUD
	return false


static func _config_only(loaded: Dictionary) -> Dictionary:
	var config_only := {}
	for key: String in DEFAULTS:
		config_only[key] = loaded.get(key, DEFAULTS[key])
	return config_only
