// Coordinates follow the V249 charts. Normalize only after removing sweep.
#include "res://assets/vehicle-paints/mega-stick/film.gdshaderinc"
uniform vec3 base_color : source_color;
uniform int part;
varying vec3 neutral;
varying float underside;

void vertex() {
	vec3 rest = film_position(VERTEX);
	neutral = vec3(rest.z, rest.x, rest.y) / 0.206 + vec3(cut.y, 0.0, 1.27);
	underside = -(mat3(paint_to_model) * NORMAL).y;
}

vec2 panel_uv() {
	if (cut.x == 1.0) { return vec2(abs(neutral.y) * 0.2 / cut.w, neutral.x * 0.5 + 0.725); }
	if (cut.x == 2.0) { return vec2(abs(neutral.y) * 0.598802, neutral.x * 0.763359 - 2.244275); }
	if (cut.x == 3.0) { return vec2(neutral.x * 0.631712 - 1.874921, neutral.z * 0.78125 - 1.0); }
	return vec2(neutral.x * 0.141443 + 0.417256, neutral.z * 1.388889 - 1.263889);
}

// Positive distances are inside. Filter at the projected pixel footprint.
float fill_shape(float d) {
	float w = max(0.0002, fwidth(d) * 0.55);
	return smoothstep(-w, w, d);
}

float stripe(float d, float half_width) {
	return fill_shape(half_width - abs(d));
}

float disc_mark(vec2 p, float radius) {
	return fill_shape(radius - length(p));
}

float star_mark(vec2 p, float size) {
	float angle = atan(p.y, p.x + 1e-6);
	return fill_shape(size * (0.72 + 0.28 * sin(5.0 * angle)) - length(p));
}

const vec3 MILK = vec3(0.955, 0.899, 0.758);
const vec3 SCARLET = vec3(0.70, 0.017, 0.032);
const vec3 NAVAL = vec3(0.009, 0.037, 0.128);
const vec3 INK = vec3(0.009, 0.013, 0.019);
const vec3 SUN = vec3(1.0, 0.52, 0.027);
