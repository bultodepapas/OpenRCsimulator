## VQ-RTL A0–A2. Forward+ 1080p with --script res://tests/capture_rt_sky_experiment.gd -- --out=<fresh>/sky.json
## The directional light misses the diffuse cards by layer. The mirror samples the lower hemisphere.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const HighGraphics := preload("res://render/high_graphics_profile.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const SkyState := preload("res://render/world/sky_state.gd")

const MODES := ["control", "color-haze", "color-field", "sky-haze", "sky-field"]
const SIZE := Vector2i(1920, 1080)
const EXPOSURE := 0.6

var _out := ""
var _camera := Camera3D.new()
var _world := WorldEnvironment.new()
var _receivers: Dictionary = {}
var _sky_hashes: Dictionary = {}
var _report := {"step": "VQ-RTL-A0/A1/A2", "captures": {}, "errors": []}


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
	_run.call_deferred()


func _run() -> void:
	if _out.is_empty() or FileAccess.file_exists(_out) or DirAccess.make_dir_recursive_absolute(_out.get_base_dir()) != OK:
		printerr("Expected --out=<fresh directory>/sky.json")
		quit(2)
		return
	_report.graphics = HighGraphics.describe()
	_report.driver = RenderingServer.get_current_rendering_driver_name()
	if not HighGraphics.active():
		_report.errors.append("Requires High Forward+")
		_finish()
		return
	# Use the analytic cloud path so background cache publication cannot change the comparison.
	OS.set_environment("OPENRC_CLOUD_SHADOW_MAP_SKY", "0")
	ShaderClock.register()
	root.size = SIZE
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(_world)
	root.add_child(_camera)
	_camera.current = true
	_camera.fov = 70.0
	_receiver("up", -2.7, -75.0)
	_receiver("vertical", -0.9, 0.0)
	_receiver("down", 0.9, 75.0)
	_receiver("mirror", 2.7, 35.0)
	Atmosphere.state = SkyState.state({
		"sun": {"azimuth_deg": 0.0, "elevation_deg": 25.0},
		"moon": {"azimuth_deg": 0.0, "elevation_deg": -30.0, "illuminated": 0.0, "phase_angle_deg": 180.0},
		"lst_deg": 0.0,
	})
	var sun := Atmosphere.create_sun(root)
	sun.light_cull_mask = 1
	for mode: String in MODES:
		Atmosphere.sky_experiment = "" if mode == "control" else mode
		for preset: String in ["clear", "fair_cumulus"]:
			if not Atmosphere.configure_appearance(SkyConfig.for_preset(preset)):
				_report.errors.append("Invalid preset " + preset)
				_finish()
				return
			if preset == "clear":
				_world.environment = Atmosphere.environment()
			else:
				# Change the appearance in place without advancing the accepted clock.
				Atmosphere.update_environment(_world.environment)
			Atmosphere.apply_light(sun)
			_world.environment.tonemap_exposure = EXPOSURE
			await _capture(mode, preset)
	for preset: String in ["clear", "fair_cumulus"]:
		_compare(preset, "color-haze", "color-field", "mirror")
		_compare(preset, "sky-haze", "sky-field", "down")
	_finish()


func _receiver(label: String, x: float, degrees: float) -> void:
	var card := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.4, 1.5)
	card.mesh = quad
	var material := StandardMaterial3D.new()
	if label == "mirror":
		material.metallic = 1.0
		material.roughness = 0.0
	else:
		material.albedo_color = Color(0.18, 0.18, 0.18).linear_to_srgb()
		material.metallic_specular = 0.0
		material.roughness = 1.0
	card.material_override = material
	card.position = Vector3(x, 0.0, -5.0)
	card.rotation_degrees.x = degrees
	card.layers = 2
	root.add_child(card)
	_receivers[label] = card


func _capture(mode: String, preset: String) -> void:
	var label := mode + "_" + preset
	var env := _world.environment
	var mat := env.sky.sky_material as ShaderMaterial
	var field: bool = mat.get_shader_parameter("field_hemisphere") == true
	var omit_disc: bool = mat.get_shader_parameter("omit_solar_disc_in_ibl") == true
	var source := Environment.AMBIENT_SOURCE_SKY if mode.begins_with("sky-") else Environment.AMBIENT_SOURCE_COLOR
	if env.ambient_light_source != source or env.reflected_light_source != Environment.REFLECTION_SOURCE_SKY \
			or field != mode.ends_with("-field") or omit_disc != (mode != "control"):
		_report.errors.append(label + " lighting controls did not resolve")
	var layers := int(ProjectSettings.get_setting("rendering/reflections/sky_reflections/roughness_layers", 8))
	for frame in 2 * layers + 4:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != SIZE:
		_report.errors.append(label + " missing 1920x1080 output")
		return
	var path := _out.get_base_dir().path_join(label + ".png")
	if FileAccess.file_exists(path) or image.save_png(path) != OK:
		_report.errors.append(label + " could not save fresh capture")
		return
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	# This strip includes the solar disc. All receivers lie below it.
	hash_context.update(image.get_region(Rect2i(0, 0, SIZE.x, 320)).get_data())
	var sky_hash := hash_context.finish().hex_encode()
	if mode == "control":
		_sky_hashes[preset] = sky_hash
	elif _sky_hashes.get(preset) != sky_hash:
		_report.errors.append(label + " displayed sky differs from control")
	var cards := {}
	for key: String in _receivers:
		var centre := Vector2i(_camera.unproject_position(_receivers[key].global_position))
		var patch := image.get_region(Rect2i(centre - Vector2i(8, 8), Vector2i(16, 16)))
		patch.resize(1, 1, Image.INTERPOLATE_LANCZOS)
		var pixel := patch.get_pixel(0, 0)
		cards[key] = [pixel.r, pixel.g, pixel.b]
	var radiance: Vector3 = mat.get_shader_parameter("field_radiance") if field else Vector3.ZERO
	_report.captures[label] = {
		"image_sha256": FileAccess.get_sha256(path), "sky_sha256": sky_hash, "cards_srgb": cards,
		"ambient": env.ambient_light_source, "energy": env.ambient_light_energy,
		"sky_contribution": env.ambient_light_sky_contribution, "reflection": env.reflected_light_source,
		"exposure": env.tonemap_exposure, "process_mode": env.sky.process_mode, "field": field,
		"field_radiance": [radiance.x, radiance.y, radiance.z], "omit_disc": omit_disc,
	}


func _compare(preset: String, a: String, b: String, card: String) -> void:
	var left: Dictionary = _report.captures.get(a + "_" + preset, {})
	var right: Dictionary = _report.captures.get(b + "_" + preset, {})
	if left.is_empty() or right.is_empty() or left.cards_srgb[card] == right.cards_srgb[card]:
		_report.errors.append("%s %s card failed to distinguish %s and %s" % [preset, card, a, b])


func _finish() -> void:
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		printerr("Cannot write ", _out)
		quit(2)
		return
	file.store_string(JSON.stringify(_report, "  ") + "\n")
	file.close()
	print("VQ-RTL-SKY ", _report.captures.size(), " captures, ", _report.errors.size(), " errors")
	quit(0 if _report.errors.is_empty() else 1)
