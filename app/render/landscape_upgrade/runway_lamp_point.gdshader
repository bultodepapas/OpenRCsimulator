// LU-RT: a self-luminous lamp head (runway end identifier, beacon lens) as a camera-facing point
// (render/landscape_upgrade/runway_lamps.gd). Same physics as scenery/ambient/fireflies.gdshader: a disc `size_m`
// across at `radiance` (scene-linear, sun irradiance = 1, from the lamp's luminous intensity), flux conserved over
// the eye's one-arcminute footprint, haze-dimmed, capped after exposure. Per instance: colour in INSTANCE_CUSTOM.rgb,
// relative output (0-1, the flash) in INSTANCE_CUSTOM.a. Never reads TIME: the presenter computes the flash.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://render/world/engine_srgb.gdshaderinc"

global uniform float world_exposure;

uniform float radiance = 1.0;
uniform float size_m = 0.08;
uniform float min_px = 2.0;
uniform float display_cap = 2.0;
uniform float haze_density = 0.0;
uniform float acuity_rad = 0.000291;

varying float gain;
varying vec3 tint;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float depth = max(-center.z, 0.001);
	float metres_per_pixel = 2.0 * depth / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float size = max(size_m, min_px * metres_per_pixel);
	VERTEX = center + vec3(VERTEX.xy * 3.0 * size, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	float footprint = max(size_m, acuity_rad * depth);
	float area = (size_m * size_m) / (footprint * footprint);
	gain = INSTANCE_CUSTOM.a * area * exp(-length(center) * haze_density);
	tint = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 3.0;
	float r2 = dot(p, p);
	float shape = 0.9 * exp(-4.0 * r2) * 4.0 / 3.14159265 + 0.1 * exp(-r2) / 3.14159265;
	// Cap the peak, then keep the profile: capping per pixel would flatten a near lamp into a square.
	float peak = radiance * gain * (0.9 * 4.0 + 0.1) / 3.14159265;
	float capped = min(peak, display_cap / max(world_exposure, 1e-6));
	ALBEDO = encode_for_engine(tint * capped * shape / ((0.9 * 4.0 + 0.1) / 3.14159265));
	ALPHA = 1.0;
}
