// Ground (L2; LANDSCAPE-PLAN, investigation 02). Ours, MIT. The grass texture in world space (one tile every tile_m
// metres), matte, and the haze written as custom FOG: the same colour formula as the engine's fog and the sky's
// horizon, exponential amount 1 − e^(−βd), plus a rim fade to full haze between rim_start and rim_end so the 6 km
// edge of the ground can never show (realistic haze leaves 36 % contrast there).
// Landscape improvement phases 2 and 5 (docs/research/landscape-improvement-2026-10-07, reports 01 and 03):
// - anti-tiling: Inigo Quilez's "technique 3" idea, our own code: an index noise picks two hashed offsets of the same
//   tile and blends them (2 textureGrad fetches); Hoskins' "hash without sine" (MIT) instead of sin() hashes;
// - macro variation: value noise at 9, 37 and 160 m plus dry patches, pinned to its mean around the pilot station so
//   the near view keeps its L9a brightness;
// - a far-field patchwork of fields (green, straw, stubble, ploughed) beyond about 1 km, so raised views do not end in
//   one even green band.
// L9c: flat field rectangles are composed in the rough ground pass, without depth-separated overlays.
// surface_kind 1/2 retain the existing plane fallback for custom layouts that cannot be consolidated.
// They first compute the rough grass exactly as the ground below does, then blend to mown turf inside a noisy border,
// so the edge is soft and irregular and never a colour seam. The runway adds filtered mowing stripes (view-dependent,
// as real stripes are) and worn touchdown zones. RC sessions optionally bind downloaded soil/grass detail maps.
// Dynamic turf follows the accepted presentation clock and active rotor footprint.
shader_type spatial;
render_mode cull_back;

#include "res://render/cloud_sunlight.gdshaderinc"
#include "res://render/wheel_impressions.gdshaderinc"
global uniform float sim_clock;
// Only the opted-in Club field sets this. Preserve the stock path on every other ground.
uniform float runway_response = 0.0;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
#include "res://render/runway_grass_pattern.gdshaderinc"
#endif
#include "res://render/rotor/surface_wash.gdshaderinc"
#include "res://render/grass_surface.gdshaderinc"
#include "res://render/treeline_ground.gdshaderinc"
#include "res://render/turf_detail.gdshaderinc"
#include "res://render/rc_ground_detail.gdshaderinc"
#include "res://render/grass_canopy.gdshaderinc"
#include "res://vehicles/ground/track_surface_detail.gdshaderinc"
#include "res://render/world/air.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"

// Both low-sun models exclude bare soil. The M2 trial replaces the ordinary canopy term.
varying float grass_canopy_weight;
uniform float canopy_fraction : hint_range(0.0, 1.0) = 0.0;
varying float canopy_weight;

uniform vec3 haze_lin = vec3(0.584, 0.768, 0.846);
uniform vec3 sun_dir = vec3(0.0, 0.707, 0.707);
uniform vec3 sun_lin = vec3(3.14159);
uniform float sun_scatter = 0.0;
// FW-22 time of day: the physical horizon lobe toward the brighter source (zero in the calibrated fixed-sun mode).
uniform vec3 lobe_lin = vec3(0.0);
uniform vec3 lobe_dir = vec3(1.0, 0.0, 0.0);
uniform float lobe_k = 8.0;
uniform float lobe_height = 1.5708;          // rad; the vertical e-folding of the lobe
uniform float beta = 0.00017;
uniform float rim_start = 4800.0;
uniform float rim_end = 6000.0;
// L7 clear preset: inverse distance distributes the artificial rim closure over projected screen rows.
uniform bool rim_angular = false;
// Phase 2 (estimates tuned on the spike of report 01: luminance spread 9-14 levels, tile repeat <= 0.30).
// Phase 5: the far-field patchwork.
uniform float fields_start_m = 700.0;
uniform float fields_full_m = 1300.0;
uniform float field_size_m = 230.0;
uniform float parcel_blend_m = 80.0;
uniform float parcel_strength = 0.6;        // of the crop factors below
uniform float fields_fade_start_m = 1800.0;  // the parcels fade out before the rim fade (L2: no step at the rim)
uniform float fields_fade_end_m = 3000.0;
// Phase 4: 0 rough, 1 mown, 2 runway; the surface's rectangle in render x/z (centre and half extents, m).
uniform int surface_kind = 0;
uniform vec2 rect_center = vec2(0.0);
uniform vec2 rect_half = vec2(1.0);
// Ground.MAX_SURFACES; initialized in full by configure_surfaces. Zero count keeps the legacy fixture unchanged.
// VQ-RTL-H4b. Optional native material metadata for secondary terrain hits.
uniform vec2 rt_terrain_center = vec2(0.0);
uniform int surface_count = 0;
uniform vec4 surface_rects[32];
uniform int surface_kinds[32];
uniform vec4 surface_bounds = vec4(0.0);
// GP-01: deterministic soil micro-relief. These amplitudes match GroundTerrain's estimates at the
// field's current rolling factors; terrain rectangles below use the same NED field layout and order.
uniform bool terrain_relief_enabled = false;
uniform bool rc_edge_relief = false;
uniform float terrain_runway_amplitude_m = 0.001;
uniform float terrain_rotorpad_amplitude_m = 0.0;
uniform float terrain_mown_amplitude_m = 0.004;
uniform float terrain_rough_amplitude_m = 0.007;
uniform float terrain_edge_blend_m = 0.5;
// Visual-only anti-aliasing: physics still samples relief at every wheel at every stage.
uniform float terrain_relief_start_m = 20.0;
uniform float terrain_relief_end_m = 80.0;
uniform float terrain_footprint_start_m = 0.08;
uniform float terrain_footprint_end_m = 0.41;
uniform int terrain_surface_count = 0;
uniform vec4 terrain_surface_rects[32];
uniform int terrain_surface_kinds[32];
uniform float mown_value = 1.25;      // report 04: rough = 0.75-0.85 × mown; the top keeps the runway readable at 100 m+
uniform float mown_desat = 0.15;      // saturation -0.05...-0.10 at this grass colour
uniform float grass_canopy : hint_range(0.0, 1.0) = 0.9; // low-sun lawn floor, render/grass_canopy.gdshaderinc
uniform float stripe_m = 1.5;         // one ride-on deck (1.2-1.8 m)
uniform float stripe_amp = 0.05;      // +-(3-6 %), below half the edge step
uniform float border_m = 0.6;         // noisy border, amplitude 0.3-0.8 m
uniform float wear = 0.45;            // touchdown wear weight, 10-30 m in from each threshold
uniform bool club_field_detail = false;

