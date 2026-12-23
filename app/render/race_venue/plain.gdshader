// DR-42: a one-colour part of a gate (its feet and sandbags) that stands in the light of the masts and the gates.
shader_type spatial;
render_mode cull_back;
#include "res://render/race_venue/light.gdshaderinc"
uniform vec4 tint : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float roughness = 0.8;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 light = decode_from_engine(tint.rgb);
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	ALBEDO = tint.rgb;
	ROUGHNESS = roughness;
	EMISSION = encode_lit_for_engine(venue_light(light * fixture_at(world) * (0.45 + 0.35 * abs(n.y))
		+ gates_on(world, n, CAMERA_POSITION_WORLD, light, roughness, 0.0, 0.0)));
}
