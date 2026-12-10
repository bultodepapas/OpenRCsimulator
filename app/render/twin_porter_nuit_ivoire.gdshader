shader_type spatial;

// Model-aligned coachwork for the Twin Porter. The delivered CAD UVs overlap and
// repeat, so broad bands and small symmetric details use the mesh's rest frame.
uniform mat4 paint_to_model;
uniform int part = 0; // body, wing, nacelle, fin, tailplane
uniform bool fine_detail = true;
uniform vec4 midnight : source_color = vec4(0.071, 0.165, 0.259, 1.0);
uniform vec4 ivory : source_color = vec4(0.90, 0.86, 0.77, 1.0);
uniform vec4 champagne : source_color = vec4(0.70, 0.50, 0.25, 1.0);

varying vec3 paint_position;

void vertex() {
	paint_position = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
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
	} else if (part == 2) {
		colour = midnight.rgb;
		roughness = 0.30;
		if (p.y > 0.013 && p.z > -0.16) {
			colour = ivory.rgb;
		}
		gold = max(stroke(p.z + 0.212, 0.0035), 0.60 * stroke(p.z + 0.060, 0.0018));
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
	}

	colour = mix(colour, champagne.rgb, gold);
	metal = 0.22 * gold; // lacquered pinlines, not bare gold metal
	ALBEDO = colour;
	ROUGHNESS = mix(roughness, 0.29, gold);
	METALLIC = metal;
	SPECULAR = 0.5;
	CLEARCOAT = 0.58;
}
