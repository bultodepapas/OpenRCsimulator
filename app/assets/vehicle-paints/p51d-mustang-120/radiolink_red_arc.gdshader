shader_type spatial;

// P-51D "Radiolink Red Arc" stock paint (render only). render/vehicle_paint.gd duplicates this
// material for each natural-metal finish material of aircraft/p51d_finish.gd and copies every
// uniform both shaders declare (the part, panel lines and airframe numbers) from that material.
// Like the stock finish it draws from object-space positions; the P-51 lofts have no UVs.
// Parts: 0 fuselage (airplane frame), 1 fixed wing (dihedral frames), 2 stabiliser (tail frame),
// 3 fin (fin frame), 4 plain moving surfaces, doors and fairings. Never reads TIME.
uniform int part;
uniform vec3 white : source_color;
uniform vec3 charcoal : source_color;
uniform vec3 red : source_color;
uniform sampler2D logo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 panel_line : source_color;
uniform float line_width;
uniform float line_darkening;
uniform float rivet_pitch;
uniform float rivet_radius;
uniform float rivet_darkening;
uniform float major_z[8];
uniform int major_count;
uniform float fus_pitch;
uniform float fus_pitch_from;
uniform vec2 longerons;
uniform float rib_pitch;
uniform vec2 spars;
uniform float rib_from;
uniform float half_span;
uniform float root_chord;
uniform float tip_chord;
uniform float le_z_tip;
uniform float cos_dihedral;
uniform float tail_pitch;
uniform float tail_spar;
uniform float stab_root_le;
uniform float stab_root_chord;
uniform float stab_tip_le;
uniform float stab_tip_chord;
uniform float stab_half_span;
uniform float stab_hinge_z;
uniform float fin_chord;

// Logo cell in the atlas (tools/skins/build_p51_radiolink.py checks this line).
const vec4 LOGO_RECT = vec4(12.0, 17.0, 1000.0, 158.0) / vec4(1024.0, 192.0, 1024.0, 192.0);
const float LOGO_ASPECT = 158.0 / 1000.0;
// "Signal": ripples radiate from the spinner (side view z, y; z is stretched by WAVE_K so they read as
// arcs on the long cowl). Rings at WAVES.xyz, thick to thin; the outermost is the cowl's aft edge and
// flows aft as the sweep.
const vec2 WAVE_SOURCE = vec2(-0.62, -0.03);
const float WAVE_K = 0.35;
const vec3 WAVES = vec3(0.115, 0.180, 0.245);
const vec3 WAVE_WIDTH = vec3(0.016, 0.012, 0.010);
// Thin red ring on the cowl just behind the spinner's cowl band (spinner back z + 0.1 m).
const vec2 RING_Z = vec2(-0.3987, -0.3837);
// The sweep: lower edge rises from the last wave under the canopy, then stays above the hero logo;
// its width grows aft of the canopy until it covers the spine and runs into the red fin.
const vec3 SWEEP_LOW = vec3(-0.050, 0.072, 0.107); // y at the wave, above the logo, at the tail
const vec2 SWEEP_WIDTH = vec2(0.026, 0.26);
const float EDGE = 0.010; // charcoal edges of every red band
// Hero logo on the white aft flanks, read nose first from either side, below the sweep.
const vec2 FLANK_Z = vec2(0.60, 1.32);
const float FLANK_TOP_Y = 0.030;
// Wing logos on the fixed panels ahead of the flap and aileron hinges: mid-span on the upper faces
// (clear of the fuel caps at x 0.29), outboard of the main gear (x 0.45) and inboard of the pitot
// (x 1.14) underneath. Panel x and chord z in the dihedral frames.
const vec2 WING_TOP_X = vec2(0.35, 1.15);
const float WING_TOP_LE_Z = 0.112;
const vec2 WING_BOTTOM_X = vec2(0.52, 1.10);
const float WING_BOTTOM_LE_Z = 0.140;
// Wing wave on both faces, behind the logos and ahead of the flap and aileron hinges, ending in the
// red tips (span 1.31 m).
const float TIP_SPAN = 1.31;
// Fin: frame origin on the rudder hinge (z 1.6212); white field with the logo below the swept leading edge.
const float FIN_HINGE_Z = 1.6212;
const vec4 FIN_FIELD = vec4(1.536, 0.224, 0.074, 0.019); // centre z, y and half sizes
const float FIN_LOGO_W = 0.132;

varying vec3 object_pos;
varying vec3 object_normal;

