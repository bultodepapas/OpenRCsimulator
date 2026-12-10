shader_type spatial;

// Model-aligned coachwork for the Twin Porter. The delivered CAD UVs overlap and
// repeat, so broad bands and small symmetric details use the mesh's rest frame.
uniform mat4 paint_to_model;
uniform int part = 0; // body, wing, nacelle, fin, tailplane, brace, gear, wheel
uniform bool fine_detail = true;
uniform vec4 midnight : source_color = vec4(0.071, 0.165, 0.259, 1.0);
uniform vec4 ivory : source_color = vec4(0.90, 0.86, 0.77, 1.0);
uniform vec4 champagne : source_color = vec4(0.70, 0.50, 0.25, 1.0);
uniform vec4 glass_dark : source_color = vec4(0.027, 0.071, 0.11, 1.0);
uniform vec4 glass_sheen : source_color = vec4(0.20, 0.34, 0.41, 1.0);
uniform vec4 titanium : source_color = vec4(0.39, 0.46, 0.50, 1.0);

varying vec3 paint_position;
varying vec3 paint_normal;

void vertex() {
	paint_position = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	paint_normal = normalize((paint_to_model * vec4(NORMAL, 0.0)).xyz);
}

float stroke(float distance_to_line, float half_width) {
	return 1.0 - smoothstep(half_width, half_width + max(fwidth(distance_to_line), 0.00045), abs(distance_to_line));
}

