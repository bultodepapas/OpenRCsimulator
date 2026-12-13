## VQ-RTL-N1. Two shadow edges with distinct native IDs, masks and sample budgets.
extends "l2_diffuse_probe.gd"

const CENTERS := [660, 1260]
var _ids := PackedInt64Array()
var _sources: Array[Light3D] = []
var _raw: Dictionary = {}


func _run() -> void:
	await process_frame
	_report.step = "VQ-RTL-N1 positional emitters"
	if not RenderingServer.has_method(&"openrc_rt_set_light_sources") or not RenderingServer.call(&"openrc_rt_get_status").get("light_apertures", false):
		_report.errors.append("Missing light aperture API")
		_finish()
		return
	var material := _build_lamp_scene()
	await _arm("clear", [], [], [], [], 0)
	await _arm("legacy", _ids, [0, 0], [], [], 2)
	await _arm("point", _ids, [0, 0], [0, 0], [4, 1], 2)
	await _arm("red", _ids, [0, 0], [0.4, 0], [4, 1], 2)
	await _arm("green", _ids, [0, 0], [0, 0.4], [1, 4], 2)
	await _arm("both", _ids, [0, 0], [0.4, 0.4], [4, 4], 2)
	await _arm("split", _ids, [0, 0], [0.4, 0.4], [1, 4], 2)
	await _arm("swapped", [_ids[1], _ids[0]], [0, 0], [0.4, 0.4], [4, 1], 2)
	await _arm("broken", _ids, [0, 0], [0.4], [1, 4], 0)
	await _arm("invalid", _ids, [0, 0], [-1, 0.4], [1, 4], 1)
	await _arm("withdraw", [], [], [], [], 0)
	# Drop the odd columns. The surviving half quads must still sample all radii.
	var original := material.shader.code
	material.shader.code = original.replace("ALBEDO =", "if (mod(floor(FRAGCOORD.x), 2.0) > 0.5) { discard; } ALBEDO =")
	await _arm("edge", _ids, [0, 0], [0.4, 0.4], [1, 1], 2)
	material.shader.code = original
	for i in 2:
		var panel: MeshInstance3D = [_left, _right][i]
		(panel.mesh as BoxMesh).size = Vector3(0.2, 0.2, 0.2)
		panel.position = _sources[i].position
	await _arm("housing", _ids, [0.0, 0.2], [0.02, 0.04], [4, 4], 2)
	await _arm("other_housing", _ids, [0.2, 0.0], [0.02, 0.04], [4, 4], 2)
	if _report.errors.is_empty():
		_evaluate()
	RenderingServer.call(&"openrc_rt_set_light_sources", PackedInt64Array(), PackedFloat32Array(), 1)
	_finish()


func _build_lamp_scene() -> ShaderMaterial:
	root.msaa_3d = Viewport.MSAA_4X
	_camera = Camera3D.new()
	_camera.cull_mask = 1 | 4
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 7.2
	root.add_child(_camera)
	_camera.look_at_from_position(Vector3.UP * 8.0, Vector3.ZERO, Vector3.FORWARD)
	_camera.current = true
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.background_mode = Environment.BG_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	root.get_world_3d().environment = env
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """shader_type spatial;
	void fragment() { ALBEDO = vec3(1.0); ROUGHNESS = 1.0; SPECULAR = 0.0; }
	void light() { DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION / PI; }"""
	for i in 2:
		var x := -2.0 if i == 0 else 2.0
		var ground := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(3.5, 3.5)
		ground.mesh = plane
		ground.material_override = material
		ground.position.x = x
		ground.layers = 1 if i == 0 else 4
		root.add_child(ground)
		var source: Light3D = OmniLight3D.new() if i == 0 else SpotLight3D.new()
		if source is OmniLight3D:
			source.omni_range = 10.0
		else:
			source.spot_range = 10.0
			source.basis = _camera.basis
		source.light_cull_mask = ground.layers
		source.position = Vector3(x, 4.0, 0)
		source.light_color = Color.RED if i == 0 else Color.GREEN
		source.light_energy = 1.5
		root.add_child(source)
		_sources.append(source)
		_ids.append(source.get_base().get_id())
	_left = _panel(-1.5)
	_right = _panel(2.5)
	for panel in [_left, _right]:
		(panel.mesh as BoxMesh).size = Vector3(1.0, 0.001, 3.0)
		panel.position.y = 2.0
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	return material