varying vec3 world_pos;
// LU-25: yield the exact validated bank footprint to the real basin geometry.
uniform int lake_mask_mode = 0; // 0 ordinary field, 1 outside bank (now a geometric cut, render/lake/lake_world.gd)
uniform int lake_bank_count = 0;
uniform vec2 lake_bank_points[64];
uniform vec4 lake_bank_bounds = vec4(0.0);

// Far-field land cover: integer-hash Voronoi parcels, each a crop colour factor. Borders blend over parcel_blend_m
// (hard edges at 2-5 km alias into row steps and shimmer from altitude).
vec3 crop(vec2 id) {
	float h = hash12(id + 91.7);
	if (h < 0.34) return vec3(1.0);                    // pasture like the field
	if (h < 0.52) return vec3(0.86, 0.97, 0.80);       // lush, darker green
	if (h < 0.68) return vec3(1.45, 1.18, 0.78);       // ripe cereal / straw
	if (h < 0.82) return vec3(1.22, 1.04, 0.82);       // stubble
	if (h < 0.93) return vec3(0.98, 0.80, 0.64);       // ploughed earth
	return vec3(1.10, 1.06, 0.92);                     // young crop
}

vec3 parcel(vec2 p, float pixel_m) {
	vec2 cell = floor(p / field_size_m);
	float d1 = 1e9;
	float d2 = 1e9;
	vec2 id1 = cell;
	vec2 id2 = cell;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			vec2 site = (c + 0.15 + 0.7 * hash22(c)) * field_size_m;
			float d = distance(p, site);
			if (d < d1) {
				d2 = d1;
				id2 = id1;
				d1 = d;
				id1 = c;
			} else if (d < d2) {
				d2 = d;
				id2 = c;
			}
		}
	}
	float cell_gap_m = d2 - d1;
	if (openrc_ground_ultra && club_field_detail) {
		// Keep the identities of neighbouring fields across the middle distance.
		// Integrate the narrow drainage margin into the meadow at grazing angles.
		float blend_m = max(12.0, 1.5 * pixel_m);
		vec3 fields = mix(crop(id2), crop(id1), 0.5 + 0.5 * smoothstep(0.0, blend_m, cell_gap_m));
		float margin = (1.0 - smoothstep(0.0, 9.0 + pixel_m, cell_gap_m))
			* (1.0 - smoothstep(4.0, 25.0, pixel_m));
		return mix(fields, vec3(0.40, 0.58, 0.52), margin);
	}
	return mix(crop(id2), crop(id1), 0.5 + 0.5 * smoothstep(0.0, parcel_blend_m, cell_gap_m));
}

// Relief is the existing horizon mesh. Warm exposed shoulders contrast with
// darker drainage folds. Use the true world height and slope, including when
// the camera rolls. Never displace flight surfaces or the distant road network.
vec3 valley_floor(vec3 turf, vec3 pos, vec3 up, float radius, float pixel_m) {
	float zone = smoothstep(155.0, 410.0, radius) * (1.0 - smoothstep(2700.0, 4450.0, radius));
	if (zone <= 0.0 || pixel_m > 180.0) return turf;
	vec2 p = pos.xz;
	float basin = vnoise(p / 335.0 + 12.7);
	float fold = vnoise(p / 122.0 + vec2(basin * 1.6, 2.7));
	float cover = mix(basin, fold, 0.57 * (1.0 - smoothstep(46.0, 122.0, pixel_m)));
	float slope = length(up.xz);
	float gravel = smoothstep(0.07, 0.26, slope + 0.095 * cover);
	float high = smoothstep(4.0, 70.0, pos.y);
	// No absolute contour bands. Shallow hollows shade only where
	// the small drainage folds meet a broader, damp basin.
	float bank = 0.48 * fold + 0.52 * basin + 0.0025 * pos.y;
	float meadow = 1.0 - smoothstep(0.15, 0.50, bank);
	float hollow = 1.0 - smoothstep(0.13, 0.27, bank);
	float resolved = 1.0 - smoothstep(8.0, 65.0, pixel_m);
	vec3 scrub = mix(vec3(0.71, 0.89, 0.81), vec3(1.23, 1.05, 0.84), smoothstep(0.18, 0.78, cover));
	vec3 pigment = mix(scrub, vec3(0.44, 0.69, 0.60), meadow * resolved);
	pigment = mix(pigment, vec3(0.40, 0.52, 0.39), hollow * resolved);
	pigment = mix(pigment, vec3(0.46, 0.64, 0.59), high * (1.0 - gravel));
	pigment = mix(pigment, vec3(1.21, 0.83, 0.64), gravel);
	float strength = (OUTPUT_IS_SRGB ? 0.53 : 1.0) * zone * (1.0 - smoothstep(75.0, 180.0, pixel_m));
	return turf * mix(vec3(1.0), pigment, strength);
}

