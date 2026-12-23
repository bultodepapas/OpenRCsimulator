// DR-42: the course map screen (lit from within) and the arch banner (printed cloth lit by the arch).
shader_type spatial;
render_mode cull_back;
#include "res://render/race_venue/light.gdshaderinc"
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float day_level = 0.0;
uniform float night_level = 0.3;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = texture(picture, UV).rgb;
	vec3 light = decode_from_engine(c);
	ALBEDO = day_level > 0.0 ? c * 0.06 : c;
	ROUGHNESS = day_level > 0.0 ? 0.25 : 0.8;
	SPECULAR = day_level > 0.0 ? 0.5 : 0.15;
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 reflected = gates_on(world, n, CAMERA_POSITION_WORLD, day_level > 0.0 ? vec3(0.02) : light, ROUGHNESS, 0.0, 0.0);
	EMISSION = encode_lit_for_engine(venue_light(light * mix(day_level, night_level, venue_night()) + reflected));
}
