// DR-42: the mown racing line, worn soil and turf chalk over the field's own ground (bake_ground.py paints the mask).
// The skin lies on the ground: pulling it 0.3 % toward the eye wins the depth test without lifting it off the grass.
shader_type spatial;
render_mode blend_mix, depth_draw_never, skip_vertex_transform, shadows_disabled;
#include "res://render/race_venue/light.gdshaderinc"
uniform sampler2D mask : filter_linear_mipmap_anisotropic, repeat_disable; // mown, soil, chalk
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D turf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * 0.997;
	NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	TANGENT = normalize(MODELVIEW_NORMAL_MATRIX * TANGENT);
	BINORMAL = normalize(MODELVIEW_NORMAL_MATRIX * BINORMAL);
}

void fragment() {
	vec3 m = texture(mask, UV).rgb;
	vec2 p = world.xz;
	vec3 soil = decode_from_engine(texture(soil_albedo, p / 2.3).rgb) * vec3(1.0, 0.94, 0.86);
	vec3 grain = decode_from_engine(texture(turf_albedo, p / 1.7).rgb);
	float tone = clamp(dot(grain, vec3(0.3, 0.6, 0.1)) / 0.09, 0.45, 1.7);
	vec3 turf = vec3(0.170, 0.225, 0.060) * tone;
	// Soil shows between the blades first, then takes over.
	float worn = smoothstep(0.25, 0.75, m.g + (0.5 - tone * 0.5) * 0.45);
	float mown = m.r * 0.75;
	float paint = m.b * 0.9;
	vec3 c = mix(mix(turf, soil, worn), vec3(0.72) * mix(0.8, 1.0, clamp(tone, 0.0, 1.0)), paint);
	ALPHA = max(max(mown, worn * 0.94 * step(0.02, m.g)), paint);
	ALBEDO = encode_lit_for_engine(c);
	ROUGHNESS = 0.95;
	SPECULAR = 0.12;
	NORMAL_MAP = texture(soil_normal, p / 2.3).rgb;
	NORMAL_MAP_DEPTH = 0.7 * worn;
}
