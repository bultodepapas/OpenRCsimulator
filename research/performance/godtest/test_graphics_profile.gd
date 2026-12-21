extends SceneTree
## GOD-13: exercise the complete policy through the real persisted product preferences.

const Preferences := preload("res://app_state/display_preferences.gd")
const Policy := preload("res://render/auto_graphics_policy.gd")
const Graphics := preload("res://debug/godtest_graphics.gd")
var failures := 0
var checks := 0
var profile_dir := ""


class ProfileDriver extends "res://debug/godtest_driver.gd":
	func _ready() -> void: pass
	func _process(_delta: float) -> void: pass
	func _fail(message: String) -> void:
		failure = message
	func _automatic_graphics_policy() -> Dictionary:
		var facts := {screen = Vector2i(1920, 1080), usable = Vector2i(1920, 1040),
			cpu_threads = 6, arm64 = false, forward_plus = false, output_pixels = 1920 * 1080,
			dynamic_resolution_supported = false, compatibility_adaptation_supported = true,
			metalfx_spatial_available = false}
		return {inputs = {adapter = "Intel(R) UHD Graphics 630", output_pixels = 1920 * 1080},
			recommendation = Policy.first_run("Intel(R) UHD Graphics 630", "Linux", 1.0, 60.0, facts)}


class ProfileApp extends Node:
	var flight: Node3D
	var ground_vehicle: Node3D
	var home_scene: Node3D
	var display_preferences: RefCounted


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var owned := OS.get_environment("OPENRC_GODTEST_TEST_PROFILE").replace("\\", "/").simplify_path()
	var user_dir := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	# Explicit file paths work on macOS too, where XDG_DATA_HOME/APPDATA are ignored.
	if owned.is_empty() or not owned.is_absolute_path() or owned == user_dir or not DirAccess.dir_exists_absolute(owned) \
		or not DirAccess.get_files_at(owned).is_empty() or not DirAccess.get_directories_at(owned).is_empty():
		_check(false, "explicit empty disposable profile directory required")
	else:
		profile_dir = owned
		for index: int in 4:
			_case(index)
		_rejections()
		_driver_integration()
		_startup_paint()
		_shadow_overrides("automatic")
		_shadow_overrides("fixed")
		_shadow_observation()
	print("GOD_GRAPHICS_PROFILE_TESTS: ", checks, " checks, ", failures, " failed")
	quit(0 if failures == 0 else 1)


