## VQ-RT-S1, seam A2: ray-traced aircraft shadow composited over the rendered frame on the official engine
## (docs/plans/optional-ray-tracing.md §3). A compute pass after the transparent pass rebuilds each pixel's world
## position from the resolved depth, traces the solar disc against the registry's scene and darkens the colour.
##
## It cannot separate the sun's share of a pixel's light, so it assumes a diffuse surface lit by ambient light plus
## the sun and removes the hidden part of the sun from that model. Specular highlights, emission and other lights
## are scaled with it; that is the approximation this seam accepts and seam B removes. It reads resolved buffers, so under MSAA a silhouette pixel takes the
## shadow of its resolved depth. Transparent surfaces drawn over a shadowed pixel are darkened with it.
##
## Properties are written on the main thread before the frame is drawn and read in the render callback.
extends CompositorEffect

const MAX_SPHERES := 4

const _SOURCE := """#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform accelerationStructureEXT tlas;
layout(set = 0, binding = 1, rgba16f) uniform restrict image2D color_image;
layout(set = 0, binding = 2) uniform sampler2D depth_texture;
layout(set = 0, binding = 3, std140) uniform Params {
	mat4 inv_projection;
	vec4 cam_x;
	vec4 cam_y;
	vec4 cam_z;
	vec4 cam_origin;
	vec4 sun;      // direction to the light xyz, tan(angular radius)
	vec4 options;  // unused, samples, frame index, output (-1 trace only, 0 shade, 1 visibility)
	vec4 sun_to_ambient; // direct sun over ambient light per channel, for a surface facing the sun
	vec4 counts;   // sphere count
	vec4 spheres[4];
} p;

float hash(uvec2 v) {
	uint h = v.x * 0x9E3779B1u ^ v.y * 0x85EBCA77u;
	h ^= h >> 15; h *= 0x2C1B3C6Du; h ^= h >> 12; h *= 0x297A2D39u; h ^= h >> 15;
	return float(h & 0x00FFFFFFu) / 16777216.0;
}

// Reversed depth: zero is the far plane, where there is no surface.
vec3 world_at(ivec2 texel, ivec2 size, out bool empty) {
	texel = clamp(texel, ivec2(0), size - 1);
	float depth = texelFetch(depth_texture, texel, 0).r;
	empty = depth <= 0.0;
	vec2 uv = (vec2(texel) + 0.5) / vec2(size);
	vec4 view = p.inv_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	return mat3(p.cam_x.xyz, p.cam_y.xyz, p.cam_z.xyz) * view.xyz + p.cam_origin.xyz;
}

bool lit(vec3 origin, vec3 direction) {
	rayQueryEXT rq;
	rayQueryInitializeEXT(rq, tlas, gl_RayFlagsOpaqueEXT | gl_RayFlagsTerminateOnFirstHitEXT, 0x01u, origin, 0.0, direction, 4000.0);
	while (rayQueryProceedEXT(rq)) {}
	return rayQueryGetIntersectionTypeEXT(rq, true) == gl_RayQueryCommittedIntersectionNoneEXT;
}

void main() {
	ivec2 size = imageSize(color_image);
	ivec2 texel = ivec2(gl_GlobalInvocationID.xy);
	if (texel.x >= size.x || texel.y >= size.y) { return; }
	bool empty;
	vec3 position = world_at(texel, size, empty);
	if (empty) { return; }
	vec3 l = normalize(p.sun.xyz);

	// Match the integrated sun (patch 0003). A 10 cm offset cleared both Stik wheels
	// at pilot distance. Keep the close-up bias for raster level-of-detail error.
	const float normal_limit = 0.05;
	const float sun_offset = 0.002;
	// Reject before paying for the four neighbour reads. Expand the sphere by the
	// maximum origin shift and project its radius onto the side of the solar cone.
	float sphere_scale = sqrt(1.0 + p.sun.w * p.sun.w);
	bool reachable = false;
	int sphere_count = int(p.counts.x);
	for (int i = 0; i < sphere_count; i++) {
		vec3 to_centre = p.spheres[i].xyz - position;
		float radius = p.spheres[i].w + normal_limit + sun_offset;
		float along = dot(to_centre, l);
		float off_axis = length(to_centre - l * along);
		if (along > -radius && off_axis <= radius * sphere_scale + max(along, 0.0) * p.sun.w * 1.01 + 0.02) {
			reachable = true;
			break;
		}
	}
	if (!reachable) {
		if (p.options.w > 0.5) { imageStore(color_image, texel, vec4(1.0)); }
		return;
	}

	// Surface normal from the nearer neighbour on each axis, so a depth edge does not bend it.
	bool e0; bool e1;
	vec3 px0 = world_at(texel + ivec2(1, 0), size, e0) - position;
	vec3 px1 = position - world_at(texel - ivec2(1, 0), size, e1);
	vec3 dx = (e1 || (!e0 && dot(px0, px0) < dot(px1, px1))) ? px0 : px1;
	vec3 py0 = world_at(texel + ivec2(0, 1), size, e0) - position;
	vec3 py1 = position - world_at(texel - ivec2(0, 1), size, e1);
	vec3 dy = (e1 || (!e0 && dot(py0, py0) < dot(py1, py1))) ? py0 : py1;
	vec3 normal = normalize(cross(dx, dy));
	vec3 to_camera = p.cam_origin.xyz - position;
	float distance_to_camera = length(to_camera);
	if (dot(normal, to_camera) < 0.0) { normal = -normal; }
	float facing = max(dot(normal, l), 0.0);
	if (facing <= 0.0 && p.options.w < 0.5) { return; }

	vec3 origin = position + normal * min(0.004 + 0.002 * distance_to_camera, normal_limit) + l * sun_offset;
	vec3 t = normalize(cross(abs(l.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), l));
	vec3 b = cross(l, t);
	uint count = uint(max(p.options.y, 1.0));
	float rotation = 6.2831853 * hash(uvec2(texel) + uvec2(uint(p.options.z) * 7919u, uint(p.options.z) * 104729u));
	float visible = 0.0;
	if (count == 1u) {
		visible = lit(origin, l) ? 1.0 : 0.0;
	} else {
		for (uint i = 0u; i < count; i++) {
			float r = sqrt((float(i) + 0.5) / float(count)) * p.sun.w;
			float angle = float(i) * 2.3999632 + rotation;
			visible += lit(origin, normalize(l + (t * cos(angle) + b * sin(angle)) * r)) ? 1.0 : 0.0;
		}
		visible /= float(count);
	}
	if (p.options.w > 0.5) {
		imageStore(color_image, texel, vec4(vec3(visible), 1.0));
		return;
	}
	if (visible >= 1.0 || p.options.w < -0.5) { return; }
	// A diffuse surface receives ambient + sun * facing. Removing the hidden part of the sun leaves this fraction.
	vec3 sun_part = max(p.sun_to_ambient.rgb, vec3(0.0)) * facing;
	vec3 kept = (1.0 + sun_part * visible) / (1.0 + sun_part);
	vec4 color = imageLoad(color_image, texel);
	color.rgb *= kept;
	imageStore(color_image, texel, color);
}
"""

