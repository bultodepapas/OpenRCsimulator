## VQ-RTL-L4. Water layer, displacement, slope, planar handback and hidden objects.
extends "l1_reflection_probe.gd"

const WATER := LIT | 32768
var _surface: MeshInstance3D
var _water := ShaderMaterial.new()


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-L4 water receiver"
	_modes.assign(["off", "ordinary", "water", "hidden", "blocked_water", "raised", "tilted",
			"short", "planar_off", "planar", "other_layer", "restore", "disabled"])


func _build_scene() -> void:
	super._build_scene()
	for child in _red.get_parent().get_children():
		if child is MeshInstance3D and child.mesh is PlaneMesh:
			_surface = child
	_water.shader = Shader.new()
	_water.shader.code = """shader_type spatial;
	render_mode blend_mix, depth_draw_always;
	uniform float rise;
	uniform float slope;
	uniform bool planar;
	void vertex() {
		VERTEX.y += rise;
	}
	void fragment() {
		ALBEDO = vec3(0.2);
		METALLIC = 1.0;
		ROUGHNESS = 0.28;
		NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, slope));
		ALPHA = 1.0;
		if (planar) {
			RADIANCE = vec4(0.0, 0.5, 0.0, 1.0);
		}
	}"""
	_surface.material_override = _water
	_blocker.layers = 8
	_report.scene.floor = {metallic = 1, roughness = 0.28, albedo_linear = 0.2, layer = 2}
	_begin_mode("off")


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if _surface == null:
		return
	_camera.cull_mask = 1 | 2
	_red.layers = 4 if mode == "hidden" else 1
	_surface.layers = 1 if mode == "other_layer" else 2
	_water.set_shader_parameter("rise", 0.45 if mode == "raised" else 0.0)
	_water.set_shader_parameter("slope", 0.25 if mode == "tilted" else 0.0)
	_water.set_shader_parameter("planar", mode in ["planar_off", "planar"])
	_range = 0.4 if mode == "short" else 3.0
	_flags = LIT if mode in ["ordinary", "planar_off", "disabled"] else WATER
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)


func _checks() -> Dictionary:
	var checks := {}
	var hit: PackedFloat32Array = _linear.results.water
	var sky: PackedFloat32Array = _linear.results.off
	checks.tint = {"ok": hit[0] > hit[1] * 2.0 and hit[1] < sky[1] * 0.8}
	checks.blocker = {"ok": _red_linear("blocked_water") < hit[0] * 0.9}
	for mode in ["ordinary", "other_layer", "disabled", "short"]:
		checks[mode] = {"ok": _linear.results[mode] == sky}
	for mode in ["hidden", "restore"]:
		checks[mode] = {"ok": _linear.results[mode] == hit}
	for mode in ["raised", "tilted"]:
		checks[mode] = {"ok": _linear.results[mode][1] > hit[1] * 1.5}
	var planar: PackedFloat32Array = _linear.results.planar
	checks.planar = {"ok": planar == _linear.results.planar_off and planar[1] > planar[0] * 2.0}
	return checks
