shader_type spatial;
render_mode depth_prepass_alpha, specular_schlick_ggx;

// Front/rear filter glass, clear acrylic end caps and the coated FPV lens.
// Only passive surfaces use this shader. The emitters retain their power state.
uniform int part;

varying vec3 mm;

void vertex() {
	mm = VERTEX * 1000.0;
}

void fragment() {
	float grazing = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float rim = pow(grazing, 5.0);
	vec3 tint = part == 1 ? vec3(0.012, 0.58, 0.49) : vec3(0.96, 0.30, 0.045);
	if (part == 3) {
		tint = vec3(0.79, 0.92, 0.97);
	} else if (part == 4) {
		tint = mix(vec3(0.013, 0.092, 0.145), vec3(0.32, 0.08, 0.48), grazing);
	}
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normalize(NORMAL));
	float glint = 1.0 - smoothstep(0.0, 0.12, abs(ray.y - 0.22));
	// The ION shares a material across the protective cheeks and flexible retainers.
	bool guard = part == 5 && mm.z < -34.0 && abs(mm.x) < 19.0 && mm.y > 8.5;
	if (part == 5) {
		tint = guard ? vec3(0.016, 0.32, 0.31) : vec3(0.006, 0.075, 0.072);
	}
	vec3 glass = mix(tint, vec3(0.92, 0.98, 1.0), 0.65 * rim + (OUTPUT_IS_SRGB ? 0.28 * glint : 0.0));
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(glass) : glass;
	ROUGHNESS = part == 3 ? 0.14 : 0.068;
	SPECULAR = part == 3 ? 0.48 : 0.53;
	ALPHA = mix(part == 3 ? 0.19 : (part == 4 ? 0.62 : 0.46), 0.95, rim);
	if (part == 5 && !guard) {
		ALBEDO = OUTPUT_IS_SRGB ? sqrt(tint) : tint;
		ROUGHNESS = 0.45;
		ALPHA = 1.0;
	}
}
