// DR-42: feather flags. UV.x runs from the pole to the free edge, UV.y up the pole. The cloth follows the accepted wind.
// COLOR.rgb = cloth colour (sRGB values), COLOR.a = a phase for each flag.
shader_type spatial;
render_mode cull_disabled;
#include "res://render/race_venue/light.gdshaderinc"
global uniform vec3 wind_vec;
const float STEP = 6.283185307179586 / 1024.0; // whole cycles over ShaderClock's wrap

varying vec3 world;

void vertex() {
	float speed = length(wind_vec);
	float reach = UV.x * UV.x * (0.3 + 0.7 * UV.y);
	float phase = COLOR.a * 40.0;
	float wave = sin(sim_clock * STEP * 717.0 - UV.x * 4.2 - UV.y * 5.0 + phase)
		+ 0.45 * sin(sim_clock * STEP * 1741.0 - UV.x * 8.0 + UV.y * 3.0 + phase * 1.7);
	vec3 push = speed > 0.05 ? wind_vec / speed * min(speed * 0.045, 0.32) : vec3(0.0);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + reach * (push + vec3(0.25, 0.0, 1.0) * wave * (0.012 + min(speed, 9.0) * 0.011));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	// A dark lower field and two rising chevrons over the club colour.
	float v = UV.y - 0.09 * abs(UV.x - 0.5) * 2.0;
	float w = fwidth(v) + 1.0e-4;
	float dark = 1.0 - smoothstep(0.22 - w, 0.22 + w, v);
	float mark = smoothstep(-w, w, 0.022 - abs(v - 0.30)) + smoothstep(-w, w, 0.022 - abs(v - 0.38));
	vec3 c = mix(mix(COLOR.rgb, vec3(0.05, 0.055, 0.08), dark), vec3(0.93), clamp(mark, 0.0, 1.0));
	vec3 light = OUTPUT_IS_SRGB ? decode_from_engine(c) : pow(c, vec3(2.2));
	ALBEDO = OUTPUT_IS_SRGB ? c : light;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = light * 0.35;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	EMISSION = encode_lit_for_engine(venue_light(light * fixture_at(world) * 0.7
		+ gates_on(world, n, CAMERA_POSITION_WORLD, light, 0.85, 0.0, 0.5)));
}