func _arm(label: String, ids, stops: Array, radii: Array, counts: Array, expected: int, axes := PackedVector3Array()) -> void:
	if not axes.is_empty():
		RenderingServer.call(&"openrc_rt_set_light_sources", PackedInt64Array(ids), PackedFloat32Array(stops), 4,
				PackedFloat32Array(radii), PackedInt32Array(counts), axes)
	elif radii.is_empty():
		RenderingServer.call(&"openrc_rt_set_light_sources", PackedInt64Array(ids), PackedFloat32Array(stops), 4)
	else:
		RenderingServer.call(&"openrc_rt_set_light_sources", PackedInt64Array(ids), PackedFloat32Array(stops), 4,
				PackedFloat32Array(radii), PackedInt32Array(counts))
	for frame in 14:
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
		await RenderingServer.frame_post_draw
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var image := root.get_texture().get_image()
	if image.get_size() != Vector2i(1920, 1080) or status.get("lights_matched") != expected or status.get("tlas_instances") != 2:
		_report.errors.append("%s lights %s, casters %s" % [label, status.get("lights_matched"), status.get("tlas_instances")])
	if image.save_png(_out.path_join(label + ".png")) != OK:
		_report.errors.append("Cannot save " + label)
	_raw[label] = image
	_report.captures[label] = {matched = status.get("lights_matched"), radii = radii, counts = counts, stops = stops}


func _evaluate() -> void:
	for i in 2:
		var x0: int = CENTERS[i]
		var open: Image = _raw["clear"]
		for label: String in _raw:
			var image: Image = _raw[label]
			var profile := []
			for delta in [-30, 30]:
				var total := 0.0
				var square := 0.0
				for y in range(440, 640):
					var base := open.get_pixel(x0 + delta, y).srgb_to_linear()
					if base[i] < 0.02 or base[i] >= 0.99 or base[1 - i] > 0.001:
						_report.errors.append("Missing, clipped or mixed source on receiver %d" % i)
						return
					var value: float = image.get_pixel(x0 + delta, y).srgb_to_linear()[i] / base[i]
					total += value
					square += value * value
				var mean := total / 200.0
				profile.append([mean, sqrt(maxf(0.0, square / 200.0 - mean * mean))])
			_report.captures[label][str(i)] = profile
			var first: float = profile[0][0]
			var last: float = profile[1][0]
			var ok := false
			if label in ["clear", "withdraw", "broken"] or (label == "invalid" and i == 0):
				ok = first > 0.98 and last > 0.98
			elif label in ["housing", "other_housing"]:
				var unblocked := (label == "housing") == (i == 1)
				ok = minf(first, last) > 0.98 if unblocked else maxf(first, last) < 0.01
			elif label in ["point", "legacy"] or (label == "red" and i == 1) or (label == "green" and i == 0):
				ok = first > 0.98 and last < 0.01
			else:
				ok = absf(first - 0.805) < 0.08 and absf(last - 0.195) < 0.08
			_report.checks[label + str(i)] = {ok = ok}
		_report.checks["discard" + str(i)] = {ok = _raw.edge.get_pixel(x0 - 29, 540)[i] < 0.001}
	_report.checks.order = {ok = _raw.split.get_data() == _raw.swapped.get_data()}
	_report.checks.variance = {ok = _report.captures.split["0"][0][1] > _report.captures.both["0"][0][1]}
