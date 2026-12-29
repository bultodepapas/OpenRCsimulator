## Native regression: source-material mask confines backlighting to leaves;
## the renderer applies albedo once, and absent direct light adds no energy.
extends SceneTree

const Trees := preload("res://render/treeline.gd")
const Margins := preload("res://render/landscape_upgrade/club_margins.gd")
const Clock := preload("res://render/shader_clock.gd")
var checks := 0
var failures := 0
var viewport: SubViewport
var material: ShaderMaterial
var sun: DirectionalLight3D
var metrics := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("skip tree-card backlight pixels: a native framebuffer is required")
		quit(0)
		return
	Clock.register()
	Clock.update(0.0, Vector3.ZERO)
	root.mode = Window.MODE_MINIMIZED
	RenderingServer.render_loop_enabled = false
	viewport = SubViewport.new()
	viewport.size = Vector2i(192, 192)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var stage := Node3D.new()
	viewport.add_child(stage)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.2
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	stage.add_child(world_environment)
	var tree := Trees.build({id = "probe", positions = [[0.0, 0.0, 0.0]]},
		{north = 0.0, east = 0.0, down = 0.0})
	stage.add_child(tree)
	material = tree.get_child(0).multimesh.mesh.surface_get_material(0)
	var height := float(Trees.identity(0.0, 0.0).height)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.current = true
	camera.look_at_from_position(Vector3(0.0, height * 0.5, height * 2.0), Vector3(0.0, height * 0.5, 0.0))
	camera.fov = 36.0
	sun = DirectionalLight3D.new()
	stage.add_child(sun)
	sun.look_at_from_position(Vector3(0.0, height * 0.5, -height * 2.0), Vector3(0.0, height * 0.5, 0.0))
	var default_backlight := float(RenderingServer.shader_get_parameter_default(material.shader.get_rid(), "backlight"))
	_check("production backlight has a bounded nonzero coefficient", default_backlight > 0.0 and default_backlight <= 1.0)
	var bark_off := await _image(0.6, 0.0, 0.0)
	var bark_on := await _image(0.6, 0.0, default_backlight)
	var bark_delta := _maximum_delta(bark_off, bark_on)
	metrics["bark_max_delta_8bit"] = bark_delta
	_check("opaque bark receives no leaf backlight", bark_delta == 0)
	var dark_off := await _image(0.4, 1.0, 0.0)
	var dark_on := await _image(0.4, 1.0, default_backlight)
	var bright_off := await _image(0.8, 1.0, 0.0)
	var bright_on := await _image(0.8, 1.0, default_backlight)
	var dark_delta := _mean_linear(dark_on) - _mean_linear(dark_off)
	var bright_delta := _mean_linear(bright_on) - _mean_linear(bright_off)
	_check("leaves receive direct-light backlighting", dark_delta > 0.00001 and bright_delta > 0.00001)
	var normalized_ratio := (bright_delta / Color(0.8, 0.8, 0.8).srgb_to_linear().r) \
		/ maxf(dark_delta / Color(0.4, 0.4, 0.4).srgb_to_linear().r, 0.00000001)
	metrics["albedo_normalized_backlight_gain_ratio"] = normalized_ratio
	_check("backlight gain does not multiply leaf albedo twice", absf(normalized_ratio - 1.0) < 0.20)
	sun.light_energy = 0.0
	var ambient_off := await _image(0.6, 1.0, 0.0)
	var ambient_on := await _image(0.6, 1.0, default_backlight)
	var ambient_delta := _maximum_delta(ambient_off, ambient_on)
	metrics["ambient_max_delta_8bit"] = ambient_delta
	_check("backlighting adds no energy without direct light", ambient_delta == 0)
	# A bank rotates the image. The lit side and the underside must stay on the same branches.
	sun.light_energy = 1.0
	sun.look_at_from_position(Vector3(2, 3, 1), Vector3.ZERO)
	var level := await _image(0.6, 1.0, default_backlight)
	camera.rotation.z = PI
	var banked := await _image(0.6, 1.0, default_backlight)
	_check_roll(level, banked, "roll_mean_delta_8bit", "rolling in place preserves crown light")
	# Tilt in place with just ambient light. Keep the same crown in view.
	sun.light_energy = 0.0
	camera.rotation = Vector3.ZERO
	camera.fov = 80.0
	var centre := await _image(0.6, 1.0, 0.0)
	camera.rotation.x = deg_to_rad(-20.0)
	var high := await _image(0.6, 1.0, 0.0)
	var middle := centre.get_pixel(96, 96).g
	var same_branch := camera.unproject_position(Vector3(0.0, height * 0.5, 0.0))
	var tilted := high.get_pixelv(Vector2i(same_branch)).g
	_check("tilting in place preserves leaf tint", middle > 0.0 and absf(middle - tilted) < 0.01)
	# The understory faces the eye. Its normals must turn with the card, including directly overhead.
	tree.hide()
	var shrub := Margins.build([[0.0, 0.0, 5.0, 4.0, 19, 127]])
	stage.add_child(shrub)
	sun.light_energy = 1.0
	var eyes := {"side": Vector3(0, 2, 9), "overhead": Vector3(0, 10, 0), "close": Vector3(3.5, 1.2, 2.5)}
	for angle: String in eyes:
		camera.fov = 70.0 if angle == "close" else 45.0
		camera.look_at_from_position(eyes[angle], Vector3(0, 2, 0), Vector3.FORWARD if angle == "overhead" else Vector3.UP)
		level = await _draw()
		camera.rotate_object_local(Vector3.BACK, PI)
		banked = await _draw()
		_check_roll(level, banked, "shrub_" + angle + "_8bit", "bank preserves understory light " + angle)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			var path := argument.trim_prefix("--out=")
			if not path.is_absolute_path() or FileAccess.file_exists(path):
				_check("output path is new and absolute", false)
				continue
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file == null:
				_check("pixel report can be written", false)
				continue
			file.store_string(JSON.stringify({checks = checks, failures = failures, metrics = metrics,
				shader_sha256 = FileAccess.get_sha256("res://render/treeline.gdshader"),
				shrub_shader_sha256 = FileAccess.get_sha256(Margins.SHADER.resource_path),
				godot = Engine.get_version_info(), adapter = RenderingServer.get_video_adapter_name(),
				renderer = RenderingServer.get_current_rendering_method()}, "\t") + "\n")
			file.close()
	viewport.free()
	print("tree-card backlight: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _image(grey: float, foliage: float, backlight: float) -> Image:
	var atlas := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(grey, grey, grey, 1.0))
	var mask := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	mask.fill(Color(foliage, foliage, foliage, 1.0))
	material.set_shader_parameter("atlas", ImageTexture.create_from_image(atlas))
	material.set_shader_parameter("foliage_mask", ImageTexture.create_from_image(mask))
	material.set_shader_parameter("backlight", backlight)
	return await _draw()


func _draw() -> Image:
	for _frame in 4:
		await process_frame
		RenderingServer.force_draw(false)
	return viewport.get_texture().get_image()


func _check_roll(level: Image, banked: Image, key: String, label: String) -> void:
	banked.rotate_180()
	var error := 0.0
	var samples := 0
	for y in level.get_height():
		for x in level.get_width():
			var a := level.get_pixel(x, y).g
			var b := banked.get_pixel(x, y).g
			if maxf(a, b) > 0.0:
				error += absf(a - b)
				samples += 1
	metrics[key] = 255.0 * error / maxi(samples, 1)
	_check(label, samples > 1000 and metrics[key] < 1.0)


func _maximum_delta(a: Image, b: Image) -> int:
	var maximum := 0
	for y in a.get_height():
		for x in a.get_width():
			var delta := a.get_pixel(x, y) - b.get_pixel(x, y)
			maximum = maxi(maximum, roundi(maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) * 255.0))
	return maximum


func _mean_linear(image: Image) -> float:
	var sum := 0.0
	for y in image.get_height():
		for x in image.get_width():
			sum += image.get_pixel(x, y).srgb_to_linear().r
	return sum / float(image.get_width() * image.get_height())


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)
