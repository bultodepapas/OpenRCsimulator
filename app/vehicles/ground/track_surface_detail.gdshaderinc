// RCV track presentation. Reuses the already bundled Poly Haven CC0 dirt maps.
// All marks are shading only: contact height and road normals remain authoritative. Mud, water,
// ruts and grass islands do not change grip; AirfieldTrack.coverage alone selects the dirt response.
uniform vec4 rc_track_shape = vec4(0.0, -45.0, 12.0, 6.0); // east, render Z, half straight, radius (m)
uniform bool rc_figure_eight = false;
uniform float rc_access_east = 0.0;
uniform bool rc_grass_slalom = false;
uniform vec4 rc_tunnel = vec4(0.0); // centre XZ and half-extents
uniform vec4 rc_quarry_takeoff = vec4(0.0);
uniform vec4 rc_quarry_return = vec4(0.0);
uniform float rc_bridge_half_span = 0.0;
uniform float rc_track_lane_half_width_m = 1.6;

// Signed distance and pixel width across the lane. A long pixel along a straight
// must not blur a stripe whose width is still resolved across it.
vec2 rc_lane_profile(vec2 p, vec2 gx, vec2 gy) {
	vec2 radial = p - rc_track_shape.xy;
	// Same reflected tangent and arc as AirfieldTrack.sample. Keep the
	// gradient in signed world coordinates for the anisotropic line filter.
	if (rc_figure_eight) {
		float sn = rc_track_shape.w / rc_track_shape.z;
		float cs = sqrt(1.0 - sn * sn);
		if (dot(abs(radial), vec2(cs, sn)) < rc_track_shape.z * cs) {
			vec2 axis = vec2(-sn, cs) * sign(radial);
			return vec2(dot(radial, axis), abs(dot(axis, gx)) + abs(dot(axis, gy)));
		}
		radial.x -= radial.x < 0.0 ? -rc_track_shape.z : rc_track_shape.z;
	} else {
		radial.x -= clamp(radial.x, -rc_track_shape.z, rc_track_shape.z);
	}
	float radius = length(radial);
	vec2 axis = radial / max(radius, 0.0001);
	return vec2(radius - rc_track_shape.w, abs(dot(axis, gx)) + abs(dot(axis, gy)));
}

// Fraction of the pixel covered by a band of fixed physical width.
float rc_strip(float offset, float half_width, float pixel) {
	float a = max(offset - pixel * 0.5, -half_width);
	float b = min(offset + pixel * 0.5, half_width);
	return max(b - a, 0.0) / pixel;
}

// RCV-52. Palette factors are written in linear light. Compatibility renders in sRGB.
vec3 rc_tone(vec3 linear) {
	return OUTPUT_IS_SRGB ? pow(linear, vec3(1.0 / 2.2)) : linear;
}

// Distance (m) along the lane from the crossing, continuous where each tangent meets its arc.
float rc_lane_station(vec2 q) {
	float sn = rc_track_shape.w / rc_track_shape.z;
	float cs = sqrt(1.0 - sn * sn);
	vec2 a = abs(q);
	float along = dot(a, vec2(cs, sn));
	if (along < rc_track_shape.z * cs) return along;
	vec2 arc = a - vec2(rc_track_shape.z, 0.0);
	return rc_track_shape.z * cs + rc_track_shape.w * atan(dot(arc, vec2(cs, sn)), dot(arc, vec2(-sn, cs)));
}

// Offset (m) from the line that the cars follow. They cut towards each apex.
float rc_driven_offset(vec2 p, float lateral) {
	float turn = smoothstep(rc_track_shape.z - 2.0, rc_track_shape.z + 1.5, abs(p.x - rc_track_shape.x));
	return lateral + 0.60 * turn;
}

