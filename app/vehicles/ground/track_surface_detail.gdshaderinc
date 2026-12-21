// RCV track presentation. Reuses the already bundled Poly Haven CC0 dirt maps.
// All marks are shading only: contact height and road normals remain authoritative.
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

// Keep both ends of the shoulder mask exact. Loose soil breaks into smaller
// tufts toward the verge, using the same pigment as the runway clippings.
float rc_shoulder(vec2 p, float coverage, float pixel, inout vec3 turf) {
	if (coverage <= 0.0 || coverage >= 1.0) return clamp(coverage, 0.0, 1.0);
	float scatter = 0.0;
	if (pixel < 0.52) {
		scatter = (vnoise(p * 1.55 + 17.0) - 0.5) * (1.0 - smoothstep(0.12, 0.52, pixel));
	}
	if (pixel < 0.10) {
		scatter += (vnoise(p * 8.0 + 3.0) - 0.5) * (1.0 - smoothstep(0.025, 0.10, pixel));
	}
	float edge = 4.0 * coverage * (1.0 - coverage);
	turf = club_wear(turf, edge * (0.39 + scatter * 0.27));
	return smoothstep(0.0, 1.0, coverage + edge * scatter * 0.39);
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

void rc_track_surface_finish(vec2 p, vec2 gx, vec2 gy, vec2 lane_profile, float view_distance_m,
		float coverage, mat4 view_matrix, inout vec3 albedo,
		inout vec3 surface_normal, inout float roughness) {
	// A second, much smaller tile restores pebble-scale detail in chase view. The
	// derivative fade prevents aliasing as those grains become subpixel.
	float footprint = max(length(gx), length(gy));
	float near_detail = (1.0 - smoothstep(13.0, 45.0, view_distance_m))
		* (1.0 - smoothstep(0.022, 0.13, footprint))
		* smoothstep(0.18, 0.72, coverage);
	vec2 fine_uv = (p + vec2(7.31, -3.74)) / 0.38;
	if (near_detail > 0.0) {
		vec3 fine_color = textureGrad(rc_dirt_albedo, fine_uv, gx / 0.38, gy / 0.38).rgb;
		// Asset luminance is approximately 0.34 in sRGB, 0.10 in linear space.
		float neutral = OUTPUT_IS_SRGB ? 0.34 : 0.10;
		float gain = OUTPUT_IS_SRGB ? 0.68 : 1.2;
		float grain = dot(fine_color, vec3(0.2126, 0.7152, 0.0722)) - neutral;
		albedo *= clamp(1.0 + grain * gain * near_detail, 0.79, 1.22);
	}
	if (near_detail > 0.001) {
		vec3 fine_normal = textureGrad(rc_dirt_normal, fine_uv, gx / 0.38, gy / 0.38).rgb;
		vec3 mapped = rc_project_normal(surface_normal, fine_normal, view_matrix, 0.30);
		surface_normal = normalize(mix(surface_normal, mapped, near_detail * 0.62));
	}

	float signed_distance = lane_profile.x;
	float lane_distance = abs(signed_distance);
	float lane = 1.0 - smoothstep(rc_track_lane_half_width_m - 0.26,
		rc_track_lane_half_width_m + 0.08, lane_distance);
	if (rc_figure_eight) {
		// Follow the racing line into the apex. The hard-packed centre dries
		// pale, while darker red fines accumulate against the outside hose.
		vec2 q = p - rc_track_shape.xy;
		float dust = footprint < 0.65 ? (vnoise(p * 1.3 + 7.3) - 0.5)
			* (1.0 - smoothstep(0.12, 0.65, footprint)) : 0.0;
		float turn = smoothstep(rc_track_shape.z - 2.0, rc_track_shape.z + 1.5, abs(q.x));
		signed_distance += (0.60 + dust * 0.18) * turn;
		float drift = footprint < 2.0 ? (vnoise(p * 0.31 + 31.0) - 0.5)
			* (1.0 - smoothstep(0.5, 2.0, footprint)) : 0.0;
		float swept = 1.0 - smoothstep(0.24, 1.37, abs(signed_distance) + dust * 0.42 + drift * 0.4);
		// Fainter wheel paths lead from the runway onto the south turn.
		if (q.y > rc_track_shape.w && abs(p.x - rc_access_east) < 1.4) {
			float trail = abs(abs(p.x - rc_access_east + drift * 0.31) - 0.28);
			swept = max(swept, 0.65 * (1.0 - smoothstep(0.06, 0.43, trail))
				* smoothstep(0.0, 2.0, q.y - rc_track_shape.w));
		}
		vec3 red_earth = OUTPUT_IS_SRGB ? vec3(1.28, 1.00, 0.88) : vec3(1.68, 1.00, 0.77);
		vec3 dry_clay = OUTPUT_IS_SRGB ? vec3(1.62, 1.42, 1.19) : vec3(2.72, 2.05, 1.42);
		vec3 tint = mix(red_earth, dry_clay, swept);
		float mottling = (0.26 * dust + 0.34 * drift) * (OUTPUT_IS_SRGB ? 1.0 : 1.85);
		albedo *= mix(vec3(1.0), tint * (1.0 + mottling), coverage);
		roughness = mix(roughness, 0.71, coverage * swept * 0.68);
	}
	if (lane > 0.001 && lane_profile.y < 0.6) {
		float wheel_wander = (vnoise(p * 0.18 + vec2(16.0, 3.0)) - 0.5) * 0.19;
		float wheel = rc_strip(abs(signed_distance - wheel_wander) - 0.245, 0.075,
			max(0.06, lane_profile.y)) * (1.0 - smoothstep(0.21, 0.6, lane_profile.y));
		float interruptions = mix(0.34, 1.0,
			smoothstep(0.24, 0.76, vnoise(p * 0.75 + vec2(11.0, 29.0))));
		float compaction = wheel * lane * interruptions * smoothstep(0.55, 0.9, coverage);
		if (rc_figure_eight && lane_distance < 1.35) {
			// Faint tread blocks on the straights, resolved only at tyre height.
			if (footprint < 0.044 && wheel > 0.0) {
				vec2 q = p - rc_track_shape.xy;
				float sn = rc_track_shape.w / rc_track_shape.z;
				float cs = sqrt(1.0 - sn * sn);
				float along = dot(abs(q), vec2(cs, sn));
				float lug = cos(74.0 * (along + 0.5 * abs(abs(signed_distance - wheel_wander) - 0.245)));
				compaction *= 1.0 + 0.52 * lug * (1.0 - smoothstep(0.012, 0.044, footprint))
					* (1.0 - smoothstep(6.0, 9.0, along));
			}
			// Softer overlapping passes alongside the two freshest ruts.
			float second = abs(abs(signed_distance + wheel_wander + 0.33) - 0.235);
			compaction += 0.44 * rc_strip(second, 0.10, max(0.12, lane_profile.y))
				* lane * smoothstep(0.55, 0.9, coverage) * (1.0 - smoothstep(0.21, 0.6, lane_profile.y));
		}
		// These are worn color/roughness marks, never geometric grooves.
		if (rc_figure_eight) {
			// Break up the edges of old prints with the existing soil grain.
			compaction *= 1.0 + (roughness - 0.5) * 0.55;
			compaction = min(compaction, 1.6);
			albedo *= 1.0 - (OUTPUT_IS_SRGB ? 0.135 : 0.255) * compaction;
		} else {
			albedo *= 1.0 - 0.115 * compaction;
		}
		roughness = mix(roughness, max(roughness - 0.055, 0.62), min(compaction, 1.0));
	}

	// Broken, slightly lighter aggregate on the margins of the driven lane.
	float shoulder = smoothstep(rc_track_lane_half_width_m - 0.42,
		rc_track_lane_half_width_m + 0.10, lane_distance)
		* (1.0 - smoothstep(rc_track_lane_half_width_m + 0.70,
			rc_track_lane_half_width_m + 1.16, lane_distance));
	if (shoulder > 0.001) {
		float looseness = 0.45 + 0.55 * vnoise(p * 1.8 + vec2(27.0, 5.0));
		albedo *= 1.0 + shoulder * looseness * coverage * 0.075;
		roughness = mix(roughness, max(roughness, 0.88), shoulder * coverage * 0.55);
		if (rc_figure_eight) {
			rc_loose_grit(p, footprint, shoulder * looseness * near_detail, view_matrix, albedo, surface_normal);
		}
	}
}

// Ribbed edging and worn apex paint sit flush with the bank. Use the centre
// radius of each stripe so the seams run radially across its whole width.
void rc_lane_edging(vec2 q, float lateral, float width, float pixel,
		inout vec3 albedo, inout float roughness) {
	// Break the inside hose at both mouths of the grass slalom.
	if (rc_grass_slalom && lateral < 0.0 && abs(q.x - rc_track_shape.z + 1.35) < 1.65) return;
	float offset = abs(lateral) - (rc_track_lane_half_width_m + 0.12);
	float apex = lateral + rc_track_lane_half_width_m - 0.16;
	bool inside = abs(q.x) > rc_track_shape.z && abs(apex) < 0.17 + width * 0.5;
	if ((!inside && abs(offset) > 0.12 + width * 0.5) || width >= 0.72) return;
	float angle = atan(q.y, abs(q.x) - rc_track_shape.z);
	if (inside && pixel < 0.5) {
		float arc = angle * (rc_track_shape.w - rc_track_lane_half_width_m + 0.16);
		// Thirteen alternating sections on each apex. Filter both the
		// longitudinal joints and the chipped edge before they go subpixel.
		float joint = abs(mod(arc + 0.80, 1.60) - 0.80);
		float cream = 1.0 - rc_strip(joint, 0.40, max(0.008, pixel));
		float chips = 0.0;
		if (rc_surface_enabled && pixel < 0.12) {
			chips = (vnoise(q * 22.0 + 4.3) - 0.5) * (1.0 - smoothstep(0.02, 0.12, pixel));
		}
		float paint = rc_strip(apex + chips * 0.035, 0.147, width)
			* rc_strip(arc, 5.20, max(0.01, pixel)) * (1.0 - smoothstep(0.18, 0.5, pixel));
		vec3 brick = OUTPUT_IS_SRGB ? vec3(0.77, 0.185, 0.085) : vec3(0.55, 0.029, 0.008);
		vec3 ivory = OUTPUT_IS_SRGB ? vec3(0.93, 0.86, 0.72) : vec3(0.85, 0.71, 0.48);
		float intact = smoothstep(-0.44, -0.12, chips) * (0.76 + 0.28 * chips);
		albedo = mix(albedo, mix(brick, ivory, cream), paint * intact);
		roughness = mix(roughness, 0.85, paint * intact);
	}
	if (abs(offset) > 0.12 + width * 0.5) return;
	float sn = rc_track_shape.w / rc_track_shape.z;
	float cs = sqrt(1.0 - sn * sn);
	float end = dot(abs(q), vec2(cs, sn)) - rc_track_shape.z * cs;
	if (end < -1.05) return;
	float fade = smoothstep(-1.05, -0.8, end) * (1.0 - smoothstep(0.24, 0.72, width));
	float band = rc_strip(offset, 0.081, width) * fade;
	float crown = 1.0 - smoothstep(0.0, 0.08, abs(offset));
	float along = angle * (rc_track_shape.w + sign(lateral) * (rc_track_lane_half_width_m + 0.12));
	float sleeve = rc_strip(mod(along + 2.25, 4.5) - 2.25, 0.085, max(0.015, pixel));
	float rib = 0.0;
	if (pixel < 0.027) {
		rib = cos(along * 165.347) * (1.0 - smoothstep(0.009, 0.027, pixel));
	}
	vec3 rubber = OUTPUT_IS_SRGB ? vec3(0.18, 0.17, 0.16) : vec3(0.028, 0.025, 0.022);
	vec3 orange = OUTPUT_IS_SRGB ? vec3(0.92, 0.48, 0.13) : vec3(0.83, 0.20, 0.015);
	vec3 edging = mix(rubber * (1.0 + 0.32 * rib), orange, sleeve) * (0.56 + 0.58 * crown);
	albedo = mix(albedo, edging, band);
	roughness = mix(roughness, 0.74 - 0.13 * rib - 0.16 * sleeve, band);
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
	vec3 fibre = OUTPUT_IS_SRGB ? vec3(0.31, 0.49, 0.245) : vec3(0.078, 0.205, 0.049);
	vec3 chalk = OUTPUT_IS_SRGB ? vec3(0.88, 0.84, 0.68) : vec3(0.75, 0.67, 0.42);
	vec3 mat = mix(fibre * (1.0 + 0.68 * nap + 0.17 * soil), chalk, 0.72 * paint);
	float scuff = 0.14 + 0.42 * track + 0.45 * soil + 0.4 * smoothstep(0.68, 1.0, -s / ramp.w);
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
			vec3 earth = OUTPUT_IS_SRGB ? vec3(1.21, 0.91, 0.75) : vec3(1.48, 0.84, 0.56);
			albedo *= mix(vec3(1.0), earth * (1.0 + line * (OUTPUT_IS_SRGB ? 0.25 : 0.56)), coverage);
		}
		// A scuffed two-row starting grid on the south-west tangent.
		float station = dot(q, vec2(cs, -sn)) + 8.55;
		float across = dot(q, vec2(sn, cs));
		if (abs(station) < 0.40 && abs(across) < rc_track_lane_half_width_m && pixel_m < 0.35) {
			float cell = rc_track_lane_half_width_m * 0.20;
			float parity = mod(floor(station / cell) + floor(across / cell), 2.0);
			vec3 ivory = OUTPUT_IS_SRGB ? vec3(0.88, 0.81, 0.66) : vec3(0.75, 0.62, 0.39);
			vec3 paint = mix(vec3(OUTPUT_IS_SRGB ? 0.095 : 0.009), ivory, parity);
			float mask = rc_strip(station, cell, max(pixel_m, 0.015))
				* (1.0 - smoothstep(0.12, 0.35, pixel_m));
			// The same pair of tyres repeatedly cuts across the chalk.
			float abrasion = rc_strip(abs(across) - 0.245, 0.095, max(0.10, pixel_m));
			float flecks = pixel_m < 0.05 ? (vnoise(p * 36.0) - 0.5)
				* (1.0 - smoothstep(0.012, 0.05, pixel_m)) : 0.0;
			float wear = 0.52 + 0.32 * vnoise(p * 5.0) + 0.46 * flecks - 0.32 * abrasion;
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
	albedo = mix(albedo, chalk, opacity * (rc_figure_eight ? 0.44 : 1.0));
	roughness = mix(roughness, 0.96, opacity);
}
