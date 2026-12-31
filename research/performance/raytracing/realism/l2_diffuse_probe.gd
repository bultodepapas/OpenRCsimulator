## VQ-RTL-L2. Two camera-hidden ceiling panels above a diffuse floor in a
## constant sky. Run the H1/H2a/L1/L2 lane at 1920x1080 with --out=<dir>.
extends SceneTree

const LitReflectionFixture = preload("l1_reflection_probe.gd")
const CONTROL := 8 | 64 | 128 | 2
const DIFFUSE := CONTROL | 512
const SKY := 0.375
const RED := Color(0.8, 0.2, 0.0)
const HEIGHT := 0.2
const FAR_HEIGHT := 12.0
const PANEL_X := 2.0
const EYE_Y := 4.0
const THICKNESS := 0.04
const TOLERANCE := 0.01

var _linear := LitReflectionFixture.LinearRegions.new()
var _camera: Camera3D
var _receiver: MeshInstance3D
var _left: MeshInstance3D
var _right: MeshInstance3D
var _out := ""
var _report := {"step": "VQ-RTL-L2 incoming diffuse light", "format": 1,
		"captures": {}, "checks": {}, "errors": []}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()
	if not _out.is_empty():
		DirAccess.make_dir_recursive_absolute(_out)
	call_deferred("_run")


func _panel(x: float) -> MeshInstance3D:
	var block := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(3.6, THICKNESS, 3.6)
	block.mesh = mesh
	block.material_override = StandardMaterial3D.new()
	block.layers = 2
	block.position = Vector3(x, HEIGHT + THICKNESS * 0.5, 0)
	root.add_child(block)
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", block.get_instance(), Color.WHITE)
	RenderingServer.call(&"instance_set_openrc_rt_caster", block.get_instance(), true)
	return block


func _build_scene() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var sky_shader := Shader.new()
	sky_shader.code = "shader_type sky; void sky() { COLOR = vec3(%s); }" % SKY
	var sky_material := ShaderMaterial.new()
	sky_material.shader = sky_shader
	var sky := Sky.new()
	sky.sky_material = sky_material
	var settings := Environment.new()
	settings.background_mode = Environment.BG_SKY
	settings.sky = sky
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	settings.ambient_light_sky_contribution = 1.0
	settings.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	settings.ssao_enabled = false
	settings.ssr_enabled = false
	var environment := WorldEnvironment.new()
	environment.environment = settings
	root.add_child(environment)

	_receiver = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(10.0, 6.0)
	_receiver.mesh = plane
	var matte := StandardMaterial3D.new()
	matte.roughness = 1.0
	matte.metallic_specular = 0.0
	matte.albedo_color = Color(0.65, 0.65, 0.65)
	_receiver.material_override = matte
	root.add_child(_receiver)

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 3.6
	_camera.cull_mask = 1
	_camera.compositor = Compositor.new()
	_camera.compositor.compositor_effects = [_linear]
	root.add_child(_camera)
	_camera.look_at_from_position(Vector3(0, EYE_Y, 0), Vector3.ZERO, Vector3.FORWARD)
	_camera.current = true
	_left = _panel(-PANEL_X)
	_right = _panel(PANEL_X)
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	RenderingServer.call(&"openrc_rt_set_specular", 0, 3.0, 0.25, 0.0, false)
	RenderingServer.call_on_render_thread(_linear.prepare)


