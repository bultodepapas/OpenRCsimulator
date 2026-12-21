// Include after cloud_field.gdshaderinc and cloud_shadow_map.gdshaderinc.
// L4c: bounded 2.5D optical-depth lighting of the existing fair-weather deck.
// Artistic estimates in noise-cell units, not a physical cloud volume. MIT.
// The shared cloud field remains the sole source of coverage and ground shadows.
vec3 cloud_relief(vec2 cells, float body, vec3 direction, vec3 light_direction,
		vec3 light_color, uint seed, float coverage, float clustering) {
	// Three increasing light-path samples approximate occlusion through a rounded
	// layer. A horizontal sun has a bounded path; zenith has no arbitrary azimuth.
	vec2 ray = light_direction.xz / max(light_direction.y, 0.28);
	// DT-MAC-06b C5b: octaves 0-2 may come from the 16-bit noise tile, octaves 3-4 stay per pixel
	// (cloud_shadow_map.gdshaderinc; exact cloud_density() when the tile is off). The silhouette stays exact.
	float near_body = cloud_detail_density(cells + ray * 0.10, seed, coverage, clustering);
	float mid_body = cloud_detail_density(cells + ray * 0.28, seed, coverage, clustering);
	float far_body = cloud_detail_density(cells + ray * 0.62, seed, coverage, clustering);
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
	if (daylight_relief > 0.0) {
		// Reuse the three light-path samples for warm exposed shoulders,
		// cool sky fill and a narrow backlit rim. Coverage stays unchanged.
		vec3 shade = vec3(0.39, 0.48, 0.62);
		float lit = clamp(transmission + 1.8 * shoulder, 0.0, 1.0);
		vec3 cloud = mix(shade, vec3(1.70, 1.58, 1.40), lit);
		cloud += vec3(1.0, 0.91, 0.78) * edge * forward * (0.24 + transmission);
		return light_color * mix(vec3(clamp(illumination + shoulder + scatter, 0.50, 1.12)), cloud, daylight_relief);
	}
	return light_color * clamp(illumination + shoulder + scatter, 0.50, 1.12);
}
