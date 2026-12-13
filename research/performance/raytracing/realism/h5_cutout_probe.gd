## A cutout between the sun and a reflected target tests secondary shadow candidates.
extends "l1_reflection_probe.gd"

const MAPS := DIRECT | 4096 | 8192
const CUTOUT := MAPS | 8388608
var _texture: ImageTexture


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-H5 alpha scissor"
	_modes.assign(["direct", "blocked_direct", "blocked_cells", "blocked_clear", "blocked_solid",
			"blocked_equal", "blocked_low", "blocked_high", "blocked_tail", "blocked_update", "blocked_restore",
			"blocked_mask", "blocked_missing", "blocked_withdraw"])


func _build_scene() -> void:
	super._build_scene()
	var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))
	image.fill_rect(Rect2i(64, 0, 64, 128), Color.WHITE)
	image.generate_mipmaps()
	_texture = ImageTexture.create_from_image(image)


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if mode in ["off", "direct", "blocked_direct"]:
		return
	var material := _blocker.material_override as StandardMaterial3D
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.albedo_texture = _texture
	material.uv1_scale = Vector3(0, 1, 1)
	material.uv1_offset = Vector3(0.25, 0, 0)
	if mode == "blocked_missing":
		material.albedo_texture = null
	if mode in ["blocked_solid", "blocked_mask"]:
		material.uv1_offset.x = 0.75
	if mode == "blocked_equal":
		material.uv1_offset.x = 0.5
	if mode in ["blocked_low", "blocked_high", "blocked_tail", "blocked_update"]:
		var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		image.fill(Color(1, 1, 1, 0.4))
		image.generate_mipmaps()
		var data := image.get_data()
		data[data.size() - 1] = 255
		var texture := ImageTexture.create_from_image(Image.create_from_data(128, 128, true, Image.FORMAT_RGBA8, data))
		material.albedo_texture = texture
		material.alpha_scissor_threshold = 0.3 if mode == "blocked_low" else 0.6
		if mode == "blocked_tail":
			material.uv1_scale = Vector3(65536, 65536, 1)
		if mode == "blocked_update":
			image.fill(Color.WHITE)
			image.generate_mipmaps()
			texture.update(image)
	RenderingServer.call(&"instance_set_openrc_rt_caster_coverage", _blocker.get_instance(), 0.5, 16)
	RenderingServer.call(&"openrc_rt_set_coverage_rays", 0 if mode == "blocked_mask" else 15)
	_flags = MAPS if mode in ["blocked_cells", "blocked_withdraw"] else CUTOUT
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)


func _checks() -> Dictionary:
	var checks := {}
	var lit := _red_linear("direct")
	var dark := _red_linear("blocked_direct")
	var span := lit - dark
	if span < 0.01:
		return {"calibration": {"ok": false}}
	for mode: String in _modes:
		if mode in ["direct", "blocked_direct"]:
			continue
		var visibility := (_red_linear(mode) - dark) / span
		var valid := false
		if mode in ["blocked_cells", "blocked_missing", "blocked_withdraw"]:
			# The receiver covers only a few deterministic cells. Compare the
			# object-space mask directly, including the missing-map fallback.
			valid = _linear.results[mode] == _linear.results.blocked_cells
		elif mode in ["blocked_solid", "blocked_equal", "blocked_low", "blocked_tail", "blocked_update"]:
			valid = absf(visibility) < 0.01
		else:
			valid = absf(visibility - 1.0) < 0.01
		checks[mode] = {"ok": valid, "visibility": visibility}
	checks.restore = {"ok": _linear.results.blocked_restore == _linear.results.blocked_clear}
	checks.withdraw = {"ok": _linear.results.blocked_withdraw == _linear.results.blocked_cells}
	return checks