// Dirt and grass meet tuft by tuft. A soft physical mask chooses where the border runs; clumps of
// three sizes decide which side wins, so there is no airbrushed band. Grass also creeps over the
// margins that no car uses, and steep or trodden earth shows through on the banks and mounds.
float rc_shoulder(vec2 p, float coverage, float pixel, float lateral, float height, float steepness,
		inout vec3 turf) {
	bool relief = height > 0.05;
	if (coverage <= 0.0 && !relief) return 0.0;
	float resolved = 1.0 - smoothstep(0.12, 0.70, pixel);
	float broad = 0.5;
	float clump = 0.5;
	float tuft = 0.5;
	if (resolved > 0.0) {
		broad = mix(0.5, vnoise(p * 0.62 + 17.0), resolved);
		clump = mix(0.5, vnoise(p * 2.7 + 3.0), 1.0 - smoothstep(0.06, 0.34, pixel));
		if (pixel < 0.09) tuft = mix(0.5, vnoise(p * 13.0 + 29.0), 1.0 - smoothstep(0.02, 0.09, pixel));
	}
	float pattern = 0.44 * broad + 0.34 * clump + 0.22 * tuft;
	float soft = mix(0.42, 0.09, resolved) + 0.10 * smoothstep(0.02, 0.12, pixel);
	float dirt = 0.0;
	if (coverage > 0.0) {
		// Values stay inside the mask, so full soil and full turf remain exact.
		float threshold = clamp(0.5 + (pattern - 0.5) * 1.75, soft + 0.02, 0.98 - soft);
		dirt = smoothstep(threshold - soft, threshold + soft, coverage);
		if (rc_figure_eight) {
			float unused = smoothstep(0.98, 1.72, abs(rc_driven_offset(p, lateral)));
			float island = smoothstep(0.60 - soft * 0.5, 0.67 + soft * 0.5, 0.40 * broad + 0.34 * clump + 0.26 * tuft + 0.17 * unused);
			dirt *= 1.0 - 0.94 * island * unused * smoothstep(0.0, 0.25, unused);
		}
	}
	float exposed = 0.0;
	if (relief) {
		// Rain and boots strip the steepest turf first, in short vertical scars.
		exposed = smoothstep(0.10, 0.34, steepness) * smoothstep(0.05, 0.25, height);
		float scar = 0.45 * broad + 0.38 * clump + 0.17 * tuft;
		dirt = max(dirt, smoothstep(0.66 - 0.20 * exposed, 0.76 - 0.18 * exposed, scar) * smoothstep(0.0, 0.35, exposed) * 0.92);
	}
	// Worn, drier blades close to any soil and on the crests.
	float edge = 4.0 * coverage * (1.0 - coverage);
	float stress = edge * (0.30 + 0.40 * (1.0 - clump));
	stress = max(stress, smoothstep(0.05, 0.45, height) * (0.06 + 0.42 * smoothstep(0.42, 0.78, broad)) + 0.24 * exposed);
	turf = club_wear(turf, stress);
	return clamp(dirt, 0.0, 1.0);
}

// Damp ground lies where water stands: the low inside of the turns, below the bridge and at the
// tunnel mouths. x is mud, y is the standing water in its deepest part. It changes no grip.
vec2 rc_damp(vec2 p, float lateral, float pixel, float height) {
	if (!rc_figure_eight || pixel > 0.8 || height > 0.30) return vec2(0.0);
	vec2 q = p - rc_track_shape.xy;
	float turn = smoothstep(rc_track_shape.z - 1.5, rc_track_shape.z + 0.8, abs(q.x));
	float basin = turn * smoothstep(-0.35, -1.05, lateral) * (1.0 - smoothstep(-1.45, -2.1, lateral) * 0.75);
	basin = max(basin, 0.74 * (1.0 - smoothstep(1.4, 4.4, length(q))));
	if (rc_tunnel.z > 0.0) {
		vec2 mouth = vec2(p.x - rc_tunnel.x, abs(p.y - rc_tunnel.y) - rc_tunnel.w);
		basin = max(basin, 0.80 * (1.0 - smoothstep(0.5, 2.1, length(mouth * vec2(0.8, 1.0)))));
	}
	basin *= 1.0 - smoothstep(0.10, 0.28, height);
	if (basin <= 0.02) return vec2(0.0);
	float fade = 1.0 - smoothstep(0.25, 0.8, pixel);
	float pool = 0.72 * vnoise(p * 0.43 + 61.0) + 0.28 * mix(0.5, vnoise(p * 2.9 + 13.0), 1.0 - smoothstep(0.08, 0.3, pixel));
	float depth = pool + 0.30 * basin - 0.30;
	float mud = smoothstep(0.36, 0.66, depth) * smoothstep(0.02, 0.45, basin);
	// Crumbs and tyre edges notch the waterline.
	float notch = pixel < 0.06 ? (vnoise(p * 9.0 + 77.0) - 0.5) * 0.045 * (1.0 - smoothstep(0.015, 0.06, pixel)) : 0.0;
	float water = smoothstep(0.655, 0.685, depth + notch) * smoothstep(0.45, 0.8, basin);
	return vec2(mud, water) * fade;
}

