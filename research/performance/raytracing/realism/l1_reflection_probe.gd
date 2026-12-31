## VQ-RTL-L1. Use the V1e camera, reflective floor, targets and 17x17 regions.
## Requires H1/H2a and L1 in the startup-enabled Vulkan lane. --out=<directory>
## The compositor samples the resolved linear floor before tone mapping. The PNGs
## are matching settled views. These readbacks are for correctness, not timing.
extends "../r0b_hit_color_probe.gd"

const PACKED := 2 | 8 | 64 # Disable quad pooling, keep the H1 publication and H2a streams.
const LIT := PACKED | 128
const DIRECT := LIT | 256
const ARMS := ["off", "packed", "occluded", "lit", "direct", "sky", "zero_direct", "emitter", "coat", "masked", "half_shadow", "fixed_face"]
const TARGETS := ["red_reflection", "white_reflection"]


class LinearRegions extends CompositorEffect:
	# Copy only the two measured windows. The rest of the image stays on the device.
	const SOURCE := """#version 450
layout(local_size_x=1) in;
layout(set=0,binding=0,rgba16f) uniform readonly image2D color_image;
layout(set=0,binding=1,std430) writeonly buffer Output { vec4 mean[2]; };
layout(push_constant,std430) uniform Params { vec4 uv; } pc;
void main() {
	int target = int(gl_GlobalInvocationID.x);
	vec2 center = target == 0 ? pc.uv.xy : pc.uv.zw;
	ivec2 p = ivec2(round(center * vec2(imageSize(color_image))));
	vec3 sum = vec3(0.0);
	for (int y = -8; y <= 8; ++y) {
		for (int x = -8; x <= 8; ++x) {
			sum += imageLoad(color_image, p + ivec2(x, y)).rgb;
		}
	}
	mean[target] = vec4(sum / 289.0, 1.0);
}
"""
	var request := ""
	var coordinates := PackedByteArray()
	var results := {}
	var failure := ""
	var rd: RenderingDevice
	var shader: RID
	var pipeline: RID
	var output: RID

	func _init() -> void:
		effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
		access_resolved_color = true

	func _code() -> String:
		return SOURCE

	func _bytes() -> int:
		return 32

	func _dispatch(list: int) -> void:
		rd.compute_list_dispatch(list, 2, 1, 1)

	func _readback() -> bool:
		return true

	func prepare() -> void:
		rd = RenderingServer.get_rendering_device()
		var source := RDShaderSource.new()
		source.source_compute = _code()
		var spirv := rd.shader_compile_spirv_from_source(source)
		if spirv.compile_error_compute != "":
			failure = spirv.compile_error_compute
			return
		shader = rd.shader_create_from_spirv(spirv, "L1 pre-tonemap reflection windows")
		if shader.is_valid():
			pipeline = rd.compute_pipeline_create(shader)
		output = rd.storage_buffer_create(_bytes())
		if not pipeline.is_valid() or not output.is_valid():
			failure = "Could not allocate the reflection readback"

	func arm(mode: String, uv: PackedByteArray) -> void:
		request = mode
		coordinates = uv

	func _render_callback(_type: int, data: RenderData) -> void:
		if request.is_empty() or not failure.is_empty():
			return
		var mode := request
		request = ""
		var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
		if buffers == null or buffers.get_view_count() != 1 or buffers.get_internal_size() != Vector2i(1920, 1080):
			failure = "Expected one 1920x1080 internal render"
			return
		var color := buffers.get_color_layer(0)
		if rd.texture_get_format(color).format != RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT:
			failure = "Expected a resolved RGBA16F color image"
			return
		var image := RDUniform.new()
		image.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		image.binding = 0
		image.add_id(color)
		var result := RDUniform.new()
		result.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		result.binding = 1
		result.add_id(output)
		var bindings := UniformSetCacheRD.get_cache(shader, 0, [image, result])
		if not bindings.is_valid():
			failure = "Could not bind the linear color buffer"
			return
		var list := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list, pipeline)
		rd.compute_list_bind_uniform_set(list, bindings, 0)
		rd.compute_list_set_push_constant(list, coordinates, 16)
		_dispatch(list)
		rd.compute_list_end()
		if _readback() and rd.buffer_get_data_async(output, _receive.bind(mode)) != OK:
			failure = "Failed to queue the linear color readback"

	func _receive(bytes: PackedByteArray, mode: String) -> void:
		if bytes.size() != 32 or bytes.decode_float(12) != 1.0 or bytes.decode_float(28) != 1.0:
			failure = "Invalid pre-tonemap readback"
			return
		results[mode] = bytes.to_float32_array()

	func release() -> void:
		for rid: RID in [pipeline, shader, output]:
			if rid.is_valid():
				rd.free_rid(rid)


