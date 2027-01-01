// L11a-R5. A patch selects lattice points. All variation lives in field metres.
shader_type spatial;
render_mode cull_disabled;
#include "res://render/cloud_sunlight.gdshaderinc"
#include "res://render/grass_canopy.gdshaderinc"
#include "res://render/world/air.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"
#include "res://render/rotor/surface_wash.gdshaderinc"
#include "res://render/runway_grass_pattern.gdshaderinc"
#include "res://render/wheel_impressions.gdshaderinc"

global uniform float sim_clock;
global uniform vec3 wind_vec;
uniform vec3 haze_lin = vec3(0.584, 0.768, 0.846);
uniform vec3 sun_dir = vec3(0.0, 0.707, 0.707);
uniform vec3 sun_lin = vec3(3.14159);
uniform float sun_scatter = 0.0;
uniform vec3 lobe_lin = vec3(0.0);
uniform vec3 lobe_dir = vec3(1.0, 0.0, 0.0);
uniform float lobe_k = 8.0;
uniform float lobe_height = 1.5708;
uniform float beta = 0.00017;
uniform float height_weight = 0.0;
uniform bool meadow_accents = false;
uniform int sparse_count;
uniform float dense_ppm;
// xyz is the wheel centre or the unit axle, w is radius or half-width.
uniform vec4 tyre_a;
uniform vec4 tyre_b;
uniform vec4 tyre_c;
uniform vec4 tyre_d;
uniform vec4 axle_a;
uniform vec4 axle_b;
uniform vec4 axle_c;
uniform vec4 axle_d;
uniform int wheel_count = 3;
uniform bool belt_contact = false;
uniform vec4 launch_bounds = vec4(0.0);
uniform vec4 launch_pad = vec4(0.0);
uniform vec4 prop_disc = vec4(0.0);
uniform vec3 prop_axis = vec3(0.0, 0.0, 1.0);
instance uniform vec4 window;
instance uniform bool foreground = false;
instance uniform bool wheel_detail = false;

varying vec3 blade_colour;
varying vec3 blade_normal;
varying vec3 world_pos;
varying vec2 blade_uv;
varying float coverage;
varying vec3 air_light;
varying vec3 air_through;

float border(vec2 p, float extent, float seed) {
	// Stagger the ends of neighbouring tufts without sliding a single root.
	vec2 r = abs(p) / extent;
	return 1.0 - smoothstep(0.32 + 0.29 * seed, 0.83 + 0.10 * seed,
		mix(max(r.x, r.y), length(r), 0.65));
}

// Part of a segment inside the two flat ends of a cylinder. An inverted
// interval denotes a miss, including the parallel case outside the slab.
vec2 axial_span(float at, float travel, float half_width) {
	if (abs(travel) < 1e-7) return abs(at) <= half_width ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
	vec2 t = (vec2(-half_width, half_width) - at) / travel;
	return vec2(max(0.0, min(t.x, t.y)), min(1.0, max(t.x, t.y)));
}

// First intersection with the swept propeller, in metres relative to the hub.
float trim_segment(vec3 start, vec3 step_m) {
	float axial = dot(start, prop_axis);
	float travel = dot(step_m, prop_axis);
	vec2 t = axial_span(axial, travel, 0.003);
	if (t.x > t.y) return 1.0;
	vec3 p = start - prop_axis * axial;
	vec3 v = step_m - prop_axis * travel;
	float radius2 = prop_disc.w * prop_disc.w;
	vec3 entry = p + v * t.x;
	if (dot(entry, entry) <= radius2) return t.x;
	float a = dot(v, v);
	float b = dot(v, p);
	float det = b * b - a * (dot(p, p) - radius2);
	if (a < 1e-12 || det < 0.0) return 1.0;
	float hit = (-b - sqrt(det)) / a;
	return hit >= t.x && hit <= t.y ? hit : 1.0;
}

#include "res://render/runway_grass_contact.gdshaderinc"

vec3 stem_dir(vec2 bend) {
	return normalize(vec3(bend.x, 1.0, bend.y));
}

