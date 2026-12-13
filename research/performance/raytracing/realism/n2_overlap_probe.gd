## N2. Count eligible clustered point lights, then compare sampled and exhaustive radiance.
extends "l2_diffuse_probe.gd"

const PROFILE := 33554432
const BUDGETS := [67108864, 134217728, 268435456]
const EXAMINE := [0, 1, 2, 4, 8, 16]
var _lamps: Array[OmniLight3D] = []


class WindowMoments extends LitReflectionFixture.LinearRegions:
	const MOMENTS := """#version 450
layout(local_size_x=256) in;
layout(set=0,binding=0,rgba16f) uniform readonly image2D color_image;
layout(set=0,binding=1,std430) writeonly buffer Output { vec4 mean[2]; };
layout(push_constant,std430) uniform Params { vec4 uv; } pc;
shared vec3 values[256];
void main() {
	uint i = gl_LocalInvocationID.x;
	uint target = gl_WorkGroupID.x;
	vec3 sum = vec3(0);
	for (uint k=i; k<36864u; k+=256u) {
		ivec2 pixel = ivec2(pc.uv.xy) + ivec2(k%192u,k/192u);
		vec3 rgb = imageLoad(color_image,pixel).rgb;
		sum += target == 0u ? rgb : rgb*rgb;
	}
	values[i]=sum;
	barrier();
	for (uint stride=128u; stride>0u; stride>>=1u) {
		if (i<stride) { values[i]+=values[i+stride]; }
		barrier();
	}
	if (i==0u) { mean[target]=vec4(values[0]/36864.0,1); }
}
"""

	func prepare() -> void:
		rd = RenderingServer.get_rendering_device()
		var source := RDShaderSource.new()
		source.source_compute = MOMENTS
		var spirv := rd.shader_compile_spirv_from_source(source)
		if not spirv.compile_error_compute.is_empty():
			failure = spirv.compile_error_compute
			return
		shader = rd.shader_create_from_spirv(spirv, "N2 linear moments")
		pipeline = rd.compute_pipeline_create(shader)
		output = rd.storage_buffer_create(32)
		if not pipeline.is_valid() or not output.is_valid():
			failure = "Missing moment pipeline"


func _run() -> void:
	await process_frame
	_report.step = "VQ-RTL-N2 cluster selection"
	if not RenderingServer.has_method(&"openrc_rt_set_light_sources"):
		_report.errors.append("Missing N1 and N2")
		_finish()
		return
	_linear = WindowMoments.new()
	_build_scene()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.background_mode = Environment.BG_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_camera.size = 7.2
	for child in root.get_children():
		if child is WorldEnvironment:
			child.environment = env
		if child is MeshInstance3D and child.mesh is PlaneMesh:
			var card := ShaderMaterial.new()
			card.shader = Shader.new()
			card.shader.code = """shader_type spatial;
				void fragment() { ALBEDO = vec3(1.0); ROUGHNESS = 1.0; SPECULAR = 0.0; }
				void light() { DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION / PI; }"""
			child.material_override = card
	_left.position = Vector3(1, 1.25, 0)
	(_left.mesh as BoxMesh).size = Vector3(0.85, 0.03, 1.5)
	_right.position = Vector3(10, 3, 0)
	for i in 17:
		var lamp := OmniLight3D.new()
		lamp.light_cull_mask = 1 if i == 0 else 0x80001
		lamp.light_energy = 0.15 + 0.03 * (i % 5)
		lamp.light_color = Color.RED
		if i == 0:
			lamp.light_color = Color.GREEN
		elif i == 1:
			lamp.light_energy = 6
		elif i == 2:
			lamp.light_color = Color.BLUE
			lamp.light_energy = 0.04
		root.add_child(lamp)
		_lamps.append(lamp)
	for spread in [false, true]:
		for count: int in EXAMINE:
			_place(count, spread)
			var key := ("spread_" if spread else "overlap_") + str(count)
			await _measure(key, PROFILE)
	if _report.errors.is_empty():
		for count: int in EXAMINE:
			var profile := _rgb("overlap_" + str(count)) * 32.0
			_report.checks["cluster_" + str(count)] = {"ok": profile.is_equal_approx(Vector3(count, count, 1))}
		_report.checks.spread = {"ok": _rgb("spread_16").x < _rgb("overlap_16").x}
	if "--profile-only" not in OS.get_cmdline_user_args():
		_place(1, false)
		await _measure("occluded", 0)
		_left.position.x += 10.0
		await _measure("unblocked", 0)
		_left.position.x -= 10.0
		if _report.errors.is_empty():
			_report.checks.blocker = {"ok": _rgb("occluded").x < 0.001 and _rgb("unblocked").x > 0.1}
		for count in [7, 8, 13, 16]:
			_place(count, false)
			var key := str(count) + "_"
			await _measure(key + "full", 0)
			for k in 3:
				await _measure(key + "budget" + str(k), PROFILE | BUDGETS[k])
				await _measure(key + "sample" + str(k), BUDGETS[k])
			await _measure(key + "restore", 0)
			if _report.errors.is_empty():
				_verify_budget(key, count)
	RenderingServer.call(&"openrc_rt_set_light_sources", PackedInt64Array(), PackedFloat32Array(), 1)
	_finish()


