shader_type spatial;
render_mode cull_disabled;

// The GP123 under the crystal cowl. Its vertex colour is base colour times baked occlusion, so most of it sits near
// 0.05 and read as a black lump. Black parts are paint and anodising, not dark metal: only the light greys are bare.
void fragment() {
	float light = dot(COLOR.rgb, vec3(0.333));
	float tint = max(COLOR.r, COLOR.b) - min(COLOR.r, COLOR.b);
	float bare = smoothstep(0.17, 0.32, light) * (1.0 - smoothstep(0.1, 0.3, tint));
	vec3 colour = pow(COLOR.rgb, vec3(0.8));
	ALBEDO = OUTPUT_IS_SRGB ? pow(colour, vec3(1.0 / 2.2)) : colour;
	METALLIC = 0.85 * bare;
	ROUGHNESS = mix(0.40, 0.34, bare);
	SPECULAR = 0.55;
}
