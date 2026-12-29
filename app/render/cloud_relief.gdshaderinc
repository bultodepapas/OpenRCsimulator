// Include after cloud_field.gdshaderinc and cloud_shadow_map.gdshaderinc.
// L4c: bounded 2.5D optical-depth lighting of the existing fair-weather deck.
// Artistic estimates in noise-cell units, not a physical cloud volume. MIT.
// The shared cloud field remains the sole source of coverage and ground shadows.
float low_sun_weight(vec3 light_direction) {
	return 1.0 - smoothstep(0.14, 0.47, light_direction.y);
}

vec3 cloud_relief(vec2 cells, float body, vec3 direction, vec3 light_direction,
		vec3 light_color, uint seed, float coverage, float clustering, bool tiled_relief, float cumulus_day) {
	// Three increasing light-path samples approximate occlusion through a rounded
	// layer. A horizontal sun has a bounded path; zenith has no arbitrary azimuth.
	vec2 ray = light_direction.xz / max(light_direction.y, 0.28);
	// Reuse the full density tile for all three samples when shading a cached deck.
	// Classic keeps its original fine noise around the sun, at twilight and in the cubemap.
	float near_body;
	float mid_body;
	float far_body;
	if (tiled_relief) {
		near_body = cloud_layer_tile_density(cells + ray * 0.10, seed, coverage, clustering);
		mid_body = cloud_layer_tile_density(cells + ray * 0.28, seed, coverage, clustering);
		far_body = cloud_layer_tile_density(cells + ray * 0.62, seed, coverage, clustering);
	} else {
		near_body = cloud_detail_density(cells + ray * 0.10, seed, coverage, clustering);
		mid_body = cloud_detail_density(cells + ray * 0.28, seed, coverage, clustering);
		far_body = cloud_detail_density(cells + ray * 0.62, seed, coverage, clustering);
	}
	float optical_depth = 0.65 * near_body + 0.45 * mid_body + 0.25 * far_body;
	float transmission = exp(-1.6 * optical_depth);
	// Ambient multiple-scattering floor keeps the aircraft background readable.
	float illumination = 0.62 + 0.38 * transmission;
	// Density differences reveal the sunward shoulders without differentiating
	// screen pixels (which would make shape depend on FOV and viewport size).
	float shoulder = clamp((body - near_body) * 1.5, -0.12, 0.20);
	float forward = pow(max(dot(direction, light_direction), 0.0), 12.0);
	float edge = 4.0 * body * (1.0 - body);
	float scatter = 0.12 * edge * forward * transmission;
	vec3 base = vec3(clamp(illumination + shoulder + scatter, 0.50, 1.12));
	// A thick core facing away from the sun sees more blue sky than direct
	// light. Keep thin edges neutral. Use the existing light path so colour
	// cannot move the silhouette, change its shadow or add another noise tap.
	float sheltered = body * (1.0 - transmission) * (1.0 - max(shoulder, 0.0) * 4.0);
	base *= mix(vec3(1.0), vec3(0.61, 0.75, 0.94), cumulus_day * sheltered);
	if (daylight_relief > 0.0) {
		// Reuse the three light-path samples for warm exposed shoulders,
		// cool sky fill and a narrow backlit rim. Coverage stays unchanged.
		float low = low_sun_weight(light_direction);
		vec3 shade = mix(vec3(0.27, 0.36, 0.51), vec3(0.31, 0.23, 0.29), low);
		vec3 beam = mix(vec3(1.0, 0.94, 0.86), vec3(1.0, 0.51, 0.22), low);
		float lit = clamp(transmission + 1.8 * shoulder, 0.0, 1.0);
		vec3 cloud = mix(shade, 1.70 * beam, lit);
		cloud += beam * edge * forward * (0.45 + transmission);
		return light_color * mix(base, cloud, daylight_relief);
	}
	return light_color * base;
}

// As the projected deck flattens, sample just its broadest octave towards
// the light. Fine shadow taps on distant wisps would shimmer in a pan.
vec3 cloud_bank(vec2 cells, vec3 direction, vec3 light_direction, uint seed) {
	// Fade variance before the base cells themselves become subpixel.
	float lit = 0.5;
	if (direction.y > 0.12) {
		float depth = cloud_field_value_noise(cells + light_direction.xz * 0.55,
				ivec2(CLOUD_FIELD_PERIOD), seed);
		lit = mix(lit, 1.0 - smoothstep(0.15, 0.85, depth), smoothstep(0.12, 0.24, direction.y));
	}
	float low = low_sun_weight(light_direction);
	float forward = pow(max(dot(direction, light_direction), 0.0), 8.0);
	vec3 shade = mix(vec3(0.48, 0.59, 0.73), vec3(0.41, 0.30, 0.34), low);
	vec3 beam = mix(vec3(1.42, 1.37, 1.28), vec3(1.65, 0.70, 0.27), low);
	return mix(shade, beam, lit * (0.75 + 0.25 * forward));
}
