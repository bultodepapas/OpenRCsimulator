// At night only, approximate the motor's warm reflection on its own enamel.
// Keep the single opaque surface and the imported metallic and roughness values.
shader_type spatial;
#include "res://render/world/engine_srgb.gdshaderinc"
#include "res://scenery/vertex_color_linear.gdshaderinc"

global uniform float world_exposure;
global uniform float sim_clock;
uniform float launch_clock;
uniform float glow_s;
uniform float roughness;
uniform float metal;
uniform bool srgb;
varying float warmth;

void vertex() {
	float age = mod(sim_clock - launch_clock, 1024.0);
	float falloff = 1.0 - smoothstep(glow_s - 0.09, glow_s, age);
	warmth = (0.025 + 0.54 * smoothstep(-0.09, 0.15, VERTEX.z)) * falloff;
}

void fragment() {
	vec3 paint = srgb ? vertex_color_to_linear(COLOR.rgb) : COLOR.rgb;
	ALBEDO = paint;
	METALLIC = metal;
	ROUGHNESS = roughness;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 bounce = vec3(1.0, 0.44, 0.13) * (paint + vec3(0.08 + 0.20 * edge * edge));
	EMISSION = encode_lit_for_engine(bounce * warmth * (0.6 / max(world_exposure, 0.6)));
}
