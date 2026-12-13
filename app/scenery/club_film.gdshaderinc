// Sunburst and Regatta change the dyed film. Leave the printed lettering,
// white rays, black insignia and clear areas of the source artwork intact.
uniform float stripe_center = 0.37;

vec3 club_film(vec3 color, float scheme, float station, bool blue_film) {
	float value = max(color.r, max(color.g, color.b));
	float chroma = blue_film ? color.b - color.r : color.r - color.b;
	float dye = smoothstep(0.16, 0.48, chroma / max(value, 0.01));
	vec3 base = scheme < 0.75 ? vec3(1.0, 0.49, 0.045) : vec3(0.015, 0.69, 0.73);
	vec3 trim = scheme < 0.75 ? vec3(0.78, 0.105, 0.08) : vec3(0.025, 0.20, 0.34);
	// A tapered sash and separated hairline across the inner panel. Fade
	// them out below a pixel instead of shimmering at the flight line.
	float width = max(0.002, fwidth(station));
	float d = abs(station - stripe_center);
	float sash = 1.0 - smoothstep(0.041 - width, 0.041 + width, d);
	float pin = 1.0 - smoothstep(0.009 - width, 0.009 + width, abs(d - 0.068));
	float stripe = max(sash, pin) * (1.0 - smoothstep(0.012, 0.07, width));
	if (blue_film) {
		// Preserve dark navy and carbon under the insignia. Only the tips
		// and the inner stripes get bright trim on a dark substrate.
		float bright = OUTPUT_IS_SRGB ? smoothstep(0.43, 0.68, value) : smoothstep(0.155, 0.42, value);
		float tip = smoothstep(0.92 - width, 0.92 + width, station);
		vec3 dark = mix(color, vertex_color_to_linear(base), max(tip, stripe));
		vec3 light = vertex_color_to_linear(mix(base, trim, stripe)) * value;
		return mix(color, mix(dark, light, bright), dye);
	}
	// The Twin Porter's orange tips would be indistinguishable from Sunburst.
	if (scheme < 0.75) {
		float orange = color.g / max(value, 0.01);
		base = mix(base, trim, smoothstep(0.25, 0.48, orange));
	}
	return mix(color, vertex_color_to_linear(mix(base, trim, stripe)) * value, dye);
}