// A square wave of period 1 (+1, then -1) box-filtered over du: the exact mean via its triangle-wave integral.
float square_filtered(float u, float du) {
	du = max(du, 1e-4);
	float a = 0.5 - abs(fract(u + 0.5 * du) - 0.5);
	float b = 0.5 - abs(fract(u - 0.5 * du) - 0.5);
	return (a - b) / du;
}

// Mown turf over the rough colour, inside the surface's rectangle (Phase 4).
vec3 surface_colour(vec3 rough, vec3 underneath, vec2 p, vec3 view, vec2 footprint, int kind, vec4 rect) {
	vec2 half_size = rect.zw;
	vec2 d = p - rect.xy;
	bool club_runway = club_field_detail && kind == 2 && !openrc_ground_simple;
	float span_m = club_runway ? max(footprint.x, footprint.y) : 0.0;
	float edge = border_m * (0.2 + 0.55 * filtered_vnoise(p / 3.5 + 41.0, span_m / 3.5)
		+ 0.25 * filtered_vnoise(p / 1.1 + 7.0, span_m / 1.1));
	// Integrate both sides of each interval. On the Club runway, a cut edge
	// rolls into the apron over roughly a third of a mower deck.
	float feather = 0.2;
	if (club_runway) {
		feather = 0.52;
		float pixel = max(footprint.x, footprint.y);
		if (pixel < 0.3 && min(half_size.x - abs(d.x), half_size.y - abs(d.y)) < 1.2) {
			edge += border_m * 0.38 * (vnoise(p * 2.8 + 9.0) - 0.5) * (1.0 - smoothstep(0.08, 0.3, pixel));
		}
		edge = max(edge, 0.16);
	}
	vec2 inset = max(half_size - vec2(edge + 0.1), vec2(0.0));
	vec2 filter_width = max(footprint, vec2(feather));
	vec2 coverage = clamp((min(d + 0.5 * filter_width, inset) - max(d - 0.5 * filter_width, -inset)) / filter_width, vec2(0.0), vec2(1.0));
	float inside = coverage.x * coverage.y;
	float luma = dot(rough, vec3(0.2126, 0.7152, 0.0722));
	// Club turf has the same grass species as its shoulder. Keep mowing readable without a luminous slab.
	float value = club_field_detail ? (kind == 2 ? 1.155 : 1.09) : mown_value;
	vec3 mown = mix(rough, vec3(luma), club_field_detail ? 0.075 : mown_desat) * value;
	if (kind == 2) {
		bool along_x = half_size.x >= half_size.y;
		float along = along_x ? d.x : d.y;
		float across = along_x ? d.y : d.x;
		float half_len = max(half_size.x, half_size.y);
		float half_wid = min(half_size.x, half_size.y);
		float u = across / (2.0 * stripe_m);
		float stripe = square_filtered(u, (along_x ? footprint.y : footprint.x) / (2.0 * stripe_m));
		vec2 axis = along_x ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
		// The view ray is already unit length. Sheen vanishes looking
		// straight down, where the projected heading would flip by 180°.
		float bend = dot(view.xz, axis);
		// Keep the club's subtle cap while letting stripe_amp=0 remove the stripes for guarded captures.
		float active_stripe_amp = club_field_detail ? clamp(stripe_amp, 0.0, 0.026) : stripe_amp;
		if (openrc_ground_ultra) {
			// Alternate mower passes curve into the turn near each threshold.
			// Filter both the grain and the narrow overlaps at grazing angles.
			float turn = 1.0 - smoothstep(0.0, 5.0, half_len - abs(along));
			float span = (along_x ? footprint.y : footprint.x) + turn * 0.42 * (along_x ? footprint.x : footprint.y);
			float pass_index = (across + turn * turn * 0.78) / stripe_m;
			stripe = square_filtered(pass_index * 0.5, span / (2.0 * stripe_m));
			float overlap = 1.0 - smoothstep(0.025, 0.11, abs(fract(pass_index + 0.5) - 0.5));
			overlap *= 1.0 - smoothstep(0.04, 0.28, span / stripe_m);
			active_stripe_amp = clamp(stripe_amp, 0.0, 0.065);
			if (club_field_detail) {
				// Managed grass holds its colour across dry patches. Preserve the
				// photographic layer, applied after surface composition, and wear.
				vec3 cut = OUTPUT_IS_SRGB ? vec3(0.462, 0.538, 0.335) : vec3(0.181, 0.251, 0.092);
				mown = mix(mown, cut, 0.62);
				// A final perimeter pass closes the turns. Mowing grain stays
				// visible broadside, where the directional sheen alone vanishes.
				float pixel = max(footprint.x, footprint.y);
				float inset_m = min(half_len - abs(along), half_wid - abs(across));
				float feather_m = max(0.14, pixel * 0.5);
				float rim = 1.0 - smoothstep(stripe_m - feather_m, stripe_m + feather_m, inset_m);
				float trim = rim * (1.0 - smoothstep(0.5, 2.0, pixel / stripe_m));
				mown *= 1.0 - active_stripe_amp * 2.4 * trim;
				stripe *= 1.0 - trim;
				overlap *= 1.0 - trim;
				float across_view = along_x ? view.z : view.x;
				bend += 0.74 * across_view * across_view;
			}
			mown *= 1.0 - active_stripe_amp * 1.15 * overlap;
		}
		mown *= 1.0 + active_stripe_amp * stripe * bend;
		float from_end = half_len - abs(along);
		float zone = smoothstep(6.0, 12.0, from_end) * (1.0 - smoothstep(26.0, 34.0, from_end));
		float centre = 1.0 - smoothstep(0.12, 0.45, abs(across) / max(half_wid, 0.1));
		float w = wear * zone * centre;
		if (club_field_detail && !openrc_ground_simple) {
			// Long patches of flattened grass follow the approach. Use signed
			// field coordinates so the two thresholds wear differently.
			float pixel = max(footprint.x, footprint.y);
			float pressure = w * (1.0 - smoothstep(0.4, 2.2, pixel));
			if (pressure > 0.0) {
				float patchiness = vnoise(vec2(along / 6.0, across / 1.8) + vec2(17.0, 31.0));
				pressure *= 0.12 + 0.78 * smoothstep(0.16, 0.86, patchiness);
			}
			if (pressure > 0.0 && pixel < 0.4) {
				pressure *= 1.0 + (vnoise(vec2(along * 0.85, across * 3.7)) - 0.5)
					* 1.6 * (1.0 - smoothstep(0.08, 0.4, pixel));
			}
			mown = club_wear(mown, pressure * 1.14);
		} else {
			w *= 0.3 + 0.7 * vnoise(p / 2.2 + 5.0);
			mown *= mix(vec3(1.0), club_field_detail ? vec3(1.01, 0.985, 0.91) : vec3(1.12, 1.0, 0.78), w);
		}
	}
	return mix(underneath, mown, inside);
}

