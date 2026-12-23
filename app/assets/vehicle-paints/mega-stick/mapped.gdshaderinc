// 7 Abisal, 8 Abisal Orgánico, 9 Lazos de Palacio, 10 Vuelo Rosa
#include "res://assets/vehicle-paints/mega-stick/charts.gdshaderinc"
#include "res://render/world/steady_glow.gdshaderinc"
#include "res://assets/vehicle-paints/mega-stick/satin.gdshaderinc"

void fragment() {
	bool organic = part == 8;
	bool vuelo = part == 10;
	bool satin = part == 9 || vuelo;
	vec4 ink;
	vec4 signals;
	sample_projected_charts(chart.xy, 0.45, ink, signals);
	if (cut.x == 0.0) {
		// The firewall ends ahead of the side chart. Mask by its rest normal
		// to leave the engine, panel returns and side ink untouched.
		if (organic && chart.x < 0.0) {
			vec2 face = (chart.zy - 0.5) * 0.72;
			float border = max(smoothstep(0.239, 0.319, abs(face.x)), smoothstep(0.266, 0.358, abs(face.y)));
			float mask = (1.0 - border) * smoothstep(0.0, 0.004, -chart.x) * smoothstep(0.18, 0.87, forward_facing);
			float ramp = clamp((face.y + 0.30) / 0.58 + 0.17, 0.0, 1.0);
			vec3 nose = mix(vec3(0.00304, 0.016, 0.02624), vec3(0.01444, 0.0865, 0.10462), ramp);
#ifndef SIMPLE_FILM
			float ridge = 1.0 - smoothstep(0.011, 0.035, abs(face.y + 0.38 * abs(face.x) - 0.16));
			nose = mix(nose, vec3(0.02519, 0.12477, 0.13287), ridge * 0.16);
			signals = mix(signals, vec4(0.5 + 0.095 * ridge, 0.0, 0.0, 0.35), mask);
#endif
			ink.rgb = mix(ink.rgb, nose, mask * 0.79);
			ink.a = mix(ink.a, 72.0 / 255.0, mask);
		} else if (satin) {
			vec2 face = (chart.zy - 0.5) * 0.72;
#ifndef SIMPLE_FILM
			// Derivatives must precede the per-pixel firewall test.
			vec2 footprint = fwidth(face);
#endif
			if (chart.x < 0.0) {
				vec2 edge = smoothstep(vec2(0.235, 0.275), vec2(0.316, 0.355), abs(face));
				float mask = (1.0 - edge.x) * (1.0 - edge.y) * smoothstep(0.28, 0.94, forward_facing);
				mask *= smoothstep(0.0, 0.004, -chart.x);
				float blush = smoothstep(-0.31, 0.28, face.y);
				vec3 panel = vuelo
					? mix(vec3(0.89627, 0.52712, 0.63076), VUELO_PEARL, 0.16 + 0.56 * blush)
					: mix(PALACIO_PINK, PALACIO_IVORY, 0.08 + 0.25 * blush);
#ifndef SIMPLE_FILM
				float radius = length(max(abs(face) - vec2(0.205, 0.224), vec2(0.0)));
				float line = satin_band(radius, 0.022, 0.0024, 0.0061, max(footprint.x, footprint.y));
				if (vuelo) {
					float stripe = satin_band(face.y + 0.18 * face.x, -0.166, 0.008, 0.023, dot(footprint, vec2(0.18, 1.0)));
					panel = mix(panel, vec3(0.7991, 0.14703, 0.31855), stripe * 0.37);
					panel = mix(panel, vec3(0.56471, 0.03071, 0.14996), line * 0.3);
				} else {
					panel = mix(panel, vec3(0.57112, 0.15896, 0.30947), line * 0.36);
				}
				signals.r = mix(signals.r, 0.5, mask);
#endif
				ink.rgb = mix(ink.rgb, panel, mask * 0.89);
				ink.a = mix(ink.a, 0.293, mask);
			}
		}
	}
	ALBEDO = ink.rgb;
	SPECULAR = satin ? 0.48 : 0.45;
	if (satin) {
		// V72 and V73 carry linear roughness in alpha and have no emission.
		METALLIC = vuelo ? 0.018 : 0.043;
		ROUGHNESS = clamp(ink.a, 0.172, 0.55);
		EMISSION = vec3(0.0);
#ifndef SIMPLE_FILM
		CLEARCOAT = high_detail ? (vuelo ? 0.166 : 0.192) : 0.12;
		CLEARCOAT_ROUGHNESS = mix(0.218, 0.286, clamp((ink.a - 0.23) / 0.15, 0.0, 1.0));
#endif
	} else {
		vec3 cyan = vec3(0.05951, 0.7991, 0.67954);
		vec3 violet = vec3(0.31399, 0.41254, 1.0);
		METALLIC = organic ? 0.019 : 0.032;
#ifdef SIMPLE_FILM
		if (organic) {
			// V71 encodes hue around neutral alpha 72. Ignore one code of compression noise.
			float glow = ink.a * 255.0 - 72.0;
			EMISSION = steady_glow(max(glow - 1.0, 0.0) * (1.34 / 182.0) * cyan
				+ max(-glow - 1.0, 0.0) * (0.48 / 71.0) * violet);
		} else {
			EMISSION = steady_glow(ink.a * 1.34 * mix(cyan, violet, smoothstep(0.02, 0.11, ink.b - ink.g)));
		}
		ROUGHNESS = organic ? 0.375 : 0.34;
#else
		CLEARCOAT = high_detail ? (organic ? 0.193 : 0.18) : 0.12;
		CLEARCOAT_ROUGHNESS = organic ? mix(0.143, 0.295, clamp((signals.a - 0.139) / 0.299, 0.0, 1.0)) : 0.257;
		EMISSION = steady_glow(signals.g * 1.34 * cyan + signals.b * 0.48 * violet);
		ROUGHNESS = clamp(signals.a, 0.176, 0.59);
#endif
	}
#ifndef SIMPLE_FILM
	float height = satin ? (vuelo ? 0.00009 * 0.245 : 0.000105 * 0.26)
		: (organic ? 0.000324 * 0.344 : 0.00029 * 0.31);
	NORMAL = film_normal(VERTEX, NORMAL, signals.r, height);
#endif
}
