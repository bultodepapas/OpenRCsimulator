// Arrecife. A continuous woodblock print across the deck and both bows.
shader_type spatial;
#include "manta.gdshaderinc"

uniform sampler2D illustration : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 ink : source_color = vec3(0.018, 0.075, 0.17);
uniform vec3 paper : source_color = vec3(1.0, 0.965, 0.85);
uniform vec3 lacquer : source_color = vec3(1.0, 0.19, 0.04);

void fragment() {
	float bow = -mm.z;
	vec2 uv = vec2(bow + 300.0, mm.x + 200.0) / vec2(800.0, 400.0);
	vec3 paint = texture(illustration, uv).rgb;
	// Carry the red solar disc onto the fins. Keep the side lettering on ink.
	float aa = max(0.06, length(fwidth(mm)) * 0.5);
	float disk = length(vec2(bow + 215.0, mm.y - 79.0));
	float sheer = mm.y - 15.0 - 3.0*sin(bow * 0.021);
	paint = mix(paint, ink, coverage(sheer, aa));
	if (tail_panel(mm)) {
		paint = mix(paper, lacquer, coverage(disk - 37.0, aa));
		if (wing(mm)) {
			// Repeat the overlapping scallops of the print in gold on red.
			float row = floor((bow + 264.0) / 12.0);
			vec2 tile = vec2(mm.x + row * 12.0, bow);
			vec2 p = mod(tile, vec2(24.0, 12.0)) - vec2(12.0, 0.0);
			float ring = abs(mod(length(p) + 2.0, 4.0) - 2.0);
			float line = coverage(ring - 0.6, aa) * coverage(length(p) - 12.0, aa);
			paint = mix(lacquer * 0.74, vec3(1.0, 0.56, 0.12), line);
		}
	}
	if (wordmark(mm) || fin_number(mm)) {
		paint = paper;
	}
	ALBEDO = paint;
	ROUGHNESS = 0.36;
	CLEARCOAT = fine_detail ? 0.32 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.24;
}
