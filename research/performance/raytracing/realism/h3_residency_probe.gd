## Four bounded albedo slots. Each receiver keeps its own UV addressing mode.
extends "l1_reflection_probe.gd"

const ONE := LIT | 4096 | 8192
const MANY := ONE | 1048576
const A := Color("d05460")
const B := Color("64d88d")
const C := Color("4c77e2")
var _maps: Array[ImageTexture] = []
var _expected := {}
var _extra: Array[MeshInstance3D] = []


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-H3 resident textures"
	_modes.assign(["control", "one", "pair", "swap", "shared", "clamp", "update", "absent", "overflow", "restore", "disable"])


func _image(color: Color) -> Image:
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.generate_mipmaps()
	return image


func _build_scene() -> void:
	super._build_scene()
	for target in [_red, _white]:
		RenderingServer.call(&"instance_set_openrc_rt_caster_color", target.get_instance(), Color.WHITE)
	for color in [A, B, C]:
		_maps.append(ImageTexture.create_from_image(_image(color)))
	var seam := _image(Color.RED)
	seam.fill_rect(Rect2i(16, 0, 16, 32), Color.BLUE)
	seam.generate_mipmaps()
	_maps.append(ImageTexture.create_from_image(seam))


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if mode == "off":
		return
	for box in _extra:
		box.free()
	_extra.clear()
	_flags = MANY
	var left := _red.material_override as StandardMaterial3D
	var right := _white.material_override as StandardMaterial3D
	left.albedo_color = Color.WHITE
	right.albedo_color = Color.WHITE
	left.albedo_texture = _maps[0]
	right.albedo_texture = _maps[1]
	var expected := [A, B]
	for mat in [left, right]:
		mat.texture_repeat = true
		mat.uv1_scale = Vector3.ONE
		mat.uv1_offset = Vector3.ZERO
	match mode:
		"control", "disable":
			_flags = LIT | 4096
			expected = [Color.WHITE, Color.WHITE]
		"one":
			_flags = ONE
		"swap":
			left.albedo_texture = _maps[1]
			right.albedo_texture = _maps[0]
			expected = [B, A]
		"shared":
			right.albedo_texture = _maps[0]
			expected = [A, A]
		"clamp":
			for mat in [left, right]:
				mat.albedo_texture = _maps[3]
				mat.uv1_scale = Vector3(0, 0, 1)
				mat.uv1_offset = Vector3(1.25, 0.5, 0.0)
			right.texture_repeat = false
			expected = [Color.RED, Color.BLUE]
		"update":
			_maps[1].update(_image(C))
			expected = [A, C]
		"absent":
			left.albedo_texture = null
			expected = [Color.WHITE, C]
		"overflow":
			for i in 3:
				var box := _box(_red.get_parent(), Vector3(25 + 3 * i, 1, 0), Color.WHITE)
				(box.material_override as StandardMaterial3D).albedo_texture = ImageTexture.create_from_image(_image(B))
				_extra.append(box)
		"restore":
			_maps[1].update(_image(B))
	_expected[mode] = expected
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)


func _capture(mode: String) -> void:
	if mode == "overflow":
		var state: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		_report.overflow = [state.get("resident_albedos"), state.get("textured_instances"), state.get("albedo_overflow_instances")]
		return
	super._capture(mode)
	if not _failed.is_empty():
		return
	var status: Dictionary = _report.captures.back().status
	var slots := 1 if mode in ["one", "shared", "clamp", "absent"] else 2
	if mode in ["control", "disable"]:
		slots = 0
	if status.get("resident_albedos") != slots or status.get("albedo_overflow_instances") != int(mode == "one"):
		_failed = "Incorrect residency " + mode


func _error(mode: String, side: int, color: Color) -> float:
	var reference: PackedFloat32Array = _linear.results.control
	var measured: PackedFloat32Array = _linear.results[mode]
	var error := 0.0
	for i in 3:
		var channel := side * 4 + i
		if reference[channel] < 0.01:
			return INF
		error = maxf(error, absf(measured[channel] / reference[channel] - color.srgb_to_linear()[i]))
	return error


func _checks() -> Dictionary:
	var checks := {"overflow": {"ok": _report.overflow == [4, 4, 1]}}
	for mode: String in _expected:
		if mode == "overflow":
			continue
		var colors: Array = _expected[mode]
		var error := maxf(_error(mode, 0, colors[0]), _error(mode, 1, colors[1]))
		if mode == "one":
			error = minf(maxf(_error(mode, 0, A), _error(mode, 1, Color.WHITE)),
					maxf(_error(mode, 0, Color.WHITE), _error(mode, 1, B)))
		checks[mode] = {"ok": error < 0.01, "max_error": error}
	checks.repeat = {"ok": _linear.results.pair == _linear.results.restore}
	return checks