// Reassign an occasional foreground tuft to a small flower. One ribbon
// forms its stalk, one folds over the centre and four triangles cup the rim.
// All six parts share the same bent tip, including tyre pressure.
void flower_head(float leaf, float row, float side, vec2 across, float size, float age,
		out vec3 offset, out vec3 normal_out, out vec3 colour_out) {
	vec2 forward = vec2(-across.y, across.x);
	vec2 radial = across;
	if (leaf == 1.0) {
		vec2 p = forward * (2.0 * row - 1.0) + across * side * (row == 0.5 ? 0.85 : 0.38);
		offset = vec3(p.x, row == 0.5 ? 0.73 : 0.0, p.y) * size;
		normal_out = normalize(vec3(p.x, 1.0, p.y));
	} else {
		if (leaf == 3.0) radial = forward;
		if (leaf == 4.0) radial = -across;
		if (leaf == 5.0) radial = -forward;
		vec2 p = mix(radial + vec2(-radial.y, radial.x) * (0.78 * side), 0.1 * radial, row);
		offset = vec3(p.x, mix(-0.38, 0.63, row), p.y) * size;
		normal_out = normalize(vec3(radial.x, 1.0, radial.y));
	}
	vec3 cream = mix(vec3(0.62, 0.56, 0.40), vec3(0.25, 0.14, 0.055), smoothstep(0.62, 0.95, age));
	colour_out = cream * (leaf == 1.0 ? 1.0 : 0.65 + 0.26 * row);
	if (leaf == 1.0 && row == 0.5) colour_out *= vec3(0.74, 0.86, 0.59);
}

// Fold the two articulated ribbons into opposite halves of a shallow,
// eight-sided flower. The inner edges share the centre and both poles.
// Tilt the whole corolla with the stalk, even when pressed across the soil.
void dandelion_head(float leaf, float row, float side, vec2 across, vec3 axis, float radius,
		out vec3 offset, out vec3 normal_out, out vec2 uv) {
	float outer = step(0.0, side);
	float y = 2.0 * row - 1.0;
	vec2 disc = vec2((1.0 - 2.0 * leaf) * outer, y) * (1.0 - 0.293 * outer * abs(y));
	vec3 right = vec3(across.x, 0.0, across.y);
	right = normalize(right - axis * dot(right, axis));
	vec3 radial = right * disc.x + cross(axis, right) * disc.y;
	offset = radius * (radial - axis * (0.27 * dot(disc, disc)));
	normal_out = normalize(axis + 0.55 * radial);
	// Reserve x in [3,5] for radial detail. Ordinary blades occupy [-1,1].
	uv = disc + vec2(4.0, 0.0);
}

