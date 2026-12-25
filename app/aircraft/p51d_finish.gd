# Procedural natural-metal finish for the P-51D (P51-V08). Parameters live in the generated p51d_appearance.gd.
# The patterns are drawn from the OBJECT-SPACE position of each skin mesh (a varying written in vertex()), so the
# lofts need no UVs: the fuselage mesh sits in the airplane frame (z stations, y height), the wing skins in their
# dihedral frames (x along the panel, z chord from the root leading edge), the stab in the tail frame (x span) and
# the fin in the fin frame (y height). No textures, never reads TIME.
#   FUSELAGE (0): the real skin joints (cowl panels, firewall, longerons, station 248, radiator housing) as lines, the cowl's
#                 Dzus fasteners beside them, small access covers, and a rivet row at every frame station.
#   WING (1):     three chordwise joints, one spanwise joint, the gun-bay doors above and the tank doors below; rivets on the ribs
#                 and spars behind the filled leading edge.
#   TAIL_H (2):   tip and leading-edge joints; rivets every pitch along the span and on the spar.
#   TAIL_V (3):   leading-edge joint; rivets every pitch up the fin and on the spar.
#   PLAIN (4):    the same metal, no lines (moving surfaces, doors, fairings).
# Each panel keeps one tone, so tones only change at a drawn joint. major_z, fus_pitch and longerons are also read by the
# paint coverings that replace this shader (render/vehicle_paint.gd copies every shared uniform).
extends RefCounted

const Appearance := preload("res://aircraft/p51d_appearance.gd")
const A: Dictionary = Appearance.DATA
const FUSELAGE := 0
const WING := 1
const TAIL_H := 2
const TAIL_V := 3
const PLAIN := 4

