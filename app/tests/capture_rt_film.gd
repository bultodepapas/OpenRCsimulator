## VQ-RTL-M1/A3. Capture isolated Stik film and tone curves on Forward+.
## Run at 1920x1080 with -- --out=<fresh directory>/film.json.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const HighGraphics := preload("res://render/high_graphics_profile.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const SkyState := preload("res://render/world/sky_state.gd")
const Stik := preload("res://aircraft/ugly_stik_model.gd")
const Finish := preload("res://aircraft/ugly_stik_finish.gd")

var _out := ""
var _world := WorldEnvironment.new()
var _camera := Camera3D.new()
var _sun: DirectionalLight3D
var _film: StandardMaterial3D
var _report := {"step": "VQ-RTL-M1/A3", "captures": {}, "errors": []}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	_run.call_deferred()


func _run() -> void:
	if _out.is_empty() or FileAccess.file_exists(_out) or DirAccess.make_dir_recursive_absolute(_out.get_base_dir()) != OK:
		printerr("Expected a fresh --out=<directory>/film.json")
		quit(2)
		return
	if not HighGraphics.active() or root.size != Vector2i(1920, 1080):
		printerr("Requires 1080p High Forward+")
		quit(2)
		return
	OS.set_environment("OPENRC_CLOUD_SHADOW_MAP_SKY", "0")
	ShaderClock.register()
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.driver = RenderingServer.get_current_rendering_driver_name()
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(_world)
	root.add_child(_camera)
	_camera.current = true
	_camera.fov = 18.0
	if not Atmosphere.configure_appearance(SkyConfig.for_preset("clear")):
		quit(2)
		return
	_light(25.0)
	if not ResourceLoader.exists(Stik.Equipment.ENGINE_SCENE_PATH):
		printerr("Import the Stik engine before capture")
		quit(2)
		return
	var model: Node3D = Stik.build().root
	root.add_child(model)
	var original := Finish.covering()
	_film = original.duplicate() as StandardMaterial3D
	var surfaces := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null:
			continue
		for i in node.mesh.get_surface_count():
			if node.get_active_material(i) == original:
				node.set_surface_override_material(i, _film)
				surfaces += 1
	_report.surfaces = surfaces
	if surfaces == 0 or _film.normal_texture != original.normal_texture or _film.albedo_texture != original.albedo_texture:
		printerr("Missing Stik covering")
		quit(2)
		return
	var sun := Atmosphere.sun_direction()
	var reflected := Vector3(-sun.x, sun.y, -sun.z)
	var mask := _roughness_mask()
	for distance in [20, 50, 100]:
		_camera.look_at_from_position(reflected * distance, Vector3.ZERO, Vector3.UP)
		for value in [20, 12, 16, 22]:
			_film.roughness = value * 0.01
			await _capture("film_%d_%d" % [distance, value])
		_film.roughness = 0.22
		_film.roughness_texture = mask
		await _capture("film_%d_mask" % distance)
		_film.roughness_texture = null
		_film.roughness = 0.20
		await _capture("film_%d_repeat" % distance)
	_camera.look_at_from_position(Vector3(6, -3, 18.84).normalized() * 20.0, Vector3.ZERO, Vector3.UP)
	for angle in [25.0, -0.9, -1.0, -1.1]:
		_light(angle)
		var env := _world.environment
		var prefix := "tone_%d_" % roundi(angle * 10.0)
		var expected := Environment.TONE_MAPPER_AGX if angle < SkyState.AGX_BELOW_SUN_DEG else Environment.TONE_MAPPER_ACES
		if env.tonemap_mode != expected or (angle == 25.0 and not is_equal_approx(env.tonemap_exposure, 0.6)):
			_report.errors.append(prefix + "unexpected control")
		await _capture(prefix + "control")
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		for white in [6, 10, 16]:
			env.tonemap_white = white
			for contrast in [1.0, 1.25]:
				env.tonemap_agx_contrast = contrast
				if not is_equal_approx(env.tonemap_white, white) or not is_equal_approx(env.tonemap_agx_contrast, contrast):
					_report.errors.append(prefix + "parameters clamped")
				await _capture(prefix + "agx_%d_%d" % [white, roundi(contrast * 100)])
		env.tonemap_white = 10
		env.tonemap_agx_contrast = 1.0
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_MIX
		env.glow_enabled = true
		for amount in [0.03, 0.08]:
			env.glow_mix = amount
			await _capture(prefix + "glow_%d" % roundi(amount * 100))
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(_report, "  ") + "\n")
	file.close()
	print("VQ-RTL-FILM ", _report.captures.size(), " captures, ", _report.errors.size(), " errors")
	quit(0 if _report.errors.is_empty() else 1)


func _light(elevation: float) -> void:
	Atmosphere.state = SkyState.state({
		"sun": {"azimuth_deg": 0.0, "elevation_deg": elevation},
		"moon": {"azimuth_deg": 0.0, "elevation_deg": -30.0, "illuminated": 0.0, "phase_angle_deg": 180.0},
		"lst_deg": 0.0,
	})
	_world.environment = Atmosphere.environment()
	if elevation == 25.0:
		# Freeze the day control. The time-of-day model otherwise applies a gain at 25 degrees.
		_world.environment.tonemap_exposure = 0.6
	if _sun == null:
		_sun = Atmosphere.create_sun(root)
	Atmosphere.apply_light(_sun)


func _roughness_mask() -> ImageTexture:
	# The existing rib and spar layout provides UV registration. Vary only
	# the secondary material input, leaving normal strength and albedo fixed.
	var normals := Finish.normal_map().get_image()
	var image := Image.create_empty(normals.get_width(), normals.get_height(), false, Image.FORMAT_R8)
	for y in image.get_height():
		for x in image.get_width():
			var pixel := normals.get_pixel(x, y)
			var slope := Vector2(pixel.r, pixel.g) - Vector2.ONE * (128.0 / 255.0)
			var factor := lerpf(0.16 / 0.22, 1.0, clampf(12.0 * slope.length(), 0.0, 1.0))
			image.set_pixel(x, y, Color(factor, 0, 0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _capture(label: String) -> void:
	for frame in 16:
		await RenderingServer.frame_post_draw
	var path := _out.get_base_dir().path_join(label + ".png")
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != Vector2i(1920, 1080) or image.save_png(path) != OK:
		_report.errors.append(label + " missing frame")
		return
	var env := _world.environment
	_report.captures[label] = {
		"sha256": FileAccess.get_sha256(path), "eye": [_camera.position.x, _camera.position.y, _camera.position.z],
		"sun": Atmosphere.state.sun_elevation_deg, "exposure": env.tonemap_exposure,
		"mode": env.tonemap_mode, "white": env.tonemap_white, "contrast": env.tonemap_agx_contrast,
		"glow_mix": env.glow_mix if env.glow_enabled else 0.0, "roughness": _film.roughness,
		"masked": _film.roughness_texture != null, "specular": _film.metallic_specular,
		"normal_scale": _film.normal_scale,
	}