func _place(count: int, spread: bool) -> void:
	var ids := PackedInt64Array()
	var radii := PackedFloat32Array()
	var counts := PackedInt32Array()
	for i in _lamps.size():
		var lamp := _lamps[i]
		lamp.visible = i <= count
		if not lamp.visible:
			continue
		# Pairs intentionally occupy the same position. The brightest point is hidden.
		lamp.position = Vector3(2 if i == 1 else -2, 2.5, (floori(i / 2.0) % 4) * 0.3)
		lamp.omni_range = 9.0
		if spread and i > 0:
			lamp.position = Vector3(3.8 if i % 2 == 0 else -3.8, 1.5, (i % 4) - 1.5)
			lamp.omni_range = 2.25
		ids.append(lamp.get_base().get_id())
		radii.append(0.0)
		counts.append(1)
	RenderingServer.call(&"openrc_rt_set_light_sources", ids, radii, 1, radii, counts)


func _measure(label: String, flags: int) -> void:
	if not _report.errors.is_empty():
		return
	RenderingServer.call(&"openrc_rt_set_debug_flags", flags)
	for frame in 10:
		await RenderingServer.frame_post_draw
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	if status.get("debug_flags") != flags or status.get("tlas_instances") != 2:
		_report.errors.append("Unexpected scene in " + label)
		return
	RenderingServer.call_on_render_thread(_linear.arm.bind(label, PackedFloat32Array([864, 444, 0, 0]).to_byte_array()))
	for frame in 24:
		await RenderingServer.frame_post_draw
		RenderingServer.force_sync()
		if _linear.results.has(label) or not _linear.failure.is_empty():
			break
	if not _linear.results.has(label):
		_report.errors.append(label + " missing readback " + _linear.failure)
		return
	var mean := _rgb(label)
	var variance := (_rgb(label, 4) - mean * mean).max(Vector3.ZERO)
	_report.captures[label] = {"mean": [mean.x, mean.y, mean.z], "variance": [variance.x, variance.y, variance.z],
			"matched": status.lights_matched, "flags": flags}


func _verify_budget(key: String, count: int) -> void:
	var full := _rgb(key + "full")
	_report.checks[key + "reference"] = {"ok": full.is_finite() and full.z > 0.00001 and full.x > full.y
			and full.y > full.z and full == _rgb(key + "restore")}
	for k in 3:
		var counts := _rgb(key + "budget" + str(k)) * 32.0
		var mean := _rgb(key + "sample" + str(k))
		var delta := (mean - full).abs() / full.max(Vector3.ONE * 0.00001)
		_report.checks[key + str(k)] = {"ok": counts.is_equal_approx(Vector3(count, 1 << k, 1))
				and mean.is_finite() and delta.y < 0.001 and delta.x < 0.04 and delta.z < 0.08,
				"relative_error": [delta.x, delta.y, delta.z]}
