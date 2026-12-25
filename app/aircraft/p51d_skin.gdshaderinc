// P-51D skin, first half: uniforms, markings and paint helpers. A finish includes this file, defines
//   void scheme(vec3 p, vec3 n, inout Coat c)
// and then includes p51d_skin_surface.gdshaderinc, which draws the plates, joints and rivets and puts the paint on them.
// Everything is laid out in the airplane frame (metres, controls neutral, gear up): +x right, +y up, -z nose. paint_to_model takes
// each mesh there, so a stripe or star crosses a hinge or a panel edge in one piece and then turns with the surface.
#include "res://assets/aircraft/p51d-mustang-120/markings.gdshaderinc"

uniform mat4 paint_to_model;
uniform int part; // the numbers of p51d_finish.gd
uniform bool fine_detail = true; // false on Low: no rivets, relief, stencils or stains
uniform bool markings_on = true; // false while the parked model samples its flat colours
uniform sampler2D markings : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 aluminium : source_color;
uniform vec3 aluminium_dark : source_color;
uniform vec3 panel_line : source_color;
uniform vec3 rivet : source_color;
uniform float metallic_value;
uniform vec2 roughness_range;
uniform float tone_variation;
uniform float line_width;
uniform float line_darkening;
uniform float rivet_pitch;
uniform float rivet_radius;
uniform float rivet_darkening;
uniform float major_z[8];
uniform int major_count;
uniform float fus_pitch;
uniform float fus_pitch_from;
uniform vec4 dividers[7];
uniform vec4 joints[12];
uniform int joint_count;
uniform vec4 covers[4];
uniform int cover_count;
uniform vec4 filter_plate;
uniform vec4 filter_holes;
uniform vec2 fastener;
uniform float divider_fasteners[7];
uniform float joint_fasteners[12];
uniform float mottle;
uniform vec3 wing_joints;
uniform float wing_joint_chord;
uniform vec4 gun_bay;
uniform vec4 tank_door;
uniform vec4 servo_covers; // span and z of the aileron servo's cover, then the flap servo's
uniform vec4 servo_cover_size; // half sizes of the wing covers, then of the tail ones
uniform vec2 stab_cover; // span and z behind the elevator hinge
uniform vec2 stab_joints;
uniform vec4 fin_joint;
uniform float rib_pitch;
uniform vec2 spars;
uniform float rib_from;
uniform float half_span;
uniform float root_chord;
uniform float tip_chord;
uniform float le_z_tip;
uniform vec2 hinge_chords; // chord fractions of flap and aileron
uniform float tail_pitch;
uniform float tail_spar;
uniform float stab_root_le;
uniform float stab_root_chord;
uniform float stab_tip_le;
uniform float stab_tip_chord;
uniform float stab_half_span;
uniform float stab_hinge_z;
uniform float fin_hinge_z;
uniform float fin_chord;
varying vec3 rest;
varying vec3 face;

const int FUSELAGE = 0;
const int WING = 1;
const int TAIL_H = 2;
const int TAIL_V = 3;
const int PLAIN = 4;
const int CONTROL = 5;
const int ELEVATOR = 6;
const int RUDDER = 7;
const int SPINNER = 8;
const int GLARE = 9;

const vec4 FIN_FOOT = vec4(1.112, 0.142, 1.640, 0.074); // z and y of the fin's lower edge, from the tail joint to the tailplane
uniform vec3 navy : source_color = vec3(0.112, 0.160, 0.253);
uniform vec3 chalk : source_color = vec3(0.906, 0.906, 0.891);
uniform vec3 ink : source_color = vec3(0.112, 0.112, 0.118);
uniform vec3 olive : source_color = vec3(0.248, 0.262, 0.190);
uniform vec3 yellow : source_color = vec3(0.896, 0.665, 0.100);

// Paint over the metal, premultiplied by its coverage, so edges blend into whatever lies below.
struct Coat {
	vec3 colour;
	float cover;
	float rough; // premultiplied as well
	float wear; // chips and stains, 0 for a clean aircraft
	float gloss; // clear coat over the paint
};

void paint(inout Coat c, vec3 colour, float rough, float k) {
	c.colour = mix(c.colour, colour, k);
	c.cover = mix(c.cover, 1.0, k);
	c.rough = mix(c.rough, rough, k);
}

// Size of a pixel in the units of a drawing on the skin, from the drawing's change over that pixel. A mirrored drawing jumps on the
// centreline, so the change of the place itself is the limit.
float pixel_size(float change) {
	return clamp(change, 1e-6, length(fwidth(rest)));
}

// Coverage of the area where the signed distance d is negative.
float inside(float d) {
	return clamp(0.5 - d / pixel_size(fwidth(d)), 0.0, 1.0);
}

// Coverage of a stripe of half width h round d = 0.
float band(float d, float h) {
	float w = pixel_size(fwidth(d));
	return clamp((h - d) / w + 0.5, 0.0, 1.0) - clamp((-h - d) / w + 0.5, 0.0, 1.0);
}

