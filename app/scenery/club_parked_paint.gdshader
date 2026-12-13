// Factory colours come from the posed aircraft. Two club liveries add wing and tail bands.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://scenery/vertex_color_linear.gdshaderinc"

varying flat float scheme;

void vertex() {
	scheme = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec3 paint = COLOR.rgb;
	if (scheme > 0.25) {
		// UVs are normalized span and length. Keep the engine, glazing and gear in
		// their original finish. Leave most of the factory colour between markings.
		float span = abs(2.0 * UV.x - 1.0);
		float wing = span + 0.14 * (UV.y - 0.5);
		float band = smoothstep(0.56, 0.58, wing) * (1.0 - smoothstep(0.81, 0.83, wing));
		float edge = smoothstep(0.70, 0.72, wing) * (1.0 - smoothstep(0.75, 0.77, wing));
		float tail = (1.0 - smoothstep(0.12, 0.22, span)) *
				smoothstep(0.72, 0.74, UV.y) * (1.0 - smoothstep(0.80, 0.82, UV.y));
		vec3 accent = scheme < 0.75 ? vec3(0.96, 0.46, 0.12) : vec3(0.04, 0.65, 0.72);
		vec3 marking = mix(accent, vec3(0.97, 0.93, 0.79), edge);
		float surface = smoothstep(0.13, 0.27, max(paint.r, max(paint.g, paint.b)));
		paint = mix(paint, marking, max(band, tail) * surface);
	}
	ALBEDO = vertex_color_to_linear(paint);
	ROUGHNESS = 0.61;
}