void shape_blade(inout vec3 vertex, vec3 base, vec3 eye, float ppm, int id, out vec3 normal_out,
		out vec3 colour_out, inout vec2 detail_uv, inout float visibility) {
	float side = vertex.x;
	float row = vertex.y;
	float leaf = vertex.z;
	vertex = vec3(0.0);
	normal_out = vec3(0.0, 1.0, 0.0);
	colour_out = vec3(0.0);
	if (ppm * 0.003 <= (wheel_detail ? 0.42 : 0.2)) return;
	if (!wheel_detail && id >= sparse_count && ppm <= dense_ppm) return;
	// Interleave the foreground with the aircraft instead of fading both
	// out over the same roots when the camera comes up to a wheel.
	vec2 cell = base.xz * 32.0 + (foreground ? vec2(5.7, 9.1) : vec2(0.0));
	vec3 seed = runway_seed(cell);
	vec2 point = base.xz + (seed.xy - 0.5) * window.z * 1.16;
	float fringe = border(point - window.xy, window.w, seed.z);
	if (!wheel_detail && id >= sparse_count) fringe *= smoothstep(dense_ppm, 2.4 * dense_ppm, ppm);
	// Since lod <= 1, a crown outside its coverage interval cannot
	// survive the later per-leaf test. Skip both noise fields there.
	float start = foreground ? 0.55 * fract(seed.y * 37.1 + seed.x * 17.7) : 0.0;
	if (fringe <= start) return;
	float mask = foreground ? 1.0 : fringe;
	// Club's consolidated turf is flat. Keep clear of the rotor pad, threshold
	// lights and both rows of edge stakes (20 m spacing). No blades on the pad.
	float edge = runway_edge(point);
	bool apron = launch_pad.z > 0.0 && edge > 2.0;
	if (apron) {
		vec2 inside = min(point - launch_bounds.xy, launch_bounds.zw - point);
		vec2 outside = abs(point - launch_pad.xy) - launch_pad.zw;
		mask *= smoothstep(0.0, 0.32, min(inside.x, inside.y)) * smoothstep(0.0, 0.12, max(outside.x, outside.y));
	} else {
		mask *= runway_cover(point, edge);
		mask *= smoothstep(0.15, 0.25, length(vec2(mod(point.x, 20.0) - 10.0, edge - 0.4)));
	}
	// Fade only the last few centimetres at a low FPV lens. No screen overlay.
	if (wheel_count == 0 && eye.y < 0.14) {
		mask *= smoothstep(0.035, 0.11, length(vec3(point.x, 0.0, point.y) - eye));
	}

	if (mask <= 0.0) return;

	// Neighbouring plants share a broad growth habit and form smaller clumps
	// within it. Individual cuts stay irregular even in a newly mown patch.
	vec3 patch = runway_patch(point);
	float wear = runway_wear(patch);
	mask *= 1.0 - smoothstep(0.18 + 0.62 * seed.y, 1.0, wear);
	if (mask <= 0.0) return;
	// Scatter by crown, independently of the jitter that places the roots.
	// Keep flowers out of the strip. A wetter pocket favours clover, while
	// plantain and dandelion share breaks in the taller grass.
	bool verge = foreground && meadow_accents && edge > 0.36;
	bool clover = verge && patch.y > 0.64 && patch.x < 0.16;
	bool bloom = clover && seed.x > (apron ? 0.969 : 0.995);
	bool pocket = verge && patch.z > 0.44 && patch.x < 0.52 && !clover;
	bool dandelion = pocket && seed.z < (apron ? 0.005 : 0.016);
	bool plantain = pocket && seed.z > 0.915 && patch.y < 0.62;
	bool flower = bloom || (dandelion && leaf < 4.0);
	bool head_vertex = bloom ? leaf > 0.0 : (dandelion && leaf < 2.0);
	// Two crossing triangular stems share the same tip. The last two
	// triangles stay at the base as spreading leaves when the stem is cut.
	bool basal = dandelion && !flower;
	// Two articulated ribbons plus two triangles make three leaflets.
	// The triangles share the third leaflet's shoulders and centreline.
	bool leaflet = clover && seed.x < 0.38 && leaf < 4.0;
	if ((leaflet || plantain) && leaf >= 2.0) {
		row = row == 0.0 ? 0.5 : mod(leaf, 2.0);
		detail_uv.y = row;
	}
	if (plantain || basal) detail_uv.x -= 4.0;
	float index = flower || leaflet || plantain || dandelion ? 0.0 : leaf;
	vec3 blade = runway_seed(cell.yx * 2.0 + vec2(index * 13.1, 71.0 + index));
	bool short_leaf = index >= 2.0;
	vec3 clump = runway_clump(point);
	vec3 cut = fract(blade.yzx * vec3(13.7, 17.1, 23.3) + seed.zxy);
	float dry = clamp(patch.x + 0.57 * (clump.x - 0.5), 0.0, 1.0);
	float broad = smoothstep(0.08, 0.92, 0.53 * patch.y + 0.47 * clump.y);
	float straw = smoothstep(0.87, 1.0, cut.x + 0.45 * dry + (short_leaf ? 0.06 : 0.0));
	float growth = 0.64 + 0.59 * clump.y + 0.27 * (seed.z - 0.5);
	// The mower leaves an uneven shoulder outside the strip. Longer green
	// leaves rise above the stubble while dry clippings remain close to ground.
	float lip = smoothstep(0.0, 0.28 + 0.30 * clump.z, edge);
	// Mown apron with scattered taller shoots. Keep an open view of the first gate.
	if (apron) lip *= 0.14 + 0.42 * patch.y * clump.y;
	float uncut = lip * (1.0 - 0.82 * straw) * (short_leaf ? 0.48 : 1.0);
	float length_m = (0.015 + 0.018 * blade.x * blade.x) * growth * (1.0 + uncut * (1.35 + 1.2 * patch.y));
	// Short stubble in thin spots, with a few arching survivors.
	if (short_leaf) length_m *= mix(0.56, 1.00, cut.z);
	// Break up the canopy skyline without exceeding the 96 mm culling bound.
	float tussock = smoothstep(0.25, 0.83, patch.y * 0.64 + clump.z * 0.36);
	length_m *= 1.0 + uncut * (0.55 * tussock - 0.19);
	float h = min(length_m * (1.0 - dry * 0.29), 0.074 + 0.022 * cut.z);
	float width_m = mix(0.0012, 0.003, clamp(0.63 * blade.y + 0.46 * broad, 0.0, 1.0));
	width_m *= (1.0 - 0.24 * straw) * (1.0 + 0.22 * uncut * broad);
	if (leaflet) {
		h = 0.011 + 0.012 * cut.x;
		width_m = 0.008 + 0.006 * cut.z;
		straw = 0.0;
	} else if (plantain || basal) {
		h = 0.044 + 0.029 * cut.x;
		width_m = 0.010 + 0.009 * cut.z;
		straw = 0.0;
	} else if (flower) {
		h = dandelion ? 0.056 + 0.028 * cut.x : 0.041 + 0.037 * cut.x;
		width_m = dandelion ? 0.0024 : 0.0015;
		straw = 0.0;
	}
	float lod = smoothstep(1.5, 4.0, ppm * h) * smoothstep(0.2, 0.6, ppm * width_m);
	if (wheel_detail) lod *= smoothstep(0.42, 0.8, ppm * width_m);
	// Moving the camera must not shorten foreground plants or pull them
	// out of contact. Stagger coverage by crown, independent of the species.
	if (foreground) {
		visibility = smoothstep(start, start + 0.45, fringe * lod);
		if (visibility <= 0.0) return;
		lod = 1.0;
	}
	float scale = height_weight * mask * lod;
	if (scale <= 0.0) return;

	float lay = patch.z + 0.59 * (clump.z - 0.5);
	float angle = TAU * (lay + (blade.z - 0.5) * mix(0.31, 1.0, seed.x));
	if (leaflet) angle += (TAU / 3.0) * min(leaf, 2.0);
	if (plantain) {
		// Two full leaves and two paired triangles. Both halves of each
		// diamond must see exactly the same wind, contact and blade seed.
		float spoke = leaf < 2.0 ? leaf : 2.0 + step(4.0, leaf);
		angle += (1.42 + 0.28 * cut.y) * spoke;
		h *= 0.73 + 0.27 * fract(0.38 * spoke + seed.y);
	}
	if (basal) angle += (leaf - 4.0) * 2.6;
	vec2 across = vec2(cos(angle), sin(angle));
	vec2 lean = vec2(-across.y, across.x);
	vec2 centre = leaflet || plantain || dandelion ? point : point + across * ((index - 2.5) * window.z * mix(0.06, 0.23, seed.y));
	vec3 root = vec3(centre.x, 0.0, centre.y);
	float gust = sin(TAU * fract(sim_clock * 0.25) + dot(point, vec2(1.7, 0.8)) + 2.0 * patch.z);
	// Fresh shoots flex freely. The dry cuttings lie low and respond less.
	float flex = (0.72 + 0.56 * blade.x) * (1.0 - 0.69 * straw);
	vec2 bend = lean * (0.15 + 1.69 * cut.y * cut.y + 2.9 * straw);
	// Long upright stems emerge above a skirt of outward-arching leaves.
	bend *= 1.0 + uncut * (0.72 - clump.y);
	// Fresh cuttings lie among the dry straw. Use the local mowing direction.
	bool cutting = short_leaf && cut.z < 0.19 && straw < 0.35 && lip < 0.5;
	if (cutting) bend = vec2(3.8, 1.4 * (patch.z - 0.5)) + lean;
	if (leaflet) bend = lean * (1.6 + cut.z);
	if (plantain || basal) bend = lean * (1.35 + 2.4 * cut.y);
	if (flower) bend *= 0.24;
	bend += wind_vec.xz / max(length(wind_vec.xz), 5.0) * (0.32 + 0.12 * gust) * flex;
	bend += 1.85 * rotor_outflow(root.xz, sim_clock) * flex;
	// Read the same world-space tread impression as the soil. No map is
	// allocated for grass alone. The live wheel still controls deeper contact.
	vec4 track = vec4(0.0);
	float laid = 0.0;
	if (wheel_region.z > 0.0) {
		track = wheel_impression(root.xz);
		laid = min(1.0, length(track.xy));
		// Pin crushed shoots against crosswinds. The same world-space lay
		// drives bent tips, the fold near the root and the ground's nap.
		bend = bend * (1.0 - 0.88 * laid) + (2.1 + 0.9 * blade.x) * track.xy;
	}
	// Use the visible length, including the window taper and screen-space LOD.
	// Each jointed leaf is two segments. The four shoots are straight.
	vec2 bow = across * (cut.z - 0.5);
	float curl = 0.12 + 0.58 * seed.y;
	vec3 tip = stem_dir(bend) * (h * scale);
	bool straight = short_leaf || dandelion;
	vec3 joint = straight ? 0.5 * tip : stem_dir(bend * mix(curl, 1.0, 0.5) + 0.5 * bow) * (0.5 * h * scale);
	vec2 shoulder = vec2(0.0);
	if (leaflet || plantain) shoulder = normalize(across + lean * 1.25 * (seed.z - 0.5)) * (0.5 * width_m * scale);
	if (basal) shoulder = across * (0.5 * width_m * scale);
	// Every stalk and head vertex uses the same unpressed pose. Test the
	// visible disc inside the petal tips, including at reduced coverage.
	float radius = (dandelion ? 0.008 + 0.005 * seed.y : 0.003 + 0.0025 * seed.y) * scale;
	vec4 corolla = vec4(0.0);
	if (flower) corolla = vec4(dandelion ? stem_dir(bend) : vec3(0.0, 1.0, 0.0), 0.90 * radius);
	vec4 contact = vec4(0.0);
	if (belt_contact) {
		contact = belt_brush(root, joint, tip, h * scale, straight, shoulder, corolla, tyre_a, tyre_c, axle_a)
			+ belt_brush(root, joint, tip, h * scale, straight, shoulder, corolla, tyre_b, tyre_d, axle_b);
	} else {
		// Uniform trip count. Keep the segment solver in one loop body.
		for (int i = 0; i < wheel_count; i++) {
			vec4 tyre = i == 0 ? tyre_a : (i == 1 ? tyre_b : (i == 2 ? tyre_c : tyre_d));
			vec4 axle = i == 0 ? axle_a : (i == 1 ? axle_b : (i == 2 ? axle_c : axle_d));
			contact += brush(root, joint, tip, h * scale, straight, shoulder, corolla, tyre, axle);
		}
	}
	bend += contact.xy * 4.5;
	float press = min(max(contact.w, laid), 1.0);
	vec2 curve = bend * mix(curl, 1.0, row) + bow * (1.0 - row);
	vec3 stem = stem_dir(curve);
	// Mix pointed tips and wider diagonal mower cuts on the articulated leaves.
	float clipped = smoothstep(0.26, 0.86, cut.z) * (1.0 - 0.85 * uncut);
	float width = side * width_m * mix(0.50, 0.022 + 0.37 * clipped, row * row);
	if (leaflet) width = side * width_m * (row == 0.5 ? 0.5 : 0.31 * row);
	if (plantain) width = side * width_m * (row == 0.5 ? 0.5 : 0.045);
	vec2 twist = normalize(across + lean * row * (seed.z - 0.5) * 2.5);
	if (dandelion && leaf == 3.0) twist = vec2(-twist.y, twist.x);
	float trim = leaflet || plantain ? 0.0 : width * (blade.x - 0.5) * 1.8 * clipped * row * row;
	vec3 offset = stem * (h * row + trim) + vec3(twist.x, 0.0, twist.y) * width;
	offset *= scale;
	offset.y *= 1.0 - 0.72 * press;
	// All vertices of a flower head must disappear together if its stalk is cut.
	float nick = 0.0;
	if (prop_disc.w > 0.0 && press == 0.0 && (row > 0.0 || head_vertex)) {
		vec3 relative = root - prop_disc.xyz;
		float lower = trim_segment(relative, joint);
		float upper = trim_segment(relative + joint, tip - joint);
		if (head_vertex && min(lower, upper) < 1.0) return;
		if (lower < 1.0 || (row == 1.0 && upper < 1.0)) {
			offset = lower < 1.0 ? joint * lower : mix(joint, tip, upper);
			offset.xz += twist * width * scale;
			nick = 1.0;
		}
	}
	if (head_vertex) {
		vec3 head = stem_dir(bend) * (h * scale);
		head.y *= 1.0 - 0.72 * press;
		if (dandelion) {
			dandelion_head(leaf, row, side, across, stem_dir(bend),
				radius, offset, normal_out, detail_uv);
			offset.y *= 1.0 - 0.72 * press;
			colour_out = mix(vec3(0.92, 0.41, 0.008), vec3(1.0, 0.74, 0.035), cut.z);
		} else {
			flower_head(leaf, row, side, across, radius, cut.z,
				offset, normal_out, colour_out);
		}
		if (track.b > 0.0) colour_out = wheel_blade_color(colour_out, track.b, false);
		colour_out *= 1.0 - 0.56 * min(contact.z, 1.0);
		vertex = root - base + head + offset;
		return;
	}
	vertex = (root - base) + offset;
	// Tilt the two edges apart to light a shallow fold without another vertex.
	vec2 normal_xz = twist * (0.55 * side) - 0.8 * stem.xz;
	normal_out = normalize(vec3(normal_xz.x, 1.0, normal_xz.y));
	vec3 tint = mix(vec3(0.041, 0.099, 0.029), vec3(0.124, 0.187, 0.041), broad);
	// Cooler fine fescue, warm new tips and older olive tufts share a site.
	float cool = smoothstep(0.40, 0.83, 0.72 * patch.z + 0.28 * clump.x);
	tint *= mix(vec3(1.13, 1.04, 0.87), vec3(0.68, 1.04, 1.54), cool);
	tint *= 0.85 + 0.29 * cut.y + row * (0.15 * tussock);
	tint = mix(tint, vec3(0.18, 0.169, 0.060), dry * 0.66);
	tint = mix(tint, mix(vec3(0.166, 0.106, 0.052), vec3(0.39, 0.33, 0.22), blade.y), straw);
	if (cutting) tint *= vec3(1.27, 1.10, 1.02);
	if (leaflet) {
		tint = mix(vec3(0.028, 0.075, 0.024), vec3(0.082, 0.15, 0.052), blade.y);
		if (row == 0.5) tint *= vec3(1.48, 1.32, 1.40);
	}
	if (plantain || basal) {
		tint = mix(vec3(0.041, 0.10, 0.040), vec3(0.115, 0.19, 0.092), cut.z);
		if (basal) tint *= vec3(0.79, 1.15, 0.69);
	}
	tint = mix(tint, vec3(0.31, 0.32, 0.12), 0.5 * nick);
	if (track.b > 0.0) {
		// Stable variation within each tuft breaks up a uniform painted stripe.
		float coat = wheel_blade_soil(track.b, laid, row);
		coat = clamp(coat * (0.68 + 0.84 * cut.x), 0.0, 1.0);
		tint = wheel_blade_color(tint, coat, false);
	}
	float root_light = mix(0.20 + 0.06 * dry, 1.34, row) * (1.0 - 0.48 * min(contact.z, 1.0));
	colour_out = tint * root_light * (0.64 + 0.38 * cut.z + 0.33 * blade.y);
}

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	blade_uv = VERTEX.xy;
	coverage = 1.0;
	// A tyre camera often sees only a slice of each grid. Test the tuft once
	// per vertex before noise, wind and contact. Bound jitter, spread and the
	// longest bent leaf in metres, including asymmetric stereo projections.
	vec3 centre = (VIEW_MATRIX * vec4(base, 1.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * vec4(centre, 1.0);
	vec2 lens = abs(vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]));
	// Support of a sphere against the two clip planes of each axis.
	// A root jitters by at most sqrt(2)*0.58 pitches, then spreads
	// radially by 2.5*0.23 pitches. Allow another 102 mm for the leaf.
	vec2 depth = 1.0 + abs(PROJECTION_MATRIX[2].xy);
	vec2 reach = (0.102 + 1.40 * window.z) * sqrt(lens * lens + depth * depth);
	blade_colour = vec3(0.0);
	blade_normal = vec3(0.0, 1.0, 0.0);
	if (all(lessThanEqual(abs(clip.xy), vec2(clip.w) + reach))) {
		float ppm = 0.5 * VIEWPORT_SIZE.y * lens.y / max(length(centre), 0.01);
		shape_blade(VERTEX, base, CAMERA_POSITION_WORLD, ppm, INSTANCE_ID, blade_normal, blade_colour, blade_uv, coverage);
	} else {
		VERTEX = vec3(0.0);
	}
	world_pos = base + VERTEX;
	air_light = vec3(0.0);
	air_through = vec3(1.0);
	if (blade_colour.r > 0.0) {
		vec3 path = world_pos - CAMERA_POSITION_WORLD;
		float d = length(path);
		vec3 v = path / max(d, 1e-3);
		air_light = openrc_air_toward(v, haze_lin, sun_dir, sun_lin * sun_scatter, lobe_lin, lobe_dir, lobe_k, lobe_height);
		air_through = openrc_air_through(beta, CAMERA_POSITION_WORLD, v, d);
	}
	// The two broad grids scale XZ spacing only. Keep each leaf in field metres.
	VERTEX.xz /= MODEL_MATRIX[0].x;
}