const SHADER_CODE := """
shader_type spatial;
uniform int part;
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
uniform vec2 longerons;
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
uniform vec2 stab_joints;
uniform vec4 fin_joint;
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
varying vec3 object_pos;

void vertex() {
	object_pos = VERTEX;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Antialiased coverage of |d| < half width.
float line_cov(float d, float hw) {
	float w = max(fwidth(d), 1e-6);
	return clamp(0.5 - (abs(d) - hw) / w, 0.0, 1.0);
}

// Distance to the nearest line of a periodic family (period p) through the origin.
float periodic(float s, float p) {
	float u = s / p - floor(s / p + 0.5);
	return abs(u) * p;
}

// Rivet row: dots of rivet_radius every rivet_pitch along coordinate `along`, at distance `across` from the line.
float rivets(float along, float across) {
	float u = (along / rivet_pitch - floor(along / rivet_pitch + 0.5)) * rivet_pitch;
	float d = length(vec2(u, across)) - rivet_radius;
	float w = max(fwidth(d), 1e-6);
	return clamp(0.5 - d / w, 0.0, 1.0);
}

// Distance from q to the segment s (xy to zw).
float segment(vec4 s, vec2 q) {
	vec2 d = s.zw - s.xy;
	vec2 r = q - s.xy;
	return length(r - d * clamp(dot(r, d) / dot(d, d), 0.0, 1.0));
}

// Fastener nearest to q beside the joint s: offset from its centre, and a number for its slot's angle. They sit in a row on each
// side, staggered; a negative pitch keeps only the row on the left of s, and 0 means none.
void fasteners(vec4 s, float pitch, vec2 q, inout vec3 head) {
	if (pitch == 0.0) return;
	vec2 d = s.zw - s.xy;
	float len = length(d);
	d /= len;
	vec2 r = q - s.xy;
	float across = d.x * r.y - d.y * r.x;
	float row = pitch < 0.0 || across > 0.0 ? 1.0 : -1.0;
	float count = max(floor(len / abs(pitch)), 1.0);
	float u = dot(r, d) * count / len + 0.15 * row;
	float k = clamp(floor(u), 0.0, count - 1.0);
	vec2 o = vec2((u - k - 0.5) * len / count, across - row * fastener.y);
	if (dot(o, o) < dot(head.xy, head.xy)) head = vec3(o, k + 0.37 * row + 50.0 * s.x);
}

// Side of the infinite line through s: 1 on its left.
float side(vec4 s, vec2 q) {
	return step(0.0, (s.z - s.x) * (q.y - s.y) - (s.w - s.y) * (q.x - s.x));
}

// Distance to the outline of a rounded rectangle (centre xy, half size zw).
float cover(vec4 r, vec2 q) {
	vec2 d = abs(q - r.xy) - r.zw + 0.004;
	return abs(length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - 0.004);
}

// Distance to the outline of a span-chord rectangle; chord fractions are scaled to metres.
float hatch(vec4 r, float span, float f, float c) {
	vec2 d = abs(vec2(span, f * c) - 0.5 * vec2(r.x + r.y, (r.z + r.w) * c)) - 0.5 * vec2(r.y - r.x, (r.w - r.z) * c);
	return abs(length(max(d, 0.0)) + min(max(d.x, d.y), 0.0));
}

void fragment() {
	vec3 p = object_pos;
	float line_d = 1e9; // distance to the nearest joint
	float row_d = 1e9;  // distance to the nearest rivet row
	float row_along = 0.0; // coordinate along that row
	float hole = 0.0; // coverage of the filter plate's perforations
	vec3 head = vec3(1e3, 1e3, 0.0); // nearest fastener
	float pixel = 1.0; // pixel size on the side view
	vec2 cell = vec2(0.0); // panel id for the tone and roughness hash
	if (part == 0) {
		vec2 q = p.zy;
		pixel = max(length(fwidth(q)), 1e-6);
		for (int i = 0; i < 7; i++) {
			line_d = min(line_d, segment(dividers[i], q));
			fasteners(dividers[i], divider_fasteners[i], q, head);
		}
		for (int i = 0; i < joint_count; i++) {
			line_d = min(line_d, segment(joints[i], q));
			fasteners(joints[i], joint_fasteners[i], q, head);
		}
		for (int i = 0; i < cover_count; i++) line_d = min(line_d, cover(covers[i], q));
		// The filter plate is tilted: work in its own axes.
		vec2 f = q - filter_plate.xy;
		f = vec2(f.x * cos(filter_holes.w) - f.y * sin(filter_holes.w), f.x * sin(filter_holes.w) + f.y * cos(filter_holes.w));
		line_d = min(line_d, cover(vec4(0.0, 0.0, filter_plate.zw), f));
		vec2 edge = filter_plate.zw - 0.0026;
		vec2 a = abs(f);
		vec2 b = a - vec2(edge.x * 0.62, edge.y);
		vec2 e = a - vec2(edge.x, edge.y * 0.5);
		b = dot(b, b) < dot(e, e) ? b : e;
		if (dot(b, b) < dot(head.xy, head.xy)) head = vec3(b * 1.4, dot(sign(f), vec2(1.0, 2.0)));
		// Staggered rows of holes: every other row moves half a pitch.
		vec2 pitch = 1.52 * filter_plate.zw / filter_holes.xy;
		vec2 g = f / pitch + 0.5 * filter_holes.xy;
		g.x += 0.5 * mod(floor(g.y), 2.0) - 0.25;
		if (all(greaterThan(g, vec2(0.0))) && all(lessThan(g, filter_holes.xy))) {
			float d = length((fract(g) - 0.5) * pitch) - filter_holes.z;
			hole = clamp(0.5 - d / pixel, 0.0, 1.0);
		}
		for (int i = 0; i < major_count; i++) row_d = min(row_d, abs(p.z - major_z[i]));
		if (p.z > fus_pitch_from) row_d = min(row_d, periodic(p.z - fus_pitch_from, fus_pitch));
		row_along = atan(p.y, abs(p.x) + 1e-6) * max(length(p.xy), 0.05);
		float ahead = side(dividers[0], q);
		float cabin = side(dividers[1], q);
		float column = ahead + 2.0 * cabin + 4.0 * side(dividers[2], q);
		float row = ahead > 0.5 ? side(dividers[3], q) + side(dividers[4], q)
				: (cabin > 0.5 ? 0.0 : side(dividers[5], q) + side(dividers[6], q));
		cell = vec2(column, row);
	} else if (part == 1) {
		float span = abs(p.x) * cos_dihedral;
		float t = clamp(span / half_span, 0.0, 1.0);
		float le = mix(0.0, le_z_tip, t);
		float c = mix(root_chord, tip_chord, t);
		float f = (p.z - le) / c;
		vec3 across = abs(vec3(span) - wing_joints);
		line_d = min(across.x, min(across.y, across.z));
		line_d = min(line_d, segment(vec4(wing_joints.x, 0.0, wing_joints.z, 0.0), vec2(span, (f - wing_joint_chord) * c)));
		line_d = min(line_d, hatch(p.y > 0.0 ? gun_bay : tank_door, span, f, c));
		// The leading third was filled and sanded smooth: no rivets there.
		if (f > wing_joint_chord) {
			if (span > rib_from) row_d = periodic(span - rib_from, rib_pitch);
			row_along = f * c;
			float ds = abs(f - spars.y) * c;
			if (ds < row_d) { row_d = ds; row_along = span; }
		}
		cell = vec2(dot(step(wing_joints, vec3(span)), vec3(1.0)), step(wing_joint_chord, f) + (p.y > 0.0 ? 0.0 : 2.0));
	} else if (part == 2) {
		float span = abs(p.x);
		float t = clamp(span / stab_half_span, 0.0, 1.0);
		float le = mix(stab_root_le, stab_tip_le, t) - stab_hinge_z;
		float c = mix(stab_root_chord, stab_tip_chord, t);
		float f = (p.z - le) / c;
		line_d = min(abs(span - stab_joints.x), span < stab_joints.x ? abs(f - stab_joints.y) * c : 1e9);
		row_d = periodic(span, tail_pitch);
		row_along = f * c;
		float ds = abs(f - tail_spar) * c;
		if (ds < row_d) { row_d = ds; row_along = span; }
		cell = vec2(step(stab_joints.x, span), step(stab_joints.y, f));
	} else if (part == 3) {
		line_d = segment(fin_joint, p.zy);
		row_d = periodic(p.y, tail_pitch);
		row_along = p.z;
		float ds = abs(p.z + fin_chord * (1.0 - tail_spar));
		if (ds < row_d) { row_d = ds; row_along = p.y; }
		cell = vec2(side(fin_joint, p.zy), 0.0);
	}
	// Plain parts (moving surfaces, doors) are small: one tone, mid roughness, so no blocks show on them.
	float h = part == 4 ? 0.5 : hash12(cell + 17.0);
	float hr = part == 4 ? 0.5 : hash12(cell + 3.7);
	vec3 base = mix(aluminium, aluminium_dark, tone_variation * (h * 2.0 - 1.0) + 0.5 * tone_variation);
	// Slow, uneven polish: hand-rubbed metal never has one roughness.
	float rub = sin(p.z * 31.0 + 2.1 * sin(p.y * 43.0 + p.x * 17.0)) * sin(p.x * 27.0 + p.y * 37.0 + 1.7 * sin(p.z * 19.0));
	float rough = mix(roughness_range.x, roughness_range.y, hr) + mottle * rub;
	vec3 c = base;
	if (part != 4) {
		float lines = line_cov(line_d, line_width * 0.5);
		c = mix(c, mix(c, panel_line, line_darkening), lines);
		float r = rivets(row_along, row_d);
		c = mix(c, mix(c, rivet, rivet_darkening), r * (1.0 - lines));
		rough = mix(rough, 0.6, max(lines, r) * 0.5);
		// Slotted fastener: a bright head in a dark ring. Far away it fades by the share of the pixel that it fills.
		float rim = length(head.xy) - fastener.x;
		if (rim < pixel) {
			float fade = min(3.0 * fastener.x * fastener.x / (pixel * pixel), 1.0);
			float turn = 6.2832 * hash12(vec2(head.z, 5.0));
			float slot = abs(dot(head.xy, vec2(cos(turn), sin(turn)))) - 0.16 * fastener.x;
			float cut = max(clamp(0.5 - slot / pixel, 0.0, 1.0), clamp(0.5 - (abs(rim) - 0.13 * fastener.x) / pixel, 0.0, 1.0));
			float on = clamp(0.5 - rim / pixel, 0.0, 1.0) * fade;
			c = mix(c, mix(aluminium * 1.12, panel_line * 0.6, cut), on);
			rough = mix(rough, 0.3, on * (1.0 - cut));
		}
	}
	c = mix(c, vec3(0.012), hole);
	ALBEDO = c;
	METALLIC = metallic_value * (1.0 - hole);
	ROUGHNESS = rough;
	SPECULAR = 0.5;
}
"""

