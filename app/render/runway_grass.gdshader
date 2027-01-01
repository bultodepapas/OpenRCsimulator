// L11a-R5. A patch selects lattice points. All variation lives in field metres.
shader_type spatial;
render_mode cull_disabled;
#include "res://render/cloud_sunlight.gdshaderinc"
#include "res://render/grass_canopy.gdshaderinc"
#include "res://render/world/air.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"
#include "res://render/rotor/surface_wash.gdshaderinc"
#include "res://render/runway_grass_pattern.gdshaderinc"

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
uniform vec4 axle_a;
uniform vec4 axle_b;
uniform vec4 axle_c;
uniform vec4 prop_disc = vec4(0.0);
uniform vec3 prop_axis = vec3(0.0, 0.0, 1.0);
instance uniform vec4 window;
instance uniform bool foreground = false;
instance uniform bool wheel_detail = false;

varying vec3 blade_colour;
varying vec3 blade_normal;
varying vec3 world_pos;
varying vec2 blade_uv;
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

// Check radial overlap only on the portion inside the tyre width. Searching
// the infinite axle first can miss the sidewall on an oblique approach.
vec2 tyre_gap(vec3 delta, vec3 segment, vec4 tyre, vec4 axle) {
	float axial = dot(delta, axle.xyz);
	float travel = dot(segment, axle.xyz);
	vec2 span = axial_span(axial, travel, axle.w + 0.002);
	vec3 radial = delta - axle.xyz * axial;
	vec3 step_r = segment - axle.xyz * travel;
	float t = -dot(radial, step_r) / max(dot(step_r, step_r), 1e-9);
	t = span.x <= span.y ? clamp(t, span.x, span.y) : clamp(t, 0.0, 1.0);
	float along = axial + travel * t;
	float rim = length(radial + step_r * t) - tyre.w;
	return vec2(max(rim, abs(along) - axle.w), along);
}

vec4 brush(vec3 root, vec3 joint, vec3 tip, vec4 tyre, vec4 axle) {
	vec3 delta = root - tyre.xyz;
	// Longest leaf plus the tyre and its shading falloff, including the sidewall.
	if (dot(delta, delta) > 0.18 * 0.18) return vec4(0.0);
	vec2 lower = tyre_gap(delta, joint, tyre, axle);
	vec2 upper = tyre_gap(delta + joint, tip - joint, tyre, axle);
	vec2 nearest = lower.x < upper.x ? lower : upper;
	float touch = 1.0 - smoothstep(-0.003, 0.002, nearest.x);
	// Only the blades beside the rubber lose light. The ground has its own contact patch.
	float shade = 1.0 - smoothstep(0.0, 0.021, nearest.x);
	return vec4(axle.xz * (nearest.y < 0.0 ? -touch : touch), shade, touch);
}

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
		offset = vec3(p.x, mix(-0.18, 0.63, row), p.y) * size;
		normal_out = normalize(vec3(radial.x, 1.0, radial.y));
	}
	vec3 cream = mix(vec3(0.62, 0.56, 0.40), vec3(0.25, 0.14, 0.055), smoothstep(0.62, 0.95, age));
	colour_out = cream * (leaf == 1.0 ? 1.0 : 0.65 + 0.26 * row);
}