## The caster scene. Its TLAS must have been committed for this frame before the viewport is drawn.
var registry: RefCounted
## World direction toward the light, and the tangent of its angular radius.
var light_direction := Vector3.UP
var light_tan_radius := 0.004625
## Direct sunlight over ambient light per colour channel, for a surface facing the sun. Sky light is bluer than
## sunlight, so the blue ratio is the smallest and a shadow keeps a blue cast.
var sun_to_ambient := Vector3(5.0, 4.0, 3.0)
var samples := 16
## Advance only while a temporal antialiasing or reconstruction provider is active.
var frame_index := 0
## The flight controller first confirms dispatches while raster still owns the shadow.
## Standalone probes composite immediately.
var apply_shadow := true
## Replace the colour by raw visibility, for inspection.
var debug_view := false

## Written by the render callback.
var traced_frames := 0
var applied_frames := 0
var last_error := ""
var color_format := -1

var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _params: RID
var _sampler: RID


func _init() -> void:
	effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd != null:
		for rid: RID in [_pipeline, _shader, _params, _sampler]:
			if rid.is_valid():
				_rd.free_rid(rid)


func _prepare() -> bool:
	if _pipeline.is_valid():
		return true
	if last_error != "":
		return false
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		last_error = "no RenderingDevice"
		return false
	var source := RDShaderSource.new()
	source.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	source.source_compute = _SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(source, false)
	if spirv.compile_error_compute != "":
		last_error = "composite shader: " + spirv.compile_error_compute
		return false
	_shader = _rd.shader_create_from_spirv(spirv, "openrc_rt_shadow_composite")
	if not _shader.is_valid():
		last_error = "composite shader creation failed"
		return false
	_pipeline = _rd.compute_pipeline_create(_shader)
	var bytes := PackedByteArray()
	bytes.resize(256)
	_params = _rd.uniform_buffer_create(bytes.size(), bytes)
	var state := RDSamplerState.new()
	state.min_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	_sampler = _rd.sampler_create(state)
	if not (_pipeline.is_valid() and _params.is_valid() and _sampler.is_valid()):
		last_error = "composite pipeline objects could not be created"
		return false
	return true