static var _shader: Shader
static var _materials := {}


## One shared, immutable material per part. `geometry` is the P-51 geometry DATA (wing and tail numbers).
static func material(part: int, geometry: Dictionary) -> ShaderMaterial:
	if _materials.has(part):
		return _materials[part]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var m := ShaderMaterial.new()
	m.shader = _shader
	var colors: Dictionary = A.colors
	m.set_shader_parameter("part", part)
	m.set_shader_parameter("aluminium", Color(colors.aluminium))
	m.set_shader_parameter("aluminium_dark", Color(colors.aluminium_dark))
	m.set_shader_parameter("panel_line", Color(colors.panel_line))
	m.set_shader_parameter("rivet", Color(colors.rivet))
	var sprayed := part == WING
	var roughness: Array = A.metal.wing_roughness_range if sprayed else A.metal.roughness_range
	m.set_shader_parameter("metallic_value", A.metal.wing_metallic if sprayed else A.metal.metallic)
	m.set_shader_parameter("roughness_range", Vector2(roughness[0], roughness[1]))
	m.set_shader_parameter("mottle", A.metal.mottle)
	m.set_shader_parameter("tone_variation", A.metal.tone_variation)
	m.set_shader_parameter("line_width", A.panel_lines.width_m)
	m.set_shader_parameter("line_darkening", A.panel_lines.darkening)
	m.set_shader_parameter("rivet_pitch", A.panel_lines.rivet_pitch_m)
	m.set_shader_parameter("rivet_radius", A.panel_lines.rivet_radius_m)
	m.set_shader_parameter("rivet_darkening", A.panel_lines.rivet_darkening)
	var majors: Array = A.fuselage.major_z_m
	var packed := PackedFloat32Array()
	for i in 8: packed.append(float(majors[i]) if i < majors.size() else 0.0)
	m.set_shader_parameter("major_z", packed)
	m.set_shader_parameter("major_count", majors.size())
	m.set_shader_parameter("fus_pitch", A.fuselage.pitch_m)
	m.set_shader_parameter("fus_pitch_from", A.fuselage.pitch_from_z_m)
	m.set_shader_parameter("longerons", Vector2(A.fuselage.longeron_y_m[0], A.fuselage.longeron_y_m[1]))
	m.set_shader_parameter("dividers", _rows(A.fuselage.dividers_zy_m.values(), 7))
	m.set_shader_parameter("joints", _rows(A.fuselage.joints_zy_m, 12))
	m.set_shader_parameter("joint_count", A.fuselage.joints_zy_m.size())
	m.set_shader_parameter("covers", _rows(A.fuselage.covers_zy_m, 4))
	m.set_shader_parameter("cover_count", A.fuselage.covers_zy_m.size())
	m.set_shader_parameter("filter_plate", _row(A.fuselage.filter_plate_zy_m))
	m.set_shader_parameter("filter_holes", Vector4(A.fuselage.filter_holes[0], A.fuselage.filter_holes[1], A.fuselage.filter_holes[2], deg_to_rad(float(A.fuselage.filter_tilt_deg))))
	var fasteners: Dictionary = A.fuselage.fasteners
	m.set_shader_parameter("fastener", Vector2(fasteners.radius_m, fasteners.row_offset_m))
	m.set_shader_parameter("divider_fasteners", _floats(fasteners.divider_spacing_m.values(), 7))
	m.set_shader_parameter("joint_fasteners", _floats(fasteners.joint_spacing_m, 12))
	m.set_shader_parameter("wing_joints", Vector3(A.wing.joint_spans_m[0], A.wing.joint_spans_m[1], A.wing.joint_spans_m[2]))
	m.set_shader_parameter("wing_joint_chord", A.wing.joint_chord_fraction)
	m.set_shader_parameter("gun_bay", _row(A.wing.gun_bay_span_chord))
	m.set_shader_parameter("tank_door", _row(A.wing.tank_door_span_chord))
	m.set_shader_parameter("stab_joints", Vector2(A.tail.stab_joint_span_m, A.tail.stab_joint_chord_fraction))
	m.set_shader_parameter("fin_joint", _row(A.tail.fin_joint_zy_m))
	m.set_shader_parameter("rib_pitch", A.wing.rib_pitch_m)
	m.set_shader_parameter("spars", Vector2(A.wing.spar_chord_fractions[0], A.wing.spar_chord_fractions[1]))
	m.set_shader_parameter("rib_from", A.wing.rib_from_span_m)
	var w: Dictionary = geometry.wing
	m.set_shader_parameter("half_span", float(w.span) / 2.0)
	m.set_shader_parameter("root_chord", w.root_chord)
	m.set_shader_parameter("tip_chord", w.tip_chord)
	m.set_shader_parameter("le_z_tip", w.le_z_tip)
	m.set_shader_parameter("cos_dihedral", cos(deg_to_rad(float(w.dihedral_deg))))
	var t: Dictionary = geometry.tail
	m.set_shader_parameter("tail_pitch", A.tail.pitch_m)
	m.set_shader_parameter("tail_spar", A.tail.spar_fraction)
	m.set_shader_parameter("stab_root_le", t.stab_root_le_z)
	m.set_shader_parameter("stab_root_chord", t.stab_root_chord)
	m.set_shader_parameter("stab_tip_le", t.stab_tip_le_z)
	m.set_shader_parameter("stab_tip_chord", t.stab_tip_chord)
	m.set_shader_parameter("stab_half_span", t.stab_half_span)
	m.set_shader_parameter("stab_hinge_z", float(t.stab_root_le_z) + float(t.elevator_hinge_fraction) * float(t.stab_root_chord))
	m.set_shader_parameter("fin_chord", float(t.rudder_hinge_z) - float(t.fin_root_le_z))
	_materials[part] = m
	return m


static func _row(r: Array) -> Vector4:
	return Vector4(r[0], r[1], r[2], r[3])


static func _floats(values: Array, size: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in size: out.append(float(values[i]) if i < values.size() else 0.0)
	return out


static func _rows(rows: Array, size: int) -> PackedVector4Array:
	var out := PackedVector4Array()
	for i in size: out.append(_row(rows[i]) if i < rows.size() else Vector4.ZERO)
	return out


## Metallic value of a finish material (for checks).
static func metallic_of(mat: Material) -> float:
	if mat is StandardMaterial3D: return (mat as StandardMaterial3D).metallic
	if mat is ShaderMaterial: return float((mat as ShaderMaterial).get_shader_parameter("metallic_value"))
	return 0.0
