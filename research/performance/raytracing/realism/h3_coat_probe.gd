## H3. Compare a single hit coat to independent direct-light ratios.
extends "h3_response_probe.gd"

const COATED := RESPONSE | 536870912


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-H3 secondary clearcoat"
	_modes.assign(["lambert","metal","plastic","rough","tinted","mapped","blocked_metal","unlit","sky",
			"restore","withdraw","zero_layer","full_layer","half_layer","smooth_layer","mapped_layer",
			"blocked_layer","no_layer_flag","replace","sky_layer","base_after"])


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	var material := _red.material_override as StandardMaterial3D
	material.clearcoat_enabled = mode.ends_with("_layer") or mode in ["no_layer_flag","replace"]
	if not material.clearcoat_enabled:
		return
	material.clearcoat = 0.0 if mode == "zero_layer" else (0.5 if mode == "half_layer" else 1.0)
	material.clearcoat_roughness = 0.05 if mode == "smooth_layer" else 0.9
	var tint := Color.WHITE
	if mode == "mapped_layer":
		tint = Color("dc8053")
		var image := Image.create(8,8,false,Image.FORMAT_RGBA8)
		image.fill(tint)
		image.generate_mipmaps()
		material.albedo_texture = ImageTexture.create_from_image(image)
	_flags = COATED | 256
	if mode == "no_layer_flag":
		_flags = RESPONSE | 256
	if mode == "sky_layer":
		_sun.light_energy = 0.0
		_flags = COATED
	RenderingServer.call(&"openrc_rt_set_debug_flags",_flags)
	var base := _ratio(material,tint.srgb_to_linear())
	var view := (Vector3(EYE.x,-EYE.y,EYE.z) - RED_CENTRE).normalized()
	var sun := _sun.global_transform.basis.z.normalized()
	var h := (sun+view).normalized()
	var alpha := lerpf(0.001,0.1,material.clearcoat_roughness)
	var d := pow(alpha / (1.0+(alpha*alpha-1.0)*h.z*h.z),2.0)
	var v := 0.25/(pow(sun.dot(h),2.0)+0.0001)
	var f := material.clearcoat * lerpf(0.04,1.0,pow(1.0-sun.dot(h),5.0))
	for i in 3:
		base[i] = (1.0-f)*base[i] + f*d*v
	_expected[mode] = base


func _checks() -> Dictionary:
	var checks := super._checks()
	for mode in ["zero_layer","full_layer","half_layer","smooth_layer","mapped_layer"]:
		var measured := []
		var error := 0.0
		for i in 3:
			var scale: float = _linear.results.lambert[i] - _linear.results.unlit[i]
			var ratio: float = (_linear.results[mode][i] - _linear.results.unlit[i])/scale
			measured.append(ratio)
			error = maxf(error,absf(ratio-_expected[mode][i]))
		checks[mode] = {"ok": error < 0.035,"ratio": measured,"expected": _expected[mode]}
	checks.restore_layer = {"ok": _linear.results.full_layer == _linear.results.replace}
	checks.zero = {"ok": _linear.results.zero_layer == _linear.results.metal}
	# Disabling only the coat restores the coated target's Lambertian fallback.
	# The independent white window must still use the enabled H3 base response.
	checks.disable = {"ok": _linear.results.no_layer_flag.slice(0,4) == _linear.results.lambert.slice(0,4)
			and _linear.results.no_layer_flag.slice(4) == _linear.results.metal.slice(4)}
	checks.base = {"ok": _linear.results.base_after == _linear.results.metal}
	checks.blocked_layer = {"ok": absf(_red_linear("blocked_layer")-_red_linear("unlit")) < 0.001}
	checks.sky_layer = {"ok": _red_linear("sky_layer") > _red_linear("unlit")+0.01}
	checks.attenuation = {"ok": _red_linear("full_layer") < _red_linear("half_layer") and _red_linear("half_layer") < _red_linear("zero_layer")}
	return checks
