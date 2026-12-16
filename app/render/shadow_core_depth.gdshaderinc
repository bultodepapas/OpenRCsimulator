#include "res://render/world/engine_srgb.gdshaderinc"

uniform vec4 light_u;
uniform vec4 light_v;
uniform vec4 light_z;
varying float light_depth;

vec4 shadow_position(vec4 p, out float depth) {
	vec2 uv = vec2(dot(p, light_u), dot(p, light_v));
	depth = dot(p, light_z);
	float z = 1.0 - depth;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = 2.0 * z - 1.0;
#endif
	return vec4(uv * 2.0 - 1.0, z, 1.0);
}

vec3 shadow_digits(float depth) {
	// Three base-16 digits survive the viewport's 8-bit colour conversion.
	float value = floor(clamp(depth, 0.0, 1.0) * 4095.0 + 0.5);
	vec3 digits = mod(floor(value / vec3(256.0, 16.0, 1.0)), 16.0) / 15.0;
	return encode_for_engine(pow((digits + 0.055) / 1.055, vec3(2.4)));
}
