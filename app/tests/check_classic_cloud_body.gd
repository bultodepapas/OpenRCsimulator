## Display-backed 1080p comparison of the production classic sky on identical camera frames.
## Optional --profile-frames=120 alternates both materials on the same viewport.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const Cache := preload("res://render/cloud_shadow_map.gd")
const SkyMirror := preload("res://render/sun/sky_mirror.gd")
const SIZE := Vector2i(1920, 1080)
const CENTER := Vector2i(Vector2(SIZE) * 0.5)
var sky := Sky.new()
var camera := Camera3D.new()
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	if not condition:
		printerr("FAIL ", label)
		failures += 1

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("A rendered display is required")
		quit(2)
		return
	var frames := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile-frames="):
			frames = arg.trim_prefix("--profile-frames=").to_int()
			if frames <= 0 or frames > 600:
				quit(2)
				return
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
	var reference := await _material("analytic")
	var cached := await _material("default")
	if failures:
		quit(1)
		return
	print("Adapter ", RenderingServer.get_video_adapter_name(), " / ", RenderingServer.get_current_rendering_method())
	var solar: Vector3 = reference.get_shader_parameter("disc_dir")
	var crossing := _solar_crossing(reference, solar)
	for view: Dictionary in [
		{name = "deck", direction = Vector3(0.6, 0.8, -0.4), offset = Vector2.ZERO},
		{name = "horizon_wrap", direction = Vector3(0.3, 0.12, -0.9), offset = Vector2(63.97, -0.02)},
		{name = "solar", direction = solar, offset = crossing},
		{name = "solar_drift", direction = solar, offset = crossing + Vector2(0.06, 0.04)},
	]:
		camera.look_at(view.direction.normalized())
		for mat: ShaderMaterial in [reference, cached]:
			mat.set_shader_parameter("cloud_offset", view.offset)
			mat.set_shader_parameter("disc_cloud_occlusion", view.name.begins_with("solar"))
		var old := await _capture(reference)
		var new_image := await _capture(cached)
		if old == null or new_image == null:
			quit(1)
			return
		var metrics := _metrics(old, new_image)
		print("Visual ", view.name, " ", JSON.stringify(metrics))
		_check(metrics.mean <= 1.0 and metrics.within_four >= 0.99 and metrics.peak <= 32, view.name)
		if view.name == "solar" or view.name == "solar_drift":
			var crop := Rect2i(CENTER - Vector2i(16, 16), Vector2i(32, 32))
			var disc := _metrics(old.get_region(crop), new_image.get_region(crop))
			print("Disc ", view.name, " ", JSON.stringify(disc))
			_check(disc.mean <= 1.0 and disc.peak <= 12, "solar region")
	await _check_relief(cached)
	# A wrong red channel must visibly change the cloud body. Disable relief for this control.
	camera.look_at(Vector3(0.6, 0.8, -0.4))
	var control := cached.duplicate() as ShaderMaterial
	control.set_shader_parameter("cloud_relief_strength", 0.0)
	var expected := await _capture(control)
	var blank := Image.create_empty(2, 2, false, Image.FORMAT_RGH)
	control.set_shader_parameter("cloud_shadow_map", ImageTexture.create_from_image(blank))
	var wrong := await _capture(control)
	if expected == null or wrong == null:
		quit(1)
		return
	var mutation := _metrics(expected, wrong)
	print("Wrong texture control ", JSON.stringify(mutation))
	_check(mutation.mean > 2.0, "wrong texture changes displayed clouds")
	# Point at the sun with its luminous disc removed so saturation cannot hide an error in the cloud mask.
	camera.look_at(solar)
	camera.fov = 8.0
	control.set_shader_parameter("sun_disc", 0.0)
	control.set_shader_parameter("cloud_offset", crossing)
	var disc_cached := await _capture(control)
	control.set_shader_parameter("classic_cloud_body_cached", false)
	var disc_analytic := await _capture(control)
	if disc_cached == null or disc_analytic == null:
		quit(1)
		return
	var center := Rect2i(CENTER - Vector2i(10, 10), Vector2i(20, 20))
	_check(_metrics(disc_cached.get_region(center), disc_analytic.get_region(center)).peak <= 1,
		"clouds above the glare sample ignore the poisoned tile")
	_check(_metrics(disc_cached, disc_analytic).mean > 1.0, "surrounding sky sees the poisoned tile")
	control.set_shader_parameter("disc_dir", Vector3(1.0, 0.0, 0.0))
	control.set_shader_parameter("classic_cloud_body_cached", true)
	var twilight := await _capture(control)
	control.set_shader_parameter("classic_cloud_body_cached", false)
	var twilight_reference := await _capture(control)
	if twilight == null or twilight_reference == null:
		quit(1)
		return
	_check(_metrics(twilight, twilight_reference).peak <= 1, "twilight preserves the star mask")
	camera.fov = 75.0
	camera.look_at(Vector3(0.6, 0.8, -0.4))
	control.set_shader_parameter("disc_dir", solar)
	control.set_shader_parameter("classic_cloud_body_cached", true)
	# With a stale seed the same poisoned texture must be ignored by the body and relief.
	control.set_shader_parameter("cloud_shadow_map_seed", Cache.STOCK_SEED + 1)
	var stale := await _capture(control)
	control.set_shader_parameter("classic_cloud_body_cached", false)
	var fallback := await _capture(control)
	if stale == null or fallback == null:
		quit(1)
		return
	_check(_metrics(stale, fallback).peak <= 1, "stale seed displays analytic sky")
	if frames > 0 and failures == 0:
		for arm: ShaderMaterial in [reference, cached]:
			arm.set_shader_parameter("disc_cloud_occlusion", false)
			arm.set_shader_parameter("cloud_offset", Vector2.ZERO)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		for arm: ShaderMaterial in [reference, cached, cached, reference, reference, cached]:
			await _profile(arm, frames)
	print("Classic cloud body: ", failures, " failed")
	quit(1 if failures else 0)

