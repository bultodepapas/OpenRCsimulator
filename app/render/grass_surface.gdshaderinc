// L11a: one texture and macro/pilot-pin function for the ground and blade roots. Ours, MIT.
#include "res://render/grass_sampling_tables.gdshaderinc"

// The sampling check also includes these functions in a canvas shader, where
// the spatial OUTPUT_IS_SRGB built-in is unavailable.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
const bool GRASS_IS_SRGB = true;
#else
const bool GRASS_IS_SRGB = false;
#endif

global uniform bool openrc_ground_simple;
global uniform bool openrc_ground_ultra;
uniform sampler2D grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_m = 6.0;
uniform float anti_tiling = 1.0;
uniform float macro_amp = 0.25;
uniform float dry_amount = 0.45;
uniform vec2 pilot_xz = vec2(0.0);
uniform float pilot_pin_m = 35.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Two fetches of the same tile at hashed offsets, blended by a slowly varying index (no visible grid of repeats).
vec3 untiled(vec2 uv) {
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	float k = vnoise(uv * 1.2) * 8.0; // ~1.2 cycles per tile: repeat peak 0.92 -> 0.25 (0.6 cycles left 0.46)
	float i = floor(k);
	float f = fract(k);
	#ifdef OPENRC_ANALYTIC_GRASS_SAMPLING
	vec4 offsets = vec4(hash22(vec2(i, 17.0)), hash22(vec2(i + 1.0, 17.0)));
#else
	vec4 offsets = GRASS_OFFSETS[clamp(int(i), 0, 8)];
#endif
	vec3 a = textureGrad(grass, uv + offsets.xy, gx, gy).rgb;
	vec3 b = textureGrad(grass, uv + offsets.zw, gx, gy).rgb;
	return mix(a, b, smoothstep(0.2, 0.8, f - 0.1 * dot(a - b, vec3(1.0))));
}

// Large-scale tone in [−1, 1] and a dry-patch weight in [0, 1].
// LU-18: procedural octaves have no mip chain. Integrate unresolved cells toward their mean
// to prevent distant grazing-angle horizontal bands and shimmer; close detail stays unchanged.
float filtered_vnoise(vec2 p, float footprint) {
	// Once the filter reaches its mean, the noise has zero contribution.
	// Keep derivatives before the branch and reconverge before later octave derivatives.
	float value = 0.5;
	if (footprint < 0.9) {
		value = mix(vnoise(p), 0.5, smoothstep(0.25, 0.9, footprint));
	}
	return value;
}

float filtered_vnoise(vec2 p) {
	return filtered_vnoise(p, max(length(dFdx(p)), length(dFdy(p))));
}

vec2 macro(vec2 p) {
	// The spike's weights (report 01 §4): the 37 m octave carries the visible variation in the pilot's far band.
	float m = 0.5 * filtered_vnoise(p / 37.0) + 0.35 * filtered_vnoise(p / 160.0 + 17.0) + 0.15 * filtered_vnoise(p / 9.0 + 5.0);
	float dry = smoothstep(0.55, 0.85, filtered_vnoise(p / 60.0 + 3.0));
	return vec2(m * 2.0 - 1.0, dry);
}

// Ultra: bridge the gap between individual blades and the 37 m field octave.
// The existing eight-cell, mipmapped turf tile gives ~3 m colonies and ~21 m
// sweeps at these scales. Rotate one layer and bend the other with the broad
// moisture field to avoid a repeating grid. No extra texture or terrain mesh.
vec3 pasture_colour(vec3 turf, vec2 p, vec2 climate) {
	vec2 gx = dFdx(p);
	vec2 gy = dFdy(p);
	float footprint = max(length(gx), length(gy));
	vec2 sweep = vec2(0.8 * p.x + 0.6 * p.y, 0.8 * p.y - 0.6 * p.x) / vec2(213.0, 133.0);
	vec2 sx = dFdx(sweep);
	vec2 sy = dFdy(sweep);
	if (footprint >= 24.0) return turf;
	float broad = textureGrad(grass, sweep + vec2(0.47, 0.18), sx, sy).g;
	// Widen the filter for the warp without differentiating filtered noise.
	vec2 colony = p / 27.0 + climate * 0.21;
	float fine = textureGrad(grass, colony, gx * (1.6 / 27.0), gy * (1.6 / 27.0)).g;
	// Spec.GRASS green is 117/255. The same material is sampled in linear
	// light on Forward+/Mobile and in display codes on Compatibility.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec2 variation = (vec2(broad, fine) - 0.459) * 10.0;
	float strength = 0.52;
#else
	vec2 variation = (vec2(broad, fine) - 0.178) * 12.0;
	float strength = 1.0;
#endif
	float cover = clamp(0.76 * variation.x + 0.82 * variation.y + 0.28 * climate.x, -1.0, 1.0);
	float dry = smoothstep(0.13, 0.95, cover + 0.36 * climate.y);
	vec3 pigment = mix(vec3(0.79, 0.94, 1.12), vec3(1.15, 0.96, 0.86), dry);
	// Ochre tips and bare fibres collect in the driest patches. Converge
	// back to the original parcel palette when the field becomes subpixel.
	float weight = 1.0 - smoothstep(4.0, 24.0, footprint);
	vec3 grass_colour = turf * pigment * (1.0 + 0.35 * cover);
	float straw = dot(turf, vec3(0.2126, 0.7152, 0.0722));
	grass_colour = mix(grass_colour, straw * vec3(1.42, 1.13, 0.68), dry * 0.49);
	return mix(turf, grass_colour, weight * strength);
}

