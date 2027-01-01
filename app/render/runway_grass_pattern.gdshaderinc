// L11a-R5. Sample both the short cut surface and its standing leaves in field
// metres. No frame, camera, moving window or instance index enters the seed.
// East centre, half width, south and north limits including the full physical
// shoulder of the installed Club circuit. Zero width means no circuit.
uniform vec4 runway_access = vec4(0.0);

float runway_access_cover(vec2 point) {
	if (runway_access.y <= 0.0) return 1.0;
	vec2 outside = vec2(abs(point.x - runway_access.x) - runway_access.y,
		max(runway_access.z + point.y, -point.y - runway_access.w));
	return smoothstep(0.13, 0.29, max(outside.x, outside.y));
}

// Signed distance from either long side of the Club strip, positive in the rough.
float runway_edge(vec2 point) {
	return abs(point.y + 15.0) - 6.0;
}

// The cut surface and its blades fade together. Leave room for the longest
// leaning leaf between a root and the hard edge of the rotor pad.
float runway_cover(vec2 point, float edge) {
	float mask = 1.0 - smoothstep(1.06, 1.58, edge);
	mask *= 1.0 - smoothstep(49.6, 49.93, abs(point.x));
	mask *= smoothstep(0.13, 0.21, max(abs(point.x) - 3.0, -point.y - 9.0));
	return mask * runway_access_cover(point);
}

vec3 runway_seed(vec2 point) {
	vec3 q = fract(point.xyx * vec3(0.1733, 0.1597, 0.1271));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}

// Three independent traits at the same sites avoid a separate noise pass for
// each colour, growth habit and direction. Smooth the boundaries of each site.
vec3 runway_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 t = f * f * (3.0 - 2.0 * f);
	return mix(mix(runway_seed(i), runway_seed(i + vec2(1.0, 0.0)), t.x),
		mix(runway_seed(i + vec2(0.0, 1.0)), runway_seed(i + vec2(1.0)), t.x), t.y);
}

// The same small clumps govern shoot growth and uneven mud pickup.
vec3 runway_clump(vec2 metres) {
	return runway_noise(metres * 24.0 + vec2(23.4, 74.1));
}

// Irregular patches elongated along the cut. The same dry areas show through
// the sparser leaves. Z biases the lay of adjacent crowns.
vec3 runway_patch(vec2 metres) {
	vec2 site = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * (metres * vec2(5.2, 8.1));
	vec3 field = runway_noise(site + vec2(17.17, 48.7));
	// Let the pattern of neighbouring growth break up the dry boundaries.
	float dry = smoothstep(0.55, 1.00, field.x + 0.24 * (field.z - 0.5));
	return vec3(dry, smoothstep(0.08, 0.92, field.y), field.z);
}

// A few small openings in the driest, weakest patches. Both shaders use
// the same two traits, so the exposed soil follows the thinning canopy.
float runway_wear(vec3 patch) {
	// Vary the margin with the local lay. The same weak areas interrupt
	// both the standing canopy and the stubble underneath it.
	float strength = patch.x - 0.55 * patch.y + 0.22 * (0.60 - patch.z);
	return smoothstep(0.68, 0.98, strength);
}
