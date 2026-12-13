## VQ-RTL-L6a. Keep the sky integral, compare sky, near and partial hits.
extends "a4_sky_probe.gd"

const STRATA := SPATIAL | 4194304


func _run() -> void:
	await process_frame
	if not RenderingServer.has_method(&"openrc_rt_set_debug_flags") or not bool(RenderingServer.call(&"openrc_rt_is_available")):
		_report.errors.append("Requires the L6a Vulkan lane")
		_finish()
		return
	_report.step = "VQ-RTL-L6a diffuse strata"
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
	await _capture("card", HEIGHT, 1.5, SPATIAL)
	await _capture("near", HEIGHT, 1.5, STRATA)
	await _capture("partial_full", 0.85, 1.5, SPATIAL)
	await _capture("partial_split", 0.85, 1.5, STRATA)
	var shader := Shader.new()
	shader.code = """shader_type sky;
	void sky() {
		COLOR = EYEDIR.y > 0.0 ? vec3(0.0, 0.0, 0.375) : vec3(0.0, 0.375, 0.0);
	}"""
	sky.shader = shader
	receiver.rotation.x = PI / 2.0
	_camera.look_at_from_position(Vector3(0, 0, EYE_Y), Vector3.ZERO, Vector3.UP)
	for frame in 32:
		await RenderingServer.frame_post_draw
	await _capture("full", FAR_HEIGHT, 1.5, SPATIAL)
	await _capture("strata", FAR_HEIGHT, 1.5, STRATA)
	await _capture("more", FAR_HEIGHT, 1.5, STRATA, 16)
	await _capture("repeat", FAR_HEIGHT, 1.5, STRATA)
	await _capture("restore", FAR_HEIGHT, 1.5, SPATIAL)
	await _capture("one", FAR_HEIGHT, 1.5, SPATIAL, 1)
	await _capture("single", FAR_HEIGHT, 1.5, STRATA, 1)
	receiver.rotation_degrees.z = 15.0
	root.msaa_3d = Viewport.MSAA_8X
	await _capture("eight", FAR_HEIGHT, 1.5, SPATIAL)
	await _capture("eight_restore", FAR_HEIGHT, 1.5, STRATA)
	root.msaa_3d = Viewport.MSAA_DISABLED
	await _capture("no_msaa", FAR_HEIGHT, 1.5, SPATIAL)
	await _capture("fallback", FAR_HEIGHT, 1.5, STRATA)
	if _report.errors.is_empty():
		_evaluate_strata()
	_finish()


func _evaluate_strata() -> void:
	var scale := _rgb("uniform").x
	if not is_finite(scale) or scale < 0.01:
		_report.errors.append("Invalid uniform reference")
		return
	for offset in [0, 4]:
		var side := "left" if offset == 0 else "right"
		_compare(side + "_near", _rgb("near", offset), _rgb("card", offset), scale)
		var partial := _rgb("partial_split", offset)
		var diff := (partial - _rgb("partial_full", offset)).abs() / scale
		_report.checks[side + "_partial"] = {"ok": partial.is_finite() and diff[diff.max_axis_index()] < 0.05,
				"max_error": diff[diff.max_axis_index()]}
		for label: String in ["full", "strata", "more"]:
			var rgb := _rgb(label, offset) / scale
			var error := (rgb - Vector3(0, 0.5, 0.5)).abs()
			_report.checks[side + "_" + label] = {"ok": rgb.is_finite() and error[error.max_axis_index()] < 0.045,
					"max_error": error[error.max_axis_index()]}
	for pair in [["full", "restore"], ["strata", "repeat"], ["one", "single"], ["eight", "eight_restore"], ["no_msaa", "fallback"]]:
		_report.checks[pair[1]] = {"ok": _linear.results[pair[0]] == _linear.results[pair[1]]}
	_report.checks.active = {"ok": _linear.results.full != _linear.results.strata}
