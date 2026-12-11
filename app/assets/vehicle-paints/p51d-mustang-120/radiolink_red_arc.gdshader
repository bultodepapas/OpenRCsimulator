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
// Flank logo: aft fuselage between the canopy and the tail, read left to right from either side.
const vec2 FLANK_Z = vec2(0.70, 1.24);
const float FLANK_TOP_Y = 0.012;
// Wing logos on the fixed panels ahead of the flap and aileron hinges: inboard on the upper faces,
// outboard of the main gear (x 0.45) on the lower faces. Panel x and chord z in the dihedral frames.
const vec2 WING_TOP_X = vec2(0.20, 0.76);
const float WING_TOP_LE_Z = 0.122;
const vec2 WING_BOTTOM_X = vec2(0.62, 1.22);
const float WING_BOTTOM_LE_Z = 0.140;
// The red arc: a circle in the side view (z, y) peaking above the flank logo.
const vec2 ARC_CENTRE = vec2(0.95, -2.40);
const float ARC_RADIUS = 2.47;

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

void fragment() {
	vec3 p = object_pos;
	vec3 n = normalize(object_normal);
	float line_d = 1e9;
	float row_along = 0.0;
	vec3 c = white;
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
		// Charcoal cowl behind a forward-raked edge, then a red keyline.
		float cowl = p.z - (0.115 + 0.30 * p.y);
		c = mix(c, charcoal, inside(cowl));
		c = mix(c, red, band(cowl, 0.012, 0.022));
		// The sweeping red arc with a charcoal pinline beneath it.
		float arc = length(p.zy - ARC_CENTRE) - ARC_RADIUS;
		float aft = inside(-cowl);
		c = mix(c, red, band(arc, -0.013, 0.013) * aft);
		c = mix(c, charcoal, band(arc, -0.027, -0.020) * aft);
		float flank = abs(n.x);
		if (flank > 0.45) {
			float w = FLANK_Z.y - FLANK_Z.x;
			float u = (p.z - FLANK_Z.x) / w;
			if (p.x > 0.0) {
				u = 1.0 - u;
			}
			c = logo_over(c, vec2(u, (FLANK_TOP_Y - p.y) / (w * LOGO_ASPECT)), smoothstep(0.45, 0.65, flank));
		}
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
		// Read from above with the nose up (text toward +X) and from below with the nose up (toward -X).
		bool upper = n.y >= 0.0;
		vec2 range = upper ? WING_TOP_X : WING_BOTTOM_X;
		float w = range.y - range.x;
		float x0 = p.x > 0.0 ? range.x : -range.y;
		float u = upper ? (p.x - x0) / w : 1.0 - (p.x - x0) / w;
		float v = (p.z - (upper ? WING_TOP_LE_Z : WING_BOTTOM_LE_Z)) / (w * LOGO_ASPECT);
		c = logo_over(c, vec2(u, v), smoothstep(0.30, 0.50, abs(n.y)));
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
		c = charcoal;
	}
	float rough = 0.30;
	if (part != 4) {
		float lines = line_cov(line_d, line_width * 0.5);
		c = mix(c, mix(c, panel_line, line_darkening * 0.6), lines);
		float r = rivets(row_along, line_d - line_width * 0.5 - rivet_radius * 2.5);
		c = mix(c, mix(c, panel_line, rivet_darkening * 0.5), r * (1.0 - lines));
		rough = mix(rough, 0.5, max(lines, r) * 0.5);
	}
	ALBEDO = c;
	METALLIC = 0.0;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	CLEARCOAT = 0.6;
	CLEARCOAT_ROUGHNESS = 0.18;
}
