// P-51D skin, second half: plates, joints, fasteners, rivets, relief and stains, with the finish's scheme() painted on.

// Share of a pixel that a line of half width hw covers.
float line_cov(float d, float hw) {
	float w = max(fwidth(d), 1e-6);
	return clamp((d + hw) / w + 0.5, 0.0, 1.0) - clamp((d - hw) / w + 0.5, 0.0, 1.0);
}

// Distance to the nearest line of a periodic family (period p) through the origin.
float periodic(float s, float p) {
	float u = s / p - floor(s / p + 0.5);
	return abs(u) * p;
}

// Rivet row: dots every rivet_pitch along `along`, at distance `across` from the line. They fade by the share of the pixel they fill.
float rivets(float along, float across) {
	float u = (along / rivet_pitch - floor(along / rivet_pitch + 0.5)) * rivet_pitch;
	float w = max(max(fwidth(along), fwidth(across)), 1e-6);
	if (w > rivet_pitch) return 0.0;
	float d = length(vec2(u, across)) - rivet_radius;
	return clamp(0.5 - d / w, 0.0, 1.0) * min(3.0 * rivet_radius * rivet_radius / (w * w), 1.0);
}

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

// Plates of the fin, which reach over two meshes.
vec2 fin_plate(vec2 q) {
	return vec2(31.0, side(fin_joint + vec4(fin_hinge_z, 0.0, fin_hinge_z, 0.0), q));
}

// Walls inside the slots round tabs, balances and hinges. The shadow map is too coarse to keep the sun out of them.
bool slot_wall(vec3 p, vec3 n) {
	if ((part == RUDDER || part == TAIL_V ? abs(n.x) : abs(n.y)) > 0.6) return false;
	float span = abs(p.x);
	if (part == TAIL_V) return p.z > fin_hinge_z - 0.061 && (p.y < 0.385 || n.z > 0.5);
	if (part == TAIL_H) return p.z > mix(stab_root_le, stab_tip_le, span / stab_half_span) + 0.05 && span < 0.485;
	if (part == WING) return p.z > 0.5 * root_chord && span < 1.376;
	return abs(tab_edge(p)) < 0.0035;
}

// Distance to the outline of a rounded rectangle (centre xy, half size zw).
float cover(vec4 r, vec2 q) {
	return abs(box(q - r.xy, r.zw - 0.004) - 0.004);
}

// Distance to the outline of a span-chord rectangle; chord fractions are scaled to metres.
float hatch(vec4 r, float span, float f, float c) {
	return abs(box(vec2(span, f * c) - 0.5 * vec2(r.x + r.y, (r.z + r.w) * c), 0.5 * vec2(r.y - r.x, (r.w - r.z) * c)));
}

struct Skin {
	vec3 albedo;
	vec3 normal;
	float metal;
	float rough;
	float specular;
	float clearcoat;
};

const vec3 NO_SHEET = vec3(-1.0);

