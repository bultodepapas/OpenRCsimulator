shader_type spatial;
render_mode cull_disabled;

// The rotating axes are the local X axes of the prop and wheel pivots.
uniform mat4 paint_to_pivot;
uniform float diameter;
uniform int part;
varying vec3 pivot;

void vertex() {
	pivot = (paint_to_pivot * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float radius = length(pivot.yz);
	vec3 cyan = vec3(0.02315, 0.3467, 0.41789);
	if (part == 0) {
		float tip = smoothstep(0.085, 0.128, pivot.x);
		float stripe = 1.0 - smoothstep(0.001, 0.004, abs(pivot.x - 0.068));
		ALBEDO = mix(mix(vec3(0.00273, 0.01681, 0.03071), vec3(0.21953, 0.56471, 0.67244), tip), cyan, stripe);
		METALLIC = 0.18;
		ROUGHNESS = 0.249;
	} else {
		float r = 2.0 * radius / diameter;
		float aa = max(fwidth(r), 0.012);
		float tire = smoothstep(0.48 - aa, 0.48 + aa, r);
		vec3 hub = mix(vec3(0.03434, 0.06125, 0.08866), cyan, 1.0 - smoothstep(0.02, 0.02 + aa, abs(r - 0.39)));
		ALBEDO = mix(hub, vec3(0.00273, 0.00478, 0.00972), tire);
		METALLIC = 0.13 * (1.0 - tire);
		ROUGHNESS = mix(0.34, 0.76, tire);
	}
}
