## Display-backed 1080p comparison of layered weather skies: tile noise against per-pixel noise on identical frames.
## Covers deck, horizon wrap, drift and zoom for every stock layered preset, then the solar disc, the twilight star
## mask, a poisoned tile and a layer without a ready tile. `-- --profile-frames=60` also alternates both on prestorm.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Cache := preload("res://render/cloud_shadow_map.gd")
const SIZE := Vector2i(1920, 1080)
const PRESETS: Array[String] = ["broken", "overcast", "prestorm", "electrical_storm"]
const WIDE_FOV := 75.0
const ZOOM_FOV := 10.0
var sky := Sky.new()
var camera := Camera3D.new()
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		printerr("FAIL ", label)
		failures += 1


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("A rendered display is required")
		quit(2)
		return
	var frames := 0
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile-frames="):
			frames = clampi(arg.trim_prefix("--profile-frames=").to_int(), 0, 600)
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	root.size = SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.scaling_3d_scale = 1.0
	root.add_child(camera)
	camera.current = true
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	camera.environment = environment
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	OS.set_environment(Cache.SKY_ENVIRONMENT_KEY, "1")
	OS.set_environment(Cache.GROUND_ENVIRONMENT_KEY, "0")
	OS.unset_environment(Cache.LAYERED_TILES_KEY)
	print("Adapter ", RenderingServer.get_video_adapter_name(), " / ", RenderingServer.get_current_rendering_method())
	for preset in PRESETS:
		var tiles := await _material(preset)
		if tiles == null:
			break
		var exact := tiles.duplicate() as ShaderMaterial
		exact.set_shader_parameter("layered_cloud_tiles", false)
		await _compare_views(preset, tiles, exact, out)
		if preset == "prestorm":
			await _masks(tiles, exact)
			if frames > 0:
				await _profile_pair(tiles, exact, frames)
	print("Layered cloud tiles: ", checks, " checks, ", failures, " failed")
	quit(1 if failures else 0)


func _material(preset: String) -> ShaderMaterial:
	_check(Atmosphere.configure_appearance(SkyConfig.for_preset(preset)), preset + " configures")
	var live := Atmosphere.sky_material()
	sky.sky_material = live
	for frame in 600:
		await process_frame
		var state := Cache.diagnostics()
		if state.effective.sky == "ready":
			var bound: Array = state.consumers.sky.filter(func(entry: Dictionary) -> bool: return entry.layered_tile_bound)
			_check(bound.size() == state.consumers.sky.size(), preset + " binds every eligible layer")
			var copy := live.duplicate() as ShaderMaterial # keeps this preset's bindings when the cache moves on
			return copy
	_check(false, preset + " tiles became ready: " + JSON.stringify(Cache.diagnostics().seeds))
	return null


func _compare_views(preset: String, tiles: ShaderMaterial, exact: ShaderMaterial, out: String) -> void:
	var motion: Variant = exact.get_shader_parameter("appearance_layer_motion")
	for view: Dictionary in [
		{name = "deck", direction = Vector3(0.6, 0.8, -0.4), fov = WIDE_FOV, drift = Vector2.ZERO},
		{name = "horizon_wrap", direction = Vector3(0.3, 0.12, -0.9), fov = WIDE_FOV, drift = Vector2(63.97, -0.02)},
		{name = "deck_drift", direction = Vector3(-0.5, 0.5, 0.6), fov = WIDE_FOV, drift = Vector2(17.013, 41.371)},
		{name = "zoom", direction = Vector3(0.6, 0.35, -0.6), fov = ZOOM_FOV, drift = Vector2(3.3, 8.1)},
	]:
		camera.fov = view.fov
		camera.look_at((view.direction as Vector3).normalized())
		for material: ShaderMaterial in [tiles, exact]:
			material.set_shader_parameter("appearance_layer_motion", _drifted(motion, view.drift))
		var old := await _capture(exact)
		var new_image := await _capture(tiles)
		if old == null or new_image == null:
			return
		var metrics := _metrics(old, new_image)
		print("Visual ", preset, " ", view.name, " ", JSON.stringify(metrics))
		_check(metrics.mean <= 1.0 and metrics.within_twelve >= 0.998, "%s %s matches per-pixel noise" % [preset, view.name])
		if not out.is_empty():
			old.save_png("%s/%s-%s-exact.png" % [out, preset, view.name])
			new_image.save_png("%s/%s-%s-tiles.png" % [out, preset, view.name])
	camera.fov = WIDE_FOV
	for material: ShaderMaterial in [tiles, exact]:
		material.set_shader_parameter("appearance_layer_motion", motion)


func _drifted(motion: Variant, drift: Vector2) -> Array:
	var moved := []
	for layer: Vector4 in motion:
		moved.append(Vector4(fposmod(layer.x + drift.x, 64.0), fposmod(layer.y + drift.y, 64.0), layer.z, layer.w))
	return moved