void shape_blade(inout vec3 vertex, vec3 base, float ppm, int id, out vec3 normal_out, out vec3 colour_out) {
	float side = vertex.x;
	float row = vertex.y;
	float leaf = vertex.z;
	// Interleave the foreground with the aircraft instead of fading both
	// out over the same roots when the camera comes up to a wheel.
	vec2 cell = base.xz * 32.0 + (foreground ? vec2(5.7, 9.1) : vec2(0.0));
	vec3 seed = runway_seed(cell);
	vec2 point = base.xz + (seed.xy - 0.5) * window.z * 1.16;
	float mask = border(point - window.xy, window.w, seed.z);
	// Club's consolidated turf is flat. Keep clear of the rotor pad, threshold
	// lights and both rows of edge stakes (20 m spacing). No blades on the pad.
	float edge = runway_edge(point);
	mask *= runway_cover(point, edge);
	mask *= smoothstep(0.15, 0.25, length(vec2(mod(point.x, 20.0) - 10.0, edge - 0.4)));

	vertex = vec3(0.0);
	normal_out = vec3(0.0, 1.0, 0.0);
	colour_out = vec3(0.0);
	if (!wheel_detail && id >= sparse_count) mask *= smoothstep(dense_ppm, 2.4 * dense_ppm, ppm);
	if (mask <= 0.0 || ppm * 0.003 <= (wheel_detail ? 0.42 : 0.2)) return;

	// Neighbouring plants share a broad growth habit and form smaller clumps
	// within it. Individual cuts stay irregular even in a newly mown patch.
	vec3 patch = runway_patch(point);
	float wear = runway_wear(patch);
	mask *= 1.0 - smoothstep(0.18 + 0.62 * seed.y, 1.0, wear);
	if (mask <= 0.0) return;
	// Keep the active strip clean. A moist patch can carry a low mat of
	// broad leaves and, much less often, a cream or spent flower head.
	bool clover = foreground && meadow_accents && edge > 0.36 && patch.y > 0.64 && patch.x < 0.16;
	bool flower = clover && seed.x > 0.995;
	float index = flower ? 0.0 : leaf;
	vec3 blade = runway_seed(cell.yx * 2.0 + vec2(index * 13.1, 71.0 + index));
	bool short_leaf = index >= 2.0;
	vec3 clump = runway_noise(point * 24.0 + vec2(23.4, 74.1));
	vec3 cut = fract(blade.yzx * vec3(13.7, 17.1, 23.3) + seed.zxy);
	float dry = clamp(patch.x + 0.57 * (clump.x - 0.5), 0.0, 1.0);
	float broad = smoothstep(0.08, 0.92, 0.53 * patch.y + 0.47 * clump.y);
	float straw = smoothstep(0.87, 1.0, cut.x + 0.45 * dry + (short_leaf ? 0.06 : 0.0));
	float growth = 0.72 + 0.54 * clump.y + 0.24 * (seed.z - 0.5);
	// The mower leaves an uneven shoulder outside the strip. Longer green
	// leaves rise above the stubble while dry clippings remain close to ground.
	float lip = smoothstep(0.0, 0.28 + 0.30 * clump.z, edge);
	float uncut = lip * (1.0 - 0.82 * straw) * (short_leaf ? 0.48 : 1.0);
	float length_m = (0.015 + 0.018 * blade.x * blade.x) * growth * (1.0 + uncut * (1.35 + 1.2 * patch.y));
	// Short stubble in thin spots, with a few arching survivors.
	if (short_leaf) length_m *= mix(0.56, 1.00, cut.z);
	float h = min(length_m * (1.0 - dry * 0.29), 0.096);
	float width_m = mix(0.0012, 0.003, clamp(0.63 * blade.y + 0.46 * broad, 0.0, 1.0));
	width_m *= 1.0 - 0.24 * straw;
	bool leaflet = clover && !flower && !short_leaf && seed.x < 0.38;
	if (leaflet) {
		h = 0.013 + 0.017 * cut.x;
		width_m = 0.007 + 0.005 * cut.z;
		straw = 0.0;
	} else if (flower) {
		h = 0.041 + 0.037 * cut.x;
		width_m = 0.0015;
		straw = 0.0;
	}
	float lod = smoothstep(1.5, 4.0, ppm * h) * smoothstep(0.2, 0.6, ppm * width_m);
	if (wheel_detail) lod *= smoothstep(0.42, 0.8, ppm * width_m);
	float scale = height_weight * mask * lod;
	if (scale <= 0.0) return;

	float lay = patch.z + 0.59 * (clump.z - 0.5);
	float angle = TAU * (lay + (blade.z - 0.5) * mix(0.31, 1.0, seed.x));
	vec2 across = vec2(cos(angle), sin(angle));
	vec2 lean = vec2(-across.y, across.x);
	vec2 centre = point + across * ((index - 2.5) * window.z * mix(0.06, 0.23, seed.y));
	vec3 root = vec3(centre.x, 0.0, centre.y);
	float gust = sin(TAU * fract(sim_clock * 0.25) + dot(point, vec2(1.7, 0.8)) + 2.0 * patch.z);
	// Fresh shoots flex freely. The dry cuttings lie low and respond less.
	float flex = (0.72 + 0.56 * blade.x) * (1.0 - 0.69 * straw);
	vec2 bend = lean * (0.15 + 1.69 * cut.y * cut.y + 2.9 * straw);
	if (leaflet) bend = lean * (1.1 + cut.z);
	if (flower) bend *= 0.24;
	bend += wind_vec.xz / max(length(wind_vec.xz), 5.0) * (0.32 + 0.12 * gust) * flex;
	bend += 1.85 * rotor_outflow(root.xz, sim_clock) * flex;
	// Use the visible length, including the window taper and screen-space LOD.
	// Each jointed leaf is two segments. The four shoots are straight.
	vec2 bow = across * (cut.z - 0.5);
	float curl = 0.12 + 0.58 * seed.y;
	vec3 tip = stem_dir(bend) * (h * scale);
	vec3 joint = short_leaf ? 0.5 * tip : stem_dir(bend * mix(curl, 1.0, 0.5) + 0.5 * bow) * (0.5 * h * scale);
	vec4 contact = brush(root, joint, tip, tyre_a, axle_a) + brush(root, joint, tip, tyre_b, axle_b)
		+ brush(root, joint, tip, tyre_c, axle_c);
	bend += contact.xy * 4.5;
	float press = min(contact.w, 1.0);
	vec2 curve = bend * mix(curl, 1.0, row) + bow * (1.0 - row);
	vec3 stem = stem_dir(curve);
	// Mix pointed tips and wider diagonal mower cuts on the articulated leaves.
	float clipped = smoothstep(0.26, 0.86, cut.z) * (1.0 - 0.85 * uncut);
	float width = side * width_m * mix(0.50, 0.022 + 0.37 * clipped, row * row);
	if (leaflet) width = side * width_m * (row == 0.5 ? 0.5 : 0.05 + 0.13 * row);
	vec2 twist = normalize(across + lean * row * (seed.z - 0.5) * 2.5);
	float trim = width * (blade.x - 0.5) * 1.8 * clipped * row * row;
	vec3 offset = stem * (h * row + trim) + vec3(twist.x, 0.0, twist.y) * width;
	offset *= scale;
	offset.y *= 1.0 - 0.72 * press;
	// All vertices of a flower head must disappear together if its stalk is cut.
	bool head_vertex = flower && leaf > 0.0;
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
		flower_head(leaf, row, side, across, (0.003 + 0.0025 * seed.y) * scale, cut.z,
			offset, normal_out, colour_out);
		colour_out *= 1.0 - 0.56 * min(contact.z, 1.0);
		vertex = root - base + head + offset;
		return;
	}
	vertex = (root - base) + offset;
	// Tilt the two edges apart to light a shallow fold without another vertex.
	vec2 normal_xz = twist * (0.55 * side) - 0.8 * stem.xz;
	normal_out = normalize(vec3(normal_xz.x, 1.0, normal_xz.y));
	vec3 tint = mix(vec3(0.041, 0.099, 0.029), vec3(0.124, 0.187, 0.041), broad);
	tint = mix(tint, vec3(0.18, 0.169, 0.060), dry * 0.66);
	tint = mix(tint, mix(vec3(0.166, 0.106, 0.052), vec3(0.39, 0.33, 0.22), blade.y), straw);
	if (leaflet) tint = mix(vec3(0.028, 0.075, 0.024), vec3(0.082, 0.15, 0.052), blade.y);
	tint = mix(tint, vec3(0.31, 0.32, 0.12), 0.5 * nick);
	float root_light = mix(0.17, 1.34, row) * (1.0 - 0.56 * min(contact.z, 1.0));
	colour_out = tint * root_light * (0.64 + 0.38 * cut.z + 0.33 * blade.y);
}

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	blade_uv = VERTEX.xy;
	// A tyre camera often sees only a slice of each grid. Test the tuft once
	// per vertex before noise, wind and contact. Bound jitter, spread and the
	// longest bent leaf in metres, including asymmetric stereo projections.
	vec3 centre = (VIEW_MATRIX * vec4(base, 1.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * vec4(centre, 1.0);
	vec2 lens = abs(vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]));
	vec2 reach = (0.102 + 1.65 * window.z) * (1.0 + lens + abs(PROJECTION_MATRIX[2].xy));
	blade_colour = vec3(0.0);
	blade_normal = vec3(0.0, 1.0, 0.0);
	if (all(lessThanEqual(abs(clip.xy), vec2(clip.w) + reach))) {
		float ppm = 0.5 * VIEWPORT_SIZE.y * lens.y / max(length(centre), 0.01);
		shape_blade(VERTEX, base, ppm, INSTANCE_ID, blade_normal, blade_colour);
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
	float resolved = 1.0 - smoothstep(0.2, 0.9, fwidth(blade_uv.x));
	float vein = 1.0 - smoothstep(0.0, 0.28, abs(blade_uv.x));
	float cut_edge = smoothstep(0.90, 1.0, blade_uv.y);
	ALBEDO = blade_colour * (1.0 + resolved * (vein * 0.18 + vec3(0.39, 0.17, 0.14) * cut_edge));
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
