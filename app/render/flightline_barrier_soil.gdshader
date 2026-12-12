shader_type spatial;
render_mode blend_mix, depth_draw_never;
uniform sampler2D soil_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 ground_m;
void vertex() {
	ground_m = VERTEX.xz;
}
void fragment() {
	if (COLOR.r < 0.5) {
		ALBEDO = texture(concrete_color, ground_m / vec2(1.10, 0.55)).rgb * vec3(0.69, 0.65, 0.57);
		ALPHA = COLOR.a;
	} else {
		vec3 soil = texture(soil_color, ground_m * 3.0).rgb;
		ALBEDO = soil * vec3(0.85, 0.81, 0.71);
		ALPHA = COLOR.a * 0.80;
	}
	ROUGHNESS = 0.95;
}