func _run() -> void:
	await process_frame
	if not RenderingServer.has_method(&"openrc_rt_set_debug_flags") or not bool(RenderingServer.call(&"openrc_rt_is_available")):
		_report.errors.append("Requires the L2 Vulkan lane with scene queries and the surface table enabled")
		_finish()
		return
	_build_scene()
	for frame in 16:
		await RenderingServer.frame_post_draw
	await _capture("sky", HEIGHT, 1.5, CONTROL, 0)
	await _capture("ao", HEIGHT, 1.5, CONTROL)
	await _capture("ao_half", HEIGHT, 1.5, CONTROL, 4, 0.5)
	await _capture("zero", HEIGHT, 1.5, DIFFUSE, 4, 0.0)
	await _capture("white", HEIGHT, 1.5, DIFFUSE, 4, 1.0, Color.WHITE)
	await _capture("red", HEIGHT, 1.5)
	await _capture("half", HEIGHT, 1.5, DIFFUSE, 4, 0.5)
	await _capture("fade", 0.6, 1.5)
	await _capture("range3", 0.6, 3.0)
	await _capture("range5", 0.6, 5.0)
	await _capture("range10", 0.6, 10.0)
	await _capture("far", FAR_HEIGHT, 10.0)
	await _capture("restored", HEIGHT, 1.5)
	# A custom irradiance receiver must retain its ambient path, including AO,
	# even with the diffuse bit and a red ceiling that would otherwise tint it.
	var original := _receiver.material_override
	var custom := ShaderMaterial.new()
	custom.shader = Shader.new()
	custom.shader.code = """
shader_type spatial;
void fragment() {
	ALBEDO = vec3(0.65);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	IRRADIANCE = vec4(0.125, 0.5, 0.25, 1.0);
}
"""
	_receiver.material_override = custom
	await _capture("custom_open", HEIGHT, 1.5, CONTROL, 0)
	await _capture("custom_ao", HEIGHT, 1.5, CONTROL)
	await _capture("custom_diffuse", HEIGHT, 1.5)
	_receiver.material_override = original
	RenderingServer.call(&"instance_set_openrc_rt_caster_emission", _left.get_instance(), Color.BLACK, 0.0, true)
	await _capture("field", HEIGHT, 1.5)
	await _capture("field_visibility", HEIGHT, 1.5, CONTROL)
	# 2 * 513^2 triangles exceed the 16 MiB edge payload. The hit remains a blocker.
	var large := PlaneMesh.new()
	large.size = Vector2(3.6, 3.6)
	large.subdivide_width = 512
	large.subdivide_depth = 512
	_left.mesh = large
	RenderingServer.call(&"instance_set_openrc_rt_caster", _left.get_instance(), true)
	RenderingServer.call(&"instance_set_openrc_rt_caster_emission", _left.get_instance(), Color.BLACK, 0.0, true)
	await _capture("no_span", HEIGHT, 1.5)
	if _report.errors.is_empty():
		_evaluate()
	_finish()


func _capture(label: String, height: float, distance: float, flags := DIFFUSE, samples := 4,
		strength := 1.0, tint := RED) -> void:
	if not _report.errors.is_empty():
		return
	_left.position.y = height + THICKNESS * 0.5
	_right.position.y = _left.position.y
	(_left.material_override as StandardMaterial3D).albedo_color = tint
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _left.get_instance(), tint)
	RenderingServer.call(&"openrc_rt_set_debug_flags", flags)
	RenderingServer.call(&"openrc_rt_set_ambient", samples, distance, strength)
	for frame in 6:
		await RenderingServer.frame_post_draw
	var points := PackedFloat32Array()
	for x: float in [-PANEL_X, PANEL_X]:
		var uv := _camera.unproject_position(Vector3(x, 0, 0)) / root.get_visible_rect().size
		points.append_array(PackedFloat32Array([uv.x, uv.y]))
	RenderingServer.call_on_render_thread(_linear.arm.bind(label, points.to_byte_array()))
	for frame in 24:
		await RenderingServer.frame_post_draw
		RenderingServer.force_sync()
		if _linear.results.has(label) or not _linear.failure.is_empty():
			break
	if not _linear.results.has(label):
		_report.errors.append("%s missing pre-tonemap regions. %s" % [label, _linear.failure])
		return
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var generation := int(status.get("material_probe_generation", 0))
	var capture := {"height_m": height, "range_m": distance, "flags": flags, "samples": samples,
			"strength": strength, "generation": generation, "tint_srgb": tint.to_html(false),
			"left": Array(_linear.results[label].slice(0, 3)), "right": Array(_linear.results[label].slice(4, 7))}
	_report.captures[label] = capture
	var partial := label == "no_span"
	var expected_reason := "lit_partial" if partial else "lit_ready"
	var only := 1 if label in ["field", "field_visibility"] else 0
	if generation <= 0 or generation != int(status.get("material_probe_attempt", -1)) \
			or status.get("surface_table_reason") != expected_reason or status.get("lit_instances") != (1 if partial else 2) \
			or status.get("lit_reflection_only") != only \
			or status.get("debug_flags") != flags or status.get("ambient_samples") != samples \
			or status.get("ambient_range") != distance or status.get("ambient_strength") != strength:
		_report.errors.append("%s missing expected L2 state. %s" % [label, str(status)])
	if not _out.is_empty():
		var image := root.get_texture().get_image()
		if image == null or image.save_png(_out.path_join(label + ".png")) != OK:
			_report.errors.append("Failed to save " + label)