void fragment() {
	NORMAL = normalize(mat3(VIEW_MATRIX) * blade_normal);
	// A pale central vein and a bleached cut edge disappear before they alias.
	vec2 footprint = fwidth(blade_uv);
	if (coverage < 1.0) {
		// Opaque cutouts anchored to the leaf, never to frame or screen pixels.
		vec2 cell = floor(blade_uv * vec2(31.0, 67.0));
		float threshold = fract(52.982 * fract(dot(cell, vec2(0.06711056, 0.00583715))));
		if (threshold >= coverage) discard;
	}
	if (blade_uv.x > 2.0) {
		vec2 disc = blade_uv - vec2(4.0, 0.0);
		float r = length(disc);
		float density = max(footprint.x, footprint.y);
		float detail = smoothstep(4.0, 12.0, r / max(density, 0.0001));
		float angle = atan(disc.y, disc.x + 0.00001);
		float floret = 23.0 * angle + 1.7 * sin(5.0 * angle) + 2.0 * r;
		float rays = sin(floret);
		// Resolve the notches only when several pixels span each floret.
		float rim = 0.906 + detail * (0.038 * sin(9.0 * angle) - 0.17 * pow(0.5 - 0.5 * rays, 3.0));
		if (r > rim) discard;
		float inner = sin(15.0 * angle + 3.0 * r);
		float petals = mix(inner, rays, smoothstep(0.38, 0.55, r + 0.07 * inner));
		ALBEDO = blade_colour * mix(vec3(0.84, 0.52, 0.28), vec3(1.12, 1.20, 1.0), smoothstep(0.12, 0.75, r))
			* (1.0 + 0.32 * detail * petals);
	} else if (blade_uv.x < -2.0) {
		// The long leaves have parallel ribs and a lighter midrib.
		float u = abs(blade_uv.x + 4.0);
		float midrib = 1.0 - smoothstep(0.0, 0.11, u);
		float ribs = cos(14.0 * u + blade_uv.y);
		float detail = 1.0 - smoothstep(0.07, 0.32, footprint.x);
		ALBEDO = blade_colour * (1.0 + detail * (0.52 * midrib + 0.09 * ribs) - 0.21 * u);
	} else {
		float resolved = 1.0 - smoothstep(0.2, 0.9, footprint.x);
		float vein = 1.0 - smoothstep(0.0, 0.28, abs(blade_uv.x));
		float cut_edge = smoothstep(0.90, 1.0, blade_uv.y);
		ALBEDO = blade_colour * (1.0 + resolved * (vein * 0.18 + vec3(0.39, 0.17, 0.14) * cut_edge));
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	cloud_transmission = cloud_sunlight(world_pos, sun_dir);
	OPENRC_AIR(air_light, air_through)
}

void light() {
	float nl = max(dot(NORMAL, LIGHT), 0.0);
	float diffuse = (LIGHT_IS_DIRECTIONAL ? grass_canopy_nl(nl, dot(VIEW_MATRIX[1].xyz, LIGHT), 0.9) : nl) / PI;
	DIFFUSE_LIGHT += LIGHT_COLOR * diffuse * ATTENUATION * (LIGHT_IS_DIRECTIONAL && dot(LIGHT, mat3(VIEW_MATRIX) * sun_dir) > 0.9999 ? cloud_transmission : 1.0);
	OPENRC_SUN_BLEND
}
