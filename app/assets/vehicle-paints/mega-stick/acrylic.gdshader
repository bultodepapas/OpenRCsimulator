shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

// Selectors 26–28. Clear resin shares one mesh with opaque tires and fittings.
uniform mat4 paint_to_pivot;
uniform float diameter;
uniform float mesh_y_min;
uniform int part;
uniform vec3 base_color : source_color;
uniform bool fine_detail;
uniform bool high_detail;
varying vec3 pivot;

void vertex() {
	pivot = (paint_to_pivot * vec4(VERTEX, 1.0)).xyz;
	if (part == 57) {
		vec3 delta = abs(COLOR.rgb - vec3(0.6));
		bool strap = max(max(delta.r, delta.g), delta.b) < 0.005;
		COLOR.a = (strap || all(greaterThan(COLOR.rgb, vec3(0.99)))) ? 1.0 : 0.0;
		pivot.y = (VERTEX.y - mesh_y_min) / max(diameter, 0.0001);
	}
}

void fragment() {
	float rim = 1.0 - abs(dot(VIEW, NORMAL));
	ALBEDO = vec3(0.47, 0.69, 0.79) + 0.18 * rim * rim;
	ROUGHNESS = high_detail ? 0.144 : 0.213;
	ALPHA = 0.39 + 0.58 * rim * rim;
	if (part >= 70) {
		bool tail = part >= 90;
		float r = length(pivot.yz) / (tail ? 0.02369 : diameter * 0.5);
		float aa = max(fwidth(r), 0.01);
		float bead = part == 78 ? 0.55 : 0.48;
		float tire = smoothstep(bead-aa, bead+aa, r);
		float axle = 1.0 - smoothstep(0.09-aa, 0.09+aa, r);
		if (fine_detail) { ALPHA += 0.28 * (1.0 - smoothstep(0.008, 0.028+aa, abs(r-0.34))); }
		ALBEDO = mix(mix(ALBEDO, vec3(0.28), axle), vec3(0.012,0.014,0.018), tire);
		ALPHA = mix(ALPHA, 1.0, max(tire, axle));
		ROUGHNESS = mix(ROUGHNESS, part == 78 ? 0.62 : 0.756, tire);
		if (tail && r > 1.07) { ALBEDO = vec3(0.29); METALLIC = 0.43; ROUGHNESS = 0.33; }
	} else if (part == 57 && COLOR.a < 0.5) {
		ALBEDO = COLOR.rgb;
		METALLIC = 0.39;
		ROUGHNESS = 0.42;
		ALPHA = 1.0;
	} else {
		ALBEDO = base_color + 0.18 * rim * rim;
		if (fine_detail && part < 40) {
			ALPHA += 0.31 * (1.0 - smoothstep(0.002, 0.005, abs(pivot.x - 0.031)));
		}
	}
	ALPHA = min(ALPHA, 1.0);
}
