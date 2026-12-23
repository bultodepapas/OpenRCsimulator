shader_type spatial;
render_mode cull_disabled;
#include "res://render/world/steady_glow.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 motion = vec4(1.0, 0.0, 0.0, 0.0);
uniform mat4 paint_to_model;
uniform bool fine_detail = true;
varying vec3 hull;

void vertex() {
	hull = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
}

// Contours follow the wave. Derivatives soften the thin gold edging in flight.
float line(float d, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(d));
}

void fragment() {
	float x = hull.z;
	float y = hull.y + 0.29 * hull.x * hull.x;
	float a = x * 3.4;
	vec2 tide = vec2(sin(a), cos(a));
	float swell = dot(tide, motion.xy);
	float return_wave = cos(0.73 * a + TAU * motion.w);
	float spine = 0.135 * swell + 0.07 * sin(1.8 * a - motion.z);
	float gap = 0.16 + 0.11 * return_wave;
	float d = y - spine;
	float band = abs(d) - gap;
	float aa = max(fwidth(band), 0.0006);
	float crest = fract(0.65 * x - motion.w * 3.0 + 0.18 * swell);
	float pearl = abs(crest - 0.5);
	float energy = max(0.0, 1.0 - 2.0 * pearl);
	float hue = smoothstep(-0.19, 0.19, d + 0.09 * return_wave);
	vec3 ocean = vec3(0.009, 0.016, 0.088);
	vec3 violet = vec3(0.14, 0.012, 0.43);
	vec3 fire = mix(vec3(1.0, 0.025, 0.23), vec3(1.0, 0.42, 0.025), energy);
	vec3 ice = mix(vec3(0.006, 0.19, 0.85), vec3(0.008, 1.0, 0.68), energy);
	vec3 silk = mix(fire, ice, hue);
	vec3 gold = vec3(1.0, 0.61, 0.19);
	float glow = max(0.0, 1.0 - abs(band) * 4.2);
	vec3 ink = mix(ocean, violet, glow * glow);
	float ribbon = line(band, 0.033 + 0.022 * energy, aa);
	ink = mix(ink, silk, ribbon);
	ink = mix(ink, gold, line(band - 0.078, 0.004, aa));
	ink = mix(ink, vec3(0.79, 1.0, 0.96), line(band + 0.018, 0.005, aa));
	float bead = length(vec2(1.25 * pearl, d));
	float flare = line(bead, 0.038, aa) + 0.5 * line(bead - 0.06, 0.004, aa);
	ink += gold * (flare + 0.23 * line(d, 0.003, aa));
	if (fine_detail && aa < 0.021) {
		float thread = abs(fract(33.0 * band + 2.0 * crest) - 0.5);
		float fade = 1.0 - smoothstep(0.005, 0.021, aa);
		ink += silk * line(thread, 0.034, aa * 33.0) * glow * fade * 0.55;
		vec2 dots = vec2(fract(x * 6.0 - 5.0 * motion.w) - 0.5, (band - 0.116) * 6.0);
		ink += gold * line(length(dots), 0.052, aa * 6.0) * fade;
		// Sparse glints in the negative space between the two currents.
		vec2 grid = vec2(x * 5.0, y * 5.0 + 0.24 * swell);
		vec2 cell = floor(grid);
		float seed = fract(dot(cell, vec2(0.382, 0.718)));
		vec2 star = abs(fract(grid) - 0.5);
		float rays = min(star.x, star.y) * 4.0 + max(star.x, star.y);
		ink += vec3(0.46, 0.94, 1.0) * line(rays, 0.12, aa * 7.0) * fade * step(0.6, seed) * (1.0 - glow);
	}
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	ink += vec3(0.026, 0.24, 0.41) * rim * rim * rim;
	ALBEDO = ink * tint.rgb;
	EMISSION = steady_glow(ink * tint.rgb * (0.23 + 0.27 * energy + flare));
	METALLIC = 0.22;
	ROUGHNESS = 0.29;
}
