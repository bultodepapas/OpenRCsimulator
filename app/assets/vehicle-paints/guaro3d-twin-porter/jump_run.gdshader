shader_type spatial;

// "Jumper RC · Jump Run": the Twin Porter as a drop-zone jump ship. The delivered CAD UVs
// overlap and repeat, so the scheme is drawn in the mesh's rest frame (metres, nose -Z,
// right +X, up +Y). Decals are projected per face side: the right flank reads toward the
// nose, the left toward the tail, the upper wing from above and the lower wing from the
// ground, so no lettering is mirrored. Atlas cells come from
// tools/skins/build_twin_porter_jumper.py; keep the RECT_* values equal to its constants.
uniform mat4 paint_to_model;
uniform int part = 0; // body, wing, nacelle, fin, tailplane, brace, gear, wheel
uniform bool fine_detail = true;
uniform sampler2D decals : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 white : source_color = vec4(0.955, 0.955, 0.945, 1.0);
uniform vec4 red : source_color = vec4(0.702, 0.118, 0.137, 1.0); // #b31e23, the logo's own red
uniform vec4 charcoal : source_color = vec4(0.17, 0.18, 0.205, 1.0);
uniform vec4 glass_dark : source_color = vec4(0.030, 0.040, 0.055, 1.0);
uniform vec4 glass_sheen : source_color = vec4(0.22, 0.28, 0.33, 1.0);
uniform vec4 alloy : source_color = vec4(0.42, 0.44, 0.46, 1.0);

const vec2 ATLAS = vec2(2048.0, 1024.0);
const vec4 RECT_LOGO = vec4(32.0, 32.0, 658.0, 256.0);
const vec4 RECT_JUMP_RUN = vec4(736.0, 32.0, 1280.0, 256.0);
const vec4 RECT_EXIT = vec4(32.0, 352.0, 960.0, 320.0);
const vec4 RECT_TAIL = vec4(1024.0, 352.0, 992.0, 256.0);
const vec4 RECT_CANOPY = vec4(32.0, 704.0, 288.0, 288.0);

varying vec3 paint_position;
varying vec3 paint_normal;

void vertex() {
	paint_position = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	paint_normal = normalize((paint_to_model * vec4(NORMAL, 0.0)).xyz);
}

float stroke(float distance_to_line, float half_width) {
	return 1.0 - smoothstep(half_width, half_width + max(fwidth(distance_to_line), 0.00045), abs(distance_to_line));
}

// Antialiased 0..1 coverage of lo < value < hi.
float between(float value, float lo, float hi) {
	float aa = max(fwidth(value), 0.0003);
	return smoothstep(lo - aa, lo + aa, value) * (1.0 - smoothstep(hi - aa, hi + aa, value));
}

// One atlas cell over a box; art (0,0) is its top-left. Sampled unconditionally (stable
// derivatives) and masked outside the box. The box keeps the cell's aspect on the mesh.
vec4 decal(vec4 rect, vec2 art) {
	vec2 inside = step(vec2(0.0), art) * step(art, vec2(1.0));
	vec2 texel = rect.xy + clamp(art, vec2(0.0), vec2(1.0)) * rect.zw;
	return texture(decals, texel / ATLAS) * inside.x * inside.y;
}

// A flank decal centred at (z, y) with the given height; the width follows the cell aspect.
// Side +1 is the right flank (reads toward the nose), -1 the left (reads toward the tail).
vec4 flank(vec4 rect, vec3 p, float side, float z, float y, float height) {
	float width = height * rect.z / rect.w;
	return decal(rect, vec2(0.5 - side * (p.z - z) / width, 0.5 - (p.y - y) / height));
}

// The fuselage band: a red chin under the nose, a belly line, then a climb-out to the fin.
float band_centre(float z) {
	return -0.152 + 0.135 * smoothstep(0.43, 0.65, z) + 0.040 * (1.0 - smoothstep(-0.30, -0.02, z));
}

float band_half(float z) {
	return 0.012 + 0.008 * smoothstep(0.43, 0.65, z);
}

vec3 over(vec3 colour, vec3 ink, float alpha) {
	return mix(colour, ink, clamp(alpha, 0.0, 1.0));
}

