// Primary-view proxy, back faces only. The same eye ray and opaque depth bound
// the finite optical path when the observer is outside or inside the volume.
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
#define DISTANT_RAIN
const bool spray = false;
global uniform float sim_clock;
uniform sampler2D shaft_texture : filter_linear_mipmap_anisotropic, repeat_enable;

// The shaft moves with its finite storm cell. Two scales of the storm's alpha
// texture describe trailing rain with gaps. Each advances an integer number of
// tiles per 1024 s clock cycle; the view and the spectral angles never advect.
vec2 shaft_coords(vec3 local) {
	return vec2(0.85 * local.x + 0.17 * local.y - 0.065 * local.z, -0.31 * local.y);
}

// Endpoints on the neighbouring pixel's ray, in shaft texture coordinates.
// A ray just outside the silhouette collapses to its closest point.
vec4 shaft_ray_uv(vec3 origin, vec3 ray) {
	float a = dot(ray, ray);
	float b = dot(origin, ray);
	float root = sqrt(max(0.0, b * b - a * (dot(origin, origin) - 1.0)));
	vec2 interval = max(vec2(0.0), (-b + vec2(-root, root)) / a);
	return vec4(shaft_coords(origin + ray * interval.x), shaft_coords(origin + ray * interval.y));
}

// Filter a slab along the ray as well as across the pixel. At an oblique
// angle one slab can span several streaks even when the screen pixel is small.
float shaft_alpha(vec2 uv, vec2 dx, vec2 dy, vec2 along) {
	if (dot(along, along) > max(dot(dx, dx), dot(dy, dy))) {
		vec2 perpendicular = vec2(-along.y, along.x);
		vec2 across = abs(dot(dx, perpendicular)) > abs(dot(dy, perpendicular)) ? dx : dy;
		return textureGrad(shaft_texture, uv, along, across).a;
	}
	return textureGrad(shaft_texture, uv, dx, dy).a;
}

float wet_shaft(vec2 uv, vec2 dx, vec2 dy, vec2 along) {
	vec2 broad = uv + vec2(0.43, 0.49 - sim_clock * (4.0 / 1024.0));
	vec2 streak_scale = vec2(2.8, 1.35);
	vec2 streak = uv * streak_scale + vec2(0.79, 0.32 - sim_clock * (7.0 / 1024.0));
	float body = shaft_alpha(broad, dx, dy, along);
	float threads = shaft_alpha(streak, dx * streak_scale, dy * streak_scale, along * streak_scale);
	return smoothstep(0.06, 0.86, body * 0.78 + threads * 0.42);
}
#include "res://scenery/ambient/habitat_droplets.gdshaderinc"
