shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://render/world/engine_srgb.gdshaderinc"

uniform mat3 aircraft_basis;
uniform mat3 part_basis = mat3(1.0);
uniform vec3 part_origin = vec3(0.0);
uniform vec4 light_u;
uniform vec4 light_v;
uniform vec4 light_z;
varying float light_depth;

void vertex() {
	vec4 p = vec4(aircraft_basis * (part_basis * VERTEX + part_origin), 1.0);
	vec2 uv = vec2(dot(p, light_u), dot(p, light_v));
	light_depth = dot(p, light_z);
	float z = 1.0 - light_depth;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = 2.0 * z - 1.0;
#endif
	POSITION = vec4(uv * 2.0 - 1.0, z, 1.0);
}

void fragment() {
	// Three base-16 digits survive the viewport's 8-bit colour conversion.
	float value = floor(clamp(light_depth, 0.0, 1.0) * 4095.0 + 0.5);
	vec3 digits = mod(floor(value / vec3(256.0, 16.0, 1.0)), 16.0) / 15.0;
	ALBEDO = encode_for_engine(pow((digits + 0.055) / 1.055, vec3(2.4)));
}