func _rgb(label: String, first := 0) -> Vector3:
	var values: PackedFloat32Array = _linear.results[label]
	return Vector3(values[first], values[first + 1], values[first + 2])


func _compare(label: String, measured: Vector3, expected: Vector3, scale: float) -> void:
	var delta := (measured - expected).abs() / scale
	var error := delta[delta.max_axis_index()]
	_report.checks[label] = {"ok": measured.is_finite() and error <= TOLERANCE,
			"expected": [expected.x, expected.y, expected.z], "max_error_relative_to_sky": error}


func _evaluate() -> void:
	var sky := _rgb("sky")
	var neutral := _rgb("sky", 4)
	if not sky.is_finite() or sky.x < 0.01 or neutral.x < 0.01:
		_report.errors.append("Unlit sky control")
		return
	var albedo := RED.srgb_to_linear()
	var red := sky * Vector3(albedo.r, albedo.g, albedo.b)
	_compare("white_conserves_sky", _rgb("white"), sky, sky.x)
	_compare("red_under_ceiling", _rgb("red"), red, sky.x)
	_compare("strength", _rgb("half"), _rgb("ao_half").lerp(red, 0.5), sky.x)
	_compare("zero_strength", _rgb("zero"), sky, sky.x)
	_compare("field_bounce", _rgb("field"), red, sky.x)
	_compare("field_excluded_from_ao", _rgb("field_visibility"), sky, sky.x)
	_compare("missing_span_blocks", _rgb("no_span"), red, sky.x)
	# At each panel center all four directions reach the underside before
	# leaving the panel. The elevation follows Malley's cosine-weighted disk.
	var offset := 0.004 + 0.002 * Vector3(PANEL_X, EYE_Y, 0).length()
	for label: String in ["fade", "range3", "range5", "range10"]:
		var distance := float(_report.captures[label].range_m)
		var weight := 0.0
		for i in 4:
			var travel := (0.6 - offset) / sqrt(1.0 - (float(i) + 0.5) / 4.0)
			weight += 0.25 * clampf(2.0 - 2.0 * travel / distance, 0.0, 1.0)
		_compare(label, _rgb(label), sky.lerp(red, weight), sky.x)
	_compare("outside_range", _rgb("far"), sky, sky.x)
	_compare("rebuild", _rgb("restored"), red, sky.x)
	for label: String in _report.captures:
		if not label.begins_with("custom_") and label not in ["ao", "ao_half", "half", "field_visibility"]:
			_compare(label + "_white_reference", _rgb(label, 4), neutral, neutral.x)
	var custom := _rgb("custom_ao")
	_report.checks.custom_lit = {"ok": custom.is_finite() and custom.y > 0.01 and custom.y > custom.x * 2.0
			and _rgb("custom_open").y > custom.y * 1.5}
	_compare("custom_path", _rgb("custom_diffuse"), custom, sky.x)
	_compare("custom_other_panel", _rgb("custom_diffuse", 4), _rgb("custom_ao", 4), sky.x)
	var ao := _rgb("ao")
	_report.checks.ao_darkens = {"ok": ao.is_finite() and ao.x < sky.x * 0.6 and absf(ao.x - ao.y) < sky.x * TOLERANCE}
	_report.checks.repeat = {"ok": _linear.results.red == _linear.results.restored}


func _finish() -> void:
	if _camera != null:
		_camera.compositor = null
		RenderingServer.call_on_render_thread(_linear.release)
		RenderingServer.call(&"openrc_rt_set_ambient", 0, 1.5, 0.0)
		RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
		RenderingServer.force_sync()
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.engine = Engine.get_version_info().string
	_report.ok = _report.errors.is_empty() and not _report.checks.is_empty()
	for key: String in _report.checks:
		if not _report.checks[key].ok:
			_report.ok = false
	if not _out.is_empty():
		var file := FileAccess.open(_out.path_join("probe.json"), FileAccess.WRITE)
		if file == null:
			printerr("Failed to write L2 probe.json")
			quit(1)
			return
		file.store_string(JSON.stringify(_report, "\t") + "\n")
		file.close()
	print("L2-RESULT ", _report.ok, " ", _report.errors)
	quit(0 if _report.ok else 1)
