shader_type spatial;

uniform sampler2D sward : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 half_extent = vec2(70.0, 7.0);
varying vec2 ground_m;

void vertex() {
	ground_m = VERTEX.xz;
}

void fragment() {
	vec2 p = ground_m;
	vec2 edge = half_extent - abs(p);
	float inside = min(edge.x, edge.y);
	vec3 grass = texture(sward, p / 2.1).rgb;
	vec3 earth = texture(soil, p / 3.2).rgb;
	float mottling = texture(sward, p / 10.3 + vec2(0.42)).g;
	float fringe = 0.28 * sin(p.x * 0.43) + 0.17 * sin(p.y * 1.3) + (mottling - 0.10) * 0.8;
	if (inside < -0.85 - fringe) {
		discard;
	}
	float worn = exp(-abs(p.y) * 0.48) * (0.10 + 0.11 * cos(p.x * 0.15));
	float verge = (1.0 - smoothstep(-0.7, 0.8, inside)) * 0.46;
	float mow = 0.96 + 0.04 * sin(p.x * 1.05);
	// Sun-bleached grass on the gravel terrace, with aggregate visible near its margins.
	vec3 blades = vec3(0.285, 0.31, 0.185) * (0.68 + grass.g * 2.3 + mottling * 0.75);
	vec3 aggregate = vec3(0.34, 0.31, 0.23) * (0.70 + earth.r * 1.9);
	ALBEDO = mix(blades, aggregate, clamp(0.25 + worn + verge + 0.18 * mottling, 0.0, 1.0)) * mow;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
