#include "res://scenery/vertex_color_linear.gdshaderinc"

#ifdef STIK_WING_PRINT
uniform sampler2D wing_print : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 wing_bounds; // leading edge UV, chord UV, lower and upper height in metres
varying float model_height;
#endif

varying flat float scheme;

void vertex() {
	scheme = INSTANCE_CUSTOM.x;
#ifdef STIK_WING_PRINT
	model_height = VERTEX.y;
#endif
}

void fragment() {
	vec3 paint = COLOR.rgb;
#ifdef STIK_WING_PRINT
	// Restrict the cropped print to the posed wing, clear of the gear and fuselage.
	// Use the source artwork on both faces; the inner panel blends into the red covering.
	float chord = (UV.y - wing_bounds.x) / wing_bounds.y;
	float station = abs(UV.x - 0.5);
	if (model_height >= wing_bounds.z && model_height <= wing_bounds.w &&
			station > 0.045 && chord >= -0.01 && chord <= 1.01) {
		paint = mix(paint, texture(wing_print, vec2(UV.x, chord)).rgb, smoothstep(0.045, 0.072, station));
	}
#endif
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