// Cubic edge feather and its derivative, matching GroundTerrain's C1 rectangle mask.
vec2 terrain_edge(float distance_m) {
	if (distance_m <= 0.0) return vec2(0.0);
	if (distance_m >= terrain_edge_blend_m) return vec2(1.0, 0.0);
	float t = distance_m / terrain_edge_blend_m;
	return vec2(t * t * (3.0 - 2.0 * t), 6.0 * t * (1.0 - t) / terrain_edge_blend_m);
}

// Rectangle coverage and gradient in renderer coordinates (east, -north).
vec3 terrain_rect_mask(vec2 p, vec4 rect) {
	vec2 low_x = terrain_edge(p.x - (rect.x - rect.z));
	vec2 high_x = terrain_edge((rect.x + rect.z) - p.x);
	vec2 low_y = terrain_edge(p.y - (rect.y - rect.w));
	vec2 high_y = terrain_edge((rect.y + rect.w) - p.y);
	float x = low_x.x * high_x.x;
	float y = low_y.x * high_y.x;
	return vec3(x * y,
		(low_x.y * high_x.x - low_x.x * high_x.y) * y,
		(low_y.y * high_y.x - low_y.x * high_y.y) * x);
}

// Layer mown and runway amplitudes over rough in the same low-to-high precedence order as the field.
vec3 terrain_amplitude(vec2 p) {
	float amplitude = terrain_rough_amplitude_m;
	vec2 gradient = vec2(0.0);
	for (int i = 0; i < min(terrain_surface_count, 32); i++) {
		vec3 mask = terrain_rect_mask(p, terrain_surface_rects[i]);
		int kind = terrain_surface_kinds[i];
		float target = terrain_mown_amplitude_m;
		if (kind == 2) target = terrain_runway_amplitude_m;
	else if (kind == 3) target = terrain_rotorpad_amplitude_m;
		float difference = target - amplitude;
		gradient = gradient * (1.0 - mask.x) + difference * mask.yz;
		amplitude += difference * mask.x;
	}
	return vec3(amplitude, gradient);
}

// [height, dh/dnorth, dh/deast], exactly the directional waves used by physics/ground_terrain.gd.
vec3 terrain_height(vec2 north_east) {
	vec3 amplitude_data = terrain_amplitude(vec2(north_east.y, -north_east.x));
	float amplitude = amplitude_data.x;
	float wave = 0.45 * sin(6.283185307179586 * (0.8 * north_east.x + 0.6 * north_east.y) / 1.2 + 0.17)
		+ 0.35 * sin(6.283185307179586 * (-0.35 * north_east.x + 0.9367496998 * north_east.y) / 0.73 + 2.11)
		+ 0.20 * sin(6.283185307179586 * (0.6 * north_east.x - 0.8 * north_east.y) / 0.41 + 4.73);
	float wave_north = 0.45 * 6.283185307179586 / 1.2 * 0.8 * cos(6.283185307179586 * (0.8 * north_east.x + 0.6 * north_east.y) / 1.2 + 0.17)
		+ 0.35 * 6.283185307179586 / 0.73 * -0.35 * cos(6.283185307179586 * (-0.35 * north_east.x + 0.9367496998 * north_east.y) / 0.73 + 2.11)
		+ 0.20 * 6.283185307179586 / 0.41 * 0.6 * cos(6.283185307179586 * (0.6 * north_east.x - 0.8 * north_east.y) / 0.41 + 4.73);
	float wave_east = 0.45 * 6.283185307179586 / 1.2 * 0.6 * cos(6.283185307179586 * (0.8 * north_east.x + 0.6 * north_east.y) / 1.2 + 0.17)
		+ 0.35 * 6.283185307179586 / 0.73 * 0.9367496998 * cos(6.283185307179586 * (-0.35 * north_east.x + 0.9367496998 * north_east.y) / 0.73 + 2.11)
		- 0.20 * 6.283185307179586 / 0.41 * 0.8 * cos(6.283185307179586 * (0.6 * north_east.x - 0.8 * north_east.y) / 0.41 + 4.73);
	// gradient is dA/d(east), dA/d(-north) because renderer y = -north.
	float amplitude_north = -amplitude_data.z;
	float amplitude_east = amplitude_data.y;
	return vec3(amplitude * wave,
		amplitude_north * wave + amplitude * wave_north,
		amplitude_east * wave + amplitude * wave_east);
}

