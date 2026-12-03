shader_type spatial;

uniform sampler2D aerial : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D pebbles : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sward : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 aerial_tint : source_color = vec4(0.61, 0.62, 0.61, 1.0);
varying vec2 ground_m;

void vertex() {
	ground_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec3 street = texture(aerial, UV).rgb * aerial_tint.rgb;
	vec2 p = ground_m;
	// The narrow east-bank gravel bench grades into the aerial survey beyond both approaches.
	float terrace = smoothstep(-137.0, -112.0, p.x) * (1.0 - smoothstep(109.0, 133.0, p.x))
			* smoothstep(-48.0, -42.0, p.y) * (1.0 - smoothstep(-1.0, 3.0, p.y));
	vec3 stones = texture(pebbles, p * 0.62).rgb;
	float fine = texture(sward, p * 0.39).g;
	float patches = smoothstep(0.12, 0.48, texture(sward, p / 15.0).g);
	vec3 shingle = mix(vec3(0.43, 0.42, 0.38), vec3(0.78, 0.74, 0.66), stones.r);
	shingle *= 0.79 + 0.62 * stones.g;
	vec3 growth = vec3(0.42, 0.43, 0.29) * (0.80 + fine * 1.2);
	ALBEDO = mix(street, mix(shingle, growth, patches * 0.48), terrace);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
