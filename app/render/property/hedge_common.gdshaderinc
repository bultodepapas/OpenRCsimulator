// SC-26: what the solid body and the leaf cut-outs of a hedge share, so both follow one uneven outline and one colour.

global uniform float sim_clock;
global uniform vec3 wind_vec;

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
