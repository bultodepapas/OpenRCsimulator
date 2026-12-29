// Pulso Boreal. Panoramic Arctic night across both sponsons.
shader_type spatial;
#include "manta.gdshaderinc"

uniform vec3 sky : source_color = vec3(0.033, 0.026, 0.131);
uniform vec3 violet : source_color = vec3(0.34, 0.08, 0.77);
uniform vec3 jade : source_color = vec3(0.02, 1.0, 0.66);
uniform vec3 ice : source_color = vec3(0.79, 0.99, 1.0);

float hash(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float ridge(float x) {
	float cell = floor(x);
	return mix(hash(vec2(cell, 7.0)), hash(vec2(cell + 1.0, 7.0)), fract(x));
}

void fragment() {
	float bow = -mm.z;
	float beam = abs(mm.x);
	float aa = max(0.08, 0.5 * length(fwidth(mm)));
	// Wrap from the deck over the gunwales and down to the waterline.
	float x = mm.x > 0.0 ? bow : 310.0 - bow;
	float h = 163.0 - beam + min(0.0, mm.y - 24.0) * 0.82;
	float arch = 55.0 + 17.0*sin(x * 0.031) + 9.0*sin(x * 0.059);
	float d = h - arch;
	float ray = sin(0.43*x - 0.12*h) * sin(0.69*x - 0.18*h);
	float folds = 0.82 + 0.18*sin(0.25*x - 0.06*h);
	if (fine_detail) {
		folds += 0.22*ray * (1.0 - smoothstep(0.6, 2.5, aa));
	}
	float curtain = exp(-abs(d) * (d < 0.0 ? 0.23 : 0.044)) * folds;
	float glow = exp(-abs(h - 22.0) * 0.036);
	vec3 paint = sky + violet * glow;
	paint += mix(jade, vec3(0.05, 0.25, 1.0), smoothstep(0.0, 44.0, d)) * curtain;
	paint += ice * 0.38 * exp(-abs(d) * 0.68);
	// A sparse starfield with isolated four-point diffraction spikes.
	vec2 grid = vec2(bow, mm.x) / 15.0;
	vec2 cell = floor(grid);
	float light = hash(cell);
	vec2 star = abs(fract(grid) - 0.2 - 0.6*vec2(hash(cell+5.0), hash(cell+8.0))) * 15.0;
	float radius = 0.35 + 0.65*light;
	if (fine_detail && light > 0.91) {
		star = vec2(min(star.x, star.y)*2.0, max(star.x, star.y)*0.22);
	}
	paint += ice * coverage(length(star) - radius, aa) * light * min(1.0, radius / aa);
	vec2 moon = vec2(bow - 129.0, mm.x - 111.0);
	float phase = max(length(moon) - 18.0, 16.8 - length(moon + vec2(7.0, 4.0)));
	paint = mix(paint, ice, coverage(phase, aa));
	// Unequal layers of angular peaks. Snow clings to the western slopes.
	float base = 6.0 + 21.0*ridge(x/51.0) + 5.0*ridge(x/10.0);
	float peak = base + 2.5*ridge(x/3.0);
	float summit = 44.0 - abs(x - 236.0)*0.82;
	float spur = 33.0 - abs(x - 270.0)*0.94;
	peak = max(peak, max(summit, spur) + 3.0 * ridge(x/5.0));
	float face = ridge((x + h*0.55)/14.0);
	float snow = coverage(peak - h - 1.0 - 11.0*face*face, aa);
	vec3 mountain = mix(vec3(0.035, 0.02, 0.25), vec3(0.07, 0.24, 0.76), face);
	mountain = mix(mountain, ice, snow * (0.46 + 0.54*face));
	paint = mix(paint, mountain, coverage(h - peak, aa));
	float shore = -3.0 + 12.0*ridge(x/35.0 + 21.0);
	if (fine_detail) {
		shore += (1.0 - abs(fract(x/5.0)*2.0 - 1.0)) * (2.0 + 8.0*ridge(x/5.0));
	}
	paint = mix(paint, sky, coverage(h - shore, aa));
	if (tail_panel(mm) && !wing(mm)) {
		paint = mix(sky, violet, smoothstep(84.0, 114.0, mm.y));
	}
	if (fin_number(mm) || wordmark(mm)) {
		paint = jade;
	}
	ALBEDO = paint;
	ROUGHNESS = 0.29;
	METALLIC = 0.19;
	CLEARCOAT = fine_detail ? 0.6 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.18;
}