void vertex() {
	object_pos = VERTEX;
	object_normal = NORMAL;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Antialiased coverage of d < 0.
float inside(float d) {
	return clamp(0.5 - d / max(fwidth(d), 1e-6), 0.0, 1.0);
}

float band(float s, float start, float end) {
	return inside(max(start - s, s - end));
}

float line_cov(float d, float hw) {
	return inside(abs(d) - hw);
}

float periodic(float s, float p) {
	float u = s / p - floor(s / p + 0.5);
	return abs(u) * p;
}

float rivets(float along, float across) {
	float u = (along / rivet_pitch - floor(along / rivet_pitch + 0.5)) * rivet_pitch;
	return inside(length(vec2(u, across)) - rivet_radius);
}

// Composite the unchanged logo over `base`; q is (along, down) in logo widths/heights, 0..1 inside.
vec3 logo_over(vec3 base, vec2 q, float weight) {
	vec2 uv = LOGO_RECT.xy + clamp(q, vec2(0.0), vec2(1.0)) * LOGO_RECT.zw;
	vec4 ink = texture(logo, uv);
	float coverage = band(q.x, 0.0, 1.0) * band(q.y, 0.0, 1.0) * weight;
	return mix(base, ink.rgb, ink.a * coverage);
}

// Signed distance to a rounded box of half size `h` and corner radius `r`.
float round_box(vec2 p, vec2 h, float r) {
	vec2 q = abs(p) - h + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// Read-direction coordinate along a flank: nose first from either side.
float along(float z, vec2 range, float side) {
	float u = (z - range.x) / (range.y - range.x);
	return side > 0.0 ? 1.0 - u : u;
}

void fragment() {
	vec3 p = object_pos;
	vec3 n = normalize(object_normal);
	float line_d = 1e9;
	float row_along = 0.0;
	vec3 c = white;
	float clear = 0.0; // no panel lines under or around a logo
	if (part == 0) {
		float d = 1e9;
		for (int i = 0; i < major_count; i++) {
			d = min(d, abs(p.z - major_z[i]));
		}
		if (p.z > fus_pitch_from) {
			d = min(d, periodic(p.z - fus_pitch_from, fus_pitch));
		}
		float ang = atan(p.y, abs(p.x) + 1e-6);
		line_d = d;
		row_along = ang * max(length(p.xy), 0.05);
		float dl = min(abs(p.y - longerons.x), abs(p.y - longerons.y));
		if (dl < line_d) { line_d = dl; row_along = p.z; }
		// Signal: charcoal cowl inside the outermost ripple, red ripples thick to thin, a red source ring.
		float r = length(vec2((p.z - WAVE_SOURCE.x) * WAVE_K, p.y - WAVE_SOURCE.y));
		float aft = inside(WAVES.z - r);
		c = mix(c, charcoal, 1.0 - aft);
		c = mix(c, red, band(r, WAVES.x - WAVE_WIDTH.x, WAVES.x + WAVE_WIDTH.x));
		c = mix(c, red, band(r, WAVES.y - WAVE_WIDTH.y, WAVES.y + WAVE_WIDTH.y));
		c = mix(c, red, band(p.z, RING_Z.x, RING_Z.y));
		// The sweep leaves the outermost ripple, climbs past the canopy and widens over the spine.
		float low = mix(SWEEP_LOW.x, SWEEP_LOW.y, smoothstep(0.10, 0.60, p.z))
				+ (SWEEP_LOW.z - SWEEP_LOW.y) * smoothstep(1.36, 1.65, p.z);
		float high = low + mix(SWEEP_WIDTH.x, SWEEP_WIDTH.y, smoothstep(0.66, 1.30, p.z));
		float beyond = inside(WAVES.z - r);
		float edge = max(band(r, WAVES.z - WAVE_WIDTH.z - EDGE, WAVES.z + WAVE_WIDTH.z + EDGE),
				band(p.y, low - EDGE, high + EDGE) * beyond);
		float signal = max(band(r, WAVES.z - WAVE_WIDTH.z, WAVES.z + WAVE_WIDTH.z), band(p.y, low, high) * beyond);
		c = mix(c, charcoal, edge);
		c = mix(c, red, signal);
		// Flank artwork only where the skin faces sideways, never on the belly or the deck.
		float flank = smoothstep(0.78, 0.88, abs(n.x));
		float w = FLANK_Z.y - FLANK_Z.x;
		float lh = w * LOGO_ASPECT;
		c = logo_over(c, vec2(along(p.z, FLANK_Z, p.x), (FLANK_TOP_Y - p.y) / lh), flank);
		clear = inside(round_box(vec2(p.z, p.y) - vec2(0.5 * (FLANK_Z.x + FLANK_Z.y), FLANK_TOP_Y - 0.5 * lh),
				vec2(0.5 * w, 0.5 * lh) + 0.02, 0.01));
	} else if (part == 1) {
		float span = abs(p.x) * cos_dihedral;
		float t = clamp(span / half_span, 0.0, 1.0);
		float le = mix(0.0, le_z_tip, t);
		float chord = mix(root_chord, tip_chord, t);
		float f = (p.z - le) / chord;
		if (span > rib_from) line_d = periodic(span - rib_from, rib_pitch);
		row_along = f * chord;
		float ds = min(abs(f - spars.x), abs(f - spars.y)) * chord;
		if (ds < line_d) { line_d = ds; row_along = span; }
		// The outermost wave carried onto both wing faces, ending in the red tips.
		float wave = p.z - (0.42 - 0.12 * pow(span / TIP_SPAN, 2.0));
		float keep = inside(span - TIP_SPAN);
		c = mix(c, charcoal, band(wave, -0.027, 0.027) * keep);
		c = mix(c, red, band(wave, -0.017, 0.017) * keep);
		// Read from above with the nose up (text toward +X) and from below with the nose up (toward -X).
		bool upper = n.y >= 0.0;
		vec2 range = upper ? WING_TOP_X : WING_BOTTOM_X;
		float le_z = upper ? WING_TOP_LE_Z : WING_BOTTOM_LE_Z;
		float w = range.y - range.x;
		float lh = w * LOGO_ASPECT;
		float x0 = p.x > 0.0 ? range.x : -range.y;
		float u = upper ? (p.x - x0) / w : 1.0 - (p.x - x0) / w;
		c = logo_over(c, vec2(u, (p.z - le_z) / lh), smoothstep(0.30, 0.50, abs(n.y)));
		clear = inside(round_box(vec2(p.x - x0 - 0.5 * w, p.z - le_z - 0.5 * lh), vec2(0.5 * w, 0.5 * lh) + 0.02, 0.01));
	} else if (part == 2) {
		float span = abs(p.x);
		float t = clamp(span / stab_half_span, 0.0, 1.0);
		float le = mix(stab_root_le, stab_tip_le, t) - stab_hinge_z;
		float chord = mix(stab_root_chord, stab_tip_chord, t);
		float f = (p.z - le) / chord;
		line_d = periodic(span, tail_pitch);
		row_along = f * chord;
		float ds = abs(f - tail_spar) * chord;
		if (ds < line_d) { line_d = ds; row_along = span; }
	} else if (part == 3) {
		line_d = periodic(p.y, tail_pitch);
		row_along = p.z;
		float ds = abs(p.z + fin_chord * (1.0 - tail_spar));
		if (ds < line_d) { line_d = ds; row_along = p.y; }
		// Red fin (the sweep's end) with a keylined white field carrying the logo on each side.
		vec2 fp = vec2(p.z + FIN_HINGE_Z, p.y);
		float field = round_box(fp - FIN_FIELD.xy, FIN_FIELD.zw, 0.008);
		c = mix(red, charcoal, inside(field - 0.005));
		c = mix(c, white, inside(field));
		clear = inside(field - 0.005);
		vec2 range = FIN_FIELD.x + vec2(-0.5, 0.5) * FIN_LOGO_W;
		float top = FIN_FIELD.y + 0.5 * FIN_LOGO_W * LOGO_ASPECT;
		c = logo_over(c, vec2(along(fp.x, range, p.x), (top - fp.y) / (FIN_LOGO_W * LOGO_ASPECT)), smoothstep(0.6, 0.8, abs(n.x)));
	}
	float rough = 0.30;
	if (part != 4) {
		float lines = line_cov(line_d, line_width * 0.5) * (1.0 - clear);
		c = mix(c, mix(c, panel_line, line_darkening * 0.6), lines);
		float r = rivets(row_along, line_d - line_width * 0.5 - rivet_radius * 2.5);
		c = mix(c, mix(c, panel_line, rivet_darkening * 0.5), r * (1.0 - lines) * (1.0 - clear));
		rough = mix(rough, 0.5, max(lines, r) * 0.5);
	}
	ALBEDO = c;
	METALLIC = 0.0;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	CLEARCOAT = 0.6;
	CLEARCOAT_ROUGHNESS = 0.18;
}
