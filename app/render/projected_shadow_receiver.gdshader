shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D mask : source_color, filter_linear, repeat_disable;
uniform float opacity = 0.5;
uniform float blur_uv = 0.01;

// Negative selects the original fixed kernel for scenery and authored proxies.
uniform float root_clearance = -1.0;

void fragment() {
	// The existing outer six taps double as a blocker search outside the
	// silhouette. A covered centre owns its edge even below a higher wing.
	vec4 centre = texture(mask, UV);
	vec2 ring = vec2(0.0);
	vec2 axis = vec2(1.0, 0.0);
	mat2 turn = mat2(vec2(0.5, 0.8660254), vec2(-0.8660254, 0.5));
	for (int i = 0; i < 6; i++) {
		ring += texture(mask, UV + axis * blur_uv).ra;
		axis = turn * axis;
	}
	float spread = 1.0;
	if (root_clearance >= 0.0 && root_clearance < 2.5) {
		float nearby = ring.x / max(ring.y, 0.001);
		float encoded = mix(nearby, centre.r / max(centre.a, 0.001), centre.a);
		float gap = root_clearance + 4.0 * (encoded - 0.5);
		// Artistic transition from tyre/skid contact to the full altitude cue.
		spread = smoothstep(0.015, 0.45, gap);
	}
	float inner = min(blur_uv * 0.45, 0.65 / float(textureSize(mask, 0).x));
	float radius = mix(inner, blur_uv * 0.45, spread);
	float coverage = centre.a * (0.52 - 0.32 * spread) + ring.y * (0.32 / 6.0) * spread;
	for (int i = 0; i < 6; i++) {
		coverage += texture(mask, UV + axis * radius).a * 0.08;
		axis = turn * axis;
	}
	ALBEDO = vec3(0.0);
	ALPHA = coverage * opacity;
}
