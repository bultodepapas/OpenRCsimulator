## VQ-RTL-N3. Independent finite lines on the N1 edge, then pulsing tape above a glossy receiver.
extends "n1_aperture_probe.gd"

const LINE := Vector3(0.4, 0, 0)
const ALONG := Vector3(0, 0, -0.4)


func _run() -> void:
	await process_frame
	_report.step = "VQ-RTL-N3 strip emitters"
	if not RenderingServer.has_method(&"openrc_rt_set_light_sources") or not RenderingServer.call(&"openrc_rt_get_status").get("light_strips", false):
		_report.errors.append("Missing N3 source API")
		_finish()
		return
	_build_lamp_scene()
	await _arm("clear", [], [], [], [], 0)
	await _line("across", [LINE, ALONG])
	await _line("along", [ALONG, LINE])
	await _line("back", [-LINE, -ALONG])
	await _line("wrong_size", [LINE], 0)
	await _line("invalid", [LINE * 12.0, ALONG], 1)
	await _line("invalid_stop", [LINE, ALONG], 1, [0.02, 0.07])
	await _arm("disc", _ids, [0, 0], [0.4, 0.4], [4, 4], 2, PackedVector3Array([Vector3.ZERO, Vector3.ZERO]))
	await _arm("disc_control", _ids, [0, 0], [0.4, 0.4], [4, 4], 2)
	if _report.errors.is_empty():
		_edges()
	await _pulse()
	RenderingServer.call(&"openrc_rt_set_light_sources", PackedInt64Array(), PackedFloat32Array(), 1)
	RenderingServer.call(&"openrc_rt_set_specular", 0, 1.0, 0.4, 0.0, true)
	_finish()


func _line(label: String, axes: Array, matched := 2, stops := [0.02, 0.02]) -> void:
	await _arm(label, _ids, stops, [0, 0], [4, 4], matched, PackedVector3Array(axes))


func _edges() -> void:
	for i in 2:
		var x0: int = CENTERS[i]
		for label in ["across", "along", "back", "wrong_size", "invalid", "invalid_stop"]:
			var excluded: bool = label == "wrong_size" or (label == "invalid" and i == 0) or (label == "invalid_stop" and i == 1)
			var crosswise: bool = (label == "along") == (i == 1)
			var ok := true
			var means := []
			for delta in [-30, 30]:
				var total := 0.0
				for y in range(440, 640):
					var open: float = _raw.clear.get_pixel(x0 + delta, y).srgb_to_linear()[i]
					var value: float = _raw[label].get_pixel(x0 + delta, y).srgb_to_linear()[i]
					ok = ok and open > 0.02 and open < 0.99
					total += value / maxf(open, 0.001)
				# At half distance the projected line covers 120 pixels.
				var expected := 1.0 if excluded or delta < 0 else 0.0
				if crosswise and not excluded:
					expected = 0.5 - float(delta) / 120.0
				means.append(total / 200.0)
				ok = ok and absf(total / 200.0 - expected) < 0.055
			_report.checks[label + str(i)] = {ok = ok, edge = means}
	_report.checks.disc = {ok = _raw.disc.get_data() == _raw.disc_control.get_data()}


func _pulse() -> void:
	_camera.position.x = -2.0
	root.get_world_3d().environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	root.get_world_3d().environment.background_color = Color.BLACK
	# Left source: pulse on a grass-coloured matte tile and a small metal insert.
	# Right source remains occluded by its original panel.
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.48, 0.7, 0.38)
	grass.roughness = 1.0
	grass.metallic_specular = 0.0
	var tile := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.4, 3.4)
	tile.mesh = plane
	tile.position = Vector3(-2, 0.01, 0)
	tile.material_override = grass
	root.add_child(tile)
	var mirror := MeshInstance3D.new()
	var metal := StandardMaterial3D.new()
	metal.metallic = 1.0
	metal.roughness = 0.08
	plane = PlaneMesh.new()
	plane.size = Vector2(1.4, 0.6)
	mirror.mesh = plane
	mirror.material_override = metal
	mirror.position = Vector3(-2, 0.02, 0)
	root.add_child(mirror)
	(_left.mesh as BoxMesh).size = Vector3(0.8, 0.01, 0.04)
	_left.position = _sources[0].position
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _left.get_instance(), Color.BLACK)
	RenderingServer.call(&"openrc_rt_set_specular", 1, 10.0, 0.4, 1.0, true)
	var axes := [LINE, ALONG]
	for tint in [Color.RED, Color.GREEN, Color.BLUE]:
		var channel := 0 if tint == Color.RED else (1 if tint == Color.GREEN else 2)
		_sources[0].light_color = tint
		RenderingServer.call(&"instance_set_openrc_rt_caster_emission", _left.get_instance(), tint, 0.35, true)
		await _line("pulse" + str(channel), axes)
		var image: Image = _raw["pulse" + str(channel)]
		var spec := image.get_pixel(960, 540).srgb_to_linear()
		var spill := image.get_pixel(960, 660).srgb_to_linear()
		var blocked := image.get_pixel(1590, 540).srgb_to_linear()
		_report.checks["rgb" + str(channel)] = {ok = spec[channel] > 0.1 and spec[(channel + 1) % 3] < 0.01
				and spill[channel] > 0.003 and spill[(channel + 1) % 3] < 0.001 and blocked.g < 0.001,
				mirror = spec.to_html(false), grass = spill.to_html(false), blocked = blocked.g}
	_sources[0].light_specular = 0.0
	await _line("no_proxy", axes)
	_report.checks.single_image = {ok = _raw.no_proxy.get_pixel(960, 540) == _raw.pulse2.get_pixel(960, 540)}
	_sources[0].light_specular = 1.0
	RenderingServer.call(&"openrc_rt_set_specular", 1, 0.5, 0.4, 1.0, true)
	await _line("short", axes)
	_sources[0].light_specular = 0.0
	await _line("short_no_proxy", axes)
	_report.checks.range_fallback = {ok = _raw.short.get_pixel(960, 540).b > _raw.short_no_proxy.get_pixel(960, 540).b + 0.05}
	RenderingServer.call(&"openrc_rt_set_specular", 1, 10.0, 0.4, 1.0, true)
	metal.clearcoat_enabled = true
	metal.clearcoat = 1.0
	metal.clearcoat_roughness = 0.35
	await _line("coat_no_proxy", axes)
	_sources[0].light_specular = 1.0
	await _line("coat", axes)
	_report.checks.coat = {ok = _raw.coat.get_pixel(960, 540).b > _raw.coat_no_proxy.get_pixel(960, 540).b + 0.05}
	metal.clearcoat_enabled = false
	metal.roughness = 0.45
	await _line("rough", axes)
	_sources[0].light_specular = 0.0
	await _line("rough_no_proxy", axes)
	_report.checks.rough = {ok = _raw.rough.get_pixel(960, 540).b > _raw.rough_no_proxy.get_pixel(960, 540).b + 0.05}
	_sources[0].light_energy = 0.0
	RenderingServer.call(&"instance_set_openrc_rt_caster_emission", _left.get_instance(), Color.BLACK, 0.0, true)
	RenderingServer.call(&"openrc_rt_set_specular", 1, 10.0, 0.4, 1.0, true)
	await _arm("dark", [], [], [], [], 0)
	_report.checks.dark = {ok = _raw.dark.get_pixel(960, 540).b < 0.01 and _raw.dark.get_pixel(960, 660).b < 0.01}