vec3 rough_grass_colour(vec2 p) {
	vec2 uv = p / tile_m;
	if (openrc_ground_simple) {
		return texture(grass, uv).rgb;
	}
	vec3 base = anti_tiling > 0.5 ? untiled(uv) : texture(grass, uv).rgb;
	vec2 mc = macro(p);
	// Pin: near the station, subtract the macro value at the station itself, so the pilot's area keeps its L9a mean
	// while the variation around it stays (fading the amplitude instead flattened the whole 30-140 m band); the
	// variation itself ramps in over the first pilot_pin_m. Dry patches, one-sided, fade in from pilot_pin_m.
	float dist_pilot = distance(p, pilot_xz);
	float pin = smoothstep(pilot_pin_m, 4.0 * pilot_pin_m, dist_pilot);
	float anchor = 0.0;
#ifndef OPENRC_ANALYTIC_GRASS_SAMPLING
	if (all(equal(pilot_xz, vec2(0.0)))) {
		anchor = GRASS_ORIGIN_ANCHOR;
	} else
#endif
	if (pin != 1.0) {
		// pilot_xz is uniform, so each original filtered octave has zero footprint.
		float anchor_noise = 0.5 * vnoise(pilot_xz / 37.0) + 0.35 * vnoise(pilot_xz / 160.0 + 17.0) + 0.15 * vnoise(pilot_xz / 9.0 + 5.0);
		anchor = anchor_noise * 2.0 - 1.0;
	}
	float tone = 1.0 + macro_amp * (mc.x - anchor * (1.0 - pin)) * smoothstep(0.0, pilot_pin_m, dist_pilot);
	vec3 dry_tint = mix(vec3(1.0), vec3(1.18, 1.04, 0.80), dry_amount * mc.y * pin); // no dry patch in the pilot box
	vec3 turf = base * tone * dry_tint;
	if (openrc_ground_ultra) {
		turf = pasture_colour(turf, p, mc);
	}
	return turf;
}

// Preserve the turf's photographic grain through a progression from cut stems to exposed loam.
// The same pigments are used at the taxi turns, touchdown patches and walking tread.
vec3 club_wear(vec3 turf, float pressure) {
	float value = dot(turf, vec3(0.2126, 0.7152, 0.0722));
	vec3 straw = value * vec3(1.23, 1.055, 0.67);
	vec3 soil = value * vec3(0.97, 0.76, 0.54);
	return mix(mix(turf, straw, smoothstep(0.0, 0.86, pressure)), soil, smoothstep(0.48, 1.0, pressure));
}