// The skin at p with normal n in the airplane frame. `sheet` is the colour of a player's own sheet, or NO_SHEET for this finish.
Skin skin(vec3 p, vec3 n, vec3 vertex, vec3 normal, vec3 sheet) {
	float span = abs(p.x);
	float line_d = 1e3; // distance to the nearest joint
	float row_d = 1e3; // distance to the nearest rivet row
	float row_along = 0.0; // coordinate along that row
	float hole = 0.0; // coverage of the filter plate's perforations
	vec3 head = vec3(1e3, 1e3, 0.0); // nearest fastener
	float pixel = max(0.7 * length(vec2(length(dFdx(p)), length(dFdy(p)))), 1e-6);
	vec2 cell = vec2(0.0); // plate number for its tone and polish
	float bow = 0.0; // sheet bulging between its frames, metres
	float cloth = 0.0;
	if (part == FUSELAGE || part == GLARE) {
		vec2 q = p.zy;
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
		float girth = atan(p.y, span + 1e-6) * max(length(p.xy), 0.05);
		row_along = girth;
		// The front of the fin belongs to the fuselage mesh: its joint and rivet rows run on without a step.
		float fin = smoothstep(0.13, 0.16, p.y) * step(1.2, p.z);
		line_d = min(line_d, segment(fin_joint + vec4(fin_hinge_z, 0.0, fin_hinge_z, 0.0), q));
		if (fin > 0.5) {
			row_d = periodic(p.y, tail_pitch);
			row_along = p.z;
		}
		float ahead = side(dividers[0], q);
		float cabin = side(dividers[1], q);
		float column = ahead + 2.0 * cabin + 4.0 * side(dividers[2], q);
		float row = ahead > 0.5 ? side(dividers[3], q) + side(dividers[4], q)
				: (cabin > 0.5 ? 0.0 : side(dividers[5], q) + side(dividers[6], q));
		// Port and starboard side plates were cut from different sheets.
		cell = vec2(column, row + (row == 1.0 && p.x > 0.0 ? 7.0 : 0.0));
		if (p.z > FIN_FOOT.x && side(FIN_FOOT, q) > 0.5) cell = fin_plate(q);
		if (ahead < 0.5) bow = 0.00006 * cos(TAU * (p.z - fus_pitch_from) / fus_pitch) * cos(girth * 48.0) * (1.0 - fin);
	} else if (part == WING || part == CONTROL) {
		float t = clamp(span / half_span, 0.0, 1.0);
		float z = p.z;
		float c = mix(root_chord, tip_chord, t);
		float f = (z - le_z_tip * t) / c;
		if (part == WING) {
			vec3 across = abs(vec3(span) - wing_joints);
			line_d = min(across.x, min(across.y, across.z));
			line_d = min(line_d, segment(vec4(wing_joints.x, 0.0, wing_joints.z, 0.0), vec2(span, (f - wing_joint_chord) * c)));
			line_d = min(line_d, hatch(n.y > 0.0 ? gun_bay : tank_door, span, f, c));
			if (n.y < 0.0) line_d = min(line_d, min(cover(vec4(servo_covers.xy, servo_cover_size.xy), vec2(span, z)), cover(vec4(servo_covers.zw, servo_cover_size.xy), vec2(span, z))));
			// The leading third was filled and sanded smooth: no rivets there.
			if (f > wing_joint_chord) {
				if (span > rib_from) row_d = periodic(span - rib_from, rib_pitch);
				row_along = f * c;
				float ds = abs(f - spars.y) * c;
				if (ds < row_d) { row_d = ds; row_along = span; }
			}
			cell = vec2(dot(step(wing_joints, vec3(span)), vec3(1.0)), step(wing_joint_chord, f) + (n.y > 0.0 ? 0.0 : 2.0) + (p.x > 0.0 ? 4.0 : 0.0));
		} else {
			bool flap = span < 0.821;
			float ribs = 0.5 * rib_pitch;
			row_d = periodic(span - rib_from, ribs);
			row_along = z;
			float ds = min(abs(f - 1.0 + (flap ? hinge_chords.x : hinge_chords.y) - 0.012 / c), abs(f - (flap ? 0.905 : 0.935))) * c;
			if (ds < row_d) { row_d = ds; row_along = span; }
			bow = -0.00005 * cos(TAU * (span - rib_from) / ribs);
			cell = vec2(flap ? 11.0 : 12.0, p.x > 0.0 ? 1.0 : 0.0);
		}
	} else if (part == TAIL_H || part == ELEVATOR) {
		float t = clamp(span / stab_half_span, 0.0, 1.0);
		float c = mix(stab_root_chord, stab_tip_chord, t);
		float f = (p.z - mix(stab_root_le, stab_tip_le, t)) / c;
		line_d = min(abs(span - stab_joints.x), part == TAIL_H && span < stab_joints.x ? abs(f - stab_joints.y) * c : 1e3);
		if (part == TAIL_H) {
			if (n.y < 0.0) line_d = min(line_d, cover(vec4(stab_cover, servo_cover_size.zw), vec2(span, p.z - stab_hinge_z)));
			row_d = periodic(span, tail_pitch);
			row_along = p.z;
			float ds = abs(f - tail_spar) * c;
			if (ds < row_d) { row_d = ds; row_along = span; }
		} else {
			float ribs = 0.62 * tail_pitch;
			row_d = periodic(span, ribs);
			row_along = p.z;
			float ds = min(abs(p.z - stab_hinge_z - 0.012), abs(p.z - stab_hinge_z - 0.048));
			if (ds < row_d) { row_d = ds; row_along = span; }
			bow = -0.00005 * cos(TAU * span / ribs);
		}
		cell = vec2(step(stab_joints.x, span) + (part == ELEVATOR ? 20.0 : 0.0), step(stab_joints.y, f) + (p.x > 0.0 ? 3.0 : 0.0));
	} else if (part == TAIL_V) {
		line_d = segment(fin_joint + vec4(fin_hinge_z, 0.0, fin_hinge_z, 0.0), p.zy);
		row_d = periodic(p.y, tail_pitch);
		row_along = p.z;
		float ds = abs(p.z - fin_hinge_z + fin_chord * (1.0 - tail_spar));
		if (ds < row_d) { row_d = ds; row_along = p.y; }
		cell = fin_plate(p.zy);
	} else if (part == RUDDER) {
		// Doped fabric: a tape over each rib, and the cloth drawn in between them.
		cloth = 1.0;
		float ribs = 0.72 * tail_pitch;
		float d = periodic(p.y - 0.022, ribs);
		row_d = d;
		row_along = p.z;
		bow = 0.00022 * smoothstep(0.0, 0.5 * ribs, d) * -1.0;
		cell = vec2(30.0, 0.0);
	} else {
		cell = vec2(40.0 + float(part), p.x > 0.0 ? 1.0 : 0.0);
	}

	float h = hash12(cell + 17.0) * 2.0 - 1.0;
	float hr = hash12(cell + 3.7);
	vec3 base = mix(aluminium, aluminium_dark, clamp(0.5 * h * tone_variation + 0.5 * tone_variation, 0.0, 1.0));
	base *= mix(vec3(1.0, 0.985, 0.955), vec3(0.965, 0.985, 1.0), hash12(cell + 9.1));
	// Slow, uneven polish: hand-rubbed metal never has one roughness.
	float rub = sin(p.z * 31.0 + 2.1 * sin(p.y * 43.0 + p.x * 17.0)) * sin(p.x * 27.0 + p.y * 37.0 + 1.7 * sin(p.z * 19.0));
	float rough = mix(roughness_range.x, roughness_range.y, hr) + mottle * rub;
	// Resolved bare sheet takes a sharper reflection. As the pixel footprint grows,
	// return to the authored broad highlight. Paint and grime still cover the metal below.
	if (fine_detail && sheet.x < 0.0 && (part == FUSELAGE || part == TAIL_H || part == TAIL_V)) {
		rough *= mix(0.55, 1.0, smoothstep(0.0025, 0.008, pixel));
	}
	float metal = metallic_value * (1.0 - 0.45 * cloth);
	if (cloth > 0.0) rough = 0.52;

	Coat c = Coat(vec3(0.0), 0.0, 0.0, 0.0, 0.0);
	if (sheet.x < 0.0) scheme(p, n, c);
	else base = sheet;
	base = base * (1.0 - c.cover) + c.colour;
	rough = rough * (1.0 - c.cover) + c.rough;
	metal *= 1.0 - c.cover;

	// Joints stay visible under paint, but thinner and softer.
	float lines = line_cov(line_d, line_width * 0.5);
	base = mix(base, base * panel_line / max(aluminium, vec3(0.05)), line_darkening * lines * mix(1.0, 0.8, c.cover));
	rough = mix(rough, 0.6, 0.5 * lines);
	float height = 0.0;
	if (fine_detail) {
		float r = rivets(row_along, row_d) * (1.0 - lines);
		if (cloth > 0.0) {
			float tape = band(row_d, 0.0046);
			base *= 1.0 + 0.035 * tape - 0.10 * band(row_d - 0.0046, 0.0004);
			height += 0.00006 * tape;
			r *= 0.4;
		}
		base = mix(base, base * rivet / max(aluminium, vec3(0.05)), rivet_darkening * r);
		// Slotted fastener: a bright head in a dark ring. Far away it fades by the share of the pixel that it fills.
		float rim = length(head.xy) - fastener.x;
		if (rim < pixel) {
			float fade = min(3.0 * fastener.x * fastener.x / (pixel * pixel), 1.0);
			float turn = TAU * hash12(vec2(head.z, 5.0));
			float slot = abs(dot(head.xy, vec2(cos(turn), sin(turn)))) - 0.16 * fastener.x;
			float cut = max(clamp(0.5 - slot / pixel, 0.0, 1.0), clamp(0.5 - (abs(rim) - 0.13 * fastener.x) / pixel, 0.0, 1.0));
			float on = clamp(0.5 - rim / pixel, 0.0, 1.0) * fade;
			vec3 steel = mix(aluminium * 1.1, base, 0.75 * c.cover);
			base = mix(base, mix(steel, base * 0.28, cut), on);
			rough = mix(rough, 0.3, on * (1.0 - cut) * (1.0 - c.cover));
		}
		// Relief: grooves at the joints, dimples at the rivets and a slight bow in each sheet.
		height += bow - 0.00016 * lines - 0.00005 * r;
		vec3 dx = dFdx(vertex);
		vec3 dy = dFdy(vertex);
		vec3 a = cross(dy, normal);
		vec3 b = cross(normal, dx);
		float det = dot(dx, a);
		normal = normalize(normal - (a * dFdx(height) + b * dFdy(height)) * sign(det) / max(abs(det), 1e-12));
		// Exhaust and oil: streaks that start behind the stacks and thin out along the flank.
		if (c.wear > 0.0 && (part == FUSELAGE || part == PLAIN) && p.z > -0.36) {
			float run = p.z + 0.30;
			float centre = 0.018 - 0.050 * run;
			float wide = 0.013 + 0.055 * run;
			float across = (p.y - centre) / wide;
			float streak = 0.55 + 0.45 * noise(vec2(p.z * 5.0, p.y * 150.0));
			float soot = exp(-across * across) * exp(-1.7 * max(run, 0.0)) * smoothstep(-0.05, 0.10, run) * streak * smoothstep(0.03, 0.09, span);
			float belly = exp(-p.x * p.x / 0.002) * smoothstep(0.0, -0.6, n.y) * smoothstep(-0.1, 0.5, p.z) * 0.30 * noise(vec2(p.x * 160.0, p.z * 4.0));
			float dirt = clamp(c.wear * (1.7 * soot + belly), 0.0, 0.85);
			base *= mix(vec3(1.0), vec3(0.17, 0.15, 0.13), dirt);
			rough = mix(rough, 0.75, dirt);
			metal *= 1.0 - dirt;
		}
	}
	if (slot_wall(p, n)) hole = 0.9;
	base = mix(base, vec3(0.012), hole);
	return Skin(base, normal, metal * (1.0 - hole), rough, 0.5 * (1.0 - hole), c.gloss * c.cover);
}

#ifndef PLAYER_SHEET
void fragment() {
	Skin s = skin(rest, normalize(face), VERTEX, NORMAL, NO_SHEET);
	ALBEDO = s.albedo;
	NORMAL = s.normal;
	METALLIC = s.metal;
	ROUGHNESS = s.rough;
	SPECULAR = s.specular;
	CLEARCOAT = s.clearcoat;
	CLEARCOAT_ROUGHNESS = 0.08;
}
#endif
