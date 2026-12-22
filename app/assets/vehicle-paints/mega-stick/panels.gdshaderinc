// Early wraps, an original winter embroidery and the V77–82 metal series.
vec4 decoration(vec2 uv, vec2 ratio, inout float metal, inout float gloss) {
	float u = uv.x;
	float v = uv.y;
	bool body = cut.x == 0.0;
	float sweep = u + (body ? 0.075 : 0.23) * (v - 0.5);
	vec3 c = base_color;
	if (part >= 14) {
		metal = 0.69;
		gloss = 0.21;
		if (body && part >= 15) {
			vec2 sheet = uv * vec2(part >= 17 ? 11.0 : 6.0, 2.0);
			vec2 seam = abs(fract(sheet + 0.5) - 0.5);
			float line = min(seam.x, seam.y);
			float panel = part >= 17 ? fill_shape(0.39 - u) : 1.0;
			if (part >= 16) { panel = max(panel, fill_shape(v - 0.77)); }
			c *= 1.0 - 0.26 * panel * stripe(line, 0.013);
			if (fine_detail) {
				vec2 rivet = vec2(seam.x - 0.05, fract(sheet.y * 5.0) - 0.5);
				float dot_mask = disc_mark(rivet * vec2(4.0, 1.0), 0.093);
				c *= 1.0 - panel * dot_mask * 0.43;
				gloss += panel * (0.058 + 0.14 * dot_mask);
			}
			if (part >= 16) { c *= 1.0 - 0.19 * stripe(v - 0.81, 0.021) * stripe(u - 0.21, 0.18); }
		}
		return vec4(c, 1.0);
	}
	if (part == 13) {
		gloss = 0.56;
		float hem = v - 0.72 - 0.05 * sin(uv.x * 31.416);
		c = mix(vec3(0.089, 0.328, 0.025), SCARLET, fill_shape(hem));
		if (cut.x >= 2.0) { c = SCARLET; }
		c = mix(c, MILK, stripe(hem, 0.049));
		vec2 tile = uv * ratio * 2.0;
		c = mix(c, MILK, star_mark(fract(tile) - 0.5, 0.28));
		if (fine_detail) { c = mix(c, SUN, stripe(hem + 0.09, 0.009)); }
		return vec4(c, 1.0);
	}
	if (part == 5) {
		metal = 0.42;
		c = mix(vec3(0.68,0.71,0.74), NAVAL, fill_shape(sweep - 0.62));
		c = mix(c, SCARLET, stripe(sweep - 0.57, 0.036));
		c = mix(c, MILK, star_mark((uv - vec2(0.77,0.49)) * ratio, 0.234));
	} else {
		if (underside > 0.0) { c *= 0.45; }
		float band = body ? v + 0.18 * u - 0.53 : sweep - 0.8;
		c = mix(c, MILK, stripe(band, 0.125));
		c = mix(c, part == 4 ? SCARLET : INK, stripe(band, 0.079));
		if (fine_detail) { c = mix(c, SUN, stripe(abs(band) - 0.144, 0.009)); }
	}
	return vec4(c, part == 1 && underside > 0.0 ? 0.43 : 1.0);
}
