## A scissored front surface alternately reveals and occludes a red object in the mirror.
extends "l1_reflection_probe.gd"

const CUTOUT := DIRECT | 4096 | 8192 | 8388608 | 1048576
var _mask: ImageTexture


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-H5 nearest visible hit"
	_modes.assign(["rear", "front", "open", "closed", "ignore", "reverse", "repeat", "unmark"])


func _build_scene() -> void:
	super._build_scene()
	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))
	image.fill_rect(Rect2i(16, 0, 16, 32), Color.WHITE)
	image.generate_mipmaps()
	_mask = ImageTexture.create_from_image(image)
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _blocker.get_instance(), Color.WHITE)


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if mode == "off":
		return
	_flags = CUTOUT
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)
	# Trace the cutout in reflection only. It cannot change the target's sun lighting.
	RenderingServer.call(&"openrc_rt_set_coverage_rays", 0 if mode == "ignore" else 8)
	_blocker.basis = Basis.IDENTITY
	if mode != "rear":
		var virtual_eye := Vector3(EYE.x, -EYE.y, EYE.z)
		_blocker.position = RED_CENTRE.lerp(virtual_eye, 0.15)
	(_blocker.mesh as BoxMesh).size = Vector3(0.45, 0.35, 0.02)
	var material := _blocker.material_override as StandardMaterial3D
	if mode in ["rear", "front", "unmark"]:
		material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		material.albedo_texture = null
		RenderingServer.call(&"instance_set_openrc_rt_caster_coverage", _blocker.get_instance(), 1.0, 8)
		return
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.albedo_texture = _mask
	material.uv1_scale = Vector3(0, 1, 1)
	material.uv1_offset.x = 0.25 if mode in ["open", "repeat"] else 0.75
	RenderingServer.call(&"instance_set_openrc_rt_caster_coverage", _blocker.get_instance(), 0.5, 8)
	if mode == "reverse":
		_mask.update(_inverted())


func _inverted() -> Image:
	var image := _mask.get_image()
	image.flip_x()
	image.generate_mipmaps()
	return image


func _checks() -> Dictionary:
	var checks := {}
	checks.separation = {"ok": _linear.results.front[1] - _linear.results.rear[1] > 0.02}
	for mode: String in _modes:
		var target := "rear" if mode in ["rear", "open", "ignore", "reverse"] else "front"
		var error := 0.0
		for i in 3:
			error = maxf(error, absf(_linear.results[mode][i] - _linear.results[target][i]))
			error = maxf(error, absf(_linear.results[mode][4 + i] - _linear.results.rear[4 + i]))
		checks[mode] = {"ok": error < 0.001, "reference": target, "max_error": error}
	return checks
