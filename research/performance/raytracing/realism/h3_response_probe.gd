## Compare secondary GGX energy with a Lambertian calibration on the same mirror.
extends "l1_reflection_probe.gd"

const RESPONSE := LIT | 4096 | 8192 | 2097152
var _expected := {}


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-H3 scalar response"
	_modes.assign(["lambert", "metal", "rough", "plastic", "tinted", "mapped", "blocked_metal", "sky", "unlit", "restore", "withdraw"])


func _build_scene() -> void:
	super._build_scene()
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _red.get_instance(), Color.WHITE)


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if mode == "off":
		return
	var material := _red.material_override as StandardMaterial3D
	material.albedo_color = Color.WHITE
	material.metallic = 0.0 if mode == "plastic" else 1.0
	material.roughness = 0.9 if mode == "rough" else 0.5
	material.metallic_specular = 0.5
	material.albedo_texture = null
	var tint := Color.WHITE
	if mode in ["tinted", "mapped"]:
		tint = Color("dc8053")
		if mode == "tinted":
			material.albedo_color = tint
		else:
			var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
			image.fill(tint)
			image.generate_mipmaps()
			material.albedo_texture = ImageTexture.create_from_image(image)
	_flags = RESPONSE | 256
	if mode in ["lambert", "withdraw"]:
		_flags = DIRECT
	if mode == "sky":
		_flags = RESPONSE
	if mode == "unlit":
		_sun.light_energy = 0.0
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)
	_expected[mode] = _ratio(material, tint.srgb_to_linear())


func _ratio(material: StandardMaterial3D, tint: Color) -> Array:
	# Independent BRDF evaluation at the centre ray with the Smith lambda form.
	var view := (Vector3(EYE.x, -EYE.y, EYE.z) - RED_CENTRE).normalized()
	var sun := _sun.global_transform.basis.z.normalized()
	var half_dir := (view + sun).normalized()
	var alpha := pow(material.roughness, 2.0)
	var lambda_v := sqrt(1.0 + alpha * alpha * (1.0 / (view.z * view.z) - 1.0))
	var lambda_l := sqrt(1.0 + alpha * alpha * (1.0 / (sun.z * sun.z) - 1.0))
	var g := 2.0 / (lambda_v + lambda_l)
	var d := pow(alpha / (1.0 + (alpha * alpha - 1.0) * half_dir.z * half_dir.z), 2.0)
	var result := []
	for i in 3:
		var base := lerpf(0.04, tint[i], material.metallic)
		var f := lerpf(base, 1.0, pow(1.0 - view.dot(half_dir), 5.0))
		result.append(tint[i] * (1.0 - material.metallic) + f * d * g / (4.0 * sun.z * view.z))
	return result


func _checks() -> Dictionary:
	var checks := {}
	for mode in ["metal", "rough", "plastic", "mapped", "tinted"]:
		var error := 0.0
		var measured := []
		for i in 3:
			var scale: float = _linear.results.lambert[i] - _linear.results.unlit[i]
			if scale < 0.0001:
				return {"calibration": {"ok": false}}
			var ratio: float = (_linear.results[mode][i] - _linear.results.unlit[i]) / scale
			measured.append(ratio)
			error = maxf(error, absf(ratio - _expected[mode][i]))
		checks[mode] = {ok = error < 0.035, measured = measured, expected = _expected[mode], error = error}
	checks.blocked = {ok = absf(_red_linear("blocked_metal") - _red_linear("unlit")) < 0.001}
	checks.sky = {ok = _red_linear("sky") > _red_linear("unlit") + 0.01}
	checks.restore = {ok = _linear.results.metal == _linear.results.restore}
	checks.withdraw = {ok = _linear.results.lambert == _linear.results.withdraw}
	return checks