// Millimetre-scale fragments washed up against the edging. One irregular
// grain per occupied cell. Keep its entire profile inside that cell.
void rc_loose_grit(vec2 p, float pixel, float amount, mat4 view_matrix,
		inout vec3 albedo, inout vec3 surface_normal) {
	if (pixel >= 0.014 || amount < 0.02) return;
	vec2 uv = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 21.0;
	vec2 seed = hash22(floor(uv));
	float size = 0.045 + 0.16 * seed.y;
	vec2 delta = fract(uv) - 0.25 - seed * 0.50;
	delta.x *= 1.0 + seed.x * 0.65;
	float radius = length(delta);
	float aa = clamp(pixel * 13.0, 0.012, 0.18);
	if (radius > size + aa) return;
	float weight = amount * (1.0 - smoothstep(0.004, 0.014, pixel))
		* (1.0 - smoothstep(size - aa, size + aa, radius));
	vec3 stone = mix(vec3(0.35, 0.29, 0.23), vec3(0.82, 0.72, 0.54), seed.x);
	if (!OUTPUT_IS_SRGB) stone *= stone;
	albedo = mix(albedo, stone, weight * 0.82);
	vec2 bevel = vec2(dot(delta, vec2(0.8, 0.6)), dot(delta, vec2(-0.6, 0.8))) / size;
	vec3 raised = rc_project_normal(surface_normal, vec3(0.5 + 0.5 * bevel * vec2(1.0, -1.0), 1.0),
		view_matrix, 0.45);
	surface_normal = normalize(mix(surface_normal, raised, weight));
}

// Open sky above a puddle: 0 below the bridge deck and inside the tunnel.
float rc_open_sky(vec2 p) {
	vec2 q = p - rc_track_shape.xy;
	float sn = rc_track_shape.w / rc_track_shape.z;
	float cs = sqrt(1.0 - sn * sn);
	float open = 1.0;
	if (rc_bridge_half_span > 0.0) {
		open = max(smoothstep(-0.5, 0.5, abs(dot(q, vec2(sn, -cs))) - rc_track_lane_half_width_m),
			smoothstep(-0.4, 0.4, abs(dot(q, vec2(cs, sn))) - rc_bridge_half_span));
	}
	if (rc_tunnel.z > 0.0) {
		vec2 inside = abs(p - rc_tunnel.xy) - rc_tunnel.zw;
		open *= smoothstep(-0.7, 0.3, max(inside.x, inside.y));
	}
	return open;
}

// One pair of tyre tracks. x is pressed soil, y the slope across the groove for its shading.
vec2 rc_tyre_pair(float offset, float half_gauge, float half_width, float pixel) {
	float wheel = abs(offset) - half_gauge;
	float width = max(half_width, pixel * 0.7);
	float t = wheel / width;
	float groove = exp(-t * t * 1.6) * half_width / width;
	return vec2(groove, 2.2 * t * groove * sign(offset));
}

