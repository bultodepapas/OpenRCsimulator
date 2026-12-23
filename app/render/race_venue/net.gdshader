// DR-42: knotted safety net, UV in metres. Cords narrower than a pixel fade to the same mean cover.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
#include "res://render/race_venue/light.gdshaderinc"
const float CELL = 0.05;
const float CORD = 0.0035;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV / CELL;
	vec2 w = fwidth(p);
	vec2 d = abs(fract(p) - 0.5);
	vec2 half_cord = vec2(CORD / CELL);
	vec2 cover = clamp((half_cord - (0.5 - d)) / max(w, vec2(1.0e-4)) + 0.5, 0.0, 1.0);
	cover = mix(cover, 2.0 * half_cord, smoothstep(0.35, 0.9, w));
	ALBEDO = vec3(0.10, 0.12, 0.12);
	ROUGHNESS = 1.0;
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 seen = 0.6 * fixture_at(world) * vec3(0.10) + gates_on(world, n, CAMERA_POSITION_WORLD, vec3(0.10), 1.0, 0.0, 1.0);
	EMISSION = encode_lit_for_engine(venue_light(seen));
	ALPHA = 1.0 - (1.0 - cover.x) * (1.0 - cover.y);
}