var _linear := LinearRegions.new()
var _blocker: MeshInstance3D
var _polished: StandardMaterial3D
var _flags := PACKED
var _last_generation := 0


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-L1 secondary shadow at a reflected hit"
	_sun_energy = 1.0
	_fixed_sample_frame = 0
	_max_roughness = 0.25
	_modes.clear()
	for arm: String in ARMS:
		_modes.append(arm)
		_modes.append("blocked_" + arm)
	_modes.append("repeat_lit")
	if not RenderingServer.has_method(&"openrc_rt_set_debug_flags"):
		_failed = "Missing the H1/H2a lane"


func _build_scene() -> void:
	super._build_scene()
	_camera.cull_mask = 1
	for child in _red.get_parent().get_children():
		if child is MeshInstance3D and child.mesh is PlaneMesh:
			_polished = child.material_override as StandardMaterial3D
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _red.get_instance(), RED_ALBEDO)
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _white.get_instance(), WHITE_ALBEDO)
	# Layer two is invisible to the primary camera. Engine casters remain in the TLAS.
	_blocker = _box(_red.get_parent(), Vector3.ZERO, Color.WHITE)
	_blocker.layers = 2
	(_blocker.mesh as BoxMesh).size = Vector3(0.85, 0.85, 0.06)
	_camera.compositor = Compositor.new()
	_camera.compositor.compositor_effects = [_linear]
	RenderingServer.call_on_render_thread(_linear.prepare)
	_begin_mode("off")


func _begin_mode(mode: String) -> void:
	_mode = mode
	var arm := mode.trim_prefix("blocked_").trim_prefix("repeat_")
	var basis := _sun.global_transform.basis
	var face := RED_CENTRE + Vector3.BACK * BOX_SIZE * 0.5
	var center := face + basis.z * 1.1
	if not mode.begins_with("blocked_"):
		center -= 3.0 * basis.x
	_blocker.global_transform = Transform3D(basis, center)
	_sun.light_energy = 0.0 if arm in ["sky", "zero_direct", "emitter"] else _sun_energy
	_sun.shadow_opacity = 0.5 if arm == "half_shadow" else 1.0
	_sun.light_cull_mask = 1 if arm == "masked" else 0xfffff
	_red.layers = 4 if arm == "masked" else 1
	# Keep the camera-facing colour constant while the hidden blocker moves.
	# The secondary query still shades the packed red albedo at the hit.
	if arm == "fixed_face" or mode == "repeat_lit":
		var material := _red.material_override as StandardMaterial3D
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if arm == "fixed_face" else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_camera.cull_mask = 1 | 4
	_polished.clearcoat_enabled = arm == "coat"
	_polished.clearcoat = 0.5
	var emits := arm == "emitter"
	RenderingServer.call(&"instance_set_openrc_rt_caster_emission", _red.get_instance(),
			Color.RED, 0.4 if emits else 0.0, emits)
	_flags = LIT
	if arm == "packed":
		_flags = PACKED
	elif arm in ["direct", "zero_direct", "masked", "half_shadow", "fixed_face"]:
		_flags = DIRECT
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)


func _send_frame() -> void:
	RenderingServer.call(&"openrc_rt_set_scene", RID(), _sun.global_transform.basis.z,
			0.004625, 4, PackedVector4Array(), _fixed_sample_frame)
	var arm := _mode.trim_prefix("blocked_")
	RenderingServer.call(&"openrc_rt_set_specular", 0 if arm == "off" else _samples,
			_range, _max_roughness, _strength, arm != "occluded")
	# Arm after the mode settles, leaving six frames for the asynchronous download.
	if _wait == 6:
		var uv := PackedFloat32Array()
		for center: Vector3 in [RED_CENTRE, WHITE_CENTRE]:
			var coord := _camera.unproject_position(_mirror_point(EYE, center)) / root.get_visible_rect().size
			uv.append_array(PackedFloat32Array([coord.x, coord.y]))
		RenderingServer.call_on_render_thread(_linear.arm.bind(_mode, uv.to_byte_array()))


