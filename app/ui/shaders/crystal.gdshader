shader_type canvas_item;
render_mode unshaded;

// UI-22-R11. Adapted from sentinelcmd's CC0 Liquid Glass UI (rounded mask/edge)
// and DimensionAlmios' MIT Shine Sweep (projected glint). See LICENSE.txt.
// Explicit event-driven progress; no wall clock, screen copy, textures or background blur.
global uniform bool openrc_glass_simple;

uniform vec2 rect_size = vec2(320.0, 56.0);
uniform float corner_radius = 7.0;
uniform vec4 base_color : source_color = vec4(0.031, 0.161, 0.059, 0.86);
uniform vec4 crystal_color : source_color = vec4(0.769, 1.0, 0.702, 1.0);
uniform vec4 emission_color : source_color = vec4(0.239, 1.0, 0.039, 1.0);
uniform float primary = 1.0;
uniform float energy = 0.0;
uniform float shine_progress = -1.0;
uniform float press_depth = 0.0;
uniform float disabled = 0.0;
uniform vec2 pointer_uv = vec2(0.5);
uniform float confirmation = 0.0;
// Independent optical controls: thin glass can retain a bright, restrained rim.
uniform float edge_width : hint_range(0.2, 1.0) = 0.52;
uniform float edge_strength : hint_range(0.0, 1.2) = 0.82;
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.48;
uniform float glint_strength : hint_range(0.0, 1.0) = 0.65;
// Preserve the menu's green ceiling by default; semantic glass can bound its own tint.
uniform vec3 well_ceiling = vec3(0.10, 0.30, 0.10);
varying vec4 vertex_tint;

const vec2 DIAG_DIR = vec2(0.9286646, 0.3709205); // (cos(0.38), sin(0.38))
const vec2 KEY_DIR = vec2(-0.45, -0.893);
const vec2 RET_DIR = vec2(0.30, 0.954);
const vec3 KEY_3D = vec3(-0.38, -0.78, 0.497); // normalized upper-left front light

void vertex() {
	vertex_tint = COLOR;
}

float rounded_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// Analytic contour normal: stable on straight edges and rounded corners at any UI scale.
vec2 contour_normal(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	vec2 corner = max(q, vec2(0.0));
	float corner_length = length(corner);
	vec2 axis = q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
	return (corner_length > 0.0001 ? corner / max(corner_length, 0.0001) : axis) * sign(p);
}

// Fast algebraic bell replacing transcendental exp(-d * d) calls.
float fast_bell(float d) {
	float inv = 1.0 / (1.0 + d * d);
	return inv * inv;
}

// Zero-trig smooth wave for poured-glass internal striae.
float tri_wave(float x) {
	float t = abs(fract(x) * 2.0 - 1.0);
	return t * t * (3.0 - 2.0 * t);
}

