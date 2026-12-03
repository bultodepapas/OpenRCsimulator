// FW-RGB-05: animated per-instance presentation over the existing NightKit strip geometry.
// Animation time and local exposure are supplied by the displayed-pose owner; this shader never reads TIME.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://render/world/engine_srgb.gdshaderinc"

#include "res://render/lighting/rgb_patterns.gdshaderinc"

uniform vec3 axis_dir = vec3(1.0, 0.0, 0.0);
uniform vec2 axis_range = vec2(0.0, 1.0); // projected start and length in the strip mesh's local frame
uniform bool use_path_uv = false; // authored centerline arc length; legacy fitted strips retain axis projection
uniform vec3 face_dir = vec3(0.0, -1.0, 0.0);
uniform float effect_gain = 1.0;
uniform float local_exposure = 1.0;
uniform float radiance = 0.25;
uniform float width_m = 0.015;
uniform float min_px = 2.0;
uniform float display_cap = 2.0;

varying float width_gain;
varying float underside;
varying float arc_u;
varying float physical_lens;

void vertex() {
	// Keep the source-frame projection before VERTEX becomes view-space for the width correction.
	float projected = dot(VERTEX, axis_dir);
	physical_lens = UV2.x;
	// TANGENT carries the local skin normal for physical-kit halos. NORMAL remains across the tape.
	vec3 outward = UV2.y > 0.5 && physical_lens < 0.5 ? TANGENT : face_dir;
	float halo_height = 0.0012 + min(width_m * 0.16, 0.0024) + 0.0001;
	vec3 centre = (MODELVIEW_MATRIX * vec4(VERTEX + outward * halo_height * UV2.y * (1.0 - UV2.x), 1.0)).xyz;
	vec3 side_vector = mat3(MODELVIEW_MATRIX) * NORMAL;
	vec3 side = normalize(side_vector);
	float physical_width = width_m * length(side_vector);
	float depth_scale = PROJECTION_MATRIX[3][3] == 0.0 ? max(-centre.z, 0.001) : 1.0;
	float metres_per_pixel = 2.0 * depth_scale / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float width = max(physical_width, min_px * metres_per_pixel);
	if (physical_lens > 0.5) {
		VERTEX = centre;
		NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
		width_gain = 1.0;
	} else {
		VERTEX = centre + side * UV.x * width * 0.5;
		NORMAL = vec3(0.0, 0.0, 1.0);
		width_gain = physical_width / width;
		width_gain *= mix(1.0, 1.0 - 0.85 * smoothstep(3.0, 10.0, physical_width / metres_per_pixel), UV2.y);
	}
	vec3 facing = normalize(MODELVIEW_NORMAL_MATRIX * outward);
	// Keep the upper/lower orientation cue on its installed side when wing depth
	// rounds to a tie in a distant pilot view, including the physical lenses.
	vec3 to_camera = PROJECTION_MATRIX[3][3] == 0.0 ? normalize(-centre) : vec3(0.0, 0.0, 1.0);
	underside = min(dot(facing, to_camera), dot(normalize(MODELVIEW_NORMAL_MATRIX * face_dir), to_camera));
	arc_u = use_path_uv ? clamp(UV.y, 0.0, 1.0) : (physical_lens > 0.5 ? UV.x : clamp((projected - axis_range.x) / max(axis_range.y, 0.00001), 0.0, 1.0));
}

void fragment() {
	// Derive from the continuous coordinate before fract/reverse or pattern branches.
	// Every camera (including orthographic previews and insets) supplies its own footprint.
	float path_footprint = fwidth(arc_u);
	vec4 sampled = lighting_pattern(arc_u, path_footprint);
	float cap = max(physical_lens > 0.5 ? min(display_cap, 0.9) : display_cap, 0.0) / max(local_exposure, 0.001);
	// Adapt the emitter first: capping after modulation would flatten breathing and
	// brightness controls under the world's large night exposure.
	float emitted = min(max(radiance * width_gain, 0.0), cap) * max(effect_gain * sampled.a, 0.0);
	float shape = 1.0;
	if (physical_lens > 0.5) {
		if (!FRONT_FACING || underside <= 0.0) { discard; }
		shape = 0.4 + 0.6 * sqrt(max(dot(normalize(NORMAL), normalize(VIEW)), 0.0));
	}
	ALBEDO = encode_for_engine(sampled.rgb * emitted * shape);
	ALPHA = physical_lens > 0.5 ? 1.0 : exp(-4.0 * UV.x * UV.x) * smoothstep(0.0, 0.15, underside);
}
