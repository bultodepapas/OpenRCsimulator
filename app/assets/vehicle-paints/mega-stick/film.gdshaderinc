// Both carrier passes use the installed skin tier. cut holds the zone,
// chord datum in source units, sweep slope and span ratio.
uniform mat4 paint_to_model;
uniform vec4 cut;
uniform bool fine_detail;
uniform bool high_detail;

// Model metres, before control motion. Keep signed span through interpolation.
vec3 film_position(vec3 vertex_position) {
	vec3 p = (paint_to_model * vec4(vertex_position, 1.0)).xyz;
	if (cut.x == 1.0) {
		p.z -= abs(p.x) * cut.z;
	}
	return p;
}

// A heat-sealed overlap changes the highlight just behind the wing nose.
// Filter the 6 mm seam away at distance. Never bake lighting into the ink.
float film_polish(float chord_m) {
	if (!high_detail) { return 0.0; }
	float polish = 0.085;
	if (cut.x == 1.0) {
		float width = max(0.0001, fwidth(chord_m));
		float seam = 1.0 - smoothstep(0.003 - width, 0.003 + width, abs(chord_m - 0.022));
		polish += 0.085 * seam * (1.0 - smoothstep(0.004, 0.014, width));
	}
	return polish;
}
