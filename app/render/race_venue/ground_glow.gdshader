// DR-42: light pools on the ground at dusk and night, from the baked fixture map and the gates' own LED frames. Additive; hidden by day.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, skip_vertex_transform, shadows_disabled, fog_disabled;
#include "res://render/race_venue/light.gdshaderinc"
uniform sampler2D mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D turf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 pad; // render x and z of the start mat, a neutral surface among the grass

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.9965;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 m = texture(mask, UV).rgb;
	vec3 grain = decode_from_engine(texture(turf_albedo, world.xz / 1.7).rgb);
	float tone = clamp(dot(grain, vec3(0.3, 0.6, 0.1)) / 0.09, 0.35, 1.8);
	// Coloured LEDs need a neutral share, or a green lawn would swallow magenta.
	vec3 albedo = mix(vec3(0.11, 0.15, 0.06), vec3(0.24, 0.19, 0.13), smoothstep(0.25, 0.75, m.g)) * tone;
	albedo = mix(albedo, vec3(0.7), m.b * 0.9);
	vec2 from_pad = abs(world.xz - pad);
	albedo = mix(albedo, vec3(0.16), step(max(from_pad.x, from_pad.y), 0.72));
	vec3 glint;
	vec3 gates = gates_at(world, vec3(0.0, 1.0, 0.0), 0.0, vec3(0.0), 0.0, glint);
	// Blades reflect part of a coloured light at their waxy surface, before their own green can filter it.
	vec3 toward_gates = mix(albedo, vec3(dot(albedo, vec3(0.3, 0.6, 0.1))), 0.55);
	ALBEDO = encode_for_engine(venue_light(albedo * fixture_at(world) + toward_gates * gates));
}
