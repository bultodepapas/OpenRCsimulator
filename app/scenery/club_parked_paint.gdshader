// Factory colours come from the posed aircraft. Custom data selects two original club schemes.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying flat float scheme;
void vertex() {
	scheme = INSTANCE_CUSTOM.x;
}
void fragment() {
	vec3 color = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		color = mix(color / 12.92, pow((color + 0.055) / 1.055, vec3(2.4)), greaterThan(color, vec3(0.04045)));
	}
	if (scheme > 0.25) {
		float ink = max(color.r, max(color.g, color.b));
		float wing = abs(2.0 * UV.x - 1.0);
		float stripe = wing + 0.32 * UV.y;
		vec3 accent = scheme < 0.75 ? vec3(0.85, 0.20, 0.035) : vec3(0.025, 0.43, 0.51);
		vec3 paint = mix(vec3(0.91, 0.88, 0.76), accent, smoothstep(0.45, 0.49, stripe));
		paint = mix(paint, vec3(0.035, 0.07, 0.12), smoothstep(0.78, 0.81, stripe));
		color = mix(color, paint, smoothstep(0.06, 0.23, ink));
	}
	ALBEDO = color;
	ROUGHNESS = 0.61;
}
