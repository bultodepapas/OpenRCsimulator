## VQ-RTL-A4. A vertical card sees half green ground and half blue sky.
## The camera moves around the stationary receiver. The environment stays fixed.
extends "l2_diffuse_probe.gd"

const SPATIAL := (DIFFUSE & ~2) | 1024
const SHADED := SPATIAL | 2048


func _run() -> void:
	await process_frame
	if not RenderingServer.has_method(&"openrc_rt_set_debug_flags") or not bool(RenderingServer.call(&"openrc_rt_is_available")):
		_report.errors.append("Requires the A4 Vulkan lane")
		_finish()
		return
	_report.step = "VQ-RTL-A4 directional sky and spatial resolve"
	_build_scene()
	var receiver: MeshInstance3D
	var sky: ShaderMaterial
	for child in root.get_children():
		if child is MeshInstance3D and child.mesh is PlaneMesh:
			receiver = child
		if child is WorldEnvironment:
			sky = child.environment.sky.sky_material
	for frame in 16:
		await RenderingServer.frame_post_draw
	await _capture("uniform", FAR_HEIGHT, 1.5, SPATIAL)
	var shader := Shader.new()
	shader.code = """shader_type sky;
	void sky() {
		COLOR = EYEDIR.y > 0.0 ? vec3(0.0, 0.0, 0.375) : vec3(0.0, 0.375, 0.0);
	}"""
	sky.shader = shader
	for frame in 32:
		await RenderingServer.frame_post_draw
	await _capture("up", FAR_HEIGHT, 1.5, SPATIAL)
	receiver.rotation.x = PI
	_camera.look_at_from_position(Vector3(0, -EYE_Y, 0), Vector3.ZERO, Vector3.BACK)
	await _capture("down", FAR_HEIGHT, 1.5, SPATIAL)
	receiver.rotation.x = PI / 2.0
	_camera.look_at_from_position(Vector3(0, 0, EYE_Y), Vector3.ZERO, Vector3.UP)
	await _capture("raw", FAR_HEIGHT, 1.5, DIFFUSE & ~2)
	await _capture("filtered", FAR_HEIGHT, 1.5, SPATIAL)
	await _capture("disabled", FAR_HEIGHT, 1.5, SPATIAL | 2)
	await _capture("sixteen", FAR_HEIGHT, 1.5, SPATIAL, 16)
	_camera.look_at_from_position(Vector3(0, 2, EYE_Y), Vector3.ZERO, Vector3.UP)
	await _capture("rotated", FAR_HEIGHT, 1.5, SHADED, 16)
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """shader_type spatial;
	void fragment() {
		ALBEDO = vec3(0.380056);
		SPECULAR = 0.0;
		ROUGHNESS = 1.0;
		NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 0.6, 0.8));
	}"""
	receiver.material_override = material
	await _capture("smooth_off", FAR_HEIGHT, 1.5, SPATIAL, 16)
	await _capture("smooth_on", FAR_HEIGHT, 1.5, SHADED, 16)
	if _report.errors.is_empty():
		_evaluate_sky()
	_finish()


func _evaluate_sky() -> void:
	var scale := _rgb("uniform").x
	if not is_finite(scale) or scale < 0.01:
		_report.errors.append("Invalid uniform reference")
		return
	for offset in [0, 4]:
		var side := "left" if offset == 0 else "right"
		_compare(side + "_sky", _rgb("up", offset), Vector3(0, 0, scale), scale)
		_compare(side + "_ground", _rgb("down", offset), Vector3(0, scale, 0), scale)
		_compare(side + "_withdraw", _rgb("disabled", offset), _rgb("raw", offset), scale)
		for label: String in ["raw", "filtered", "sixteen", "rotated", "smooth_off"]:
			var rgb := _rgb(label, offset) / scale
			var error := (rgb - Vector3(0.0, 0.5, 0.5)).abs()
			var tolerance := 0.04 if label in ["raw", "filtered"] else 0.02
			_report.checks[side + "_" + label] = {"ok": rgb.is_finite() and error[error.max_axis_index()] <= tolerance,
					"error": error[error.max_axis_index()], "tolerance": tolerance}
		var shaded := _rgb("smooth_on", offset) / scale
		_report.checks[side + "_shading"] = {"ok": shaded.is_finite() and shaded.z > 0.65 and shaded.y < 0.25
				and absf(shaded.z + shaded.y - 0.9) < 0.025}
