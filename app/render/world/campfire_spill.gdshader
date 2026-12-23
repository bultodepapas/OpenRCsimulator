// Flat club turf only. Stand in for the fire's Omni when the scene budget excludes it.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://render/world/engine_srgb.gdshaderinc"

uniform sampler2D turf : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 light_position;
uniform vec3 energy_rgb;
varying vec2 offset_m;
varying vec2 turf_uv;
varying flat vec3 tint;
// The pool under the flame is this much brighter than the light itself, so ALPHA stays below 1.
const float PEAK = 4.0;

void vertex() {
	offset_m = VERTEX.xz;
	turf_uv = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / 1.5;
	// Encode once per corner. The texture only modulates the dry grass response.
	tint = encode_for_engine(PEAK * energy_rgb * vec3(0.16, 0.235, 0.052));
}

void fragment() {
	vec2 delta = offset_m - light_position.xz;
	float r2 = dot(delta, delta);
	float d2 = r2 + light_position.y * light_position.y;
	// Let the grass blades catch grazing light. The soil nearest the
	// stones is sheltered, even when the flame moves in a gust.
	// Inverse square times the cosine on level ground, like the lamp it stands in for.
	float response = light_position.y / (d2 * sqrt(d2)) / PEAK;
	float shade = smoothstep(0.12, 0.32, dot(offset_m, offset_m));
	float fade = 1.0 - smoothstep(4.0, 8.41, r2);
	float grass = texture(turf, turf_uv).g;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	grass *= grass;
#endif
	ALBEDO = tint;
	ALPHA = clamp((0.64 + 5.0 * grass) * response * shade * fade, 0.0, 1.0);
}
