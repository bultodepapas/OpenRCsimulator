## SC-BAL / N2. Render the solo native controller's first burn and compare it
## with its idle pose. Run with the pinned editor, --resolution 1920x1080
## --script <absolute path to this script> -- --out=<fresh absolute directory>.
extends SceneTree

const Balloon := preload("res://scenery/ambient/balloon.gd")
const Primary := preload("res://scenery/ambient/layers.gd").PRIMARY
const Exposure := preload("res://render/world/exposure.gd")
const DisplayColor := preload("res://render/viewport_color.gd")
const Stage := preload("res://sim/native_stage.gd")
const Wind := preload("res://physics/wind_field.gd")
const Weather := preload("res://sim/native/weather_adapter.gd")
const RASTER := Vector2i(1920, 1080)
const NIGHT := -18.0
const RANGE := [32.0, 580.0]

var _native: RefCounted
var _model: Node3D
var _camera := Camera3D.new()
var _env := Environment.new()
var _sky_key := DirectionalLight3D.new()
var _weather: Dictionary
var _ticket := PackedInt64Array()
var _view := PackedFloat64Array()
var _records: Array[Dictionary] = []
var _out := ""
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if DisplayServer.get_name() == "headless" or not _out.is_absolute_path() \
			or DirAccess.dir_exists_absolute(_out) or DirAccess.make_dir_recursive_absolute(_out) != OK:
		printerr("N2 needs a rendered window and a fresh absolute --out directory")
		quit(1)
		return
	var status := Stage.library_status(true)
	if not status.ok or not ClassDB.class_exists(&"OpenRCNativeAmbient"):
		printerr("N2 native setup failed ", status)
		quit(1)
		return
	_native = ClassDB.instantiate(&"OpenRCNativeAmbient")
	_weather = Weather.snapshot(Wind.build(WindConfig.defaults()).field)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = RASTER
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_DISABLED
	DisplayColor.configure(root)
	var world := WorldEnvironment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment = _env
	root.add_child(world)
	_sky_key.rotation_degrees = Vector3(-30, -35, 0)
	root.add_child(_sky_key)
	_camera.fov = 50.0
	_camera.cull_mask = Primary
	root.add_child(_camera)
	_camera.current = true
	for detailed: bool in [true, false]:
		var tier := 3 if detailed else 1
		_model = Balloon.new(tier, detailed)
		root.add_child(_model)
		_model.configure(Primary)
		for distance: float in RANGE:
			for skin: int in Balloon.SKINS.size():
				await _compare(tier, distance, skin)
				if _failed:
					break
			if _failed:
				break
		_model.free()
		if _failed:
			break
	var receipt: String = {"Windows": Stage.WINDOWS_RECEIPT_PATH, "macOS": Stage.MACOS_RECEIPT_PATH}.get(
		OS.get_name(), Stage.RECEIPT_PATH)
	var report := {engine = Engine.get_version_info().string, os = OS.get_name(),
		renderer = RenderingServer.get_current_rendering_method(),
		driver = RenderingServer.get_current_rendering_driver_name(), adapter = RenderingServer.get_video_adapter_name(),
		resolution = [root.size.x, root.size.y], scale_3d = root.scaling_3d_scale, msaa = root.msaa_3d,
		fov_y_degrees = _camera.fov, night_elevation_degrees = NIGHT, receipt_sha256 = FileAccess.get_sha256(receipt),
		passes = _records, passed = not _failed}
	var file := FileAccess.open(_out.path_join("night.json"), FileAccess.WRITE)
	if file == null:
		_failed = true
	else:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	print("SC-BAL N2 ", "failed" if _failed else "passed", " ", _records.size(), " comparisons")
	quit(1 if _failed else 0)


func _check(ok: bool, text: String) -> bool:
	if not ok:
		_failed = true
		printerr("SC-BAL N2 failed: ", text)
	return ok


