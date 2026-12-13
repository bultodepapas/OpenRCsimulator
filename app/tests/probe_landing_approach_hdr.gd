extends "res://tests/test_landing_approach_lighting.gd"
## FW-35: compare the production SDR footprint with a linear readback at the same frozen tick.
## HDR values are relative scene units per unit exposure. Compatibility supplies the SDR control.

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("The landing footprint probe requires a rendered display")
		quit(1)
		return
	var loaded := FieldLoader.load_from()
	_check("club field loads", loaded.ok)
	if loaded.ok:
		for activation: String in ["on", "off"]:
			await _inspect(loaded.field, "night", false, activation, Airplane.STIK_ID, "fitted")
		await _inspect(loaded.field, "night", false, "off", Airplane.TIMBER_ID, "legacy")
		for preset: String in ["blue_hour", "night"]:
			await _inspect(loaded.field, preset, true, "auto", Airplane.STIK_ID, "fitted")
	print("Landing footprint probe: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _inspect(field: Dictionary, preset: String, fixed: bool, activation: String, id: String, kit: String) -> void:
	var run := _build_approach(field, preset, fixed, activation, id, kit)
	if run.is_empty(): return
	for tick in range(0, 761, 4): _present(run, tick)
	var view: SubViewport = run.view
	var camera: Camera3D = run.camera
	var env: Environment = run.environment
	var linear := env.duplicate(false) as Environment
	linear.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	linear.glow_enabled = false
	linear.adjustment_enabled = false
	var hdr := RenderingServer.get_current_rendering_method() == "forward_plus"
	# Sample native aircraft layers first. The second pass excludes the meshes on the
	# same camera while the beams and their host transforms stay in place.
	var production_hdr := view.use_hdr_2d
	for visible: bool in [true, false]:
		if not visible:
			for mesh: MeshInstance3D in run.aircraft.find_children("*", "MeshInstance3D", true, false):
				mesh.layers = 1 << 19
			camera.set_cull_mask_value(20, false)
		camera.environment = null
		view.use_hdr_2d = production_hdr
		var sdr := await _paired(run, false)
		view.use_hdr_2d = hdr
		camera.environment = linear
		var matte := await _ground_pixels(run, linear, hdr)
		if matte.is_empty() or sdr.is_empty(): break
		var pixels: Array[Vector2i] = matte.pixels
		var report := {"aircraft": id, "installation": kit, "sky": preset, "fixed_sdr": fixed,
			"field_activation": activation, "airframe_visible": visible, "display_exposure": env.tonemap_exposure,
			"matte_white_delta": matte.white_delta, "image_format": matte.format,
			"sampled_ground_pixels": pixels.size(), "region_pixels": _near_pixels(camera).size(),
			"sdr": _stats(sdr, pixels, 1.0, true)}
		if hdr:
			# Fixed gains keep dim turf above half-float underflow. Doubling the gain
			# must recover the same peak once both images are divided by their gain.
			var previous_peak := 0.0
			for gain: float in [1024.0, 2048.0]:
				linear.tonemap_exposure = gain
				var pair := await _paired(run, true)
				if pair.is_empty(): break
				var stats := _stats(pair, pixels, gain, false)
				_check("landing increment exceeds repeated-OFF noise", stats.peak_increment > 2.0 * stats.max_repeat_error)
				if previous_peak > 0.0:
					_check("gain-normalized linear peak repeats within two percent", absf(stats.peak / previous_peak - 1.0) < 0.02)
				previous_peak = stats.peak
				report["linear_at_%d" % int(gain)] = stats
			_check("both linear gains measured", report.has("linear_at_2048"))
		print("FOOTPRINT ", JSON.stringify(report))
	view.queue_free()
	await process_frame


func _paired(run: Dictionary, raw: bool) -> Array[Image]:
	for beam: SpotLight3D in run.beams: beam.hide()
	var dark := await _frame(run.view, raw)
	var repeat := await _frame(run.view, raw)
	for beam: SpotLight3D in run.beams: beam.show()
	var lit := await _frame(run.view, raw)
	if dark == null or repeat == null or lit == null: return []
	return [dark, repeat, lit]


## A two-color matte tags visible turf on the same mesh and depth buffer. Opaque
## aircraft pixels cancel; partial coverage below 99% is excluded from both statistics.
func _ground_pixels(run: Dictionary, linear: Environment, hdr: bool) -> Dictionary:
	var ground := (run.camera as Camera3D).get_parent().get_node("Field/rough") as MeshInstance3D
	var original := ground.material_override
	var matte := StandardMaterial3D.new()
	matte.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matte.disable_fog = true
	ground.material_override = matte
	linear.tonemap_exposure = 2.0 if hdr else 1.0
	matte.albedo_color = Color.BLACK
	var black := await _frame(run.view, true)
	matte.albedo_color = Color.WHITE
	var white := await _frame(run.view, true)
	ground.material_override = original
	if black == null or white == null: return {}
	if hdr:
		_check("raw floating-point HDR target", white.get_format() in [Image.FORMAT_RGBH, Image.FORMAT_RGBAH, Image.FORMAT_RGBF, Image.FORMAT_RGBAF, Image.FORMAT_RGBE9995])
	var result: Array[Vector2i] = []
	var levels := PackedFloat32Array()
	for p: Vector2i in _near_pixels(run.camera):
		var coverage := (white.get_pixelv(p).r - black.get_pixelv(p).r) / linear.tonemap_exposure
		if absf(coverage - 1.0) < 0.01:
			result.append(p)
			levels.append(coverage * linear.tonemap_exposure)
	_check("matte resolves visible turf at the known white level", result.size() > 100)
	if result.is_empty(): return {}
	levels.sort()
	return {"pixels": result, "format": white.get_format(), "white_delta": levels[levels.size() >> 1]}


func _stats(pair: Array[Image], points: Array[Vector2i], gain: float, display: bool) -> Dictionary:
	var scale := 255.0 if display else 1.0 / gain
	var on := PackedFloat32Array()
	var increment := PackedFloat32Array()
	var noise := 0.0
	var clipped := 0
	for p in points:
		var a := pair[0].get_pixelv(p)
		var b := pair[1].get_pixelv(p)
		var c := pair[2].get_pixelv(p)
		on.append(maxf(c.r, maxf(c.g, c.b)) * scale)
		increment.append(maxf(c.r - a.r, maxf(c.g - a.g, c.b - a.b)) * scale)
		noise = maxf(noise, maxf(absf(b.r - a.r), maxf(absf(b.g - a.g), absf(b.b - a.b))) * scale)
		if display and ((c.r8 == 255 and a.r8 < 255) or (c.g8 == 255 and a.g8 < 255) or (c.b8 == 255 and a.b8 < 255)):
			clipped += 1
	on.sort()
	increment.sort()
	var rank := ceili(0.99 * points.size()) - 1
	var result := {"peak": on[-1], "p99": on[rank], "peak_increment": increment[-1],
		"p99_increment": increment[rank], "max_repeat_error": noise}
	if display: result.newly_clipped = clipped
	return result
