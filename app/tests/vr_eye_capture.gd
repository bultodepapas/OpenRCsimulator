## X-PERC-9.2. Probe only. Sample the same rendered frame from both layers
## before XR distortion. The resolved Mobile color target lacks CAN_COPY_FROM.
extends CompositorEffect

const SOURCE := """
#version 450
layout(local_size_x=8, local_size_y=8) in;
#ifdef MONO
layout(set=0,binding=0) uniform sampler2D eyes;
#else
layout(set=0,binding=0) uniform sampler2DArray eyes;
#endif
layout(set=0,binding=1,std430) writeonly buffer OutputPixels { uint pixels[]; };
void main() {
	ivec3 p = ivec3(gl_GlobalInvocationID);
	#ifdef MONO
	ivec3 size = ivec3(textureSize(eyes, 0), 1);
#else
	ivec3 size = textureSize(eyes, 0);
#endif
	if (any(greaterThanEqual(p, size))) return;
#ifdef MONO
	vec3 c = max(texelFetch(eyes, p.xy, 0).rgb, vec3(0.0));
#else
	vec3 c = max(texelFetch(eyes, p, 0).rgb, vec3(0.0));
#endif
	// Bounded preview of scene-linear values, independent of display tone mapping.
	c = sqrt(c / (c + vec3(1.0)));
	pixels[(p.z * size.y + p.y) * size.x + p.x] = packUnorm4x8(vec4(c, 1.0));
}
"""

var _views := 2
var _expected_samples := 0
var _crop := Rect2i()
var _right_crop := Rect2i()
var _sent := false
var _tag := "vr"
var _done := false
var _ok := false
var _resources: Array[RID] = []


func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true


static func capture(camera: Camera3D, tag := "vr", crop := Rect2i(), mono := false, right_crop := Rect2i()) -> bool:
	if camera.compositor != null or not tag.is_valid_filename():
		return false
	var probe := preload("vr_eye_capture.gd").new()
	probe._tag = tag
	if OS.get_environment("OPENRC_VR_VISIBILITY") == "silhouette":
		probe._expected_samples = 1 << camera.get_viewport().msaa_3d
	probe._views = 1 if mono else 2
	probe._crop = crop
	probe._right_crop = right_crop
	var compositor := Compositor.new()
	compositor.compositor_effects = [probe]
	camera.compositor = compositor
	for i in 24:
		await RenderingServer.frame_post_draw
		if probe._done:
			break
	camera.compositor = null
	RenderingServer.call_on_render_thread(probe._release)
	return probe._ok


func _render_callback(_type: int, data: RenderData) -> void:
	if _sent:
		return
	_sent = true
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if buffers == null or buffers.get_view_count() != _views:
		return
	var rd := RenderingServer.get_rendering_device()
	# Inspect the multisampled target before reading the resolved preview.
	if _expected_samples > 0:
		var target := buffers.get_color_texture(buffers.get_msaa_3d() != RenderingServer.VIEWPORT_MSAA_DISABLED)
		if not target.is_valid() or (1 << rd.texture_get_format(target).samples) != _expected_samples:
			push_error("VR_PROBE colour target sample count differs from the viewport")
			return
	var color := buffers.get_color_layer(0) if _views == 1 else buffers.get_color_texture()
	var format := rd.texture_get_format(color)
	var size := Vector2i(format.width, format.height)
	if format.array_layers != _views or size.x * size.y > 4096 * 4096:
		return
	var source := RDShaderSource.new()
	source.source_compute = SOURCE.replace("#version 450", "#version 450\n#define MONO") if _views == 1 else SOURCE
	var code := rd.shader_compile_spirv_from_source(source)
	if not code.compile_error_compute.is_empty():
		push_error(code.compile_error_compute)
		return
	var shader := rd.shader_create_from_spirv(code, "OpenRC stereo probe")
	var pipeline := rd.compute_pipeline_create(shader)
	var sampler := rd.sampler_create(RDSamplerState.new())
	var output := rd.storage_buffer_create(size.x * size.y * 4 * _views)
	var eyes := RDUniform.new()
	eyes.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	eyes.binding = 0
	eyes.add_id(sampler)
	eyes.add_id(color)
	var pixels := RDUniform.new()
	pixels.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	pixels.binding = 1
	pixels.add_id(output)
	var bindings := rd.uniform_set_create([eyes, pixels], shader, 0)
	_resources = [bindings, pipeline, shader, sampler, output]
	if not bindings.is_valid() or not pipeline.is_valid():
		return
	var list := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(list, pipeline)
	rd.compute_list_bind_uniform_set(list, bindings, 0)
	rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), _views)
	rd.compute_list_end()
	if rd.buffer_get_data_async(output, _receive.bind(size)) != OK:
		push_error("Could not request stereo readback")


func _receive(bytes: PackedByteArray, size: Vector2i) -> void:
	_save.call_deferred(bytes, size)


func _save(bytes: PackedByteArray, size: Vector2i) -> void:
	_done = true
	var stride := size.x * size.y * 4
	if bytes.size() != stride * _views or (_views == 2 and bytes.slice(0, stride) == bytes.slice(stride)):
		return
	for view in _views:
		var region := _right_crop if view == 1 and _right_crop.has_area() else _crop
		if region.has_area() and not Rect2i(Vector2i.ZERO, size).encloses(region):
			return
		var image := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8,
			bytes.slice(view * stride, (view + 1) * stride))
		var path := "user://%s-%d-%d.png" % [_tag, OS.get_process_id(), view]
		var low := 1.0
		var high := 0.0
		for y in range(0, size.y, 16):
			for x in range(0, size.x, 16):
				var value := image.get_pixel(x, y).get_luminance()
				low = minf(low, value)
				high = maxf(high, value)
		if region.has_area():
			image = image.get_region(region)
		if high - low < 0.02 or image.save_png(path) != OK:
			return
		print("VR_PROBE ", "" if _tag == "vr" else _tag + "_", "eye=", view, " size=", size,
			" file=", ProjectSettings.globalize_path(path))
	if _expected_samples > 0:
		print("VR_PROBE target tag=", _tag, " samples=", _expected_samples)
	_ok = true


func _release() -> void:
	var rd := RenderingServer.get_rendering_device()
	for rid in _resources:
		if rid.is_valid():
			rd.free_rid(rid)
	_resources.clear()
