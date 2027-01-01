shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

// Dynamic exhaust oil, wet rivulet sheen, and carbon soot residue projected
// onto airframe skin downstream of combustion exhaust outlets.
// Zero shader TIME: every parameter is driven solely by accepted simulation ticks.

uniform float oil_deposit = 0.0;
uniform float soot_deposit = 0.0;
uniform float wetness = 0.0;
uniform float streak_reach = 0.28;
uniform float flow_phase = 0.0;
uniform float seed = 0.0;
uniform vec3 oil_color : source_color = vec3(0.16, 0.10, 0.045);
uniform vec3 soot_color : source_color = vec3(0.055, 0.048, 0.042);
uniform float oil_roughness = 0.11;
uniform float soot_roughness = 0.86;
uniform float max_opacity = 0.84;

float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amp = 0.5;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		value += amp * vnoise(p);
		p = rot * p * 2.04 + vec2(17.1, 31.7);
		amp *= 0.5;
	}
	return value;
}

float rivulet_height(float u, float v, float s, float reach_v, float front, float end_guard, float lat_guard) {
	float jitter = (vnoise(vec2(u * 4.5 + seed * 0.7, v * 12.0 + seed)) - 0.5) * 0.08 * u;
	float vj = v + jitter;
	float rivulet = pow(smoothstep(0.32, 0.78, fbm(vec2(u * 4.5 - flow_phase * 0.45 + seed * 2.3, vj * 68.0 + seed * 7.1))), 1.35);
	float spatter = smoothstep(0.64, 0.84, vnoise(vec2(u * 58.0 + seed, vj * 92.0)));
	float tail = 1.0 - smoothstep(reach_v * 0.18, reach_v, u);
	float envelope = exp(-s * s * 1.65) * tail * front * end_guard * lat_guard;
	return envelope * (0.68 * rivulet + 0.32 * spatter);
}

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float s = v * 2.0 - 1.0;
	float skin_mask = COLOR.a;

	float reach_v = clamp(streak_reach * (0.72 + 0.42 * vnoise(vec2(v * 7.0 + seed, 1.3))), 0.14, 1.0);
	float front = smoothstep(0.0, 0.055, u);
	float tail = 1.0 - smoothstep(reach_v * 0.18, reach_v, u);
	float end_guard = 1.0 - smoothstep(0.90, 1.0, u);
	float lat_guard = 1.0 - smoothstep(0.82, 0.99, abs(s));

	float jitter = (vnoise(vec2(u * 4.5 + seed * 0.7, v * 12.0 + seed)) - 0.5) * 0.08 * u;
	float vj = v + jitter;

	float coarse = smoothstep(0.24, 0.76, fbm(vec2(u * 2.2 - flow_phase * 0.18 + seed, vj * 14.0 + seed * 3.1)));
	float fine = smoothstep(0.28, 0.74, fbm(vec2(u * 6.0 - flow_phase * 0.45 + seed * 1.7, vj * 46.0 + seed * 5.3)));
	float rivulet = pow(smoothstep(0.32, 0.78, fbm(vec2(u * 4.5 - flow_phase * 0.45 + seed * 2.3, vj * 68.0 + seed * 7.1))), 1.35);
	float spatter = smoothstep(0.64, 0.84, vnoise(vec2(u * 58.0 + seed, vj * 92.0))) * exp(-s * s * 1.15) * tail;

	float soot_profile = exp(-s * s * 4.2) * (1.0 - smoothstep(0.06, min(reach_v, 0.68), u)) * (0.55 + 0.65 * coarse);
	float oil_profile = exp(-s * s * 1.65) * tail * (0.28 + 0.72 * coarse) * (0.45 + 0.95 * rivulet);

	float oil_level = pow(clamp(oil_deposit, 0.0, 1.0), 0.78);
	float soot_level = pow(clamp(soot_deposit, 0.0, 1.0), 0.82);

	float soot_mask = clamp(soot_level * soot_profile * 1.25 * front * end_guard * lat_guard * skin_mask, 0.0, 1.0);
	float oil_mask = clamp(oil_level * (oil_profile * 1.35 + 0.42 * spatter) * front * end_guard * lat_guard * skin_mask, 0.0, 1.0);
	float wet_film = clamp(oil_mask * (0.40 + 0.60 * wetness) * (0.50 + 0.85 * rivulet), 0.0, 1.0);

	float total_alpha = clamp(1.0 - (1.0 - soot_mask * 0.86) * (1.0 - oil_mask * 0.82), 0.0, max_opacity);
	if (total_alpha < 0.004) {
		discard;
	}

	// Finite-difference tangent-space normal for glistening wet oil rivulets.
	float eps_u = 0.005;
	float eps_v = 0.007;
	float h0 = rivulet_height(u, v, s, reach_v, front, end_guard, lat_guard);
	float hu = rivulet_height(min(u + eps_u, 1.0), v, s, reach_v, front, end_guard, lat_guard);
	float hv = rivulet_height(u, min(v + eps_v, 1.0), min((v + eps_v) * 2.0 - 1.0, 1.0), reach_v, front, end_guard, lat_guard);
	float dh_du = (hu - h0) / eps_u * wet_film;
	float dh_dv = (hv - h0) / eps_v * wet_film;
	vec3 rivulet_n = normalize(vec3(-dh_du * 0.55, -dh_dv * 1.35, 1.0));
	NORMAL_MAP = rivulet_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = clamp(wetness * 1.0, 0.0, 1.0);

	float soot_share = soot_mask / max(soot_mask + oil_mask, 0.001);
	vec3 oil_toned = mix(oil_color, oil_color * 0.78, fine * 0.5);
	ALBEDO = mix(oil_toned, soot_color, soot_share);
	ROUGHNESS = mix(mix(0.40, soot_roughness, soot_share), oil_roughness, wet_film);
	METALLIC = 0.0;
	SPECULAR = mix(0.35, 0.96, wet_film);
	CLEARCOAT = clamp(wet_film * 1.0, 0.0, 1.0);
	CLEARCOAT_ROUGHNESS = mix(0.18, 0.05, wetness);
	ALPHA = total_alpha;
}