void fragment() {
	vec3 p = paint_position;
	vec3 n = paint_normal;
	float side = p.x >= 0.0 ? 1.0 : -1.0;
	float span = abs(p.x);
	vec3 colour = white.rgb;
	float roughness = 0.28;
	float metal = 0.0;
	float coat = 0.55;

	if (part == 0) {
		// A red chin under the nose thins to a belly line, then the band climbs out across
		// the tail cone into the red fin.
		float centre = band_centre(p.z);
		float half_band = band_half(p.z);
		float upper = centre + half_band;
		float lower = centre - half_band - 0.30 * (1.0 - smoothstep(0.41, 0.55, p.z));
		float band = between(p.y, lower, upper);
		colour = over(colour, red.rgb, band);
		colour = over(colour, charcoal.rgb, stroke(p.y - (upper + 0.0065), 0.0016));
		// Charcoal anti-glare panel on the nose ahead of the windscreen.
		float glare = smoothstep(0.35, 0.6, n.y) * (1.0 - smoothstep(-0.092, -0.084, p.z));
		colour = over(colour, charcoal.rgb, glare);
		roughness = mix(roughness, 0.42, glare);

		float on_flank = smoothstep(0.55, 0.80, abs(n.x));
		// The sponsor logo, large on a white field on both flanks.
		vec4 logo = flank(RECT_LOGO, p, side, 0.2975, -0.0755, 0.1109);
		colour = over(colour, logo.rgb, logo.a * on_flank);
		// Stencilled jump-run marking on the nose, both sides.
		vec4 jump_run = flank(RECT_JUMP_RUN, p, side, -0.160, -0.0935, 0.0245);
		colour = over(colour, charcoal.rgb, jump_run.a * on_flank);
		// A stick of jumpers under open canopies, trailing above the climbing band.
		for (int i = 0; i < 3; i++) {
			float z = 0.468 + 0.0375 * float(i);
			float size = 0.036 - 0.006 * float(i);
			float y = band_centre(z) + band_half(z) + 0.012 + 0.5 * size;
			vec4 chute = flank(RECT_CANOPY, p, side, z, y, size);
			colour = over(colour, charcoal.rgb, chute.a * on_flank);
		}
		// Fictional tail number on the white tail cone below the band.
		vec4 tail = flank(RECT_TAIL, p, side, 0.618, -0.0905, 0.0205);
		colour = over(colour, charcoal.rgb, tail.a * on_flank);
		if (side < 0.0) {
			// The jump door's stencil and handle; its frame is drawn after the glazing below.
			vec4 exit_mark = flank(RECT_EXIT, p, side, 0.068, -0.077, 0.026);
			colour = over(colour, red.rgb, exit_mark.a * on_flank);
			if (fine_detail) {
				vec2 handle = abs(vec2(p.z - 0.101, p.y + 0.103)) - vec2(0.0055, 0.0018);
				float grip = 1.0 - smoothstep(0.0, 0.0006, length(max(handle, 0.0)) + min(max(handle.x, handle.y), 0.0));
				colour = over(colour, charcoal.rgb, grip * on_flank);
			}
		}

		// The molded cabin has window contours but no glazing: tint the side and front panes.
		float side_floor = -0.048 + 0.022 * smoothstep(-0.042, 0.025, p.z);
		float side_window = smoothstep(-0.050, -0.045, p.z)
			* (1.0 - smoothstep(0.055, 0.061, p.z))
			* smoothstep(side_floor, side_floor + 0.004, p.y)
			* smoothstep(0.45, 0.68, abs(n.x));
		float wind_window = smoothstep(-0.080, -0.074, p.z)
			* (1.0 - smoothstep(-0.017, -0.011, p.z))
			* smoothstep(-0.057, -0.050, p.y)
			* smoothstep(0.38, 0.64, -n.z);
		float mullion = stroke(p.z - 0.012, 0.0025) * side_window;
		float glazing = clamp(max(side_window * (1.0 - mullion), wind_window), 0.0, 1.0);
		float reflection = clamp(0.20 + 0.32 * (p.y + 0.05) / 0.07, 0.12, 0.53);
		colour = mix(colour, mix(glass_dark.rgb, glass_sheen.rgb, reflection), glazing);
		roughness = mix(roughness, 0.10, glazing);
		coat = mix(coat, 0.93, glazing);
		metal = 0.04 * glazing;
		colour = over(colour, charcoal.rgb, mullion);
		if (side < 0.0) {
			// The jump door aft of the cabin windows on the left side, framing the aft pane.
			vec2 door = vec2(p.z - 0.0575, p.y + 0.068);
			vec2 q = abs(door) - vec2(0.0575, 0.0615) + 0.008;
			float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.008;
			colour = over(colour, charcoal.rgb, stroke(edge, 0.0013) * smoothstep(0.55, 0.80, abs(n.x)));
		}
	} else if (part == 1) {
		// White wings, red tips and a large logo on each half, above and below.
		colour = over(colour, red.rgb, smoothstep(0.734, 0.738, span));
		colour = over(colour, charcoal.rgb, stroke(span - 0.7255, 0.0016));
		float upper_face = smoothstep(0.20, 0.50, n.y);
		float lower_face = smoothstep(0.20, 0.50, -n.y);
		float top_height = 0.100;
		float top_width = top_height * RECT_LOGO.z / RECT_LOGO.w;
		vec4 top = decal(RECT_LOGO, vec2(0.5 + (p.x - side * 0.555) / top_width, 0.5 + (p.z - 0.0725) / top_height));
		float under_height = 0.120;
		float under_width = under_height * RECT_LOGO.z / RECT_LOGO.w;
		vec4 under = decal(RECT_LOGO, vec2(0.5 - (p.x - side * 0.553) / under_width, 0.5 + (p.z - 0.0725) / under_height));
		colour = over(colour, top.rgb, top.a * upper_face);
		colour = over(colour, under.rgb, under.a * lower_face);
	} else if (part == 2) {
		// Nacelles: white with a red intake lip and a charcoal ring.
		colour = over(colour, red.rgb, 1.0 - smoothstep(-0.212, -0.208, p.z));
		colour = over(colour, charcoal.rgb, stroke(p.z + 0.199, 0.0022));
		colour = over(colour, charcoal.rgb, 0.85 * stroke(p.z + 0.060, 0.0012));
	} else if (part == 3) {
		// The band ends in a red fin; the rudder carries an altitude ladder up to 15K.
		colour = red.rgb;
		if (fine_detail) {
			float rung = abs(fract((p.y - 0.004) / 0.0195 + 0.5) - 0.5) * 0.0195;
			float index = floor((p.y - 0.004) / 0.0195 + 0.5);
			float tick_start = mod(index, 2.0) < 0.5 ? 0.672 : 0.684;
			float ladder = stroke(rung, 0.0014) * between(p.z, tick_start, 0.700)
				* step(0.0, index) * step(index, 7.0) * smoothstep(0.30, 0.60, abs(n.x));
			colour = over(colour, white.rgb, ladder);
		}
	} else if (part == 4) {
		colour = over(colour, red.rgb, smoothstep(0.213, 0.217, span));
		colour = over(colour, charcoal.rgb, stroke(span - 0.2065, 0.0014));
	} else if (part == 5) {
		// Satin charcoal wing braces.
		colour = charcoal.rgb;
		roughness = 0.40;
		metal = 0.20;
		coat = 0.20;
		colour = over(colour, red.rgb, stroke(p.y + 0.025, 0.0023));
	} else if (part == 6) {
		colour = charcoal.rgb;
		roughness = 0.38;
		metal = 0.25;
		coat = 0.18;
	} else if (part == 7) {
		// Tyre sidewalls stay rubber; only the disc and hub read as alloy.
		colour = vec3(0.035, 0.041, 0.048);
		roughness = 0.79;
		coat = 0.0;
		float radius = length(vec2(p.y + 0.227, p.z + 0.039));
		float side_face = smoothstep(0.32, 0.60, abs(n.x));
		float hub = (1.0 - smoothstep(0.013, 0.017, radius)) * side_face;
		colour = mix(colour, alloy.rgb, hub);
		roughness = mix(roughness, 0.34, hub);
		metal = 0.55 * hub;
		colour = over(colour, red.rgb, side_face * 0.9 * stroke(radius - 0.008, 0.0013));
	}

	ALBEDO = colour;
	ROUGHNESS = roughness;
	METALLIC = metal;
	SPECULAR = 0.5;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = 0.14;
}