func _lighting(elevation: float) -> void:
	# An isolated scene with fixed exposures and external illumination for
	# each sky. The native presenter gets the same elevation as this fixture.
	var daylight := smoothstep(-12.0, 12.0, elevation)
	_env.background_color = Color("#151f34").lerp(Color("#98b8d0"), daylight)
	_env.ambient_light_color = Color("#8798b6").lerp(Color("#e4edf5"), daylight)
	_env.ambient_light_energy = lerpf(0.025, 0.55, daylight)
	_sky_key.light_color = Color("#b2bfd7").lerp(Color("#fff3de"), daylight)
	_sky_key.light_energy = lerpf(0.055, 1.1, daylight)
	_env.tonemap_exposure = lerpf(2.0, 0.90, daylight)
	Exposure.set_value(_env.tonemap_exposure)


func _aim(center: Vector3, distance: float, overhead := false) -> void:
	# Keep the lens and balloon-relative eye fixed through the physical rise.
	var target := center - Vector3.UP * 2.85
	if overhead:
		_camera.look_at_from_position(center + Vector3.UP * distance, center, Vector3.FORWARD)
	else:
		_camera.look_at_from_position(target + Vector3(0.39, 0, 0.92).normalized() * distance, target, Vector3.UP)
	_view.resize(43)
	var xf := _camera.get_camera_transform()
	var offset := 1
	for v: Vector3 in [xf.origin, -xf.basis.z, xf.basis.x, xf.basis.y]:
		for k in 3:
			_view[offset + k] = v[k]
		offset += 3
	_view[13] = _camera.near
	_view[14] = _camera.far
	_view[15] = _camera.fov
	_view[16] = float(RASTER.x) / RASTER.y
	_view[17] = RASTER.y
	_view[18] = 1.0


func _sample(elevation: float, reduced := false) -> PackedFloat64Array:
	_view[19] = elevation
	_view[21] = float(reduced)
	_ticket[7] += 1
	var result: Array = _native.evaluate(_ticket, _view)
	if not _check(result.size() == 5 and result[0] == _ticket and result[1] == 1 and result[2].size() == 10,
			"one complete visible native packet at %d" % _ticket[5]):
		return PackedFloat64Array()
	return result[2]


func _advance(count: int) -> bool:
	while count > 0:
		var step := mini(count, 12)
		if not _check(_native.accept(1, _ticket[5] + 1, _ticket[5] + step), "accepted contiguous time"):
			return false
		_ticket[5] += step
		count -= step
	return true


func _image(p: PackedFloat64Array, distance: float, filename := "", overhead := false) -> Image:
	var pos := Vector3(p[0], p[1], p[2])
	_aim(pos, distance, overhead)
	_model.publish(pos, Vector2(p[3], p[4]), p[5], p[6], p[7], int(p[8]), int(p[9]))
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var pixels := DisplayColor.display_image(root.get_texture().get_image(), root.use_hdr_2d)
	_check(pixels != null and pixels.get_size() == RASTER, "1080p readback")
	_check(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME) == 1,
			"one submitted model draw")
	if not filename.is_empty() and pixels != null:
		_check(pixels.save_png(_out.path_join(filename + ".png")) == OK, filename)
	return pixels


## Median added linear display luminance within a central strip of the cloth.
## Image coordinates are relative to the same tracking camera at both ticks.
func _gain(dark: Image, lit: Image, low: float, high: float, distance: float) -> float:
	var focal := RASTER.y * 0.5 / tan(deg_to_rad(_camera.fov * 0.5))
	var px_per_m := focal / distance
	var left := floori(RASTER.x * 0.5 - px_per_m * 1.2)
	var right := ceili(RASTER.x * 0.5 + px_per_m * 1.2)
	var top := floori(RASTER.y * 0.5 - px_per_m * (high + 2.85))
	var bottom := ceili(RASTER.y * 0.5 - px_per_m * (low + 2.85))
	return _median_gain(dark, lit, Rect2i(left, top, right - left, bottom - top))


func _median_gain(dark: Image, lit: Image, area: Rect2i) -> float:
	var gains := PackedFloat64Array()
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var a := dark.get_pixel(x, y).srgb_to_linear().get_luminance()
			var b := lit.get_pixel(x, y).srgb_to_linear().get_luminance()
			gains.append(b - a)
	gains.sort()
	return gains[gains.size() / 2]


