extends SceneTree
## Native rendered pixels for stock and RGB physical bulbs. Headless skips pixels explicitly.

const Lights := preload("res://render/world/aircraft_lights.gd")
const Exposure := preload("res://render/world/exposure.gd")
const Clock := preload("res://render/shader_clock.gd")
const LightingPolicy := preload("res://render/lighting/lighting_policy.gd")
const ViewportColor := preload("res://render/viewport_color.gd")
const RGB_LAMP := preload("res://render/lighting/rgb_lamp.gdshader")
const SIZE := Vector2i(1920, 1080)
const BULB_SIZE_M := 0.03
const EXPOSURE := 8.0
const CLOCK_SECONDS := 8.25

var _checks := 0
var _failures := 0
var _capture_requested := false
var _capture_directory := ""
var _viewport: SubViewport
var _camera: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-physical-bulbs="):
			_capture_requested = true
			_capture_directory = argument.trim_prefix("--capture-physical-bulbs=").strip_edges()
	if DisplayServer.get_name() == "headless":
		print("SKIP physical bulb pixel checks: a native display and renderer are required.")
		if _capture_requested:
			printerr("FAIL physical bulb capture cannot be produced by a headless renderer")
		quit(1 if _capture_requested else 0)
		return
	if _capture_requested:
		if not _capture_directory.is_absolute_path() or DirAccess.make_dir_recursive_absolute(_capture_directory) != OK:
			printerr("FAIL physical bulb capture requires a writable absolute directory")
			quit(1)
			return
	_setup_viewport()
	var bulbs := _make_bulbs()
	var on := await _frame()
	_check("native pixel image is 1920x1080", on != null and on.get_size() == SIZE)
	if on == null or on.get_size() != SIZE:
		_viewport.free()
		quit(1)
		return
	for fixture: Dictionary in bulbs:
		(fixture.material as ShaderMaterial).set_shader_parameter("radiance", 0.0)
	var off := await _frame()
	_check("emission-off reference is 1920x1080", off != null and off.get_size() == SIZE)
	if off == null or off.get_size() != SIZE:
		_viewport.free()
		quit(1)
		return
	var metrics: Array[Dictionary] = []
	for fixture: Dictionary in bulbs:
		var position: Vector3 = fixture.position
		var center := _patch(on, position)
		var center_off := _patch(off, position)
		# Offset 78% of the dome radius between mesh meridians, clear of the socket.
		var edge_position := position + Vector3(cos(PI / 10.0), 0.0, sin(PI / 10.0)) * (BULB_SIZE_M * 0.42 * 0.78)
		var edge := _patch(on, edge_position)
		var edge_off := _patch(off, edge_position)
		var channel := int(fixture.channel)
		var name := str(fixture.name)
		var center_value := center[channel]
		var edge_value := edge[channel]
		var center_signal := center_value - center_off[channel]
		var edge_signal := edge_value - edge_off[channel]
		# In an 8-bit sRGB capture, code 253 is 0.9823 linear and remains resolved;
		# 254 is 0.9911. Reject the latter and clipping, without rejecting code 253.
		_check("%s apex retains its color and a nonclipped core" % name,
			_dominant(center, channel) and center_value < 0.99, str(center))
		_check("%s edge retains its color" % name, _dominant(edge, channel), str(edge))
		_check("%s emission is visible above its passive lens at apex and edge" % name,
			center_signal > 0.04 and edge_signal > 0.025,
			"apex %.4f edge %.4f" % [center_signal, edge_signal])
		_check("%s dome has a visible center-to-edge emission gradient" % name,
			center_value > edge_value + 0.01 and center_signal > edge_signal + 0.008,
			"apex %.4f edge %.4f; signal %.4f / %.4f" % [center_value, edge_value, center_signal, edge_signal])
		metrics.append({"name": name, "channel": channel, "apex_linear": _array(center),
			"edge_linear": _array(edge), "apex_off_linear": _array(center_off), "edge_off_linear": _array(edge_off)})
	if _capture_requested:
		_check("write lit bulb capture", on.save_png(_capture_directory.path_join("physical-bulbs-on.png")) == OK)
		_check("write emission-off bulb capture", off.save_png(_capture_directory.path_join("physical-bulbs-off.png")) == OK)
		_write_metrics(metrics)
	_viewport.free()
	await process_frame
	print("Physical bulb native pixels: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _setup_viewport() -> void:
	LightingPolicy.apply({"aircraft_lighting_quality": "high", "aircraft_lighting_reduced_flashes": false})
	Exposure.set_value(EXPOSURE)
	Clock.register()
	Clock.update(CLOCK_SECONDS)
	_viewport = SubViewport.new()
	_viewport.size = SIZE
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	ViewportColor.configure(_viewport)
	root.add_child(_viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.035
	environment.tonemap_exposure = EXPOSURE
	var world := WorldEnvironment.new()
	world.environment = environment
	_viewport.add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, -28, 0)
	key.light_energy = 0.08
	key.shadow_enabled = false
	_viewport.add_child(key)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 0.16
	_camera.near = 0.001
	_camera.far = 10.0
	_viewport.add_child(_camera)
	_camera.current = true
	_camera.look_at_from_position(Vector3(0, 0.4, 0), Vector3.ZERO, Vector3.FORWARD)


func _make_bulbs() -> Array[Dictionary]:
	var colors: Array[Color] = [Color(1.0, 0.06, 0.04), Color(0.08, 1.0, 0.25), Color(0.08, 0.25, 1.0)]
	var names: Array[String] = ["red", "green", "blue"]
	var fixtures: Array[Dictionary] = []
	for row in 2:
		for channel in 3:
			var position := Vector3(float(channel - 1) * 0.048, 0.0, -0.026 if row == 0 else 0.026)
			var name := ("stock_" if row == 0 else "rgb_") + str(names[channel])
			var bulb := Lights.bulb(name, colors[channel], position, BULB_SIZE_M)
			_viewport.add_child(bulb)
			var source := bulb.mesh.surface_get_material(0) as ShaderMaterial
			var material := source
			if row == 1:
				material = ShaderMaterial.new()
				material.shader = RGB_LAMP
				for parameter: String in ["light_color", "radiance", "size_m", "min_px", "flash", "display_cap"]:
					material.set_shader_parameter(parameter, source.get_shader_parameter(parameter))
				material.set_shader_parameter("effect_gain", 1.0)
				material.set_shader_parameter("local_exposure", EXPOSURE)
				material.set_shader_parameter("local_clock", CLOCK_SECONDS)
				material.set_shader_parameter("vfx_mode", 0.0)
				bulb.set_surface_override_material(0, material)
			fixtures.append({"name": name, "position": position, "channel": channel, "material": material})
	return fixtures


func _frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	return ViewportColor.display_image(_viewport.get_texture().get_image(), _viewport.use_hdr_2d)


## Averaging in linear light suppresses isolated specular pixels and raster noise.
func _patch(image: Image, point: Vector3) -> Vector3:
	var center := Vector2i(_camera.unproject_position(point))
	var total := Vector3.ZERO
	var samples := 0
	for y in range(center.y - 3, center.y + 4):
		for x in range(center.x - 3, center.x + 4):
			if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
				continue
			var color := image.get_pixel(x, y).srgb_to_linear()
			total += Vector3(color.r, color.g, color.b)
			samples += 1
	return total / float(samples) if samples > 0 else Vector3(-1, -1, -1)


func _dominant(sample: Vector3, channel: int) -> bool:
	if not sample.is_finite() or channel < 0 or channel > 2:
		return false
	var selected := sample[channel]
	var other := maxf(sample[(channel + 1) % 3], sample[(channel + 2) % 3])
	return selected > 0.08 and selected > other * 1.4 and selected - other > 0.04


func _write_metrics(metrics: Array[Dictionary]) -> void:
	var file := FileAccess.open(_capture_directory.path_join("physical-bulbs-metrics.json"), FileAccess.WRITE)
	if file == null:
		_check("open bulb capture metrics", false)
		return
	var data := {"format": "openrc-physical-bulb-pixels v1", "width": SIZE.x, "height": SIZE.y,
		"exposure": EXPOSURE, "ambient_energy": 0.035, "key_energy": 0.08, "clock_seconds": CLOCK_SECONDS,
		"method": RenderingServer.get_current_rendering_method(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(), "engine": Engine.get_version_info(), "samples": metrics}
	file.store_string(JSON.stringify(data, "  ", true, true) + "\n")
	file.close()
	_check("write bulb capture metrics", FileAccess.file_exists(_capture_directory.path_join("physical-bulbs-metrics.json")))


func _array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL ", label, ": ", detail)
