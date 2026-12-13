## M3b. The water shader supplies red screen radiance. Green is the reflected
## environment, blue is local air scatter. Check before tone mapping.
extends "l4_water_probe.gd"

const SPLIT := WATER | 524288


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-M3b interface"
	_modes.assign(["control", "0", "60", "80", "fog", "layer", "repeat_60", "return"])


func _build_scene() -> void:
	super._build_scene()
	_water.shader.code = """shader_type spatial;
	render_mode blend_mix, depth_draw_always;
	uniform float angle;
	uniform float opacity;
	void fragment() {
		ALBEDO = vec3(0.0);
		ROUGHNESS = 0.22;
		SPECULAR = 0.357;
		ALPHA = 1.0;
		vec3 axis = normalize(cross(VIEW, vec3(0.0, 1.0, 0.0)));
		NORMAL = cos(angle) * VIEW + sin(angle) * axis;
		RADIANCE = vec4(0.0, 1.0, 0.0, 1.0);
		IRRADIANCE = vec4(0.25, 0.0, 0.0, 0.0);
		FOG = vec4(0.0, 0.0, 0.5, opacity);
	}
	void light() { DIFFUSE_LIGHT = vec3(0.0); SPECULAR_LIGHT = vec3(0.0); }
	"""
	_report.scene.floor = {roughness = 0.22, specular = 0.357, layer = 2}
	_begin_mode("control")


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if _surface == null:
		return
	_surface.layers = 1 if mode == "layer" else 2
	var angle := float(mode) if mode.is_valid_float() else 60.0
	_water.set_shader_parameter("angle", deg_to_rad(angle))
	_water.set_shader_parameter("opacity", 0.5 if mode == "fog" else 0.0)
	_flags = WATER if mode in ["control", "return"] else SPLIT
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)


func _checks() -> Dictionary:
	var checks := {}
	# Independent scalar reference from preflight.dielectric.
	var expected := {"0": 0.02037, "60": 0.05969, "80": 0.34792}
	for mode in expected:
		var values: PackedFloat32Array = _linear.results[mode]
		for i in [0, 4]:
			checks[mode + "_" + str(i)] = {"ok": absf(values[i] - 0.25) < 0.001 and absf(values[i + 1] - expected[mode]) < 0.002 and values[i + 2] < 0.001}
	var fog: PackedFloat32Array = _linear.results.fog
	checks.fog = {"ok": absf(fog[0] - 0.25) < 0.001 and absf(fog[1] - 0.5 * expected["60"]) < 0.001 and absf(fog[2] - 0.25) < 0.001}
	checks.layer = {"ok": _red_linear("layer") < 0.001}
	checks.control = {"ok": _red_linear("control") < 0.001 and _linear.results.control == _linear.results["return"]}
	checks.repeat = {"ok": _linear.results["60"] == _linear.results.repeat_60}
	return checks