void fragment() {
	vec3 p = paint_position;
	float span = abs(p.x);
	vec3 colour = ivory.rgb;
	float roughness = 0.27;
	float metal = 0.0;
	float gold = 0.0;
	float coat = 0.58;

	if (part == 0) {
		// The lower cabin and tail boom form one long blue volume. A shallow
		// sweep lifts the waistline under the wing and settles it at the tail.
		float rise = smoothstep(-0.25, 0.37, p.z) * (1.0 - smoothstep(0.46, 0.73, p.z));
		float waist = -0.063 + 0.018 * rise;
		if (p.y < waist) {
			colour = midnight.rgb;
			roughness = 0.32;
		}
		gold = max(stroke(p.y - waist, 0.0028), 0.55 * stroke(p.y - (waist - 0.014), 0.0012));
		if (fine_detail && span > 0.052 && p.z > -0.17 && p.z < 0.65) {
			// Small flush fastener heads sit below the dividing line on both flanks.
			float station = abs(fract((p.z + 0.17) / 0.036) - 0.5) * 0.036;
			gold = max(gold, 0.42 * stroke(station, 0.0010) * stroke(p.y - (waist - 0.026), 0.0010));
		}
		// The print-model cabin has molded window contours but no glazing
		// material or interior. Tint only its forward and side-facing skin;
		// the ivory roof and narrow mullion remain painted frames.
		float side_floor = -0.048 + 0.022 * smoothstep(-0.042, 0.025, p.z);
		float side_window = smoothstep(-0.050, -0.045, p.z)
			* (1.0 - smoothstep(0.055, 0.061, p.z))
			* smoothstep(side_floor, side_floor + 0.004, p.y)
			* smoothstep(0.45, 0.68, abs(paint_normal.x));
		float wind_window = smoothstep(-0.080, -0.074, p.z)
			* (1.0 - smoothstep(-0.017, -0.011, p.z))
			* smoothstep(-0.057, -0.050, p.y)
			* smoothstep(0.38, 0.64, -paint_normal.z);
		float mullion = stroke(p.z - 0.012, 0.0025) * side_window;
		float glazing = clamp(max(side_window * (1.0 - mullion), wind_window), 0.0, 1.0);
		float reflection = clamp(0.20 + 0.32 * (p.y + 0.05) / 0.07, 0.12, 0.53);
		vec3 glass_colour = mix(glass_dark.rgb, glass_sheen.rgb, reflection);
		colour = mix(colour, glass_colour, glazing);
		roughness = mix(roughness, 0.105, glazing);
		coat = mix(coat, 0.93, glazing);
		metal = 0.045 * glazing;
		gold = max(gold, 0.55 * mullion);
		gold = max(gold, 0.55 * side_window * stroke(p.y - (side_floor + 0.003), 0.0013));
		// Small port and starboard access-panel outlines break up the long
		// lower fuselage without inventing passenger doors.
		if (fine_detail && span > 0.060 && p.z > 0.13 && p.z < 0.23 && p.y > -0.133 && p.y < -0.077) {
			float edge = min(min(abs(p.z - 0.133), abs(p.z - 0.227)),
				min(abs(p.y + 0.130), abs(p.y + 0.080)));
			gold = max(gold, 0.36 * stroke(edge, 0.0010));
		}
	} else if (part == 1) {
		// The bright upper wing reads in flight; its dark lower face and
		// symmetric swept tip cuffs keep the silhouette unmistakable.
		bool upper = p.y > 0.004;
		colour = upper && span < 0.626 ? ivory.rgb : midnight.rgb;
		roughness = upper ? 0.27 : 0.33;
		gold = stroke(span - 0.626, 0.0042);
		if (upper && span > 0.69 && span < 0.701) {
			colour = ivory.rgb;
		}
		if (upper && span > 0.708 && span < 0.712) {
			gold = 0.65;
		}
		if (upper) {
			// Paired strokes in a roundel denote the twin powerplants. The
			// mark is original geometry in paint space, readable from above.
			vec2 mark = vec2(span - 0.505, (p.z - 0.078) * 1.08);
			float radius = length(mark);
			float field = 1.0 - smoothstep(0.035, 0.038, radius);
			colour = mix(colour, midnight.rgb, field);
			gold = max(gold, stroke(radius - 0.039, 0.0020));
			float bars = max(stroke(mark.y - 0.50 * mark.x - 0.009, 0.0023),
				stroke(mark.y - 0.50 * mark.x + 0.009, 0.0023));
			colour = mix(colour, ivory.rgb, bars * (1.0 - smoothstep(0.026, 0.029, radius)));
		}
	} else if (part == 2) {
		colour = midnight.rgb;
		roughness = 0.30;
		if (p.y > 0.013 && p.z > -0.16) {
			colour = ivory.rgb;
		}
		gold = max(stroke(p.z + 0.212, 0.0035), 0.60 * stroke(p.z + 0.060, 0.0018));
		if (fine_detail && abs(span - 0.238) > 0.027 && p.y > -0.018 && p.y < 0.006
			&& p.z > -0.155 && p.z < -0.068) {
			float vent_station = abs(fract((p.z + 0.155) / 0.022) - 0.5) * 0.022;
			gold = max(gold, 0.42 * stroke(vent_station, 0.0010) * stroke(p.y + 0.005, 0.0030));
		}
	} else if (part == 3) {
		colour = midnight.rgb;
		roughness = 0.31;
		float diagonal = p.z - (0.54 + 0.41 * (p.y + 0.04));
		gold = max(stroke(diagonal, 0.0065), 0.55 * stroke(diagonal - 0.025, 0.0022));
		if (p.y > 0.157) {
			colour = ivory.rgb;
		}
	} else if (part == 4) {
		bool upper = p.y > -0.047;
		colour = upper && span < 0.208 ? ivory.rgb : midnight.rgb;
		roughness = upper ? 0.27 : 0.33;
		gold = stroke(span - 0.208, 0.0035);
	} else if (part == 5) {
		// The two wing braces came from different source materials. Give
		// both the same satin alloy and a narrow collar at the wing root.
		colour = titanium.rgb;
		roughness = 0.38;
		metal = 0.48;
		coat = 0.16;
		gold = 0.55 * stroke(p.y + 0.025, 0.0023);
	} else if (part == 6) {
		colour = mix(titanium.rgb, midnight.rgb, 0.40);
		roughness = 0.36;
		metal = 0.44;
		coat = 0.15;
		gold = 0.45 * stroke(p.y + 0.181, 0.0020);
	} else if (part == 7) {
		// Tire sidewalls remain rubber; only the disk and hub read as alloy.
		colour = vec3(0.035, 0.041, 0.048);
		roughness = 0.79;
		coat = 0.0;
		float radius = length(vec2(p.y + 0.227, p.z + 0.039));
		float side_face = smoothstep(0.32, 0.60, abs(paint_normal.x));
		float hub = (1.0 - smoothstep(0.013, 0.017, radius)) * side_face;
		colour = mix(colour, titanium.rgb, hub);
		roughness = mix(roughness, 0.34, hub);
		metal = 0.55 * hub;
		gold = side_face * 0.60 * stroke(radius - 0.008, 0.0012);
	}

	colour = mix(colour, champagne.rgb, gold);
	metal = max(metal, 0.22 * gold); // lacquered pinlines, not bare gold metal
	ALBEDO = colour;
	ROUGHNESS = mix(roughness, 0.29, gold);
	METALLIC = metal;
	SPECULAR = 0.5;
	CLEARCOAT = coat;
}
