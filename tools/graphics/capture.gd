## Repeatable native renderer captures for the opt-in graphics comparison.
## Uses the production field, atmosphere, lake, scenery and aircraft builders.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const FieldRenderer := preload("res://render/field.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Airplane := preload("res://render/airplane.gd")
const Frames := preload("res://render/frames.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const Lighting := preload("res://render/time_of_day_lighting.gd")
const TimeConfig := preload("res://environment/time_of_day_config.gd")
const HighGraphics := preload("res://render/high_graphics_profile.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const Shadow := preload("res://render/shadow.gd")

const SHADOW_ARGUMENTS := {"--shadow-technique": "shadow_technique", "--shadow-quality": "shadow_quality",
	"--shadow-distance": "shadow_distance", "--shadow-softness": "shadow_softness", "--shadow-cue": "shadow_aircraft_cue"}

const DEFAULT_AIRCRAFT := "jensen-das-ugly-stik-60"
const P51_AIRCRAFT := "p51d-mustang-120"
const DEFAULT_WIDTH := 1920
const WIDTHS := [1280, 1920, 2560, 3840]
const WARMUP_SECONDS := 10.0

var _values: Dictionary = {}
## The aircraft cue's per-frame update (as flight calls it every frame), when --aircraft-cue=on.
var _cue_update := Callable()


func _initialize() -> void:
	var parsed := _parse_args(OS.get_cmdline_user_args())
	if not parsed.ok:
		printerr("graphics capture: ", parsed.error)
		quit(2)
		return
	if parsed.help:
		print("Usage: --script tools/graphics/capture.gd -- --out PATH [--width 1280|1920|2560] [--aircraft default|p51d-mustang-120] [--hour 0..24] [--view all|aircraftground|pilot|pavilion|lake|flightline|windsock] [--seconds N] [--contact-shadows profile|off|on] [--aa msaa4|none|taa|fsr2_native] [--scale native|bilinear67|metalfx_spatial_85|metalfx_spatial_quality] [--aircraft-cue off|on]")
		quit()
		return
	_values = parsed.values
	run.call_deferred()


func _parse_args(raw: PackedStringArray) -> Dictionary:
	var values := {}
	var allowed := ["--out", "--width", "--aircraft", "--hour", "--view", "--seconds", "--contact-shadows", "--aa", "--scale",
		"--aircraft-cue", "--aircraft-motion"]
	allowed.append_array(SHADOW_ARGUMENTS.keys())
	var i := 0
	while i < raw.size():
		var token: String = raw[i]
		if token == "--help":
			return {ok = true, help = true, values = {}}
		var equals := token.find("=")
		var key := token if equals < 0 else token.substr(0, equals)
		if not allowed.has(key):
			return {ok = false, error = "unknown argument '%s'" % token}
		var value := ""
		if equals >= 0:
			value = token.substr(equals + 1)
		else:
			i += 1
			if i >= raw.size() or raw[i].begins_with("--"):
				return {ok = false, error = "%s requires a value" % key}
			value = raw[i]
		if values.has(key) or value.strip_edges().is_empty():
			return {ok = false, error = "%s was repeated or has an empty value" % key}
		values[key] = value.strip_edges()
		i += 1
	if not values.has("--out"):
		return {ok = false, error = "--out is required"}
	var shadows := ShadowSettings.DEFAULTS.duplicate(true)
	for flag: String in SHADOW_ARGUMENTS:
		if values.has(flag):
			var key: String = SHADOW_ARGUMENTS[flag]
			if not ShadowSettings.CHOICES[key].has(values[flag]):
				return {ok = false, error = "%s must be one of %s" % [flag, str(ShadowSettings.CHOICES[key])]}
			shadows[key] = values[flag]
	var width := DEFAULT_WIDTH
	if values.has("--width"):
		if not str(values["--width"]).is_valid_int():
			return {ok = false, error = "--width must be 1280, 1920, 2560 or 3840"}
		width = int(values["--width"])
	if not WIDTHS.has(width):
		return {ok = false, error = "--width must be 1280, 1920, 2560 or 3840"}
	var aircraft := str(values.get("--aircraft", "default"))
	if aircraft not in ["default", P51_AIRCRAFT]:
		return {ok = false, error = "--aircraft must be default or %s" % P51_AIRCRAFT}
	var view := str(values.get("--view", "all"))
	if view not in ["all", "aircraftground", "pilot", "pavilion", "lake", "flightline", "windsock"]:
		return {ok = false, error = "--view must be all, aircraftground, pilot, pavilion, lake, flightline or windsock"}
	if values.has("--hour"):
		if not str(values["--hour"]).is_valid_float():
			return {ok = false, error = "--hour must be in [0, 24)"}
		var hour := float(values["--hour"])
		if not is_finite(hour) or hour < 0.0 or hour >= 24.0:
			return {ok = false, error = "--hour must be in [0, 24)"}
	var seconds := 0.0
	var contact_shadows := str(values.get("--contact-shadows", "profile"))
	if contact_shadows not in ["profile", "off", "on"]:
		return {ok = false, error = "--contact-shadows must be profile, off or on"}
	# VQ-04b SA-02/SA-25: draw the production planar aircraft cue (bind, articulation and handoff as in flight).
	var aircraft_cue := str(values.get("--aircraft-cue", "off"))
	if aircraft_cue not in ["off", "on"]:
		return {ok = false, error = "--aircraft-cue must be off or on"}
	# SA-25: spin the aircraft a little every frame so masks and native maps do the work of a flight.
	var aircraft_motion := str(values.get("--aircraft-motion", "off"))
	if aircraft_motion not in ["off", "spin"]:
		return {ok = false, error = "--aircraft-motion must be off or spin"}
	var aa := str(values.get("--aa", "msaa4"))
	if aa not in ["msaa4", "none", "taa", "fsr2_native"]:
		return {ok = false, error = "--aa must be msaa4, none, taa or fsr2_native"}
	# DT-MAC-06b C1: 3D input scale for Retina comparisons; MetalFX also needs OPENRC_METALFX_TRIAL=1 and Metal.
	var scale := str(values.get("--scale", "native"))
	if scale not in ["native", "bilinear67", "metalfx_spatial_85", "metalfx_spatial_quality"]:
		return {ok = false, error = "--scale must be native, bilinear67, metalfx_spatial_85 or metalfx_spatial_quality"}
	if scale != "native" and aa != "msaa4":
		return {ok = false, error = "--scale comparisons keep the default 4x MSAA"}
	if values.has("--seconds"):
		if not str(values["--seconds"]).is_valid_float():
			return {ok = false, error = "--seconds must be greater than zero"}
		seconds = float(values["--seconds"])
		if not is_finite(seconds) or seconds <= 0.0 or seconds > 1800.0:
			return {ok = false, error = "--seconds must be in (0, 1800]"}
		if view == "all":
			return {ok = false, error = "--seconds profiling requires one named --view"}
	return {ok = true, help = false, values = {out = str(values["--out"]), width = width,
		aircraft = aircraft, hour = float(values.get("--hour", "-1")), view = view, seconds = seconds, contact_shadows = contact_shadows, aa = aa, shadows = shadows, scale = scale,
		aircraft_cue = aircraft_cue, aircraft_motion = aircraft_motion}}


func run() -> void:
	ShadowSettings.apply(_values.shadows)
	if _values.aa in ["taa", "fsr2_native"] and not HighGraphics.active():
		_fail("temporal AA comparisons require native High")
		return
	var out := _prepare_output(str(_values.out))
	if out.is_empty():
		_fail("--out must name a new directory; existing paths are never overwritten")
		return
	var loaded := FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	if not loaded.ok:
		_fail("production field failed validation: " + "; ".join(loaded.errors))
		return
	var lighting: Dictionary = {}
	if float(_values.hour) >= 0.0:
		var config: Dictionary = TimeConfig.defaults()
		config.mode = "astronomical"
		config.local_seconds = float(_values.hour) * 3600.0
		lighting = Lighting.snapshot(config)

	# Make this producer independent of desktop toggles while retaining the bundled accepted scenery.
	OS.set_environment("OPENRC_SCENERY", "on")
	OS.set_environment("OPENRC_SCENERY_QUALITY", "high")
	OS.set_environment("OPENRC_SCENERY_AUDIO", "off")
	OS.set_environment("OPENRC_SCENERY_FILE", "")
	OS.set_environment("OPENRC_LAKE", "on")
	Atmosphere.state = {}
	Atmosphere.engine_shadows = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.render_loop_enabled = false
	var size := Vector2i(int(_values.width), int(int(_values.width) * 9.0 / 16.0))
	root.size = size
	var viewport := SubViewport.new()
	viewport.name = "GraphicsComparisonViewport"
	viewport.size = size
	viewport.msaa_3d = Viewport.MSAA_4X if _values.aa == "msaa4" else Viewport.MSAA_DISABLED
	viewport.use_taa = _values.aa == "taa"
	if _values.aa == "fsr2_native":
		# Reuse product reconstruction at full resolution, without an extra sharpener.
		Reconstruction.apply(viewport, {reconstruction = "fsr2_native", fsr2_sharpness = 0.0})
		if Reconstruction.describe(viewport).effective != "fsr2_native":
			viewport.free()
			_fail("FSR2 Native AA is unavailable; refusing a mislabeled fallback capture")
			return
	if _values.scale == "bilinear67":
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		viewport.scaling_3d_scale = 2.0 / 3.0
	elif _values.scale != "native":
		Reconstruction.apply(viewport, {reconstruction = _values.scale, msaa_3d = Viewport.MSAA_4X})
		if Reconstruction.describe(viewport).selected != _values.scale:
			viewport.free()
			_fail("%s is unavailable here (needs OPENRC_METALFX_TRIAL=1 and Metal); refusing a mislabeled capture" % _values.scale)
			return
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	ShaderClock.register()
	ShaderClock.update(0.0)
	var world := Node3D.new()
	world.name = "GraphicsComparisonWorld"
	viewport.add_child(world)
	var environment := Atmosphere.environment(lighting)
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	world.add_child(world_environment)
	var field_node := FieldRenderer.build(loaded.field, lighting)
	world.add_child(field_node)
	var sun := Atmosphere.create_sun(world, lighting)
	if _values.contact_shadows != "profile":
		if not HighGraphics.active():
			_fail("contact-shadow A/B controls require native High")
			return
		ProjectSettings.set_setting(HighGraphics.CONTACT_SHADOW_SETTING, _values.contact_shadows == "on")
	var camera := Camera3D.new()
	camera.name = "ComparisonCamera"
	camera.fov = 50.0
	camera.near = 0.1
	camera.far = 21000.0
	world.add_child(camera)
	camera.current = true
	var aircraft_id := P51_AIRCRAFT if _values.aircraft == P51_AIRCRAFT else DEFAULT_AIRCRAFT
	var aircraft_data: Dictionary = Airplane.build(aircraft_id)
	if aircraft_data.is_empty() or not (aircraft_data.get("root") is Node3D):
		world.queue_free()
		viewport.queue_free()
		await process_frame
		_fail("production aircraft builder failed for '%s'" % aircraft_id)
		return
	var aircraft: Node3D = aircraft_data.root
	aircraft.name = "ComparisonAirplane"
	aircraft.visible = false
	world.add_child(aircraft)
	var cue: MeshInstance3D = null
	var cue_extent := Vector2.ZERO
	if _values.aircraft_cue == "on":
		cue = Shadow.create(world)
		Shadow.Projected.tag_articulation(aircraft_data)
		Shadow.bind_model(cue, aircraft)
		cue_extent = Shadow.model_extent(aircraft)
	var cases: Array[Dictionary] = []
	for item: Dictionary in _view_cases():
		if _values.view == "all" or item.id == _values.view:
			cases.append(item)
	var profile: Dictionary = HighGraphics.describe()
	var case_reports: Array[Dictionary] = []
	var status := 0
	for item: Dictionary in cases:
		var camera_ned: Array = item.camera_ned
		var target_ned: Array = item.target_ned
		camera.position = Frames.ned_to_render(camera_ned)
		camera.look_at(Frames.ned_to_render(target_ned), Vector3.UP)
		var aircraft_visible := bool(item.aircraft_visible)
		aircraft.visible = aircraft_visible
		if aircraft_visible:
			aircraft.position = Frames.ned_to_render(item.aircraft_ned)
			aircraft.basis = Frames.attitude_to_render(deg_to_rad(float(item.aircraft_yaw_deg)), 0.0, 0.0)
		ShaderClock.update(0.0)
		Atmosphere.update_clouds(environment, 0.0)
		if cue != null or _values.aircraft_motion == "spin":
			if cue != null:
				cue.visible = aircraft_visible
			var spin: bool = _values.aircraft_motion == "spin" and aircraft_visible
			_cue_update = func() -> void:
				if spin:
					aircraft.rotate_y(deg_to_rad(1.0))
				if cue != null:
					Shadow.update(cue, aircraft.basis, aircraft.position, cue_extent.x, cue_extent.y, Atmosphere.shadow_direction(lighting),
						Shadow.cue_strength("auto", Atmosphere.shadow_strength(lighting)), "auto", 0.0)
			_cue_update.call()
		var entry := {"id": item.id, "camera_ned": camera_ned, "target_ned": target_ned,
			"aircraft_id": aircraft_id, "aircraft_visible": aircraft_visible,
			"aircraft_ned": item.get("aircraft_ned", []), "manual_draw": true}
		if float(_values.seconds) > 0.0:
			entry["profile"] = await _profile_view(viewport, camera, float(_values.seconds))
		else:
			await _settle_frames(90)
			var image := viewport.get_texture().get_image()
			var image_path := out.path_join(str(item.id) + ".png")
			if image.is_empty() or image.save_png(image_path) != OK:
				printerr("graphics capture: failed to save %s" % image_path)
				status = 1
				break
			entry["image"] = image_path
			entry["settled_draw_frames"] = 90
		entry["counters"] = _counters(viewport)
		case_reports.append(entry)
		print("graphics capture: %s complete" % item.id)

	var sun_params: Dictionary = Atmosphere.parameters(lighting)
	var report := {"format": "openrc-graphics-capture v1", "engine": Engine.get_version_info(),
		"shadows": ShadowSettings.describe(),
		"native_field_casters": field_node.get_meta("shadow_native_casters", {}),
		"renderer": RenderingServer.get_current_rendering_method(), "profile": profile,
		"gpu": {"name": RenderingServer.get_video_adapter_name(), "api": RenderingServer.get_video_adapter_api_version()},
		"viewport": [size.x, size.y], "msaa_3d": viewport.msaa_3d, "offscreen": true,
		"aa": {"requested": _values.aa, "use_taa": viewport.use_taa,
			"scaling_3d_mode": viewport.scaling_3d_mode, "scaling_3d_scale": viewport.scaling_3d_scale,
			"fsr_sharpness": viewport.fsr_sharpness, "texture_mipmap_bias": viewport.texture_mipmap_bias,
			"scale_requested": _values.scale, "reconstruction": Reconstruction.describe(viewport)},
		"lighting": {"hour": _values.hour, "snapshot": lighting, "sun_azimuth_deg": sun_params.sun_azimuth_deg,
			"sun_elevation_deg": sun_params.sun_elevation_deg, "sun_direction_render": _vec_array(Atmosphere.sun_direction(lighting)),
			"sun_energy": Atmosphere.light_energy(lighting), "engine_shadows": Atmosphere.engine_shadows,
			"sun_shadow_enabled": sun.shadow_enabled},
		"environment": {"ssao_enabled": environment.ssao_enabled, "glow_enabled": environment.glow_enabled,
			"ssao_radius": environment.ssao_radius, "ssao_intensity": environment.ssao_intensity,
			"ssao_power": environment.ssao_power, "ssao_detail": environment.ssao_detail,
			"ssao_light_affect": environment.ssao_light_affect,
			"contact_shadows": ProjectSettings.get_setting(HighGraphics.CONTACT_SHADOW_SETTING, false),
			"contact_shadow_sun_allowed": sun.shadow_contact_shadows_allow,
			"contact_shadow_sun_blur": sun.shadow_contact_shadows_blur,
			"contact_shadow_surface_thickness": ProjectSettings.get_setting(HighGraphics.CONTACT_SHADOW_SETTING.replace("enabled", "surface_thickness")),
			"contact_shadow_length": ProjectSettings.get_setting(HighGraphics.CONTACT_SHADOW_SETTING.replace("enabled", "shadow_length")),
			"multi_bounce_occlusion_startup": ProjectSettings.get_setting("rendering/lights_and_shadows/multi_bounce_occlusion/enabled", false),
			"reflected_light_source": environment.reflected_light_source, "tonemap_mode": environment.tonemap_mode,
			"tonemap_exposure": environment.tonemap_exposure, "fog_enabled": environment.fog_enabled,
			"fog_density": environment.fog_density}, "arguments": _values, "cases": case_reports,
		"performance_claim": false}
	var report_file := FileAccess.open(out.path_join("report.json"), FileAccess.WRITE)
	if report_file == null:
		printerr("graphics capture: cannot write report.json")
		status = 1
	else:
		report_file.store_string(JSON.stringify(report, "\t"))
		report_file.close()
	world.queue_free()
	await process_frame
	viewport.queue_free()
	await process_frame
	quit(status)


func _view_cases() -> Array[Dictionary]:
	var pilot_camera: Array[float] = [0.0, 0.0, -1.7]
	var pilot_direction := Vector3(40.0, 40.0, -8.0).normalized() * 40.0
	var pilot_aircraft: Array[float] = [pilot_camera[0] + pilot_direction.x,
		pilot_camera[1] + pilot_direction.y, pilot_camera[2] + pilot_direction.z]
	return [
		{"id": "flightline", "camera_ned": [8.0, -9.0, -1.2], "target_ned": [4.5, -12.0, -0.35],
			"aircraft_ned": [], "aircraft_yaw_deg": 0.0, "aircraft_visible": false},
		{"id": "windsock", "camera_ned": [-1.0, -8.0, -3.6], "target_ned": [-6.0, -11.0, -3.3],
			"aircraft_ned": [], "aircraft_yaw_deg": 0.0, "aircraft_visible": false},
		{"id": "aircraftground", "camera_ned": [7.0, 32.0, -2.0], "target_ned": [0.0, 38.0, -0.5],
			"aircraft_ned": [0.0, 38.0, -0.5], "aircraft_yaw_deg": 0.0, "aircraft_visible": true},
		{"id": "pilot", "camera_ned": pilot_camera, "target_ned": pilot_aircraft,
			"aircraft_ned": pilot_aircraft, "aircraft_yaw_deg": 0.0, "aircraft_visible": true},
		{"id": "pavilion", "camera_ned": [-8.0, -13.0, -2.5], "target_ned": [-22.0, 0.0, -1.5],
			"aircraft_ned": [], "aircraft_yaw_deg": 0.0, "aircraft_visible": false},
		{"id": "lake", "camera_ned": [80.0, 90.0, -5.0], "target_ned": [110.0, 125.0, 0.0],
			"aircraft_ned": [], "aircraft_yaw_deg": 0.0, "aircraft_visible": false},
	]


func _settle_frames(count: int) -> void:
	for _frame in range(count):
		if _cue_update.is_valid():
			_cue_update.call()
		await process_frame
		RenderingServer.force_draw(false)


func _profile_view(viewport: SubViewport, _camera: Camera3D, seconds: float) -> Dictionary:
	var rid := viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var warmup_end := Time.get_ticks_usec() + int(WARMUP_SECONDS * 1000000.0)
	while Time.get_ticks_usec() < warmup_end:
		if _cue_update.is_valid():
			_cue_update.call()
		await process_frame
		RenderingServer.force_draw(false)
	# VQ-04b SA-25: offscreen passes (aircraft/field shadow masks, cloud tiles, reflections) by their own GPU time.
	# A viewport that did not draw in a frame reports its last value, so each sample also records the update mode:
	# only UPDATE_ALWAYS viewports are fresh every frame; the others are attributed when they redraw.
	var offscreen: Array[SubViewport] = []
	for node in viewport.find_children("*", "SubViewport", true, false):
		offscreen.append(node as SubViewport)
		RenderingServer.viewport_set_measure_render_time((node as SubViewport).get_viewport_rid(), true)
	var samples: Array[Dictionary] = []
	var sub_samples := {}
	var last := Time.get_ticks_usec()
	var end := last + int(seconds * 1000000.0)
	while Time.get_ticks_usec() < end:
		if _cue_update.is_valid():
			_cue_update.call()
		await process_frame
		RenderingServer.force_draw(false)
		var now := Time.get_ticks_usec()
		samples.append({"wall_ms": float(now - last) / 1000.0,
			"cpu_ms": RenderingServer.viewport_get_measured_render_time_cpu(rid),
			"gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(rid)})
		for sub in offscreen:
			if not is_instance_valid(sub):
				continue
			var key := str(viewport.get_path_to(sub))
			if not sub_samples.has(key):
				sub_samples[key] = {"size": [sub.size.x, sub.size.y], "gpu_ms": PackedFloat32Array(), "update_modes": {}}
			var series: PackedFloat32Array = sub_samples[key].gpu_ms # packed arrays copy: append, then store back
			series.append(RenderingServer.viewport_get_measured_render_time_gpu(sub.get_viewport_rid()))
			sub_samples[key].gpu_ms = series
			var mode := str(sub.render_target_update_mode)
			sub_samples[key].update_modes[mode] = int(sub_samples[key].update_modes.get(mode, 0)) + 1
		last = now
	var subviewports := {}
	for key: String in sub_samples:
		var gpu: PackedFloat32Array = sub_samples[key].gpu_ms
		var sorted := Array(gpu)
		sorted.sort()
		subviewports[key] = {"size": sub_samples[key].size, "samples": gpu.size(),
			"gpu_ms_median": float(sorted[sorted.size() / 2]) if not sorted.is_empty() else 0.0,
			"gpu_ms_max": float(sorted.back()) if not sorted.is_empty() else 0.0,
			"update_modes": sub_samples[key].update_modes}
	return {"warmup_seconds": WARMUP_SECONDS, "sample_duration_seconds": seconds,
		"raw_observations_no_claim": true, "samples_wall_cpu_gpu_ms": samples, "subviewports": subviewports}


func _counters(viewport: SubViewport) -> Dictionary:
	var rid := viewport.get_viewport_rid()
	return {"draw_calls": RenderingServer.viewport_get_render_info(rid,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"primitives": RenderingServer.viewport_get_render_info(rid,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)}


func _prepare_output(raw: String) -> String:
	var path := raw.strip_edges()
	if path.is_empty():
		return ""
	var absolute := ""
	if path.begins_with("res://") or path.begins_with("user://"):
		absolute = ProjectSettings.globalize_path(path)
	elif path.is_absolute_path():
		absolute = path
	else:
		absolute = ProjectSettings.globalize_path("res://").path_join(path)
	absolute = absolute.simplify_path()
	if DirAccess.dir_exists_absolute(absolute) or FileAccess.file_exists(absolute):
		return ""
	var parent := absolute.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent) and DirAccess.make_dir_recursive_absolute(parent) != OK:
		return ""
	if DirAccess.make_dir_absolute(absolute) != OK:
		return ""
	return absolute


func _vec_array(value: Vector3) -> Array[float]:
	return [value.x, value.y, value.z]


func _fail(message: String) -> void:
	printerr("graphics capture: " + message)
	quit(1)