func _case(index: int) -> void:
	var manifest := {window_mode = "borderless", resolution = [1920, 1080], scene_detail = "low",
		camera = "pilot", max_fps = 0, vsync_mode = "disabled"}
	if index == 1: manifest.merge({render_scale = 85, dynamic_resolution_fps = 60})
	if index == 2: manifest.merge({render_scale = 100, dynamic_resolution_fps = 0, max_fps = 60, vsync_mode = "enabled"})
	if index == 3: manifest.resolution = [3840, 2160]
	var candidate := Preferences.DEFAULTS.duplicate(true)
	candidate.merge({window_mode = manifest.window_mode, window_resolution = "auto", scene_detail = manifest.scene_detail,
		camera_view = "pilot", camera_auto_zoom = false, max_fps = manifest.max_fps, vsync_mode = manifest.vsync_mode,
		reconstruction = "native", master_volume = 0.0}, true)
	var path := profile_dir.path_join("graphics-%d.display" % index)
	_check(not FileAccess.file_exists(path), "fixture uses a fresh path")
	_check(Preferences.save_to(path, candidate) == OK, "fixture baseline saved")
	var adapter := "Intel(R) UHD Graphics 630" if index != 3 else "NVIDIA GeForce RTX 3090"
	var pixels := 1920 * 1080 if index != 3 else 3840 * 2160
	var facts := {screen = Vector2i(1920, 1080), usable = Vector2i(1920, 1040),
		cpu_threads = 6, arm64 = false, forward_plus = index == 3, output_pixels = pixels,
		dynamic_resolution_supported = false, compatibility_adaptation_supported = index != 3,
		metalfx_spatial_available = false}
	var recommendation := Policy.first_run(adapter, "Linux", 1.0, 60.0, facts)
	if index != 3:
		# Independent policy expectations: the old GPU_MANAGED_KEYS filter lost these values.
		for key: String in ["tree_detail", "ground_detail"]:
			_check(recommendation.get(key) == "simple", "UHD policy recommends simple " + key)
		_check(recommendation.get("dynamic_resolution_fps") == 30, "product can recommend Compatibility adaptation")
	var prepared := Graphics.prepare(path, manifest, recommendation, {adapter = adapter, output_pixels = pixels})
	_check(prepared.ok, "complete recommendation persisted")
	if not prepared.ok: return
	var receipt: Dictionary = prepared.receipt
	var loaded := Preferences.new(path)
	_check(Graphics.mismatch(receipt.expected, loaded.config).is_empty(), "real product loader matches all expected values")
	_check(int(loaded.config.dynamic_resolution_fps) == int(manifest.get("dynamic_resolution_fps", 0)), "benchmark target overrides implicit adaptation")
	_check(loaded.config.max_fps == manifest.max_fps and loaded.config.vsync_mode == manifest.vsync_mode, "pacing preserved")
	_check(loaded.config.window_mode == "borderless" and loaded.config.scene_detail == "low", "window and scene preserved")
	_check(loaded.config.camera_view == "pilot" and not loaded.config.camera_auto_zoom, "camera preserved")
	_check(loaded.config.reconstruction == "native" and loaded.config.master_volume == 0.0, "reconstruction and mute preserved")
	if manifest.has("render_scale"):
		_check(loaded.config.render_scale == manifest.render_scale, "explicit scale preserved")
	elif index != 3:
		_check(loaded.config.render_scale == 75, "recommended scale applied")
	if index != 3:
		for key: String in ["tree_detail", "ground_detail"]:
			_check(loaded.config[key] == "simple", "independent " + key + " reaches product")
		for key: String in ["lens_effects", "lens_rain", "lens_grime", "impact_effects"]:
			_check(loaded.config[key] == "off", "lightweight " + key + " reaches product")
		_check(loaded.config.flag_animation == "auto" and loaded.config.shadow_softness == "hard", "Automatic flags and hard shadows reach product")
		_check(loaded.config.birds == "few", "lightweight hardware keeps Few birds")
		_check(not loaded.config.aircraft_lighting_show_vfx, "aircraft VFX disabled by policy")
		_check(loaded.config.aircraft_detail == "balanced", "absent aircraft recommendation retains product default")
	for key: String in recommendation:
		_check(receipt.applied.has(key) != receipt.skipped.has(key), "every policy key is accounted for exactly once: " + key)
	var corrupt := loaded.config.duplicate(true)
	corrupt.tree_detail = "full" if loaded.config.tree_detail == "simple" else "simple"
	_check(not Graphics.mismatch(receipt.expected, corrupt).is_empty() if receipt.expected.has("tree_detail") else true, "changed readback is detected")


func _rejections() -> void:
	for index: int in 2:
		var path := profile_dir.path_join("invalid-graphics-%d.display" % index)
		_check(Preferences.save_to(path, Preferences.DEFAULTS.duplicate(true)) == OK, "negative baseline saved")
		var recommendation := {future_unpersisted_key = "simple"} if index == 0 else {tree_detail = "invalid"}
		var result := Graphics.prepare(path, {}, recommendation, {})
		_check(not result.ok, "unknown or invalid policy preference is refused")


func _driver_integration() -> void:
	var driver := ProfileDriver.new()
	driver.config = {graphics = "automatic", window_mode = "borderless", resolution = [1920, 1080],
		scene_detail = "low", camera = "pilot", max_fps = 0, vsync_mode = "disabled",
		aircraft = "sebart-avanti-s-a200-p100rx", paint = "elan_35"}
	driver._prepare_profile(profile_dir)
	var profile := preload("res://app_state/preferences.gd").load_from(profile_dir.path_join("settings.cfg"))
	_check(profile.paint_favorites == {"jensen-das-ugly-stik-60": "", "sebart-avanti-s-a200-p100rx": "elan_35"},
		"explicit paint fixes both the parked startup model and the selected model")
	_check(not profile.random_sky_on_start and profile.sky_config == SkyConfig.defaults(),
		"paint comparisons start with the same cloud motion before the weather dialog")
	_check(driver.failure.is_empty(), "real driver prepares the complete automatic profile")
	_check(driver.graphics_profile.get("format") == Graphics.FORMAT, "driver records versioned graphics evidence")
	var app := ProfileApp.new()
	app.display_preferences = Preferences.new(profile_dir.path_join("settings.cfg.display"))
	driver.app = app
	_check(app.display_preferences.config.tree_detail == "simple" and app.display_preferences.config.ground_detail == "simple", "driver no longer filters independent lightweight controls")
	_check(driver._check_graphics("test Home"), "driver accepts product readback")
	app.display_preferences.config.tree_detail = "full"
	_check(not driver._check_graphics("test flight") and not driver.failure.is_empty(), "driver refuses changed loaded graphics")
	driver.free()
	app.free()


