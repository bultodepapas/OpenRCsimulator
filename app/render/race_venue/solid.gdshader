// DR-42: every plain prop surface in one draw. COLOR.rgb = albedo (sRGB values), COLOR.a = baked ambient occlusion,
// UV = roughness and metallic. Lamps light props from the baked fixture map and the gates from their LED frames: no real lights, the same everywhere.
shader_type spatial;
render_mode cull_back;
#include "res://render/race_venue/light.gdshaderinc"

varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
}

void fragment() {
	float shade = mix(0.35, 1.0, COLOR.a);
	vec3 light = OUTPUT_IS_SRGB ? decode_from_engine(COLOR.rgb) : pow(COLOR.rgb, vec3(2.2));
	ALBEDO = OUTPUT_IS_SRGB ? COLOR.rgb : light;
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
	AO = COLOR.a;
	float facing = 0.45 + 0.35 * abs(world_normal.y) + 0.2 * world_normal.x;
	vec3 seen = light * shade * facing * fixture_at(world) * smoothstep(7.5, 1.0, world.y);
	seen += shade * gates_on(world, normalize(world_normal), CAMERA_POSITION_WORLD, light, UV.x, UV.y, 0.0);
	EMISSION = encode_lit_for_engine(venue_light(seen));
}
