// V72 and V73 scene-linear pigments shared by the film, hardware and propeller sweep.
const vec3 PALACIO_IVORY = vec3(1.0, 0.87962, 0.81485);
const vec3 PALACIO_PINK = vec3(0.84687, 0.34670, 0.50289);
const vec3 PALACIO_RIBBON = vec3(0.59720, 0.11444, 0.30499);
const vec3 PALACIO_CHAMPAGNE = vec3(0.70838, 0.47932, 0.29177);
const vec3 VUELO_PEARL = vec3(1.0, 0.92158, 0.90466);
const vec3 VUELO_BLUSH = vec3(0.89627, 0.47932, 0.6105);
const vec3 VUELO_RIBBON = vec3(0.5972, 0.0331, 0.16513);
const vec3 VUELO_ACCENT = vec3(0.80695, 0.1912, 0.35153);

float satin_band(float x, float center, float inner, float outer, float aa) {
	float width = max(outer - inner, aa);
	return (1.0 - smoothstep(inner, inner + width, abs(x - center)))
		* (1.0 - smoothstep(outer, outer * 3.0, aa));
}