## The stars and the CPU glare mirror evaluate per-pixel noise, so the drawn cloud must use it at the sun and at twilight.
## Relief is off: it only shades, and may use the tile everywhere.
func _masks(tiles: ShaderMaterial, exact: ShaderMaterial) -> void:
	var poisoned := tiles.duplicate() as ShaderMaterial
	var reference := exact.duplicate() as ShaderMaterial
	var blank := ImageTexture.create_from_image(Image.create_empty(2, 2, false, Image.FORMAT_RGH))
	for slot in Cache.MAX_TILES:
		if poisoned.get_shader_parameter(Cache._slot_parameter(slot, "_enabled")) == true:
			poisoned.set_shader_parameter(Cache._slot_parameter(slot, ""), blank)
	for material: ShaderMaterial in [poisoned, reference]:
		material.set_shader_parameter("cloud_relief_strength", 0.0)
		material.set_shader_parameter("sun_disc", 0.0)
	var solar: Vector3 = reference.get_shader_parameter("disc_dir")
	camera.look_at(Vector3(0.6, 0.8, -0.4).normalized())
	_check(_metrics(await _capture(reference), await _capture(poisoned)).mean > 2.0, "a poisoned tile changes the drawn cloud")
	camera.look_at(solar)
	camera.fov = 8.0
	var at_sun_exact := await _capture(reference)
	var at_sun := await _capture(poisoned)
	var disc := Rect2i(Vector2i(Vector2(SIZE) * 0.5) - Vector2i(10, 10), Vector2i(20, 20))
	_check(_metrics(at_sun_exact.get_region(disc), at_sun.get_region(disc)).peak <= 1, "the solar disc keeps the glare mask")
	_check(_metrics(at_sun_exact, at_sun).mean > 1.0, "the sky around the sun reads the tile")
	camera.fov = WIDE_FOV
	camera.look_at(Vector3(0.6, 0.8, -0.4).normalized())
	for material: ShaderMaterial in [poisoned, reference]:
		material.set_shader_parameter("disc_dir", Vector3(1.0, 0.0, 0.0))
	_check(_metrics(await _capture(reference), await _capture(poisoned)).peak <= 1, "twilight keeps the star mask")
	# A layer whose tile is pending, stale or absent must draw per-pixel noise, body and relief alike.
	for material: ShaderMaterial in [poisoned, reference]:
		material.set_shader_parameter("disc_dir", solar)
		material.set_shader_parameter("cloud_relief_strength", 1.0)
	for slot in Cache.MAX_TILES:
		for material: ShaderMaterial in [poisoned, reference]:
			material.set_shader_parameter(Cache._slot_parameter(slot, "_enabled"), false)
	_check(_metrics(await _capture(reference), await _capture(poisoned)).peak <= 1, "layers without a ready tile stay per-pixel")


func _capture(material: ShaderMaterial) -> Image:
	sky.sky_material = material
	for frame in 3:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != SIZE:
		_check(false, "1920x1080 readback")
		return Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGB8)
	image.convert(Image.FORMAT_RGB8)
	return image


func _metrics(a: Image, b: Image) -> Dictionary:
	var left := a.get_data()
	var right := b.get_data()
	if left == right:
		return {mean = 0.0, peak = 0, within_four = 1.0, within_twelve = 1.0}
	var total := 0
	var peak := 0
	var four := 0
	var twelve := 0
	for i in range(0, left.size(), 3):
		var dr := absi(left[i] - right[i])
		var dg := absi(left[i + 1] - right[i + 1])
		var db := absi(left[i + 2] - right[i + 2])
		var worst := maxi(dr, maxi(dg, db))
		total += dr + dg + db
		peak = maxi(peak, worst)
		four += int(worst <= 4)
		twelve += int(worst <= 12)
	return {mean = float(total) / left.size(), peak = peak, within_four = 3.0 * four / left.size(),
		within_twelve = 3.0 * twelve / left.size()}


func _profile_pair(tiles: ShaderMaterial, exact: ShaderMaterial, frames: int) -> void:
	camera.look_at(Vector3(0.3, 0.45, -0.8).normalized())
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for material: ShaderMaterial in [exact, tiles, tiles, exact]:
		sky.sky_material = material
		for frame in 30:
			await RenderingServer.frame_post_draw
		var gpu := PackedFloat64Array()
		for frame in frames:
			await RenderingServer.frame_post_draw
			var ms := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
			if ms > 0.0:
				gpu.append(ms)
		gpu.sort()
		print("Profile ", JSON.stringify({tiles = material.get_shader_parameter("layered_cloud_tiles"),
			samples = gpu.size(), gpu_median_ms = null if gpu.is_empty() else gpu[floori(gpu.size() * 0.5)]}))
