// Included in fragment(). Keep ALPHA in the caller for projected shadows.
	vec2 uv = panel_uv();
	vec2 ratio = cut.x == 1.0 ? vec2(2.5 * cut.w, 1.0) : vec2(cut.x == 0.0 ? 9.82 : 1.25, 1.0);
	float metal = 0.02;
	float gloss = 0.35;
	vec4 paint = decoration(uv, ratio, metal, gloss);
	ALBEDO = paint.rgb;
	METALLIC = metal;
	ROUGHNESS = max(0.105, gloss - film_polish((neutral.x + 1.45) * 0.206));
	if (high_detail) {
		CLEARCOAT = mix(0.195, 0.08, metal);
		CLEARCOAT_ROUGHNESS = 0.225;
	}
