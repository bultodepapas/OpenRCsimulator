// SC-26: what the flat layers of the club property share (ground_strip.gdshader, meadow_ground.gdshader).

vec3 authored(vec3 srgb) {
	return OUTPUT_IS_SRGB ? srgb : srgb * (srgb * (0.305306011 * srgb + 0.682171111) + 0.012522878);
}

// Brightness of a photograph as a share of its own mean, close to how it looks on screen in every renderer.
float shade_of(vec3 rgb, float mean_srgb) {
	float v = dot(rgb, vec3(0.3, 0.6, 0.1));
	return (OUTPUT_IS_SRGB ? v : sqrt(v) * 1.08) / mean_srgb;
}

// Patches from the soft low mips of the soil photograph, about -1 to 1.
float patches(sampler2D soil, vec2 uv, float level) {
	return clamp((shade_of(textureLod(soil, uv, level).rgb, 0.334) - 1.0) * 14.0, -1.0, 1.0);
}

// The countryside's depth offset, so flat layers stay apart from the air. A higher `order` lies on top.
vec4 lifted(vec4 view_position, float order) {
	float offset_m = min(6.0, view_position.z * view_position.z * 0.0000015) * order;
	view_position.xyz *= max(0.0, 1.0 - offset_m / max(length(view_position.xyz), 0.01));
	return view_position;
}
