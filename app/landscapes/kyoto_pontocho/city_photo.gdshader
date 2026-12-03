shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;

void fragment() {
	// Lift shadows already present in the municipal photographs before scene lighting adds its own.
	vec3 photo = texture(atlas, UV).rgb;
	vec3 lifted = pow(photo, vec3(0.76));
	ALBEDO = lifted * (OUTPUT_IS_SRGB ? 0.81 : 0.65);
	ROUGHNESS = 1.0;
}