void rc_track_surface_finish(vec2 p, vec2 gx, vec2 gy, vec2 lane_profile, float view_distance_m,
		float coverage, vec2 damp, float height, mat4 view_matrix, inout vec3 albedo,
		inout vec3 surface_normal, inout float roughness) {
	// A second, much smaller tile restores pebble-scale detail in chase view. The
	// derivative fade prevents aliasing as those grains become subpixel.
	float footprint = max(length(gx), length(gy));
	float near_detail = (1.0 - smoothstep(13.0, 45.0, view_distance_m))
		* (1.0 - smoothstep(0.022, 0.13, footprint))
		* smoothstep(0.18, 0.72, coverage);
	vec2 fine_uv = (p + vec2(7.31, -3.74)) / 0.38;
	if (near_detail > 0.001) {
		vec3 fine_color = textureGrad(rc_dirt_albedo, fine_uv, gx / 0.38, gy / 0.38).rgb;
		// Asset luminance is approximately 0.34 in sRGB, 0.10 in linear space.
		float neutral = OUTPUT_IS_SRGB ? 0.34 : 0.10;
		float gain = OUTPUT_IS_SRGB ? 0.68 : 1.2;
		float grain = dot(fine_color, vec3(0.2126, 0.7152, 0.0722)) - neutral;
		albedo *= clamp(1.0 + grain * gain * near_detail, 0.79, 1.22);
		vec3 fine_normal = textureGrad(rc_dirt_normal, fine_uv, gx / 0.38, gy / 0.38).rgb;
		vec3 mapped = rc_project_normal(surface_normal, fine_normal, view_matrix, 0.30);
		surface_normal = normalize(mix(surface_normal, mapped, near_detail * 0.62));
	}

	float lane_distance = abs(lane_profile.x);
	float lane = 1.0 - smoothstep(rc_track_lane_half_width_m - 0.26,
		rc_track_lane_half_width_m + 0.08, lane_distance);
	if (!rc_figure_eight) {
		// Legacy oval recordings keep their original two worn wheel paths.
		if (lane > 0.001 && lane_profile.y < 0.6) {
			float wander = (vnoise(p * 0.18 + vec2(16.0, 3.0)) - 0.5) * 0.19;
			float wheel = rc_strip(abs(lane_profile.x - wander) - 0.245, 0.075,
				max(0.06, lane_profile.y)) * (1.0 - smoothstep(0.21, 0.6, lane_profile.y));
			float compaction = wheel * lane * mix(0.34, 1.0,
				smoothstep(0.24, 0.76, vnoise(p * 0.75 + vec2(11.0, 29.0)))) * smoothstep(0.55, 0.9, coverage);
			albedo *= 1.0 - 0.115 * compaction;
			roughness = mix(roughness, max(roughness - 0.055, 0.62), compaction);
		}
		return;
	}

	vec2 q = p - rc_track_shape.xy;
	float driven = rc_driven_offset(p, lane_profile.x);
	float dust = footprint < 0.65 ? (vnoise(p * 1.3 + 7.3) - 0.5)
		* (1.0 - smoothstep(0.12, 0.65, footprint)) : 0.0;
	float drift = footprint < 2.0 ? (vnoise(p * 0.31 + 31.0) - 0.5)
		* (1.0 - smoothstep(0.5, 2.0, footprint)) : 0.0;
	// Packed loam dries pale on the racing line. The unswept soil keeps its darker humus.
	float swept = 1.0 - smoothstep(0.20, 1.45, abs(driven) + dust * 0.85 + drift * 0.8);
	if (q.y > rc_track_shape.w && abs(p.x - rc_access_east) < 1.4) {
		float trail = abs(abs(p.x - rc_access_east + drift * 0.31) - 0.28);
		swept = max(swept, 0.65 * (1.0 - smoothstep(0.06, 0.43, trail)) * smoothstep(0.0, 2.0, q.y - rc_track_shape.w));
	}
	vec3 loam = rc_tone(vec3(1.10, 1.24, 1.44));
	vec3 packed_dust = rc_tone(vec3(2.26, 2.52, 2.86));
	vec3 subsoil = rc_tone(vec3(1.92, 1.98, 1.96));
	vec3 tint = mix(loam, packed_dust, swept);
	// Banks are built from paler, slightly warmer earth dug below the topsoil.
	tint = mix(tint, mix(subsoil, packed_dust, 0.35 * swept), smoothstep(0.14, 0.75, height) * 0.72);
	float mottling = (0.42 * dust + 0.55 * drift) * (OUTPUT_IS_SRGB ? 0.55 : 1.0);
	albedo *= mix(vec3(1.0), tint * (1.0 + mottling), coverage);
	roughness = mix(roughness, 0.78, coverage * swept * 0.5);

	if (lane_distance < rc_track_lane_half_width_m + 0.5 && lane_profile.y < 0.6) {
		float pixel = max(lane_profile.y, 0.004);
		float fade = (1.0 - smoothstep(0.21, 0.6, pixel)) * smoothstep(0.35, 0.8, coverage);
		vec2 broad = vec2(vnoise(p * 0.17 + vec2(16.0, 3.0)), vnoise(p * 0.21 + vec2(71.0, 43.0))) - 0.5;
		// Two settled ruts, then looser passes that wander, cross and leave the line.
		vec2 print = rc_tyre_pair(driven - broad.x * 0.34, 0.235, 0.085, pixel);
		float track_offset = driven - broad.x * 0.34;
		print *= mix(0.45, 1.0, smoothstep(0.24, 0.70, vnoise(p * 0.75 + vec2(11.0, 29.0))));
		vec2 crossing = rc_tyre_pair(driven + 0.30 - broad.y * 2.6, 0.225, 0.060, pixel);
		vec2 stray = rc_tyre_pair(driven - 0.36 + (broad.x + broad.y) * 2.9, 0.250, 0.055, pixel);
		float recent = smoothstep(0.36, 0.62, vnoise(p * 0.33 + 5.0));
		print += crossing * 0.72 * recent + stray * 0.62 * (1.0 - 0.7 * recent);
		float relief = 1.0;
		if (footprint < 0.044) {
			// Chevron blocks, visible only at tyre height. Mud holds them best.
			float station = rc_lane_station(q);
			float lug = cos(78.0 * (station + 0.5 * abs(abs(track_offset) - 0.235)));
			relief += (0.42 + 0.35 * damp.x) * lug * (1.0 - smoothstep(0.012, 0.044, footprint));
		}
		float pressed = min(print.x, 1.5) * fade * (0.72 + 0.75 * damp.x);
		albedo *= 1.0 - (OUTPUT_IS_SRGB ? 0.17 : 0.33) * min(pressed * relief, 1.6);
		roughness = mix(roughness, max(roughness - 0.10, 0.55), min(pressed, 1.0));
		// Shade the grooves and the small rims of soil beside them. Contact height is unchanged.
		if (pixel < 0.05 && pressed > 0.01) {
			vec2 outward = q;
			float sn = rc_track_shape.w / rc_track_shape.z;
			float cs = sqrt(1.0 - sn * sn);
			if (dot(abs(q), vec2(cs, sn)) < rc_track_shape.z * cs) outward = vec2(-sn, cs) * sign(q);
			else outward.x -= sign(q.x) * rc_track_shape.z;
			outward = normalize(outward + vec2(1e-5));
			float slope = clamp(print.y, -1.0, 1.0) * fade * (0.20 + 0.20 * damp.x) * (1.0 - smoothstep(0.02, 0.05, pixel));
			surface_normal = normalize(surface_normal - slope * (view_matrix * vec4(outward.x, 0.0, outward.y, 0.0)).xyz);
		}
	}

	// Loose crumbs and pebbles pushed to both sides of the driven line.
	float shoulder = smoothstep(0.62, 1.25, abs(driven)) * (1.0 - smoothstep(rc_track_lane_half_width_m + 0.70,
		rc_track_lane_half_width_m + 1.16, lane_distance));
	if (shoulder > 0.001) {
		float looseness = 0.35 + 0.65 * vnoise(p * 1.8 + vec2(27.0, 5.0));
		albedo *= 1.0 + shoulder * looseness * coverage * 0.09;
		roughness = mix(roughness, max(roughness, 0.90), shoulder * coverage * 0.55);
		rc_loose_grit(p, footprint, shoulder * looseness * near_detail * (1.0 - damp.x), view_matrix, albedo, surface_normal);
	}

	// Wet soil darkens first, then shines. Standing water levels its own surface.
	float mud = damp.x * coverage;
	if (mud > 0.0) {
		albedo *= mix(vec3(1.0), rc_tone(vec3(0.45, 0.41, 0.37)), mud);
		roughness = mix(roughness, 0.50, mud * 0.85);
		float water = damp.y * coverage;
		if (water > 0.0) {
			albedo = mix(albedo, rc_tone(vec3(0.046, 0.036, 0.025)), water * 0.86);
			vec3 level = (view_matrix * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
			surface_normal = normalize(mix(surface_normal, level, water * 0.96));
			roughness = mix(roughness, 0.06, water);
		}
	}
}

// Drain hose pegged along the inside of each turn. Years of traffic have half buried it:
// soil and grass cover it in stretches, and only its crown shows elsewhere.
void rc_lane_edging(vec2 q, float lateral, float width, float pixel,
		inout vec3 albedo, inout float roughness) {
	// Break the inside hose at both mouths of the grass slalom.
	if (lateral > 0.0 || (rc_grass_slalom && abs(q.x - rc_track_shape.z + 1.35) < 1.65)) return;
	if (width >= 0.5) return;
	float wander = (vnoise(q * 0.9 + 8.0) - 0.5) * 0.10;
	float offset = abs(lateral) - (rc_track_lane_half_width_m + 0.10) - wander;
	if (abs(offset) > 0.07 + width * 0.5) return;
	float sn = rc_track_shape.w / rc_track_shape.z;
	float cs = sqrt(1.0 - sn * sn);
	float end = dot(abs(q), vec2(cs, sn)) - rc_track_shape.z * cs;
	if (end < -0.4) return;
	float buried = smoothstep(0.50, 0.66, 0.7 * vnoise(q * 0.8 + 51.0) + 0.3 * vnoise(q * 4.6 + 9.0));
	float fade = smoothstep(-0.4, 0.1, end) * (1.0 - smoothstep(0.16, 0.5, width)) * buried;
	float band = rc_strip(offset, 0.036, width) * fade;
	float crown = 1.0 - smoothstep(0.0, 0.036, abs(offset));
	float rib = 0.0;
	if (pixel < 0.02) {
		float angle = atan(q.y, abs(q.x) - rc_track_shape.z);
		rib = cos(angle * (rc_track_shape.w - rc_track_lane_half_width_m) * 240.0) * (1.0 - smoothstep(0.006, 0.02, pixel));
	}
	vec3 rubber = rc_tone(vec3(0.052, 0.046, 0.038)) * (1.0 + 0.25 * rib) * (0.62 + 0.62 * crown);
	albedo = mix(albedo, rubber, band * 0.92);
	roughness = mix(roughness, 0.84, band);
}

// Worn green launch mats follow the two staggered dirt kickers. The panel
// coordinates come from the authored ramp centres and approach lengths.
void rc_launch_mat(vec2 p, vec4 ramp, vec2 axis, float footprint,
		inout vec3 albedo, inout float roughness) {
	vec2 offset = p - ramp.xy;
	float x = dot(offset, vec2(-axis.y, axis.x));
	float s = dot(offset, axis);
	// Keep the stitched edge clear of the hose and apex paint on the turn.
	float side = ramp.z - 0.04 - abs(x - 0.18 * sign(axis.x));
	float edge = min(side, min(s + ramp.w, 0.09 - s));
	if (edge < -footprint || footprint > 0.45) return;
	float fine = 1.0 - smoothstep(0.016, 0.083, footprint);
	float nap = 0.0;
	float soil = 0.0;
	if (rc_surface_enabled && footprint < 0.15) {
		nap = (vnoise(vec2(x * 94.0, s * 39.0)) - 0.5) * fine;
		soil = (vnoise(p * 12.0) - 0.5) * (1.0 - smoothstep(0.05, 0.15, footprint));
	}
	float track = 1.0 - smoothstep(0.05, 0.19, abs(abs(x + 0.03 * s) - 0.245));
	float mix_width = max(0.009, footprint * 0.6);
	float panel = smoothstep(-mix_width, mix_width, edge + soil * 0.026);
	float paint = rc_strip(edge - 0.055, 0.025, max(0.014, footprint));
	vec3 fibre = rc_tone(vec3(0.078, 0.112, 0.047));
	vec3 chalk = rc_tone(vec3(0.33, 0.29, 0.20));
	vec3 mat = mix(fibre * (1.0 + 0.68 * nap + 0.17 * soil), chalk, 0.72 * paint);
	// The club's matting has lain in the dirt for seasons.
	float scuff = 0.34 + 0.42 * track + 0.45 * soil + 0.4 * smoothstep(0.68, 1.0, -s / ramp.w);
	if (rc_surface_enabled && footprint < 0.075) {
		// Two stitched seams, with a washer at each fixing along the edging.
		float stitch = cos(155.0 * s) * (1.0 - smoothstep(0.007, 0.022, footprint));
		mat *= 1.0 - rc_strip(side - 0.096, 0.006, mix_width) * (0.32 + 0.18 * stitch);
		float spacing = max(0.10, (ramp.w - 0.07) / 4.0);
		float pin = length(vec2(side - 0.054, mod(s + spacing * 0.5, spacing) - spacing * 0.5));
		float washer = rc_strip(pin - 0.014, 0.006, mix_width) * fine;
		mat = mix(mat, chalk, washer);
		mat *= 1.0 - 0.85 * fine * (1.0 - smoothstep(0.003, 0.011 + mix_width, pin));
		float lug = cos(74.0 * (s + 0.5 * abs(abs(x + 0.03 * s) - 0.245)));
		scuff += 0.21 * track * lug * (1.0 - smoothstep(0.016, 0.045, footprint));
	}
	albedo = mix(albedo, mat, panel * clamp(1.0 - scuff, 0.0, 1.0));
	roughness = mix(roughness, 0.92, panel);
}

// Paint lies in the road material itself, following the exact sampled surface.
// Its ragged opacity models rubbed chalk; it adds no visual or physical height.
void rc_track_paint_lane(vec2 p, vec2 lane_profile, float pixel_m, float coverage,
		inout vec3 albedo, inout float roughness) {
	if (rc_figure_eight) {
		vec2 q = p - rc_track_shape.xy;
		float sn = rc_track_shape.w / rc_track_shape.z;
		float cs = sqrt(1.0 - sn * sn);
		if (!rc_surface_enabled) {
			// Simple uses the same clay palette without any soil textures.
			float turn = smoothstep(rc_track_shape.z - 2.0, rc_track_shape.z + 1.5, abs(q.x));
			float line = 1.0 - smoothstep(0.24, 1.37, abs(lane_profile.x + 0.60 * turn));
			vec3 earth = rc_tone(vec3(1.20, 1.36, 1.62));
			albedo *= mix(vec3(1.0), earth * (1.0 + line * (OUTPUT_IS_SRGB ? 0.25 : 0.56)), coverage);
		}
		// A scuffed two-row starting grid on the south-west tangent.
		float station = dot(q, vec2(cs, -sn)) + 8.55;
		float across = dot(q, vec2(sn, cs));
		if (abs(station) < 0.40 && abs(across) < rc_track_lane_half_width_m && pixel_m < 0.35) {
			float cell = rc_track_lane_half_width_m * 0.20;
			float parity = mod(floor(station / cell) + floor(across / cell), 2.0);
			vec3 ivory = rc_tone(vec3(0.68, 0.61, 0.47));
			vec3 paint = mix(rc_tone(vec3(0.030, 0.026, 0.021)), ivory, parity);
			float mask = rc_strip(station, cell, max(pixel_m, 0.015))
				* (1.0 - smoothstep(0.12, 0.35, pixel_m));
			// The same pair of tyres repeatedly cuts across the chalk.
			float abrasion = rc_strip(abs(across) - 0.245, 0.095, max(0.10, pixel_m));
			float flecks = pixel_m < 0.05 ? (vnoise(p * 36.0) - 0.5)
				* (1.0 - smoothstep(0.012, 0.05, pixel_m)) : 0.0;
			float wear = 0.26 + 0.38 * vnoise(p * 5.0) + 0.46 * flecks - 0.32 * abrasion;
			albedo = mix(albedo, paint, mask * clamp(wear, 0.0, 0.93));
		}
		// Soft ambient occlusion from the slab above the lower lane, even
		// with directional shadows disabled. Leave the embankments clear.
		if (rc_bridge_half_span > 0.0) {
			float cross = abs(dot(q, vec2(sn, -cs)));
			float station_under = abs(dot(q, vec2(cs, sn)));
			float occlusion = (1.0 - smoothstep(rc_track_lane_half_width_m - 0.35,
				rc_track_lane_half_width_m + 0.78, cross))
				* (1.0 - smoothstep(rc_bridge_half_span - 1.5, rc_bridge_half_span, station_under));
			albedo *= 1.0 - (OUTPUT_IS_SRGB ? 0.38 : 0.61) * occlusion;
		}
		if (rc_tunnel.z > 0.0 && abs(p.x - rc_tunnel.x) < rc_tunnel.z + 1.0) {
			vec2 margin = rc_tunnel.zw - abs(p - rc_tunnel.xy);
			float depth = smoothstep(-0.60, 1.55, margin.y) * smoothstep(-0.3, 0.60, margin.x);
			float pool = 0.5 - 0.5 * cos((p.y - rc_tunnel.y) * 4.19);
			albedo *= 1.0 - depth * (OUTPUT_IS_SRGB ? 0.59 : 0.81);
			albedo *= 1.0 + depth * pool * vec3(0.21, 0.14, 0.06);
		}
		if (rc_quarry_takeoff.z > 0.0 && p.x < rc_track_shape.x - rc_track_shape.z) {
			if (q.y < 0.0) {
				rc_launch_mat(p, rc_quarry_takeoff, vec2(-cs, sn), pixel_m, albedo, roughness);
			} else if (rc_quarry_return.z > 0.0) {
				rc_launch_mat(p, rc_quarry_return, vec2(cs, sn), pixel_m, albedo, roughness);
			}
		}
		// Keep the crossing and access apron open.
		if (dot(abs(q), vec2(sn, cs)) < rc_track_lane_half_width_m + 0.20
				|| (q.y > 0.0 && lane_profile.x > 0.0 && abs(p.x - rc_access_east) < 1.58)) return;
		rc_lane_edging(q, lane_profile.x, max(0.012, lane_profile.y), pixel_m, albedo, roughness);
		return;
	}
	float offset = abs(lane_profile.x) - rc_track_lane_half_width_m;
	float width = max(0.019, lane_profile.y);
	if (abs(offset) > 0.043 + width * 0.5) return;
	// Retain broken chalk up close and converge to its mean opacity as chips
	// become subpixel. Never widen the 67 mm marking to a solid distant line.
	float chalk_weight = 0.62;
	if (pixel_m < 0.082) {
		float edge = vnoise(p * 19.0 + vec2(41.0, 13.0)) - 0.5;
		offset += edge * 0.018 * (1.0 - smoothstep(0.013, 0.047, pixel_m));
		float chips = smoothstep(0.26, 0.54, vnoise(p * 11.0 + vec2(8.0, 34.0)));
		chalk_weight = mix(0.16 + 0.72 * chips, chalk_weight, smoothstep(0.023, 0.082, pixel_m));
	}
	float opacity = rc_strip(offset, 0.0335, width) * chalk_weight * smoothstep(0.28, 0.72, coverage);
	vec3 chalk = OUTPUT_IS_SRGB ? vec3(0.88, 0.84, 0.73) : vec3(0.75, 0.67, 0.49);
	albedo = mix(albedo, chalk, opacity);
	roughness = mix(roughness, 0.96, opacity);
}
