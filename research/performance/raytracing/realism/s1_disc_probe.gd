## Solar shadow. Receiver coordinates map directly to the analytic strip in preflight.py.
extends "l2_diffuse_probe.gd"

const RADIAL := 131072
const FILTER := 65536 | RADIAL
const WIDTH := 1920
const HEIGHT_PX := 1080
const DIAMETER := 0.53


func _run() -> void:
	await process_frame
	_report.step = "VQ-RTL-S1 solar visibility"
	if not RenderingServer.has_method(&"openrc_rt_set_debug_flags"):
		_report.errors.append("Requires the S1 research lane")
		_finish()
		return
	root.msaa_3d = Viewport.MSAA_4X
	_camera = Camera3D.new()
	_camera.cull_mask = 1
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(_camera)
	_camera.look_at_from_position(Vector3.UP, Vector3.ZERO, Vector3.FORWARD)
	_camera.current = true
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.basis = _camera.basis
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.background_mode = Environment.BG_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	root.get_world_3d().environment = env
	var floor_node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(24, 24)
	floor_node.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """shader_type spatial;
	void fragment() { ALBEDO = vec3(1.0); ROUGHNESS = 1.0; SPECULAR = 0.0; }
	void light() { DIFFUSE_LIGHT = vec3(ATTENUATION); }"""
	floor_node.material_override = material
	root.add_child(floor_node)
	_left = _panel(0.0)
	_right = _panel(0.0)
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	if OS.get_cmdline_user_args().has("--motion"):
		await _motion()
		_finish()
		return
	for d in [2, 30, 50, 100, 300]:
		var radius := float(d) * tan(deg_to_rad(DIAMETER * 0.5))
		_camera.size = radius * 6.0
		# The 100 m reference has edges at 0.10 and 0.30 m. Scale the other strips by distance.
		(_left.mesh as BoxMesh).size = Vector3(0.002 * d, 0.0001, 6.0 * radius)
		_left.position = Vector3(0.002 * d, d + 0.00805, 0.0)
		_right.position = Vector3(50.0, 2.0, 0.0)
		await _sample("%d_raw" % d, RADIAL, 4)
		await _sample("%d_spatial" % d, FILTER, 4)
		if d == 100:
			await _sample("100_legacy", 0, 4)
			await _sample("100_fixed", FILTER & ~RADIAL, 4)
			await _sample("100_many", FILTER, 32)
			await _sample("100_disabled", FILTER | 2, 4)
			(_right.mesh as BoxMesh).size = Vector3(0.06, 0.0001, 8.0)
			_right.position = Vector3(-0.06, 30.00805, 0.0)
			await _sample("100_two", FILTER, 4, 2.0)
			_right.position = Vector3(50.0, 2.0, 0.0)
			await _sample("100_return", FILTER, 4)
	_finish()


func _sample(label: String, flags: int, count: int, strips := 1.0) -> void:
	RenderingServer.call(&"openrc_rt_set_debug_flags", flags)
	for frame in 12:
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, tan(deg_to_rad(DIAMETER * 0.5)),
				count, PackedVector4Array(), 0)
		await RenderingServer.frame_post_draw
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var image := root.get_texture().get_image()
	if image.get_size() != Vector2i(WIDTH, HEIGHT_PX) or status.get("debug_flags") != flags \
			or status.get("tlas_instances") != 2 or status.get("samples") != count:
		_report.errors.append("Unexpected render state " + label)
		return
	if image.save_png(_out.path_join(label + ".png")) != OK:
		_report.errors.append("Cannot save " + label)
	var sum := 0.0
	var square := 0.0
	for y in range(440, 640):
		for x in range(956, 964):
			var v := image.get_pixel(x, y).srgb_to_linear().r
			sum += v
			square += v * v
	var mean := sum / 1600.0
	_report.captures[label] = {visibility = mean, stddev = sqrt(maxf(0.0, square / 1600.0 - mean * mean)),
			flags = flags, samples = count, height_m = _camera.size}
	_report.checks[label] = {ok = absf(mean - (1.0 - strips * 0.245235)) < 0.045}


## First draw at each pose, including the vacated footprint. One tick at 240 Hz
## covers 0.125 m at 30 m/s. The fixed camera projects 240 pixels per metre.
func _motion() -> void:
	_report.step = "VQ-RTL-S1 moving edge"
	_camera.size = 4.5
	(_left.mesh as BoxMesh).size = Vector3(0.05, 0.0001, 6.0)
	_left.position = Vector3(-3.0, 2.00805, 0.0)
	_right.position = Vector3(50.0, 2.0, 0.0)
	var previous := -720
	for flags in [RADIAL, FILTER]:
		RenderingServer.call(&"openrc_rt_set_debug_flags", flags)
		for frame in 12:
			_submit_sun()
			await RenderingServer.frame_post_draw
		var center_bytes := PackedByteArray()
		for hz in [30, 60, 120]:
			for step in range(-3, 4):
				var tick: int = step * (240 / int(hz))
				var x := 30 * tick
				var label := "%d_%d_%d" % [flags, hz, step]
				await process_frame
				_left.position.x = float(tick) * 0.125
				_submit_sun()
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
				if image.get_size() != Vector2i(WIDTH, HEIGHT_PX) or status.get("debug_flags") != flags 						or status.get("tlas_instances") != 2 or status.get("samples") != 4:
					_report.errors.append("Unexpected render state " + label)
					return
				if x == 0:
					if center_bytes.is_empty():
						center_bytes = image.get_data()
					elif image.get_data() != center_bytes:
						_report.errors.append("History changed the centre pose " + label)
				var weight := 0.0
				var first := 0.0
				var vacated := 0.0
				for row in range(476, 604):
					for offset in range(-12, 12):
						var darkness := 1.0 - image.get_pixel(960 + x + offset, row).srgb_to_linear().r
						weight += darkness
						first += (offset + 0.5) * darkness
						if x != previous:
							vacated = maxf(vacated, 1.0 - image.get_pixel(960 + previous + offset, row).srgb_to_linear().r)
				var shift := first / maxf(weight, 0.0001)
				var width := weight / 128.0
				_report.captures[label] = {tick = tick, center_px = 960 + x, shift_px = shift, width_px = width, residual = vacated}
				_report.checks[label] = {ok = absf(shift) < 0.5 and absf(width - 12.0) < 0.5 and vacated < 0.01}
				previous = x


func _submit_sun() -> void:
	RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, tan(deg_to_rad(DIAMETER * 0.5)),
			4, PackedVector4Array(), 0)
