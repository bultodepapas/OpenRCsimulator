shader_type spatial;

// "Jumper RC · Jump Run": the Twin Porter as a drop-zone jump ship. The delivered CAD UVs
// overlap and repeat, so the scheme is drawn in the mesh's rest frame (metres, nose -Z,
// right +X, up +Y). Decals are projected per face side: the right flank reads toward the
// nose, the left toward the tail, the upper wing from above and the lower wing from the
// ground, so no lettering is mirrored; the fin logo reads upward on both sides. Atlas cells come from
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
varying vec3 flank_view_normal;

void vertex() {
	paint_position = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	paint_normal = normalize((paint_to_model * vec4(NORMAL, 0.0)).xyz);
	// The flat flank normal of this side, in view space. Rest transforms are rigid.
	vec3 outward = vec3(paint_position.x >= 0.0 ? 1.0 : -1.0, 0.0, 0.0);
	flank_view_normal = normalize((MODELVIEW_MATRIX * vec4(transpose(mat3(paint_to_model)) * outward, 0.0)).xyz);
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

// The swash, echoing the logo's J: a red chin under the nose thins to a belly line below the
// wordmark, then thickens and curls up over the tail cone into the fin root.
float band_centre(float z) {
	return -0.152 + 0.135 * smoothstep(0.43, 0.65, z) + 0.030 * (1.0 - smoothstep(-0.30, -0.02, z));
}

float band_half(float z) {
	return 0.012 + 0.014 * smoothstep(0.43, 0.65, z);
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
		colour = over(colour, charcoal.rgb, stroke(p.y - (upper + 0.0080), 0.0032));
		// Charcoal anti-glare panel on the nose ahead of the windscreen.
		float glare = smoothstep(0.35, 0.6, n.y) * (1.0 - smoothstep(-0.092, -0.084, p.z));
		colour = over(colour, charcoal.rgb, glare);
		roughness = mix(roughness, 0.42, glare);
		// A tapering red streak runs from the windscreen over the roof and tail cone and joins
		// the swash at the fin, so the swash reads from above too.
		float streak_width = mix(0.007, 0.030, smoothstep(-0.02, 0.60, p.z));
		float streak = (1.0 - smoothstep(streak_width - 0.0008, streak_width + 0.0008, span))
			* smoothstep(-0.032, -0.018, p.z) * smoothstep(0.45, 0.70, n.y);
		colour = over(colour, red.rgb, streak);

		float on_flank = smoothstep(0.55, 0.80, abs(n.x));
		// The logo field between the door and the band's climb is one clean surface: the
		// molded round ports and the part seam under the wordmark take the flank's flat
		// normal and paint, so no ring or seam line crosses the logo.
		float field = between(p.z, 0.118, 0.445) * between(p.y, -0.146, -0.012) * step(0.045, span);
		// The sponsor logo, large on a white field on both flanks.
		vec4 logo = flank(RECT_LOGO, p, side, 0.2975, -0.0755, 0.1109);
		colour = over(colour, logo.rgb, logo.a * field);
		// The jumpers under open canopies, grouped just aft of the wordmark above the band.
		vec3 chutes[3] = vec3[3](vec3(0.470, -0.078, 0.044), vec3(0.509, -0.050, 0.032), vec3(0.462, -0.038, 0.026));
		for (int i = 0; i < 3; i++) {
			vec4 chute = flank(RECT_CANOPY, p, side, chutes[i].x, chutes[i].y, chutes[i].z);
			colour = over(colour, charcoal.rgb, chute.a * on_flank);
		}
		// Fictional registration on the nose.
		vec4 registration = flank(RECT_TAIL, p, side, -0.145, -0.092, 0.026);
		colour = over(colour, charcoal.rgb, registration.a * on_flank);
		NORMAL = normalize(mix(NORMAL, flank_view_normal, field));
		if (side < 0.0) {
			// The jump door's stencil and handle; its frame is drawn after the glazing below.
			// Aft of the wing strut's line in side view (z 0.025-0.046).
			vec4 exit_mark = flank(RECT_EXIT, p, side, 0.0805, -0.079, 0.0215);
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
			vec2 door = vec2(p.z - 0.0575, p.y + 0.066);
			vec2 q = abs(door) - vec2(0.0575, 0.0585) + 0.008;
			float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.008;
			// A bold red door surround reads as the jump door from the field.
			colour = over(colour, red.rgb, stroke(edge, 0.0030) * smoothstep(0.55, 0.80, abs(n.x)));
		}
	} else if (part == 1) {
		// White wings, red tips and a large logo on each half, above and below.
		colour = over(colour, red.rgb, smoothstep(0.750, 0.754, span));
		colour = over(colour, charcoal.rgb, stroke(span - 0.7425, 0.0030));
		// Each logo fills nearly the whole fixed chord, ahead of the aileron and flap hinges.
		float upper_face = smoothstep(0.02, 0.15, n.y);
		float lower_face = smoothstep(0.02, 0.15, -n.y);
		float height = 0.152;
		float width = height * RECT_LOGO.z / RECT_LOGO.w;
		vec4 top = decal(RECT_LOGO, vec2(0.5 + (p.x - side * 0.515) / width, 0.5 + (p.z - 0.0725) / height));
		// Underneath, the logo sits outboard of the wing-brace attachment (|x| 0.366), so the
		// brace never crosses the letters from below.
		float under_height = 0.136;
		float under_width = under_height * RECT_LOGO.z / RECT_LOGO.w;
		vec4 under = decal(RECT_LOGO, vec2(0.5 - (p.x - side * 0.5645) / under_width, 0.5 + (p.z - 0.0725) / under_height));
		colour = over(colour, top.rgb, top.a * upper_face);
		colour = over(colour, under.rgb, under.a * lower_face);
	} else if (part == 2) {
		// Nacelles: a red intake lip behind the charcoal spinner, a charcoal ring, and a
		// red cheat-line with its charcoal pinstripe running back along each side.
		colour = over(colour, red.rgb, 1.0 - smoothstep(-0.212, -0.208, p.z));
		colour = over(colour, charcoal.rgb, stroke(p.z + 0.199, 0.0022));
		float run = smoothstep(-0.205, -0.010, p.z);
		float half_line = mix(0.0065, 0.0028, run);
		float line_centre = -0.006 - 0.004 * run;
		float tail_off = 1.0 - smoothstep(-0.030, -0.008, p.z);
		colour = over(colour, red.rgb, between(p.y, line_centre - half_line, line_centre + half_line) * tail_off);
		colour = over(colour, charcoal.rgb, stroke(p.y - (line_centre - half_line - 0.0045), 0.0017) * tail_off);
	} else if (part == 3) {
		// One tail block: the swash rises through the fillet and fin root and curls up across
		// the rudder; above it a white fixed fin carries the logo, reading upward on both sides
		// clear of the hinge (z 0.646), and a satin charcoal rudder keeps its moulded ribs quiet
		// behind a red trailing edge.
		float curl = 0.004 + 0.018 * smoothstep(0.560, 0.646, p.z) + 12.0 * pow(max(p.z - 0.640, 0.0), 2.0);
		float rudder = smoothstep(0.6455, 0.6475, p.z);
		float swash = 1.0 - smoothstep(curl - 0.0006, curl + 0.0006, p.y);
		float trailing = smoothstep(0.6995, 0.7005, p.z);
		colour = over(colour, charcoal.rgb, rudder);
		colour = over(colour, red.rgb, max(swash, trailing));
		colour = over(colour, charcoal.rgb, stroke(p.y - (curl + 0.0070), 0.0030) * (1.0 - rudder));
		roughness = mix(roughness, 0.48, rudder * (1.0 - swash) * (1.0 - trailing));
		coat = mix(coat, 0.25, rudder * (1.0 - swash) * (1.0 - trailing));
		float fin_side = smoothstep(0.30, 0.55, abs(n.x));
		float fin_length = 0.126;
		float height = fin_length * RECT_LOGO.w / RECT_LOGO.z;
		vec4 logo = decal(RECT_LOGO, vec2(0.5 + (p.y - 0.097) / fin_length, 0.5 - side * (p.z - 0.612) / height));
		colour = over(colour, logo.rgb, logo.a * fin_side * (1.0 - rudder));
	} else if (part == 4) {
		colour = over(colour, red.rgb, smoothstep(0.213, 0.217, span));
		colour = over(colour, charcoal.rgb, stroke(span - 0.2060, 0.0020));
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