func _render_callback(_callback_type: int, render_data: RenderData) -> void:
	if registry == null or not registry.ready() or not _prepare():
		return
	var buffers := render_data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := render_data.get_render_scene_data()
	if buffers == null or scene == null:
		return
	var size := buffers.get_internal_size()
	if size.x <= 0 or size.y <= 0 or buffers.get_view_count() == 0:
		return
	var spheres: Array[Vector4] = registry.spheres()
	if spheres.is_empty():
		return
	var camera := scene.get_cam_transform()
	var apply := apply_shadow
	for view in buffers.get_view_count():
		var color := buffers.get_color_layer(view)
		var depth := buffers.get_depth_layer(view)
		if not color.is_valid() or not depth.is_valid():
			last_error = "composite colour or depth layer unavailable"
			return
		color_format = _rd.texture_get_format(color).format
		if color_format != RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT:
			last_error = "unsupported colour format %d" % color_format
			return
		var floats := PackedFloat32Array()
		var inverse := scene.get_view_projection(view).inverse() if buffers.get_view_count() > 1 else scene.get_cam_projection().inverse()
		for column in [inverse.x, inverse.y, inverse.z, inverse.w]:
			floats.append_array([column.x, column.y, column.z, column.w])
		for axis in [camera.basis.x, camera.basis.y, camera.basis.z, camera.origin]:
			floats.append_array([axis.x, axis.y, axis.z, 0.0])
		var light := light_direction.normalized()
		floats.append_array([light.x, light.y, light.z, light_tan_radius])
		var output := 1.0 if debug_view else 0.0
		floats.append_array([0.0, float(samples), float(frame_index), output if apply else -1.0])
		floats.append_array([sun_to_ambient.x, sun_to_ambient.y, sun_to_ambient.z, 0.0])
		floats.append_array([float(mini(spheres.size(), MAX_SPHERES)), 0.0, 0.0, 0.0])
		for index in MAX_SPHERES:
			var sphere := spheres[index] if index < spheres.size() else Vector4.ZERO
			floats.append_array([sphere.x, sphere.y, sphere.z, sphere.w])
		var bytes := floats.to_byte_array()
		# Never dispatch with the previous frame's camera or shadow ownership.
		if _rd.buffer_update(_params, 0, bytes.size(), bytes) != OK:
			last_error = "composite parameter update failed"
			return

		var u_tlas := RDUniform.new()
		u_tlas.uniform_type = RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE
		u_tlas.binding = 0
		u_tlas.add_id(registry.tlas)
		var u_color := RDUniform.new()
		u_color.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
		u_color.binding = 1
		u_color.add_id(color)
		var u_depth := RDUniform.new()
		u_depth.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
		u_depth.binding = 2
		u_depth.add_id(_sampler)
		u_depth.add_id(depth)
		var u_params := RDUniform.new()
		u_params.uniform_type = RenderingDevice.UNIFORM_TYPE_UNIFORM_BUFFER
		u_params.binding = 3
		u_params.add_id(_params)
		var uniform_set := UniformSetCacheRD.get_cache(_shader, 0, [u_tlas, u_color, u_depth, u_params])
		if not uniform_set.is_valid():
			last_error = "composite uniform set could not be created"
			return
		var list := _rd.compute_list_begin()
		if list == RenderingDevice.INVALID_ID:
			last_error = "composite compute list unavailable"
			return
		_rd.compute_list_bind_compute_pipeline(list, _pipeline)
		_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
		_rd.compute_list_dispatch(list, int(ceil(size.x / 8.0)), int(ceil(size.y / 8.0)), 1)
		_rd.compute_list_end()
	traced_frames += 1
	if apply:
		applied_frames += 1
