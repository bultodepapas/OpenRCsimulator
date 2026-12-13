// Authored film atlas, with the club's removable stripes on painted surfaces only.
shader_type spatial;
uniform sampler2D covering : source_color, filter_linear_mipmap_anisotropic;
uniform float roughness;
varying vec3 local_position;
varying flat float paint;

void vertex() {
	local_position = VERTEX;
	paint = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec3 color = texture(covering, UV).rgb;
	if (paint > 0.25) {
		float span = abs(local_position.x) + 0.14 * local_position.z;
		float band = smoothstep(0.42, 0.425, span) * (1.0 - smoothstep(0.60, 0.605, span));
		float edge = smoothstep(0.53, 0.535, span) * (1.0 - smoothstep(0.555, 0.56, span));
		float tail = smoothstep(0.45, 0.455, local_position.z) * (1.0 - smoothstep(0.51, 0.515, local_position.z));
		vec3 stripe = paint < 0.75 ? vec3(0.91, 0.25, 0.025) : vec3(0.015, 0.36, 0.43);
		color = mix(color, mix(stripe, vec3(0.94, 0.89, 0.71), edge), max(band, tail));
	}
	ALBEDO = color;
	ROUGHNESS = roughness;
}
