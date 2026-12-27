## VQ-RTL A0–A2. Forward+ 1080p with --script res://tests/capture_rt_sky_experiment.gd -- --out=<fresh>/sky.json
## The directional light misses the diffuse cards by layer. The mirror samples the lower hemisphere.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const HighGraphics := preload("res://render/high_graphics_profile.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const SkyState := preload("res://render/world/sky_state.gd")
const SkyLight := preload("res://render/world/sky_light.gd")

const MODES := ["control", "color-haze", "color-field", "sky-haze", "sky-field",
	"stock-field", "stock-haze-no-disc", "stock-field-no-disc", "restored"]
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
	if "--wing" in OS.get_cmdline_user_args():
		await _wing_light()
		_finish()
		return
	# The original A0 experiments predate LGT-26. Natural fill otherwise
	# overrides their explicit colour, sky and lower hemisphere choices.
	SkyLight.enabled = false
	Atmosphere.state = SkyState.state({
		"sun": {"azimuth_deg": 0.0, "elevation_deg": 25.0},
		"moon": {"azimuth_deg": 0.0, "elevation_deg": -30.0, "illuminated": 0.0, "phase_angle_deg": 180.0},
		"lst_deg": 0.0,
	})
	var sun := Atmosphere.create_sun(root)
	sun.light_cull_mask = 1
	for mode: String in MODES:
		Atmosphere.sky_experiment = "" if mode in ["control", "restored"] else mode
		for preset: String in ["clear", "fair_cumulus"]:
			if not Atmosphere.configure_appearance(SkyConfig.for_preset(preset)):
				_report.errors.append("Invalid preset " + preset)
				_finish()
				return
			if _world.environment == null:
				_world.environment = Atmosphere.environment()
			else:
				# Reuse the same Sky through edits, mode changes and restoration.
				Atmosphere.update_environment(_world.environment)
			Atmosphere.apply_light(sun)
			_world.environment.tonemap_exposure = EXPOSURE
			await _capture(mode, preset)
	for preset: String in ["clear", "fair_cumulus"]:
		_compare(preset, "color-haze", "color-field", "mirror")
		_compare(preset, "sky-haze", "sky-field", "down")
		_compare(preset, "control", "stock-field", "mirror")
		_compare(preset, "stock-haze-no-disc", "stock-field-no-disc", "mirror")
		var captures: Dictionary = _report.captures
		if captures.size() != MODES.size() * 2:
			continue
		var original: Dictionary = captures["control_" + preset]
		if captures["restored_" + preset].image_sha256 != original.image_sha256:
			_report.errors.append(preset + " stock image not restored")
		for mode: String in ["color-haze", "color-field", "stock-field", "stock-haze-no-disc", "stock-field-no-disc"]:
			var result: Dictionary = captures[mode + "_" + preset]
			for card: String in ["up", "vertical", "down"]:
				if result.cards_srgb[card] != original.cards_srgb[card]:
					_report.errors.append("%s %s changed matte %s" % [mode, preset, card])
	_check_column_release()
	_finish()


## D.1. Separate launches keep each renderer's startup policy and sky history.
## The matte cards see no direct sun. The Stik sees the same sun in both arms.
func _wing_light() -> void:
	if not SkyLight.enabled or not Atmosphere.sky_experiment.is_empty() or HighGraphics.daylight != "off":
		_report.errors.append("Use natural light with no sky or photographic daylight override")
		return
	_report.step = "VQ-RTL-D.1"
	_report.engine_sha256 = FileAccess.get_sha256(OS.get_executable_path())
	_report.patched = RenderingServer.has_method(&"openrc_rt_get_status")
	_report.directional = SkyLight.by_direction()
	_report.trial = SkyLight.rt_directional_fill
	_report.msaa = root.msaa_3d
	var model: Node3D = preload("res://aircraft/ugly_stik_model.gd").build().root
	root.add_child(model)
	Atmosphere.engine_shadows = true
	var sun := Atmosphere.create_sun(root)
	sun.light_cull_mask = 1
	if not Atmosphere.configure_appearance(SkyConfig.for_preset("clear")):
		_report.errors.append("Invalid clear preset")
		return
	for elevation: int in [65, 8]:
		Atmosphere.state = SkyState.state({
			"sun": {"azimuth_deg": 225.0, "elevation_deg": float(elevation)},
			"moon": {"azimuth_deg": 0.0, "elevation_deg": -30.0, "illuminated": 0.0, "phase_angle_deg": 180.0},
			"lst_deg": 0.0})
		if _world.environment == null:
			_world.environment = Atmosphere.environment()
		else:
			Atmosphere.update_environment(_world.environment)
		Atmosphere.apply_light(sun)
		_camera.transform = Transform3D.IDENTITY
		_camera.fov = 70.0
		model.visible = false
		for card: MeshInstance3D in _receivers.values():
			card.visible = true
		var label := "sun%d" % elevation
		await _capture("wing", label)
		if not _report.errors.is_empty():
			return
		var data: Dictionary = _report.captures["wing_" + label]
		data.sun = [sun.light_energy, sun.light_color.to_html(false), var_to_bytes(sun.transform).hex_encode()]
		data.poses = {}
		for card: MeshInstance3D in _receivers.values():
			card.visible = false
		model.visible = true
		_camera.fov = 35.0
		_camera.look_at_from_position(Vector3(-3.2, 0.65, 3.4), Vector3(0, 0.1, 0), Vector3.UP)
		for bank: int in [-35, 35]:
			model.rotation_degrees.z = bank
			for frame in 8:
				await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var path := _out.get_base_dir().path_join("%s_bank%d.png" % [label, bank])
			if image == null or image.get_size() != SIZE or FileAccess.file_exists(path) or image.save_png(path) != OK:
				_report.errors.append("Missing bank view " + path)
				return
			data.poses[str(bank)] = {"frame": var_to_bytes([_camera.transform, model.transform]).hex_encode(),
				"image_sha256": FileAccess.get_sha256(path)}


func _check_column_release() -> void:
	var env := _world.environment
	var mat := env.sky.sky_material as ShaderMaterial
	for pass_index in 2:
		Atmosphere.sky_experiment = "column"
		Atmosphere.update_environment(env)
		if mat.get_shader_parameter("column_view") == null or not env.has_meta(&"rt_column_ambient"):
			_report.errors.append("column failed to bind on pass %d" % pass_index)
		Atmosphere.sky_experiment = ""
		Atmosphere.update_environment(env)
		if mat.get_shader_parameter("column_view") != null or mat.has_meta("daylight_key") \
				or env.has_meta(&"rt_column_ambient") or env.has_meta(&"rt_sky_trial") \
				or mat.get_shader_parameter("field_hemisphere") == true \
				or mat.get_shader_parameter("omit_solar_disc_in_ibl") == true \
				or env.ambient_light_sky_contribution != 1.0:
			_report.errors.append("column failed to release on pass %d" % pass_index)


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
	var contribution := 0.0 if mode.begins_with("color-") else 1.0
	var expected_field := mode.contains("-field")
	var expected_omit := mode not in ["control", "restored", "stock-field"]
	if mode == "wing":
		expected_field = not _report.patched or _report.trial
		expected_omit = expected_field
		source = Environment.AMBIENT_SOURCE_SKY if expected_field else Environment.AMBIENT_SOURCE_COLOR
	if env.ambient_light_source != source or env.reflected_light_source != Environment.REFLECTION_SOURCE_SKY \
			or env.ambient_light_sky_contribution != contribution or field != expected_field or omit_disc != expected_omit:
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
	if mode in ["control", "wing"]:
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
