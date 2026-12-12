shader_type spatial;
render_mode cull_disabled;

uniform sampler2D clumps : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec4 leaf = texture(clumps, UV);
	ALBEDO = leaf.rgb * COLOR.rgb;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	// Both faces represent a volume of leaves, including when seen from above.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 0.96;
	SPECULAR = 0.05;
}