float box(vec2 d, vec2 h) {
	vec2 q = abs(d) - h;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Five-pointed star with its points at distance r, one of them up.
float star(vec2 p, float r) {
	const vec2 a = vec2(0.809017, -0.587785);
	const vec2 b = vec2(-0.809017, -0.587785);
	p.x = abs(p.x);
	p -= 2.0 * max(dot(a, p), 0.0) * a;
	p -= 2.0 * max(dot(b, p), 0.0) * b;
	p = vec2(abs(p.x), p.y - r);
	vec2 e = 0.381966 * vec2(0.587785, 0.809017) - vec2(0.0, 1.0);
	return length(p - e * clamp(dot(p, e) / dot(e, e), 0.0, r)) * sign(p.y * e.x - p.x * e.y);
}

// National insignia of 1943: star of radius r, bars of r by r/2, blue border of r/8. d: right and up from its centre.
void insignia(inout Coat c, vec2 d, float r, float rough) {
	float w = pixel_size(0.7 * length(fwidth(d)));
	if (!markings_on || abs(d.x) > 2.13 * r + w || abs(d.y) > 1.13 * r + w) return;
	float disc = length(d) - r;
	float outline = min(disc - 0.125 * r, box(d, vec2(2.125, 0.375) * r));
	float inner = min(max(box(d, vec2(2.0, 0.25) * r), -disc), star(d, r));
	paint(c, navy, rough, clamp(0.5 - outline / w, 0.0, 1.0));
	paint(c, chalk, rough, clamp(0.5 - inner / w, 0.0, 1.0));
}

// Lettering from the atlas: cell of markings.gdshaderinc, d right and up from its centre, height of the whole mark.
float mark(vec4 cell, vec2 d, float height) {
	float scale = cell.w / height;
	float w = pixel_size(0.7 * length(fwidth(d)));
	vec2 q = vec2(d.x, -d.y) * scale;
	if (!markings_on || abs(q.x) > 0.5 * cell.z + 5.0 || abs(q.y) > 0.5 * cell.w + 5.0) return 0.0;
	float s = (textureLod(markings, (cell.xy + 0.5 * cell.zw + q) / MARKS_SIZE, log2(max(w * scale, 1.0))).r - 0.5) * 2.0 * MARKS_SPREAD / scale;
	return clamp(0.5 + s / w, 0.0, 1.0);
}

void letters(inout Coat c, vec4 cell, vec2 d, float height, vec3 colour) {
	paint(c, colour, 0.6, mark(cell, d, height));
}

// Small lettering, only drawn close by.
void stencil(inout Coat c, vec4 cell, vec2 d, float height, vec3 colour) {
	if (fine_detail) paint(c, colour, 0.6, mark(cell, d, height));
}

// Right and up on the side view as each flank shows it.
vec2 flank(vec3 p, vec2 zy) {
	return vec2(p.x < 0.0 ? p.z - zy.x : zy.x - p.z, p.y - zy.y);
}

// Right and forward on a wing or tail face as seen from outside; x keeps its sign.
vec2 plan(vec3 p, vec3 n, vec2 xz) {
	return vec2((p.x - xz.x) * (n.y < 0.0 ? -1.0 : 1.0), xz.y - p.z);
}

bool lifting() {
	return part == WING || part == CONTROL || part == TAIL_H || part == ELEVATOR;
}

bool vertical_tail(vec3 p) {
	return part == TAIL_V || part == RUDDER || (part == FUSELAGE && p.z > FIN_FOOT.x
			&& p.y > mix(FIN_FOOT.y, FIN_FOOT.w, (p.z - FIN_FOOT.x) / (FIN_FOOT.z - FIN_FOOT.x)));
}

// The wing with its root fillets and gear doors, which are PLAIN parts.
bool wing_skin(vec3 p) {
	return part == WING || part == CONTROL || (part == PLAIN && p.y < -0.07 && p.z > -0.06 && p.z < 0.76 && (abs(p.x) > 0.0985 || p.z < 0.5));
}

bool tail_skin(vec3 p) {
	return part == TAIL_H || part == ELEVATOR || (part == PLAIN && p.z > 1.27 && p.y > 0.06);
}

// Distance to the edge of the trim tab on this surface, negative on the tab; the slot round it is there in the mesh.
float tab_edge(vec3 p) {
	float span = abs(p.x);
	if (part == RUDDER) return max(abs(p.y - 0.2851) - 0.0692, 1.7279 - 0.1866 * (p.y - 0.2165) - p.z);
	if (part == ELEVATOR) return max(abs(span - 0.1955) - 0.1031, mix(stab_root_le + stab_root_chord, stab_tip_le + stab_tip_chord, span / stab_half_span) - 0.0279 - p.z);
	if (part == CONTROL) return max(abs(span - 0.9866) - 0.1185, mix(root_chord, le_z_tip + tip_chord, span / half_span) - 0.0259 - p.z);
	return 1.0;
}

bool trim_tab(vec3 p) {
	return tab_edge(p) < 0.0;
}

// Coverage of a sprayed area: d < 0 inside, edge about `soft` wide, never finer than a pixel.
float sprayed(float d, float soft) {
	float w = max(soft, pixel_size(fwidth(d)));
	return smoothstep(w, -w, d);
}

// Paint worn through to the metal in flecks where k is high.
void chip(inout Coat c, vec2 q, float k) {
	if (!fine_detail) return;
	float left = 1.0 - smoothstep(0.62, 0.70, noise(q * 420.0) * 0.5 + noise(q * 110.0) * 0.5 + 0.35 * k - 0.35) * min(3.0 * k, 1.0);
	c.colour *= left;
	c.cover *= left;
	c.rough *= left;
}