# Red contains the complete noise field. Remove the coarse octaves in green
# to distinguish full-tile lighting from the original fine-noise path.
func _check_relief(cached: ShaderMaterial) -> void:
	camera.look_at(Vector3(0.6, 0.8, -0.4))
	var intact := cached.duplicate() as ShaderMaterial
	intact.set_shader_parameter("cloud_offset", Vector2.ZERO)
	intact.set_shader_parameter("disc_cloud_occlusion", false)
	var tile: Texture2D = intact.get_shader_parameter("cloud_shadow_map")
	var image := tile.get_image()
	image.convert(Image.FORMAT_RH)
	var red_only := intact.duplicate() as ShaderMaterial
	red_only.set_shader_parameter("cloud_shadow_map", ImageTexture.create_from_image(image))
	for daylight in [true, false]:
		# Keep the disc outside this view so the solar exclusion cannot affect the comparison.
		var disc := Vector3(0.0, 0.5, 0.8660254) if daylight else Vector3.RIGHT
		for mat: ShaderMaterial in [intact, red_only]:
			mat.set_shader_parameter("disc_dir", disc)
		var expected := await _capture(intact)
		var observed := await _capture(red_only)
		if expected == null or observed == null:
			return
		var delta := _metrics(expected, observed)
		print("Relief daylight=", daylight, " ", JSON.stringify(delta))
		if daylight:
			_check(delta.peak <= 1, "cached daylight relief only needs the complete noise field")
		else:
			_check(delta.mean > 0.1, "twilight retains the fine-noise relief path")

func _solar_crossing(material: ShaderMaterial, direction: Vector3) -> Vector2:
	# At a cloud edge the CPU glare mirror and the rendered disc are sensitive to small density errors.
	for step in 512:
		var offset := Vector2(step * 0.03125, step * 0.046875)
		material.set_shader_parameter("cloud_offset", offset)
		var transmission := SkyMirror.transmission(material, direction)
		if transmission > 0.2 and transmission < 0.7:
			print("Solar crossing transmission ", transmission, " offset ", offset)
			return offset
	_check(false, "found a partially occluded solar disc")
	return Vector2.ZERO

func _material(mode: String) -> ShaderMaterial:
	if mode == "default":
		OS.unset_environment(Cache.CLASSIC_BODY_KEY)
	else:
		OS.set_environment(Cache.CLASSIC_BODY_KEY, mode)
	var material := Atmosphere.sky_material()
	sky.sky_material = material
	for frame in 300:
		var tiles: Array = Cache.diagnostics().seeds
		if not tiles.is_empty() and tiles[0].status != "pending":
			print(mode, " tile ", JSON.stringify(tiles[0]))
			_check(tiles[0].seed == Cache.STOCK_SEED, "classic stock seed")
			if mode == "default":
				_check(tiles[0].status == "ready" and tiles[0].producer == "cooked"
						and material.get_shader_parameter("classic_cloud_body_cached") == true, "cooked body ready")
			var bound := material.duplicate() as ShaderMaterial
			# The duplicate retains the bindings of this arm while the other producer starts cold.
			Cache.apply_sky(material, [])
			return bound
		await process_frame
	_check(false, mode + " tile timeout")
	return material

func _capture(mat: ShaderMaterial) -> Image:
	sky.sky_material = mat
	for frame in 3:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != SIZE:
		_check(false, "1920x1080 readback")
		return null
	image.convert(Image.FORMAT_RGB8)
	return image

func _metrics(a: Image, b: Image) -> Dictionary:
	var left := a.get_data()
	var right := b.get_data()
	var total := 0
	var peak := 0
	var within := 0
	for i in range(0, left.size(), 3):
		var dr := absi(left[i] - right[i])
		var dg := absi(left[i + 1] - right[i + 1])
		var db := absi(left[i + 2] - right[i + 2])
		var worst := maxi(dr, maxi(dg, db))
		total += dr + dg + db
		peak = maxi(peak, worst)
		within += int(worst <= 4)
	return {mean = float(total) / left.size(), peak = peak, within_four = 3.0 * within / left.size()}

func _profile(material: ShaderMaterial, frames: int) -> void:
	sky.sky_material = material
	for frame in 30:
		await RenderingServer.frame_post_draw
	var gpu := PackedFloat64Array()
	var wall := PackedFloat64Array()
	var tick := Time.get_ticks_usec()
	for frame in frames:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		wall.append((now - tick) / 1000.0)
		tick = now
		var ms := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		if ms > 0.0:
			gpu.append(ms)
	wall.sort()
	gpu.sort()
	var gpu_median: Variant = null
	if not gpu.is_empty():
		gpu_median = gpu[floori(gpu.size() * 0.5)]
	print("Profile ", JSON.stringify({cached = material.get_shader_parameter("classic_cloud_body_cached"),
		frames = frames, wall_median_ms = wall[floori(frames * 0.5)], wall_p95_ms = wall[ceili(frames * 0.95) - 1],
		gpu_samples = gpu.size(), gpu_median_ms = gpu_median}))
