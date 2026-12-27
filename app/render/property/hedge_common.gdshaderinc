// SC-26: what the solid body and the leaf cut-outs of a hedge share, so both follow one uneven outline and one colour.

global uniform float sim_clock;
#include "res://render/gusts.gdshaderinc"

float swell(vec2 p) {
	return 0.5 * sin(p.x * 0.83 + 1.7 * sin(p.y * 0.61)) + 0.3 * sin(p.y * 1.9 + 1.3 * sin(p.x * 1.37))
		+ 0.2 * sin((p.x + p.y) * 3.1 + 2.0 * sin(p.x * 2.3));
}

// The direction of the row, the same for modules that lie the other way round.
vec3 row_direction(vec3 axis) {
	vec3 along = normalize(axis);
	return along * (along.x + 0.001 * along.z < 0.0 ? -1.0 : 1.0);
}

// World point `at` of a hedge at `centre`, moved out and up; `height` is 0 at the foot and 1 at the top.
vec3 swollen(vec3 at, vec3 centre, vec3 along, float height) {
	vec3 side = cross(along, vec3(0.0, 1.0, 0.0));
	at.y *= 1.0 + 0.11 * swell(at.xz);
	return at + side * (sign(dot(vec3(at.x - centre.x, 0.0, at.z - centre.z), side)) * 0.10 * swell(at.zx * 1.31 + 7.0) * height);
}

// The kinds of bush along the row: hawthorn, darker holly and ivy, paler field maple, bramble turning brown.
vec3 bush_tint(vec3 at) {
	float kind = swell(at.xz * 0.27);
	float patchy = swell(at.zx * 0.09 + 3.0);
	vec3 tint = mix(vec3(1.0), kind > 0.0 ? vec3(1.12, 1.08, 0.95) : vec3(0.76, 0.84, 0.82), abs(kind));
	return tint * mix(vec3(1.0), patchy > 0.0 ? vec3(1.08, 0.98, 0.84) : vec3(0.90, 0.98, 0.94), abs(patchy));
}

// What flowers in June and July: how far a bush is an elder (x) or a dog rose or bramble (y), 0 to 1. The thresholds put
// an elder in 36% and a rose in 29% of 30 m lengths, as in the Countryside Survey 2000 of British hedges.
vec2 flowering(vec3 at) {
	return smoothstep(vec2(0.78, 0.84), vec2(0.90, 0.95), vec2(swell(at.xz * 0.23 + 11.0), swell(at.xz * 0.31 + 29.0)));
}

// One flower or none per cell of `size` metres; each lies on whatever surface cuts through it. The result is the share of
// the pixel that it covers, and beyond the size of a flower the mean share.
float flowers(vec3 at, float size, float radius, float share, float pixel) {
	vec3 cell = at / size;
	uvec3 id = uvec3(ivec3(floor(cell)) + 32768);
	uint hash = (id.x * 73856093u) ^ (id.y * 19349663u) ^ (id.z * 83492791u);
	hash = (hash ^ (hash >> 13u)) * 1274126177u;
	vec4 dice = vec4(uvec4(hash, hash >> 8u, hash >> 16u, hash >> 24u) & uvec4(255u)) / 255.0;
	float away = length(fract(cell) - 0.5 - (dice.xyz - 0.5) * (1.0 - 2.0 * radius)) * size;
	away += 0.15 * radius * size * (sin(dot(at, vec3(113.0, 71.0, -97.0))) + sin(dot(at, vec3(-83.0, 127.0, 61.0)))); // ragged
	float edge = 0.5 * pixel + 0.004;
	float disc = (1.0 - smoothstep(radius * size - edge, radius * size + edge, away)) * step(dice.w, share);
	return mix(disc, share * 2.1 * radius * radius, smoothstep(0.7, 2.0, pixel / (radius * size)));
}

vec3 flower_colour(vec3 srgb) {
	return OUTPUT_IS_SRGB ? srgb : srgb * (srgb * (0.305306011 * srgb + 0.682171111) + 0.012522878);
}

// The metres that a pixel covers at a point `depth` metres in front of the camera. Some renderers flip the vertical axis.
float pixel_m(float depth, mat4 projection, vec2 viewport) {
	return 2.0 * depth / (abs(projection[1][1]) * viewport.y);
}

// `colour` with the flowers in it. `height` is 0 at the foot and 1 at the top, `pixel` the metres that a pixel covers.
vec3 in_flower(vec3 colour, vec3 at, vec2 kinds, float height, float pixel) {
	if (kinds.x > 0.01) {
		// Creamy plates as wide as a hand, mostly on the sunny upper half.
		colour = mix(colour, flower_colour(vec3(0.80, 0.78, 0.62)), flowers(at, 0.27, 0.30, 0.8 * kinds.x * smoothstep(0.25, 0.75, height), pixel));
	}
	if (kinds.y > 0.01) {
		colour = mix(colour, flower_colour(vec3(0.86, 0.68, 0.73)), flowers(at, 0.12, 0.27, 0.7 * kinds.y * smoothstep(0.15, 0.5, height), pixel));
	}
	return colour;
}
