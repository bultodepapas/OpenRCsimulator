// V75 Ojo del Tiempo. The film and its two light masks are opaque.
#include "res://assets/vehicle-paints/mega-stick/charts.gdshaderinc"
#include "res://render/world/steady_glow.gdshaderinc"
#include "res://assets/vehicle-paints/mega-stick/satin.gdshaderinc"

// The circle is drawn on a 2 by 5 chart. Locally undo the span stretch
// and sweep shear around the seal, returning to the chart at the borders.
vec2 seal_uv(vec2 uv) {
	float offset = uv.y - 0.465;
	float weight = 1.0 - smoothstep(0.11, 0.36, abs(offset) * cut.w);
	uv.y += (cut.w - 1.0) * offset * weight;
	float edge = 1.0 - smoothstep(0.30, 0.435, abs(uv.x - 0.447));
	uv.x += 2.5 * cut.z * offset * weight * edge;
	return uv;
}

void fragment() {
	vec2 uv = chart.xy;
	if (cut.x == 1.0 && (cut.w != 1.0 || cut.z != 0.0)) {
		uv = seal_uv(uv);
	}
	vec4 ink;
	vec4 signals;
	sample_projected_charts(uv, 0.37, ink, signals);
#ifdef SIMPLE_FILM
	// Compact V71/V75 convention. One code either side of 72 absorbs noise.
	float glow = ink.a * 255.0 - 72.0;
	vec2 lights = max(vec2(glow, -glow) - 1.0, vec2(0.0)) / vec2(182.0, 71.0);
	float roughness = 0.46491;
#else
	vec2 lights = signals.gb;
	float roughness = signals.a;
#endif
	if (cut.x == 0.0) {
		vec2 face = (chart.zy - 0.5) * 0.72;
		vec2 edge = smoothstep(vec2(0.238, 0.266), vec2(0.322, 0.355), abs(face));
		float mask = (1.0 - edge.x) * (1.0 - edge.y) * smoothstep(0.29, 0.965, forward_facing);
		mask *= smoothstep(0.0, 0.004, -chart.x);
		vec3 panel = mix(vec3(0.020289, 0.036889, 0.08022), vec3(0.141263, 0.024158, 0.059511),
			smoothstep(-0.268, 0.212, face.y + 0.32 * face.x));
#ifndef SIMPLE_FILM
		float radius = length(max(abs(face) - vec2(0.188, 0.217), vec2(0.0)));
		float aa = fwidth(radius);
		float outer = satin_band(radius, 0.023, 0.0017, 0.0037, aa);
		float inner = satin_band(radius, 0.007, 0.0011, 0.0024, aa);
		panel = mix(panel, vec3(0.552011, 0.291771, 0.124772), 0.79 * max(outer, 0.78 * inner));
		signals.r = mix(signals.r, 0.5, mask);
#endif
		ink.rgb = mix(ink.rgb, panel, 0.93 * mask);
		roughness = mix(roughness, 0.437, mask);
		lights *= 1.0 - mask;
	}
	// Green also occurs in the gold. Exclude the jade facets from metal.
	float jade = clamp((ink.g - ink.r - 0.032) / 0.278, 0.0, 1.0);
	float brass = clamp((ink.g - ink.b - 0.025) / 0.117, 0.0, 1.0) * (1.0 - jade);
	ALBEDO = ink.rgb;
	METALLIC = 0.044 + 0.775 * brass;
	ROUGHNESS = clamp(roughness, 0.205, 0.615);
	SPECULAR = 0.48;
	EMISSION = steady_glow(vec3(0.371238, 0.904661, 0.40724) * (1.05 * lights.x)
		+ vec3(1.0, 0.417885, 0.090842) * (0.38 * lights.y));
#ifndef SIMPLE_FILM
	float polished = max(brass, jade);
	CLEARCOAT = (0.046 + 0.247 * polished) * (high_detail ? 1.0 : 0.65);
	CLEARCOAT_ROUGHNESS = 0.265;
	NORMAL = film_normal(VERTEX, NORMAL, signals.r, 0.000203 * 0.44);
#endif
}