// 5-op polynomial hash for subtle crystalline micro-grain (zero texture VRAM).
float glass_grain(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Shared by panel sweeps and button engagement, evaluated only when shine_progress > -0.5.
float projected_shine(float diagonal, float shine_aa) {
	float distance_to_shine = abs(diagonal - shine_progress);
	float soft = 1.0 - smoothstep(0.0, 0.12, distance_to_shine);
	float hard = 1.0 - smoothstep(max(0.012 - shine_aa, 0.0), 0.012 + shine_aa, distance_to_shine);
	return mix(soft, hard, 0.24);
}

void fragment() {
	vec2 half_size = max(rect_size * 0.5, vec2(1.0));
	float radius = min(corner_radius, min(half_size.x, half_size.y));
	vec2 p = (UV - 0.5) * rect_size;
	float sdf = rounded_box(p, half_size, radius);
	float aa = max(fwidth(sdf), 0.6);
	if (sdf > aa) {
		discard;
	}
	float mask = 1.0 - smoothstep(-aa, aa, sdf);
	float depth = max(-sdf, 0.0);
	vec3 body = base_color.rgb;
	float opacity = base_color.a;

	if (openrc_glass_simple) {
		// Low-end / simple generic glass mode: minimal ALU, no animated shine/pointer caustics.
		if (primary < -0.5) {
			if (disabled < 0.5 && (energy > 0.001 || confirmation > 0.001)) {
				float lip = 1.0 - smoothstep(0.8, 2.5, depth);
				float response = energy * 0.12 + confirmation * 0.20;
				body = mix(body, emission_color.rgb, lip * response);
				opacity = max(opacity, lip * response);
			}
		} else if (primary < 0.5) {
			float lip = 1.0 - smoothstep(0.8, 2.4, depth);
			body += crystal_color.rgb * (1.0 - UV.y) * 0.022;
			body = mix(body, crystal_color.rgb, lip * (0.04 + (1.0 - UV.y) * 0.05));
		} else if (disabled < 0.5) {
			float lip = 1.0 - smoothstep(0.6, 3.2, depth);
			body *= 0.84 + 0.16 * (1.0 - UV.y);
			body += mix(crystal_color.rgb, emission_color.rgb, 0.55) * lip * (0.26 + energy * 0.14 + confirmation * 0.16) * edge_strength;
			body *= 1.0 - press_depth * 0.12;
			body = mix(body, min(body, well_ceiling), smoothstep(6.0, 9.0, depth));
			opacity = mix(base_color.a, min(base_color.a + 0.16, 1.0), lip);
		}
	} else {
		float diagonal = dot(UV, DIAG_DIR);
		float shine_aa = 1.4 / max(min(rect_size.x, rect_size.y), 1.0);

		if (primary < -0.5) {
			// Secondary actions keep their native neutral fill. Feedback stays on the rim.
			if (disabled < 0.5 && (energy > 0.001 || confirmation > 0.001)) {
				float lip = 1.0 - smoothstep(1.0, 2.5, depth);
				float shine = (energy > 0.001 && shine_progress > -0.5) ? projected_shine(diagonal, shine_aa) : 0.0;
				float response = energy * shine * 0.10 + confirmation * 0.22;
				body = mix(body, emission_color.rgb, lip * response);
				opacity = max(opacity, lip * response);
			}
		} else if (primary < 0.5 || disabled < 0.5) {
			// Contour lighting belongs to panels and enabled glass, never secondary actions.
			float one_minus_y = 1.0 - UV.y;
			float light = one_minus_y * one_minus_y;
			float reflection = 1.0 - smoothstep(0.0, 0.36, abs(diagonal - 0.26));
			vec2 normal = contour_normal(p, half_size, radius);
			float k0 = max(dot(normal, KEY_DIR), 0.0);
			float key_light = k0 * k0;
			float r0 = max(dot(normal, RET_DIR), 0.0);
			float r2 = r0 * r0;
			float return_light = r2 * r2;
			float shine = (shine_progress > -0.5 && (primary < 0.5 || energy > 0.001))
				? projected_shine(diagonal, shine_aa)
				: 0.0;

			if (primary < 0.5) {
				// Neutral panels bypass the extra fluorescent-wall/reflection work.
				float bevel = 1.0 - smoothstep(1.0, 2.5, depth);
				float edge_light = bevel * (0.12 + key_light * 0.64 + return_light * 0.24);
				body += crystal_color.rgb * (light * 0.012 + reflection * 0.006);
				body = mix(body, crystal_color.rgb, edge_light * 0.09);
				body += crystal_color.rgb * shine * 0.025;
			} else {
				// Advanced comic-book nuclear glass: sculptural 3D beveled uranium rim,
				// deep dark obsidian-emerald core, refracted gloss ribbons & micro-inclusions.
				float rim_depth = depth / edge_width;
				float rim_aa = aa / edge_width;
				float bevel = 1.0 - smoothstep(0.8, 10.2, rim_depth);
				float bevel_t = clamp(1.0 - rim_depth / 9.8, 0.0, 1.0);
				float bevel_slope = bevel_t * bevel_t;
				float bevel_z = sqrt(max(1.0 - bevel_slope * bevel_slope, 0.04));
				vec3 n3 = vec3(normal * bevel_slope, bevel_z);
				float fresnel = (1.0 - bevel_z) * (1.0 - bevel_z);

				vec2 p_lit = p - vec2(0.0, press_depth * 1.4);
				vec2 p_shift = energy > 0.001 ? (pointer_uv - vec2(0.5)) * (0.045 * energy) : vec2(0.0);

				// Deep dark core with domain-warped striae, sparkling inclusions & micro-grain.
				float core_depth = smoothstep(2.0, 15.0, depth);
				float w1 = tri_wave(p.x * 0.017 + p.y * 0.026);
				float striae = tri_wave(p.x * -0.012 + p.y * 0.039 + w1 * 0.42);
				float grain = glass_grain(floor(p)) - 0.5;
				float speck = glass_grain(floor(p * 0.42));
				body *= mix(0.90, 0.44, core_depth) + light * 0.20;
				body += emission_color.rgb * (0.022 + striae * 0.036 + reflection * 0.022) * (1.0 - core_depth * 0.40);
				body += emission_color.rgb * grain * (0.010 + bevel * 0.032);

				// Sharp inner dark refraction groove separates the thick 3D bevel from the lens well.
				float inner_groove = fast_bell((rim_depth - 7.4) / 1.6);
				body *= 1.0 - inner_groove * 0.44;

				// Refracted comic-book gloss ribbons + curved upper-dome glass meniscus.
				float y_off = UV.y - 0.5;
				float refracted_diag = diagonal + (y_off * y_off) * 0.12
					+ dot(n3.xy, vec2(0.055, -0.045)) - dot(p_shift, DIAG_DIR);
				float folded_reflection = 1.0 - smoothstep(0.003, 0.042, abs(refracted_diag - 0.29));
				float reflection_echo = 1.0 - smoothstep(0.001, 0.007, abs(refracted_diag - 0.355));
				float secondary_slash = (1.0 - smoothstep(0.002, 0.014, abs(refracted_diag - 0.72))) * 0.45;
				vec3 gloss_tint = mix(emission_color.rgb, crystal_color.rgb, 0.44);
				body += gloss_tint * (folded_reflection * 0.175 + reflection_echo * 0.070 + secondary_slash * 0.055) * reflection_strength;

				float dx = UV.x - 0.42;
				float face_arc = UV.y - 0.055 * (1.0 - dx * dx * 2.6);
				float meniscus = smoothstep(0.30, 0.08, face_arc) * 0.065 + fast_bell((face_arc - 0.14) / 0.08) * 0.11;
				body += gloss_tint * meniscus * (1.0 + energy * 0.22) * reflection_strength;
				body *= 1.0 - press_depth * 0.16;

				// Dual-wall 3D parallax depth and directional uranium bevel fluorescence.
				float lower_edge = smoothstep(0.45, 0.95, UV.y);
				float one_minus_x = 1.0 - UV.x;
				float key_falloff = 0.35 + 0.65 * (one_minus_x * one_minus_x);
				float return_falloff = 0.35 + 0.65 * (UV.x * UV.x);
				float wall = fast_bell((rim_depth - 3.2) / 2.7);
				float outer_catch = 1.0 - smoothstep(0.26, 0.30 + rim_aa, abs(rim_depth - 1.15));
				float inner_catch = 1.0 - smoothstep(0.26, 0.30 + rim_aa, abs(rim_depth - 5.9));

				float rear_sdf = rounded_box(
					p_lit - vec2(0.5 * edge_width, 2.4 * edge_width),
					max(half_size - vec2(3.1 * edge_width), vec2(0.5)),
					max(radius - 3.1 * edge_width, 0.0)
				);
				float rear_catch = 1.0 - smoothstep(0.20, 0.45 + aa, abs(rear_sdf));
				float rear_pool = (1.0 - smoothstep(0.0, 5.2, max(-rear_sdf, 0.0))) * smoothstep(0.48, 0.96, UV.y);

				float inclusion = smoothstep(0.965, 0.995, speck) * bevel * (0.28 + 0.32 * wall);
				float wall_tex = 0.84 + 0.32 * striae;
				float light_path = 0.24 + key_light * key_falloff * 0.66 + return_light * return_falloff * 0.44;
				float fluorescence = wall * wall_tex * light_path * (1.02 + energy * 0.32);
				fluorescence += outer_catch * (0.18 + key_light * key_falloff * 0.48 + fresnel * 0.18);
				fluorescence += inner_catch * (0.05 + lower_edge * return_falloff * 0.30);
				fluorescence += rear_catch * (0.09 + lower_edge * return_falloff * 0.26) + rear_pool * 0.18;
				fluorescence += fast_bell(rim_depth * 0.28) * 0.16 + inclusion;
				fluorescence *= 1.0 - press_depth * 0.22;
				body += emission_color.rgb * fluorescence * edge_strength;

				// Crisp 3D comic-book bevel highlights and upper-left / lower-right corner glints.
				float n_dot_key = max(dot(n3, KEY_3D), 0.0);
				float k2 = n_dot_key * n_dot_key;
				float k4 = k2 * k2;
				float key_sharp = k4 * k4;
				float ul = max(dot(normal, vec2(-0.7071068, -0.7071068)), 0.0);
				float ul2 = ul * ul;
				float corner_spark = (ul2 * ul2) * outer_catch;
				float lr = max(dot(normal, vec2(0.7071068, 0.7071068)), 0.0);
				float lr2 = lr * lr;
				float lr_spark = (lr2 * lr2) * outer_catch;
				body += crystal_color.rgb * (
					outer_catch * key_sharp * 0.42
					+ corner_spark * 0.56
					+ lr_spark * 0.20
					+ inner_catch * key_light * 0.15
					+ inclusion * 0.45
				) * edge_strength * (1.0 - press_depth * 0.18);

				// Sweeping interactive glint & pointer-tracked internal caustic.
				if (shine > 0.001 && energy > 0.001) {
					body += mix(crystal_color.rgb, emission_color.rgb, 0.60) * shine * energy * (0.014 + bevel * 0.50) * glint_strength;
				}
				if (energy > 0.001) {
					vec2 pointer_delta = (UV - pointer_uv) * vec2(1.0, 0.45);
					float pointer_dist = length(pointer_delta) / 0.22;
					float pointer_light = fast_bell(pointer_dist);
					body += emission_color.rgb * bevel * (pointer_light * energy * 0.16);
				}
				if (confirmation > 0.001) {
					body += mix(emission_color.rgb, crystal_color.rgb, 0.35) * bevel * (confirmation * 0.24);
				}

				// Hairline dark comic outer ink contour (< 0.85 px) to separate glass from bright skies.
				body *= mix(0.55, 1.0, smoothstep(0.0, 0.85, depth));
				// Protect the text well while retaining a broad luminous wall outside it.
				body = mix(body, min(body, well_ceiling), smoothstep(6.2, 9.2, depth));
				opacity = mix(base_color.a, 1.0, bevel * 0.95);
			}
		}
	}
	COLOR = vec4(body, mask * opacity) * vertex_tint;
}