func _compare(tier: int, distance: float, skin: int) -> void:
	var prefix := "%s-%dm-%s" % ["light" if tier == 1 else "detailed", int(distance), Balloon.SKINS[skin]]
	var id := PackedInt64Array([1, 1, 1, 0, 2, 0, 0, skin, tier, 1])
	if not _check(_native.configure(id, _weather, PackedVector3Array()), "native " + prefix):
		return
	_ticket = PackedInt64Array([1, 1, 1, 1, 2, 0, _camera.get_instance_id(), 0, 1])
	_lighting(NIGHT)
	_aim(Vector3(245, 105, -520), distance)
	var p := _sample(NIGHT)
	if p.is_empty() or not _check(p[5] == 0 and p[6] == 0, "idle " + prefix):
		return
	var idle := await _image(p, distance, prefix + "-idle")
	var check_crown := skin == 0 and distance == RANGE[0]
	var idle_crown: Image
	if check_crown:
		idle_crown = await _image(p, distance, "", true)
		_aim(Vector3(p[0], p[1], p[2]), distance)
	while p[5] < 0.99 and _ticket[5] < 240 * 120:
		if not _advance(12):
			return
		p = _sample(NIGHT)
		if p.is_empty():
			return
	if not _check(p[5] >= 0.99, "burn found within two minutes") or not _advance(192):
		return
	p = _sample(NIGHT)
	var expected_lod := 1 if distance > 100.0 or tier == 1 else 3
	if p.is_empty() or not _check(p[8] == skin and int(p[9]) == expected_lod, "native skin and LOD"):
		return
	var lit := await _image(p, distance, prefix + "-burn")
	var reduced := _sample(NIGHT, true)
	if reduced.is_empty():
		return
	var soft := await _image(reduced, distance, prefix + "-reduced" if skin == 0 else "")
	var lower := _gain(idle, lit, -6.5, -4.0, distance)
	var upper := _gain(idle, lit, 6.9, 7.5, distance)
	var softer := _gain(idle, soft, -6.5, -4.0, distance)
	_check(lower > 0.0, prefix + " fired lower cloth")
	_check(softer >= 0.0 and softer < lower and reduced[6] == 0, prefix + " softened glow")
	_check(lit.get_pixel(20, 20) == idle.get_pixel(20, 20), prefix + " background stable")
	var record := {model = prefix, tick = _ticket[5], lod = expected_lod, glow = p[5],
		flame = p[6], reduced_glow = reduced[5], lower_gain = lower, upper_flank_gain = upper, reduced_gain = softer}
	record.draws = root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	record.triangles = root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	if check_crown:
		# A pilot-side camera sees the forward shoulder in front of the crown.
		# Look down onto the resolved central patch with the same lens at 32 m.
		var lit_crown := await _image(p, distance, "", true)
		var crown := _median_gain(idle_crown, lit_crown, Rect2i(RASTER / 2 - Vector2i(10, 10), Vector2i(20, 20)))
		_check(lower >= 0.02 and absf(crown) <= 0.10 * lower, prefix + " resolved crown and lower panel")
		record.crown_gain = crown
		_aim(Vector3(p[0], p[1], p[2]), distance)
	if skin == 0:
		var resumed := _sample(NIGHT)
		if resumed.is_empty():
			return
		var held := await _image(resumed, distance)
		_check(resumed == p and held.get_data() == lit.get_data(), prefix + " paused image")
		for elevation: float in [-0.5, 35.0]:
			_lighting(elevation)
			var daylight := _sample(elevation)
			if daylight.is_empty():
				return
			_check(daylight[5] < p[5] and daylight[5] > 0, "time-of-day contrast")
			var phase := "dusk" if elevation < 0 else "day"
			record[phase + "_glow"] = daylight[5]
			await _image(daylight, distance, prefix + "-" + phase)
	_records.append(record)
