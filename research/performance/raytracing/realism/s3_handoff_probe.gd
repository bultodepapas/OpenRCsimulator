## S3. Cross the daylight threshold in both directions in one environment.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const SkyState := preload("res://render/world/sky_state.gd")
const World := preload("res://render/world/world.gd")
const Controller := preload("res://render/ray_tracing/controller.gd")
const Composite := preload("res://render/ray_tracing/shadow_composite.gd")
const Clock := preload("res://render/shader_clock.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const DEGREES := [1.90, 1.99, 2.00, 2.01, 2.05, 2.10, 2.25, 2.50, 3.0, 4.0, 5.0, 5.99, 6.0, 6.01, 8.0]


func _initialize() -> void:
	_run.call_deferred()


func _sun(degrees: float) -> Dictionary:
	return SkyState.state({
		"lst_deg": 0.0, "sun": {"elevation_deg": degrees, "azimuth_deg": 0.0},
		"moon": {"elevation_deg": -40.0, "azimuth_deg": 180.0, "phase_angle_deg": 180.0, "illuminated": 0.0}})


func _run() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	if not out.is_absolute_path() or FileAccess.file_exists(out) or root.size != Vector2i(1920, 1080) \
			or not Atmosphere.HighGraphics.active() or not Atmosphere.configure_appearance(SkyConfig.for_preset("clear")):
		quit(2)
		return
	Clock.register()
	root.msaa_3d = Viewport.MSAA_4X
	root.scaling_3d_scale = 1.0
	var camera := Camera3D.new()
	camera.fov = 50
	root.add_child(camera)
	camera.current = true
	var light := DirectionalLight3D.new()
	root.add_child(light)
	Atmosphere.state = _sun(DEGREES[0])
	var env := Atmosphere.environment()
	Atmosphere.HighGraphics.configure_flow_sky(env)
	camera.environment = env
	var controller := Controller.new()
	controller._sun = light
	controller._environment = env
	controller._effect = Composite.new()
	controller.sky_ambient = Atmosphere.sky_ambient_linear
	# The spheres sample diffuse and reflected sky from the same viewport.
	for i in 3:
		var ball := MeshInstance3D.new()
		ball.mesh = SphereMesh.new()
		var surface := StandardMaterial3D.new()
		surface.albedo_color = Color(0.46, 0.46, 0.46) if i == 0 else Color.WHITE
		surface.metallic = 0.0 if i == 0 else 1.0
		surface.roughness = [1.0, 0.03, 0.4][i]
		ball.material_override = surface
		ball.position = Vector3((i - 1) * 1.5, -0.72, -4.0)
		root.add_child(ball)
	var rows := []
	var mat := env.sky.sky_material as ShaderMaterial
	var textures := {}
	for step in DEGREES.size() * 2 - 1:
		var degrees: float = DEGREES[mini(step, 2 * DEGREES.size() - 2 - step)]
		# Interpolate across a synthetic 0.1 degree step. Restore the stepped
		# state before reading the same compositor inputs as a flight.
		var offset := 0.05 if step < DEGREES.size() else -0.05
		var stepped := _sun(degrees - offset)
		Atmosphere.state = World.frame_state(stepped, _sun(degrees + offset), 0.5)
		var start := Time.get_ticks_usec()
		Atmosphere.apply_state_to_sky(mat)
		Atmosphere.apply_state_to_environment(env)
		env.tonemap_exposure = Atmosphere.state.exposure
		Atmosphere.apply_light(light)
		var elapsed := Time.get_ticks_usec() - start
		var sky := Atmosphere.sky_ambient_linear()
		var beam := Atmosphere.sun_linear()
		Atmosphere.state = stepped
		controller._update_light()
		var ratio: Vector3 = controller._effect.sun_to_ambient
		var table := mat.get_shader_parameter("column_view") as ImageTexture
		if table != null:
			textures[table.get_instance_id()] = true
		for draw in (24 if step == 0 else 8):
			await RenderingServer.frame_post_draw
		var file := out.get_base_dir().path_join("%02d.png" % step)
		var image := root.get_texture().get_image()
		if image.get_size() != root.size or image.save_png(file) != OK:
			quit(3)
			return
		rows.append({"degrees": degrees, "update_us": elapsed, "sha256": FileAccess.get_sha256(file),
			"ratio": [ratio.x, ratio.y, ratio.z],
			"ambient": [sky.x, sky.y, sky.z], "sun": [beam.x, beam.y, beam.z],
			"column": table != null and float(mat.get_shader_parameter("column_scale")) > 0,
			"sky_source": env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY,
			"contribution": env.ambient_light_sky_contribution})
	controller.free()
	var result := FileAccess.open(out, FileAccess.WRITE)
	if result == null:
		quit(4)
		return
	result.store_string(JSON.stringify({"experiment": Atmosphere.sky_experiment, "rows": rows,
		"textures": textures.size(), "msaa4": root.msaa_3d == Viewport.MSAA_4X,
		"scale": root.scaling_3d_scale, "device": RenderingServer.get_video_adapter_name()}))
	result.close()
	quit()
