// LGT-32, LGT-33: the colour of hazy air, and the depth of the morning mist. Terrain, water, objects (air.gdshaderinc)
// and the sky at its horizon (sky.gdshader) all use these, so land and sky meet without a line. No built-ins here: a sky
// shader and a surface shader have different ones. Names start with oa_, because Godot refuses a parameter or a local that
// the shader around it uses for a uniform.
#ifndef OPENRC_AIR_LIGHT
#define OPENRC_AIR_LIGHT

// The arch of dawn and dusk, or of the moon: `oa_narrow` holds it around the direction `oa_at`, and `oa_height`
// (radians) is how far it reaches up.
vec3 openrc_air_glow(vec3 oa_v, vec3 oa_glow, vec3 oa_at, float oa_narrow, float oa_height) {
	if (all(equal(oa_glow, vec3(0.0)))) return vec3(0.0); // the fixed Day has none
	float oa_around = max(dot(oa_v.xz / max(length(oa_v.xz), 1e-4), normalize(oa_at.xz + vec2(1e-6, 0.0))), 0.0);
	return oa_glow * pow(oa_around, oa_narrow) * exp(-max(asin(clamp(oa_v.y, -1.0, 1.0)), 0.0) / oa_height);
}

// `oa_haze` is the horizon's own colour, and `oa_beam` the light scattered around the sun.
vec3 openrc_air_light(vec3 oa_v, vec3 oa_haze, vec3 oa_sun, vec3 oa_beam, vec3 oa_glow, vec3 oa_at, float oa_narrow, float oa_height) {
	return oa_haze + oa_beam * pow(max(dot(oa_v, oa_sun), 0.0), 8.0) + openrc_air_glow(oa_v, oa_glow, oa_at, oa_narrow, oa_height);
}

// LGT-33: the share of light that comes through a low layer of mist. oa_mist: density at its base (1/m), 1 / scale height,
// height of the base (m), and the depth up to which it stays thin: mist lies around the mown field, not on it. That
// keeps an aircraft clear at flying distance, and far trees stand in it. One curve for land and sky, so they meet.
float openrc_mist_through(float oa_depth, float oa_thin) {
	return exp(-oa_depth * oa_depth / (oa_depth + oa_thin));
}

// To a point `oa_path` metres away. `oa_rise`: height gained per metre.
float openrc_mist_to_point(vec4 oa_mist, float oa_eye, float oa_rise, float oa_path) {
	if (oa_mist.x <= 0.0) return 1.0;
	float oa_from = oa_mist.y * max(oa_eye - oa_mist.z, 0.0);
	float oa_to = oa_mist.y * max(oa_eye + oa_rise * oa_path - oa_mist.z, 0.0);
	float oa_mean = abs(oa_to - oa_from) < 0.001 ? exp(-oa_from) : (exp(-oa_from) - exp(-oa_to)) / (oa_to - oa_from);
	return openrc_mist_through(oa_mist.x * oa_path * oa_mean, oa_mist.w);
}

float openrc_mist_to_sky(vec4 oa_mist, float oa_eye, float oa_rise) {
	if (oa_mist.x <= 0.0) return 1.0;
	return openrc_mist_through(oa_mist.x * exp(-oa_mist.y * max(oa_eye - oa_mist.z, 0.0)) / (oa_mist.y * max(oa_rise, 1e-4)), oa_mist.w);
}
#endif
