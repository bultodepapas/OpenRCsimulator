// V74. Pigment alpha is a light mask, never window coverage.
#include "res://assets/vehicle-paints/mega-stick/charts.gdshaderinc"
#include "res://render/world/steady_glow.gdshaderinc"
#include "res://assets/vehicle-paints/mega-stick/armadura_colors.gdshaderinc"
uniform bool fixed_wing;
#ifdef WING_WINDOWS
uniform bool range_limited;
#endif

// Signed distance in the unswept Blender chart. A common chord interval
// intersects three disjoint spans, each with 45-degree clipped corners.
float panel_distance(vec2 p) {
	float station = p.y - 2.1;
	float chord = min(p.x + 0.98 - 0.037 * station, -0.18 + 0.045 * station - p.x);
	vec3 spans = min(p.y - vec3(0.91, 1.72, 2.91), vec3(1.66, 2.85, 3.85) - p.y);
	float span = max(max(spans.x, spans.y), spans.z);
	return min(min(chord, span), (chord + span - 0.085) * 0.707107);
}

void fragment() {
	vec4 ink;
	vec4 signals;
	sample_projected_charts(chart.xy, 0.37, ink, signals);
	float pane = 0.0;
	if (fixed_wing) {
		float d = panel_distance(chart.xy * vec2(2.0, 5.0) - vec2(1.45, 0.0));
		float aa = max(0.003, 0.55 * fwidth(d));
		pane = smoothstep(-aa, aa, d);
		float border = smoothstep(-0.049 - aa, -0.049 + aa, d);
		ink.rgb = mix(ink.rgb, ARM_GRAPHITE, border);
#ifndef SIMPLE_FILM
		float line = smoothstep(-0.0275 - aa, -0.0275 + aa, d) - smoothstep(-0.014 - aa, -0.014 + aa, d);
		ink.rgb = mix(ink.rgb, ARM_BRASS, line);
#endif
		ink.a *= 1.0 - border;
	} else if (cut.x == 0.0) {
		vec2 face = (chart.zy - 0.5) * 0.72;
		vec2 edge = smoothstep(vec2(0.235, 0.275), vec2(0.316, 0.355), abs(face));
		float mask = (1.0 - edge.x) * (1.0 - edge.y) * smoothstep(0.28, 0.94, forward_facing);
		mask *= smoothstep(0.0, 0.004, -chart.x);
		vec3 panel = mix(vec3(0.08438, 0.00561, 0.01370), vec3(0.18116, 0.00478, 0.01850),
			0.16 + 0.56 * smoothstep(-0.31, 0.28, face.y));
#ifndef SIMPLE_FILM
		float stripe = abs(face.y + 0.18 * face.x + 0.166);
		float radius = length(max(abs(face) - vec2(0.205, 0.224), vec2(0.0)));
		panel = mix(panel, vec3(0.49102, 0.03190, 0.05613), 0.37 * (1.0 - smoothstep(0.008, 0.023, stripe)));
		panel = mix(panel, vec3(0.73791, 0.41789, 0.12477), 0.3 * (1.0 - smoothstep(0.0024, 0.0061, abs(radius - 0.022))));
#endif
		ink = mix(ink, vec4(panel, 0.0), 0.89 * mask);
	}
	float gold = clamp((ink.g - 0.074) / 0.246, 0.0, 1.0);
	ALBEDO = mix(ink.rgb, vec3(0.83, 0.475, 0.115), pane);
	METALLIC = (0.465 + 0.39 * gold) * (1.0 - pane);
	SPECULAR = 0.48;
	EMISSION = steady_glow(vec3(0.37124, 0.69387, 0.80695) * (0.34 * ink.a));
#ifdef SIMPLE_FILM
	ROUGHNESS = mix(0.30542, 0.23, pane);
#else
	ROUGHNESS = mix(clamp(signals.a, 0.20, 0.51), 0.21, pane);
	CLEARCOAT = (high_detail ? 0.375 - 0.12 * gold : 0.16) * (1.0 - pane);
	CLEARCOAT_ROUGHNESS = 0.237;
	NORMAL = film_normal(VERTEX, NORMAL, signals.r, 0.00013 * 0.285 * (1.0 - pane));
#endif
#ifdef WING_WINDOWS
	// Thin amber film. Depth prepass keeps the surrounding metal solid.
	float rim = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	// Close the panes just before Balanced culls the timber at 18 m.
	float visibility = range_limited ? 1.0 - smoothstep(15.0, 17.5, length(VERTEX)) : 1.0;
	ALPHA = mix(1.0, 0.18 + 0.46 * rim * rim * rim, pane * visibility);
#endif
}