// Keep club mowing and taxi wear on both the ground and near-grass roots.
vec3 club_turf(vec3 grass_colour, vec2 p, bool enabled) {
	if (!enabled) return grass_colour;
	vec2 pixel = fwidth(p);
	float footprint = max(pixel.x, pixel.y);
	vec2 d = abs(p - vec2(0.0, -15.0));
	// Full detail carries the apron mottling into the rough. Let the
	// filtered patches survive after the individual blades disappear.
	// Simple keeps its old cost and Ultra has its own pasture layers.
	bool rough = !openrc_ground_simple && !openrc_ground_ultra;
	if (!rough && (d.x >= 63.0 || d.y >= 20.0)) return grass_colour;
	vec2 delta = d - vec2(50.0, 6.0);
	float edge = length(max(delta, vec2(0.0))) + min(max(delta.x, delta.y), 0.0);
	// At grazing angles each patch flattens into a horizontal stripe well
	// before the noise cell itself becomes subpixel.
	float detail = 1.0 - smoothstep(0.04, 0.38, footprint);
	if (edge >= 13.0 && (!rough || detail <= 0.0)) return grass_colour;
	float mottling = filtered_vnoise(p / 3.7 + 19.0, openrc_ground_simple ? 0.0 : footprint / 3.7) - 0.5;
	if (rough) {
		float variation = detail * mottling * smoothstep(1.0, 9.0, edge) * (GRASS_IS_SRGB ? 0.5 : 1.0);
		grass_colour *= vec3(1.0) + variation * vec3(0.37, 0.23, 0.09);
		if (edge >= 13.0) return grass_colour;
	}
	float apron = 1.0 - smoothstep(2.6, 6.0, edge + mottling * 1.6);
	vec3 result = grass_colour * mix(vec3(1.0), vec3(1.045, 1.065, 1.025), apron);
	if (openrc_ground_simple) return result;

	float verge = smoothstep(0.0, 0.7, edge) * (1.0 - smoothstep(6.0, 13.0, edge));
	// The mower travels east-west. A low view along the pass can still resolve
	// differences across the cut after the individual blades have disappeared.
	// Keep both patterns fixed in metres and blend their values at the shoulder.
	float managed = 1.0 - smoothstep(-1.2, 1.8, edge);
	float grain = 0.0;
	if (managed < 1.0) {
		grain = filtered_vnoise(p / 0.52 + 7.0, footprint / 0.52) - 0.5;
	}
	float growth_grain = grain;
	if (managed > 0.0) {
		// Rotate the noise lattice after stretching it. No row of lattice
		// points coincides with a mower pass or the runway boundary.
		vec2 scale = vec2(0.73, 0.12);
		mat2 rotation = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
		vec2 span = pixel / scale;
		float lay = filtered_vnoise(rotation * (p / scale) + vec2(17.0, 12.0), length(span)) - 0.5;
		growth_grain = mix(grain, 0.72 * lay, managed);
	}
	// Resolve patches to their local mean before fading the whole apron.
	float cover_variation = clamp(1.15 * mottling + 1.22 * growth_grain, -1.0, 1.0);
	vec3 growth = mix(vec3(0.72, 0.72, 1.13), vec3(1.05, 0.99, 1.015), cover_variation * 0.5 + 0.5);
	float response = GRASS_IS_SRGB ? 0.5 : 1.0;
	float coverage = apron + verge * (1.0 - apron);
	result *= mix(vec3(1.0), growth, response * coverage * (1.0 - smoothstep(2.5, 12.0, footprint)));
	float resolved = 1.0 - smoothstep(0.4, 2.5, footprint);
	if (edge < -0.75 || resolved == 0.0) return result;
	// Same metre-scale dry patches as RunwayMeadow._dryness (east, -north).
	float dry = smoothstep(-0.35, 1.1, sin(0.41 * p.x - 0.26 * p.y)
		+ 0.65 * sin(0.18 * p.x + 0.71 * p.y) + 0.45 * sin(0.93 * p.x + 0.17 * p.y));
	// A thin ragged band of clippings at the mower limit gives way to taller, patchier grass.
	float lip = 1.0 - smoothstep(0.0, 0.78, abs(edge - 0.55 + mottling * 0.6 + grain * 0.35));
	float stems = verge * (0.105 + 0.19 * dry + 0.23 * mottling + 0.19 * grain)
		+ lip * (0.14 + 0.14 * grain);
	if (openrc_ground_ultra) {
		// Break the line of clippings with the same dry colonies as the
		// meadow. Keep them in the straw part of club_wear, above the soil.
		float ragged = edge + (1.5 * mottling + 0.85 * grain) * smoothstep(0.0, 1.4, edge);
		float fringe = smoothstep(0.0, 2.1, ragged) * (1.0 - smoothstep(2.2, 10.0, ragged));
		float gaps = smoothstep(0.05, 1.3, dry + 0.8 * mottling + 0.55 * grain);
		stems = fringe * (0.06 + 0.43 * gaps) + lip * (0.17 + 0.12 * gaps + 0.22 * grain);
	}
	float taxi = 0.0;
	if (p.y > -10.0 && p.y < -4.0) {
		float wide = 1.0 - smoothstep(0.35, 1.62, abs(p.y + 6.35 + mottling * 0.36) + grain * 0.36);
		float ends = (1.0 - smoothstep(39.0, 44.0, d.x)) * smoothstep(3.7, 5.8, d.x);
		float turn = 1.0 - smoothstep(0.4, 1.95, abs(d.x - 39.0 + mottling * 0.6) + grain * 0.4);
		float links = turn * smoothstep(-9.55, -8.15, p.y) * (1.0 - smoothstep(-7.1, -6.4, p.y));
		taxi = max(wide * ends, links) * (0.32 + 0.22 * turn + 0.42 * mottling + 0.56 * grain);
	}
	return club_wear(result, max(stems, taxi) * resolved);
}