func _startup_paint() -> void:
	var directory := profile_dir.path_join("stik")
	_check(DirAccess.make_dir_absolute(directory) == OK, "fresh Stik profile")
	var driver := ProfileDriver.new()
	driver.config = {graphics = "fixed", window_mode = "borderless", resolution = [1920, 1080],
		aircraft = "jensen-das-ugly-stik-60", paint = "silver_ace"}
	driver._prepare_profile(directory)
	var profile := preload("res://app_state/preferences.gd").load_from(directory.path_join("settings.cfg"))
	_check(driver.failure.is_empty() and profile.paint_favorites == {"jensen-das-ugly-stik-60": "silver_ace"},
		"the requested Stik paint takes precedence over the factory startup paint")
	driver.free()


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func _shadow_overrides(mode: String) -> void:
	var directory := profile_dir.path_join("shadow-" + mode)
	_check(DirAccess.make_dir_absolute(directory) == OK, "fresh shadow test profile")
	var driver := ProfileDriver.new()
	var requested := {shadow_technique = "shadowcore", shadow_quality = "ultra",
		shadow_distance = "far", shadow_aircraft_cue = "sun", shadow_softness = "soft", shadow_cloud = "off"}
	driver.config = {graphics = mode, window_mode = "borderless", resolution = [1920, 1080]}
	driver.config.merge(requested)
	driver._prepare_profile(directory)
	_check(driver.paint_favorites.is_empty(), "unpainted runs retain normal Home selection")
	_check(driver.failure.is_empty(), mode + " prepares shadow overrides")
	var app := ProfileApp.new()
	app.display_preferences = Preferences.new(directory.path_join("settings.cfg.display"))
	driver.app = app
	_check(Graphics.mismatch(requested, app.display_preferences.config).is_empty(), mode + " reads all shadow settings")
	_check(driver._check_graphics("Home"), mode + " accepts shadow readback")
	app.display_preferences.config.shadow_technique = "auto"
	_check(not driver._check_graphics("flight"), mode + " rejects changed shadow settings")
	driver.free()
	app.free()


func _shadow_observation() -> void:
	var driver := ProfileDriver.new()
	var app := ProfileApp.new()
	driver.app = app
	app.display_preferences = Preferences.new(profile_dir.path_join("fixed-observation.display"))
	root.add_child(app)
	app.flight = Node3D.new()
	app.add_child(app.flight)
	app.home_scene = Node3D.new()
	app.add_child(app.home_scene)
	var carrier := ProfileDriver.CueShadow.create(app.flight, "auto", true)
	var projector := ProfileDriver.ProjectedShadow.new()
	projector.name = "ProjectedShadow"
	carrier.add_child(projector)
	var field := ProfileDriver.FieldShadows.new()
	field.name = "ProjectedFieldShadows"
	app.flight.add_child(field)
	ProfileDriver.FieldPolicy.attach(app.flight)
	var baseline := driver._shadow_receipt()
	_check(baseline.installed.depth_projectors == 0 and baseline.installed.field_maps == 0,
		"an empty manager and a planar cue have no depth coverage")
	# Exercise the registered owners without rendering any pixels.
	projector.depth_shadow = true
	projector.shadow_core = preload("res://render/shadow_core.gd").new()
	field.club_map = Node.new()
	field.add_child(field.club_map)
	var observed := driver._shadow_receipt()
	_check(observed.installed.depth_projectors == 1 and observed.installed.field_maps == 1,
		"phase-end receipts count the active world's registered projectors and Club base map")
	_check(observed.installed.native_projectors == int(projector.shadow_core.native_fit()),
		"projector count follows the actual fitter")
	app.flight = null
	var home := driver._shadow_receipt()
	_check(home.installed.depth_projectors == 0 and home.installed.field_maps == 0,
		"returning to Home excludes a retained flight world")
	driver.free()
	app.free()