func _capture(mode: String) -> void:
	super._capture(mode)
	if not _failed.is_empty():
		return
	RenderingServer.force_sync()
	if not _linear.results.has(mode):
		_failed = "%s missing linear readback. %s" % [mode, _linear.failure]
		return
	var sample: Dictionary = _report.captures.back()
	var values: PackedFloat32Array = _linear.results[mode]
	for i in TARGETS.size():
		var rgb := Vector3(values[4 * i], values[4 * i + 1], values[4 * i + 2])
		if not rgb.is_finite() or sample.regions[TARGETS[i]].get("pixels", 0) != 289:
			_failed = "Invalid reflection window in %s" % mode
			return
		sample.regions[TARGETS[i]].before_tonemap = [rgb.x, rgb.y, rgb.z]
	var status: Dictionary = sample.status
	var generation := int(status.get("material_probe_generation", 0))
	var edges: Array = status.get("material_probe_edges", [])
	var tlas: RID = status.get("material_probe_tlas", RID())
	var table: RID = status.get("material_probe_table", RID())
	if not tlas.is_valid() or not table.is_valid() or edges.size() != 3 \
			or int(status.get("material_probe_count", 0)) != 3 or generation <= _last_generation \
			or generation != int(status.get("material_probe_attempt", -1)) or int(status.get("debug_flags", 0)) != _flags:
		_failed = "Missing current TLAS, material or edges in " + mode
		return
	for rid: RID in edges:
		if not rid.is_valid():
			_failed = "Invalid edge handle in " + mode
			return
	_last_generation = generation
	if _flags & 128 and (status.get("surface_table_reason") != "lit_ready" \
			or status.get("surface_table_count") != 3 or status.get("lit_instances") != 3):
		_failed = "Missing fragment lookup in " + mode


func _red_linear(mode: String) -> float:
	return float(_linear.results[mode][0])


func _checks() -> Dictionary:
	var checks := {}
	for arm: String in ARMS:
		var blocked := "blocked_" + arm
		checks[arm + "_white_stable"] = _stable_rgb(arm, blocked, "white_reflection")
		checks[arm + "_floor_stable"] = _stable_rgb(arm, blocked, "floor_between")
		if arm in ["off", "packed", "occluded", "sky", "zero_direct", "emitter"]:
			checks[arm + "_red_stable"] = _stable_rgb(arm, blocked, "red_reflection")
	for arm: String in ["lit", "direct", "coat"]:
		var lit := _red_linear(arm)
		var shaded := _red_linear("blocked_" + arm)
		checks[arm + "_shadows_red"] = {"ok": lit - shaded > 0.1 * lit and shaded >= 0.0,
				"lit": lit, "shaded": shaded}
	var direct := _red_linear("direct") - _red_linear("occluded")
	var hidden := _red_linear("blocked_direct") - _red_linear("blocked_occluded")
	var full_delta := _red_linear("lit") - _red_linear("blocked_lit")
	checks.direct_extinguished = {"ok": direct > 0.002 and absf(hidden) <= 0.01 * direct,
			"direct": direct, "blocked": hidden}
	checks.fixed_source = _stable_rgb("fixed_face", "blocked_fixed_face", "red_face")
	var fixed := _red_linear("fixed_face") - _red_linear("occluded")
	var blocked_fixed := _red_linear("blocked_fixed_face") - _red_linear("blocked_occluded")
	checks.fixed_source_shadow = {"ok": _rgb("fixed_face", "red_face").x > 0.1
			and absf(fixed - direct) <= 0.01 * direct and absf(blocked_fixed) <= 0.01 * direct,
			"direct": fixed, "blocked": blocked_fixed}
	checks.single_direct_term = {"ok": absf(full_delta - direct) <= 0.01 * direct,
			"full_delta": full_delta, "direct": direct}
	# Calibrate the receiver with known emitted radiance. Godot scales the directional
	# light by pi, cancelling the Lambertian denominator on the box front.
	var gain := (_red_linear("emitter") - _red_linear("sky")) / 0.4
	var expected := gain * RED_ALBEDO.srgb_to_linear().r * _sun_energy * _sun.global_transform.basis.z.z
	checks.lambert_scale = {"ok": expected > 0.0 and absf(direct - expected) < 0.01 * expected,
			"expected": expected, "measured": direct}
	checks.masked = {"ok": _red_linear("masked") < 0.001 and _red_linear("blocked_masked") < 0.001}
	var half_delta := _red_linear("half_shadow") - _red_linear("blocked_half_shadow")
	checks.shadow_opacity = {"ok": absf(half_delta - 0.5 * direct) < 0.01 * direct, "difference": half_delta}
	checks.zero_sun = {"ok": _red_linear("zero_direct") < 0.001 and _red_linear("sky") > 0.002}
	checks.emission = {"ok": _red_linear("emitter") > _red_linear("sky") + 0.002}
	checks.primary_shadow = {"ok": _rgb("lit", "red_face").x > _rgb("blocked_lit", "red_face").x + 0.01}
	checks.red_tint = {"ok": _red_linear("lit") > 2.0 * float(_linear.results.lit[1])}
	checks.white_lit = {"ok": float(_linear.results.direct[4]) > 0.002}
	checks.repeat = {"ok": _linear.results.lit == _linear.results.repeat_lit}
	return checks


func _finish() -> bool:
	if _camera != null:
		_camera.compositor = null
		RenderingServer.call_on_render_thread(_linear.release)
		RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
		RenderingServer.force_sync()
	return super._finish()