void vertex() {
	// The field shades its millimetre-scale relief on a flat plane. Keep
	// the overlay visible where the worn grass follows a shallow hollow.
	if (rc_track_surface && rc_grass_slalom && VERTEX.x > rc_track_shape.x) {
		VERTEX.y = max(VERTEX.y, 0.001);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rc_coverage = 1.0 - COLOR.a;
}

void fragment() {
	grass_canopy_weight = 1.0;
	vec3 col = rough_grass_colour(world_pos.xz);
	col = club_turf(col, world_pos.xz, club_field_detail);
	// Evaluate derivatives before the terrain branch; suppress subpixel relief and skip all wave work beyond 80 m.
	vec2 footprint = fwidth(world_pos.xz);
	vec3 to_frag = world_pos - CAMERA_POSITION_WORLD;
	float d = length(to_frag);
	vec3 v = to_frag / max(d, 1e-3);
	// End the bank lighting before the last stepped grid cell. Apply field
	// relief only to the exposed turf side, before the shared detail normals.
	float exposed_turf = 0.0;
	float bank_steepness = 0.0;
	if (rc_track_surface) bank_steepness = 1.0 - (mat3(INV_VIEW_MATRIX) * normalize(NORMAL)).y;
	if (rc_track_surface && rc_coverage < 0.38) {
		// RCV-52: grassed banks and mounds keep the normal of their own slope.
		exposed_turf = (1.0 - smoothstep(0.12, 0.38, rc_coverage)) * (1.0 - smoothstep(0.012, 0.05, world_pos.y));
		vec3 field_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		NORMAL = normalize(mix(NORMAL, field_up, exposed_turf));
	}
	float relief_fraction = terrain_relief_enabled ? 1.0 : (rc_edge_relief ? exposed_turf : 0.0);
	if (!openrc_ground_simple && relief_fraction > 0.0 && d < terrain_relief_end_m) {
		float distance_weight = 1.0 - smoothstep(terrain_relief_start_m, terrain_relief_end_m, d);
		float footprint_m = max(footprint.x, footprint.y);
		float footprint_weight = 1.0 - smoothstep(terrain_footprint_start_m, terrain_footprint_end_m, footprint_m);
		float relief_weight = distance_weight * footprint_weight * relief_fraction;
		if (relief_weight > 0.001) {
			vec3 relief = terrain_height(vec2(-world_pos.z, world_pos.x));
			vec3 base_normal = normalize(NORMAL);
			vec3 east_view = (VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
			vec3 north_view = (VIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz;
			vec3 perturbation = -relief.z * east_view - relief.y * north_view;
			perturbation *= relief_weight;
			perturbation -= base_normal * dot(base_normal, perturbation);
			NORMAL = normalize(base_normal + perturbation);
		}
	}
	float dist_pilot = distance(world_pos.xz, pilot_xz);
	float far = smoothstep(fields_start_m, fields_full_m, dist_pilot) * (1.0 - smoothstep(fields_fade_start_m, fields_fade_end_m, dist_pilot));
	float parcel_weight = far * parcel_strength;
	// The parcel has no effect at zero weight; its nine-site search needs no derivatives.
	if (!openrc_ground_simple && parcel_weight != 0.0) {
		if (openrc_ground_ultra && club_field_detail) parcel_weight *= 1.55;
		col *= mix(vec3(1.0), parcel(world_pos.xz, max(footprint.x, footprint.y)), parcel_weight);
	}
	if (openrc_ground_ultra && club_field_detail) {
		col = valley_floor(col, world_pos, mat3(INV_VIEW_MATRIX) * NORMAL, dist_pilot, max(footprint.x, footprint.y));
	}
	// Derivatives must be evaluated before spatially varying branches/loops (including the bounds early-out).
	// Explicit derivatives outside divergent surface/LOD branches.
	vec2 turf_dx = dFdx(world_pos.xz);
	vec2 turf_dy = dFdy(world_pos.xz);
	if (surface_kind > 0) {
		col = surface_colour(col, col, world_pos.xz, v, footprint, surface_kind, vec4(rect_center, rect_half));
	} else if (surface_count > 0) {
		vec2 p = world_pos.xz;
		if (all(greaterThanEqual(p, surface_bounds.xy - footprint)) && all(lessThanEqual(p, surface_bounds.zw + footprint))) {
			vec3 rough = col;
			for (int i = 0; i < min(surface_count, 32); i++) {
				vec4 rect = surface_rects[i];
				if (all(lessThanEqual(abs(p - rect.xy), rect.zw + footprint))) {
					col = surface_colour(rough, col, p, v, footprint, surface_kinds[i], rect);
				}
			}
		}
	}
	cloud_transmission = cloud_sunlight(world_pos, sun_dir);
	float detail_weight = openrc_ground_simple ? 0.0 : turf_weight(turf_dx, turf_dy, d);
	float photo_weight = (rc_surface_enabled || (!openrc_ground_simple && grass_photo_enabled)) ? rc_near_weight(turf_dx, turf_dy, d) : 0.0;
	detail_weight *= 1.0 - photo_weight;
	if (detail_weight > 0.0) {
		vec3 detail = turf_sample(world_pos.xz, turf_dx, turf_dy);
		col *= 1.0 + (detail.b - 0.5) * 0.9 * detail_weight;
		// Packed slopes are linear data in world x/z. NORMAL is in view space.
		vec2 slope = (detail.rg * 2.0 - 1.0) * 0.65 * detail_weight;
		vec3 perturbation = (VIEW_MATRIX * vec4(slope.x, 0.0, slope.y, 0.0)).xyz;
		vec3 base_normal = normalize(NORMAL);
		perturbation -= base_normal * dot(base_normal, perturbation);
		NORMAL = normalize(base_normal + perturbation);
	}
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	rc_soil_specular = 0.0;
	float dirt_weight = 0.0;
	float track_pixel = 0.0;
	vec2 lane_profile = vec2(0.0);
	if (rc_track_surface) {
		track_pixel = max(length(turf_dx), length(turf_dy));
		lane_profile = rc_lane_profile(world_pos.xz, turf_dx, turf_dy);
		dirt_weight = rc_surface_enabled ? rc_shoulder(world_pos.xz, rc_coverage, track_pixel, lane_profile.x,
				world_pos.y, bank_steepness, col)
			: smoothstep(0.0, 1.0, rc_coverage);
	}
	ALBEDO = col;
	grass_canopy_weight = 1.0 - dirt_weight;
	// VQ-RTL-M2. The field has one sky light. Preserve the matte response
	// above 25 degrees, below the horizon and on the dirt track.
	canopy_weight = canopy_fraction * (1.0 - dirt_weight) * smoothstep(0.0, 0.06, sun_dir.y)
			* (1.0 - smoothstep(0.12, 0.42262, sun_dir.y));
	// The Simple flight surface retains the physical shoulder and lane markings with no soil maps.
	if (rc_track_surface && !rc_surface_enabled) {
		vec3 earth = OUTPUT_IS_SRGB ? vec3(0.386, 0.323, 0.246) : vec3(0.127, 0.087, 0.049);
		// Reuse the existing ground sample for grain, with no extra samplers.
		float grain = dot(col, vec3(0.2126, 0.7152, 0.0722));
		earth *= clamp(0.66 + grain * (OUTPUT_IS_SRGB ? 0.9 : 2.8), 0.78, 1.22);
		ALBEDO = mix(ALBEDO, earth, dirt_weight);
		rc_track_paint_lane(world_pos.xz, lane_profile, track_pixel, rc_coverage, ALBEDO, ROUGHNESS);
	} else if (photo_weight > 0.0 || dirt_weight > 0.0) {
		vec2 uv_a;
		vec2 uv_b;
		float uv_blend;
		vec3 base_normal = normalize(NORMAL);
		if (photo_weight > 0.0 && dirt_weight < 1.0) {
			rc_uvs(world_pos.xz, 1.4, uv_a, uv_b, uv_blend);
			vec3 grass_color;
			vec3 grass_normal;
			float grass_roughness;
			rc_grass_sample(uv_a, uv_b, turf_dx / 1.4, turf_dy / 1.4, uv_blend, grass_color, grass_normal, grass_roughness);
			// Retain the accepted field palette/stripes and distant brightness.
			ALBEDO *= grass_photo_modulation(grass_color, uv_blend, photo_weight);
			NORMAL = rc_project_normal(base_normal, grass_normal, VIEW_MATRIX, photo_weight * 0.65);
			ROUGHNESS = mix(1.0, max(grass_roughness, 0.78), photo_weight);
		}
		if (dirt_weight > 0.0) {
			rc_uvs(world_pos.xz, 2.0, uv_a, uv_b, uv_blend);
			vec3 dirt_color;
			vec3 dirt_normal;
			float dirt_roughness;
			rc_dirt_sample(uv_a, uv_b, turf_dx * 0.5, turf_dy * 0.5, uv_blend,
				photo_weight > 0.0, dirt_color, dirt_normal, dirt_roughness);
			ALBEDO = mix(ALBEDO, dirt_color, dirt_weight);
			if (photo_weight > 0.0) {
				NORMAL = normalize(mix(NORMAL, rc_project_normal(base_normal, dirt_normal, VIEW_MATRIX, 0.55 * photo_weight), dirt_weight));
			}
			ROUGHNESS = mix(ROUGHNESS, clamp(dirt_roughness, 0.65, 1.0), dirt_weight);
			rc_soil_specular = dirt_weight;
			if (rc_track_surface) {
				vec2 damp = rc_damp(world_pos.xz, lane_profile.x, track_pixel, world_pos.y);
				rc_track_surface_finish(world_pos.xz, turf_dx, turf_dy, lane_profile, d, dirt_weight,
					damp, world_pos.y, VIEW_MATRIX, ALBEDO, NORMAL, ROUGHNESS);
				rc_track_paint_lane(world_pos.xz, lane_profile, track_pixel,
					dirt_weight, ALBEDO, ROUGHNESS);
				// Puddles mirror the sky. Every other ground pixel keeps zero ambient reflection.
				SPECULAR = damp.y > 0.0 ? 0.5 * damp.y * dirt_weight * mix(0.35, 1.0, rc_open_sky(world_pos.xz)) : 0.0;
			}
		}
	}
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	// Cross-cut thatch between the blades. Reuse the packed turf tile at
	// mowing scale. Filter these fine fibres by the longer pixel axis.
	if (runway_response > 0.0 && d < 4.0 && turf_detail_strength > 0.0) {
		vec2 p = world_pos.xz;
		float strip = runway_cover(p, runway_edge(p));
		float close = strip * runway_response * (1.0 - dirt_weight) * (1.0 - smoothstep(0.85, 4.0, d));
		float span = max(length(turf_dx), length(turf_dy));
		close *= 1.0 - smoothstep(0.004, 0.024, span);
		if (close > 0.0) {
			vec3 patch = runway_patch(p);
			float strip_wear = runway_wear(patch);
			float turf_lod = log2(max(1.0, span * float(textureSize(turf_detail, 0).x)));
			vec3 cut = textureLod(turf_detail, p, turf_lod).rgb;
			float fibre = smoothstep(0.465, 0.67, cut.b);
			vec3 growth = mix(vec3(0.91, 0.91, 0.92), vec3(1.11, 1.04, 0.84), patch.y);
			vec3 base = ALBEDO * growth * mix(vec3(0.63, 0.59, 0.48), vec3(1.07, 1.08, 0.99), fibre);
			// A finer pass through the existing Club scan breaks up blurred gaps at tyre height.
			if (grass_photo_enabled && span < 0.006) {
				// This extra pigment layer has no directional detail. Filter it by
				// the longest footprint instead of taking anisotropic taps at grazing angles.
				float lod = log2(max(1.0, span * 3.1 * float(textureSize(rc_grass_albedo, 0).x)));
				vec3 fleck = textureLod(rc_grass_albedo, p * 3.1, lod).rgb;
				vec3 ratio = clamp(fleck / RC_GRASS_MEAN_LINEAR, vec3(0.25), vec3(2.5));
				base *= mix(vec3(1.0), ratio, 0.72 * (1.0 - smoothstep(0.001, 0.006, span)));
			}
			// Reuse the field's straw pigment while retaining the fine grain below it.
			base = club_wear(base, 0.56 * patch.x);
			// Darker soil, a few cut stems and low crowns. Shade the relief
			// without displacing the surface that supports the wheels.
			// Leave narrow surviving fibres across the edges of bare spots.
			// At grazing angles the packed slopes and fibre masks both mip out.
			float crumbs = clamp(0.5 + 1.8 * (cut.r - cut.g), 0.0, 1.0);
			float soil = smoothstep(0.07, 0.93, strip_wear + 0.45 * (crumbs - fibre)
				* (4.0 * strip_wear * (1.0 - strip_wear)));
			base = mix(base, vec3(0.088, 0.059, 0.035) * (0.66 + 0.55 * fibre + 0.38 * crumbs), soil);
			base += vec3(0.115, 0.089, 0.053) * smoothstep(0.69 - 0.14 * patch.x, 0.89, cut.b);
			ALBEDO = mix(ALBEDO, base, close);
			vec2 slope = (cut.rg - 0.5) * (1.18 - soil * (0.65 - 0.56 * crumbs));
			slope = (slope + 0.14 * (patch.yz - 0.5)) * close;
			NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(slope.x, 0.0, slope.y));
		}
	}
#endif
	// Wind lays the short turf in a different direction. Tilt its shading
	// normal and reveal the paler underside toward the camera. Preserve
	// the texture coordinates, painted soil and track markings.
	if (openrc_rotor_wash.w > 0.0 && dirt_weight < 1.0) {
		vec2 flow = rotor_outflow(world_pos.xz, sim_clock) * (1.0 - dirt_weight);
		float radius = openrc_rotor_wash.z;
		float unresolved = smoothstep(0.08, 0.32, max(footprint.x, footprint.y) / radius);
		flow *= 1.0 - unresolved;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		// At grazing angles the long pixel axis can erase the whole wash.
		// Integrate the jet envelope over the pixel, losing the eddies first.
		if (runway_response > 0.0 && unresolved > 0.0 && dot(openrc_prop_axis, openrc_prop_axis) > 0.5) {
			vec2 p = world_pos.xz - openrc_rotor_wash.xy;
			if (dot(p, p) < 256.0 * radius * radius) {
				// Smoothly hand off to the ordinary wash. The last pixel can
				// straddle a threshold or the side of the strip at grazing angles.
				vec2 half_pixel = max(0.5 * (abs(turf_dx) + abs(turf_dy)), vec2(0.12));
				vec2 inside = vec2(50.0, 6.0) - abs(world_pos.xz + vec2(0.0, 15.0));
				vec2 edge = smoothstep(-half_pixel, half_pixel, inside);
				vec2 axis = openrc_prop_axis;
				vec2 side = vec2(-axis.y, axis.x);
				vec2 span = abs(vec2(dot(turf_dx, axis), dot(turf_dx, side)))
					+ abs(vec2(dot(turf_dy, axis), dot(turf_dy, side)));
				span = max(span / radius, vec2(0.001));
				float behind = dot(p, axis) / radius;
				float dist = abs(dot(p, side)) / radius;
				float half_width = 0.85 + 0.16 * clamp(behind, 0.0, 13.0);
				float rolloff = max(0.5 * half_width, 0.5 * span.y);
				float across = 1.0 - smoothstep(0.83 * half_width - rolloff, 0.83 * half_width + rolloff, dist);
				float reach = smoothstep(0.0, 2.5, behind) * (1.0 - smoothstep(4.0, 13.0, behind));
				float coverage = min(1.0, 1.66 * half_width / span.y) * min(1.0, 7.25 / span.x);
				coverage *= edge.x * edge.y * runway_cover(world_pos.xz, runway_edge(world_pos.xz));
				flow += axis * (0.8 * openrc_rotor_wash.w * runway_response * unresolved * across * reach * coverage * (1.0 - dirt_weight));
			}
		}
#endif
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(flow.x, 0.0, flow.y) * 0.46);
		float nap = 0.21 * dot(flow, -v.xz) + 0.08 * dot(flow, flow);
		ALBEDO *= 1.0 + nap * (OUTPUT_IS_SRGB ? 0.5 : 1.0);
	}
	if (wheel_region.z > 0.0) {
		wheel_finish(world_pos.xz, turf_dx, turf_dy, mat3(VIEW_MATRIX), OUTPUT_IS_SRGB, ALBEDO, NORMAL, ROUGHNESS);
	}
	float direct_light;
	ALBEDO = grove_floor(ALBEDO, world_pos.xz, sun_dir, direct_light);
	grove_light = direct_light;
	vec3 air_light = openrc_air_toward(v, haze_lin, sun_dir, sun_lin * sun_scatter, lobe_lin, lobe_dir, lobe_k, lobe_height);
	float rim = rim_angular
		? 1.0 - smoothstep(1.0 / rim_end, 1.0 / rim_start, 1.0 / max(d, 1e-3))
		: smoothstep(rim_start, rim_end, d);
	vec3 air_through = min(openrc_air_through(beta, CAMERA_POSITION_WORLD, v, d), vec3(1.0 - rim));
	OPENRC_AIR(air_light, air_through)
	// DT-MAC-06b D1: no shoreline `discard`. Its mere presence disabled hidden-surface removal on Apple GPUs
	// (≈ 2 ms per frame at 2560×1600 on an M1); render/lake/lake_world.gd cuts the bank polygon from the mesh.
}

// Preserve this shader's existing Compatibility fallback: Lambert (no diffuse_burley render mode).
// LIGHT_COLOR includes PI; the renderer applies ALBEDO after accumulating diffuse light.
// Explicit Burley changes grazing views even with clouds disabled; see the zero-strength A/B proof.
void light() {
	float facing = dot(NORMAL, LIGHT);
	float nl = max(facing, 0.0);
	// A low sun still lights the blades of the lawn (render/grass_canopy.gdshaderinc); bare soil stays Lambert.
	float diffuse = (LIGHT_IS_DIRECTIONAL && canopy_fraction == 0.0 ? mix(nl, grass_canopy_nl(facing, dot(VIEW_MATRIX[1].xyz, LIGHT), grass_canopy), grass_canopy_weight) : nl) * (1.0 / PI);
	if (LIGHT_IS_DIRECTIONAL && canopy_weight > 0.0) {
		// Mean absolute projected area of two-sided vertical blades with
		// uniform azimuth is 2/pi times the horizontal light component.
		float side = (2.0 / PI) * sqrt(max(0.0, 1.0 - sun_dir.y * sun_dir.y));
		diffuse = mix(diffuse, side / PI, canopy_weight);
	}
	float transmission = LIGHT_IS_DIRECTIONAL && dot(LIGHT, mat3(VIEW_MATRIX) * sun_dir) > 0.9999 ? cloud_transmission * grove_light : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * diffuse * ATTENUATION * transmission;
	// Dry soil's weak dielectric reflection, with the downloaded roughness.
	// Zero outside the RC dirt; the accepted field lighting remains exact there.
	if (rc_soil_specular > 0.0) {
		vec3 half_vector = normalize(LIGHT + VIEW);
		float nl = max(dot(NORMAL, LIGHT), 0.0);
		float nv = max(dot(NORMAL, VIEW), 0.001);
		float nh = max(dot(NORMAL, half_vector), 0.0);
		float vh = clamp(dot(VIEW, half_vector), 0.0, 1.0);
		float a2 = pow(ROUGHNESS, 4.0);
		float denominator = nh * nh * (a2 - 1.0) + 1.0;
		float distribution = a2 / max(PI * denominator * denominator, 0.0001);
		float k = pow(ROUGHNESS + 1.0, 2.0) * 0.125;
		float geometry = (nl / max(nl * (1.0 - k) + k, 0.001)) * (nv / (nv * (1.0 - k) + k));
		float fresnel = 0.04 + 0.96 * pow(1.0 - vh, 5.0);
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * transmission * rc_soil_specular * distribution * geometry * fresnel / (4.0 * nv);
	}
	OPENRC_SUN_BLEND
}
