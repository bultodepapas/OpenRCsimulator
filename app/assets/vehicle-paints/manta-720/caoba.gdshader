// Caoba Náutica. Bookmatched veneer under varnish, with maple deck seams.
// Rest coordinates in mm keep the boards attached to the hull during roll.
shader_type spatial;
render_mode specular_schlick_ggx;

#include "manta.gdshaderinc"

uniform vec3 heart : source_color = vec3(0.30, 0.069, 0.031);
uniform vec3 honey : source_color = vec3(0.86, 0.415, 0.165);
uniform vec3 maple : source_color = vec3(1.0, 0.87, 0.61);
uniform vec3 midnight : source_color = vec3(0.035, 0.102, 0.15);

uniform vec3 brass : source_color = vec3(0.99, 0.72, 0.29);

float random_board(float n) {
	// The same cut should have the same shade on every renderer.
	float q = fract(n * 0.1031 + 0.372);
	q *= q + 33.33;
	return fract(q * (q + q));
}

float ribbon(float phase, float footprint) {
	return sin(phase) * (1.0 - smoothstep(1.1, 3.5, footprint));
}

void fragment() {
	float beam = abs(mm.x);
	float bow = -mm.z;
	// Taper the sheer planks towards the nose. Turn the grain up the sides.
	float station = beam + 0.000092 * pow(max(bow - 60.0, 0.0), 2.0);
	// The upright fin panels are cut separately, across their height.
	float fin = smoothstep(54.0, 60.0, mm.y) * step(96.0, beam);
	station = mix(station, mm.y + 0.13*bow, fin);
	float side = smoothstep(150.0, 174.0, beam);
	station += side * (23.0 - mm.y) * 0.64;
	float width = 15.5;
	float board = floor(station / width);
	float x = mod(station, width);
	float aa = max(0.05, 0.55 * fwidth(station));
	float joint = min(x, width - x);
	float seam = (1.0 - smoothstep(0.48-aa, 0.48+aa, joint))
			* (1.0 - smoothstep(1.1, 4.6, aa));
	float seed = random_board(board);
	float u = bow * (0.020 + seed*0.011) + seed * 18.0;
	// Offset each cut through the growth rings, with a long cathedral figure.
	float across = x + 2.6*sin(u * 0.43) + 0.63*sin(u * 1.9 + x * 0.27);
	float t = length(vec2(across - 6.0, 2.4 + 1.9*sin(u * 0.73))) * 2.9;
	float grain = ribbon(t, fwidth(t));
	float tone = 0.31 + 0.26*seed + 0.13*grain + 0.08*sin(u + 0.4*across);
	if (fine_detail) {
		float ray = 12.8*across + 2.5*sin(u * 1.8) + 1.3*sin(3.1*across);
		tone += 0.125*ribbon(ray, fwidth(ray)) + 0.055*ribbon(2.3*t, 2.3*fwidth(t));
	}
	vec3 wood = mix(heart, honey, clamp(tone, 0.0, 1.0));
	// The broad centre king plank has a pair of fine inlaid lines.
	float king = 1.0 - smoothstep(7.2-aa, 7.2+aa, beam);
	wood *= 1.0 - 0.48*king;
	float inlay = 1.0 - smoothstep(0.77-aa, 0.77+aa, abs(beam - 7.2));
	float caulk = max(inlay, seam * smoothstep(8.0, 10.0, beam)) * (1.0 - fin);
	vec3 paint = mix(wood, maple, caulk * 0.86);
	float edge = max(0.06, 0.5 * length(fwidth(mm)));
	float gold = 0.0;
	// Ivory topsides, gold rub rail and deep blue antifouling below the chine.
	float sheer = mm.y - 18.0 - 0.018 * bow;
	if (sheer < 2.0 && beam > 75.0) {
		paint = mix(paint, maple, coverage(sheer, edge));
		paint = mix(paint, midnight, coverage(sheer + 41.0, edge));
		gold = coverage(abs(sheer) - 1.5, edge);
	}
	if (tail_panel(mm)) {
		paint = midnight;
		gold = coverage(abs(mm.y - 54.0) - 1.4, edge);
		if (wing(mm)) {
			// Fan of stepped brass lines at the ends of the horizontal foil.
			float fan = beam - 73.0 - abs(bow + 239.0) * 0.61;
			gold = coverage(abs(mod(fan, 6.0) - 3.0) - 1.1, edge) * step(0.0, fan);
		}
	} else if (mm.y > 20.0) {
		// Single port-side porcelain oval surrounding the cast numerals.
		float oval = length(vec2((bow - 217.0) * 0.61, mm.x + 138.8));
		paint = mix(paint, midnight, coverage(oval - 27.0, edge));
		paint = mix(paint, maple, coverage(oval - 23.0, edge));
		gold = coverage(abs(oval - 25.0) - 0.86, edge);
		if (part == 5 && oval < 32.0) {
			paint = midnight;
			gold = 0.0;
		}
		// Starboard compass. Fold the angle into alternate long and short
		// points and split each point along its own axis for two-tone inlay.
		vec2 p = vec2(bow - 109.0, mm.x - 136.0);
		float r = length(p);
		if (r < 35.0) {
			float angle = atan(p.y, p.x + 0.0001);
			float arc = mod(angle + PI/8.0, PI/4.0) - PI/8.0;
			float spoke = r * (abs(sin(arc)) * 4.0 + cos(arc));
			float tip = abs(arc) < PI/16.0 ? 30.0 : 21.0;
			float facet = mod(arc + PI/16.0, PI/8.0) - PI/16.0;
			float ray = r * (abs(sin(facet)) * 7.0 + cos(facet));
			paint = mix(paint, midnight, coverage(r - 32.0, edge));
			float rim = min(abs(r - 31.0), abs(r - 24.0));
			gold = coverage(rim - 0.78, edge);
			if (fine_detail) {
				float ticks = coverage(abs(sin(angle * 36.0)) * 0.76 - 0.27, edge);
				gold = max(gold, ticks * coverage(abs(r - 27.0) - 1.7, edge));
			}
			float star = max(coverage(ray - tip, edge * 4.0), coverage(spoke - 23.0, edge * 2.0));
			paint = mix(paint, facet > 0.0 ? maple : wood * 0.34, star);
			gold = mix(gold, facet > 0.0 ? 0.0 : 0.9, star);
			gold = max(gold, coverage(abs(r - 3.0) - 1.0, edge));
		}
	}
	if (wordmark(mm) || fin_number(mm)) {
		paint = wing(mm) || fin_number(mm) ? maple : midnight;
		gold = fin_number(mm) ? 0.6 : 0.0;
	}
	ALBEDO = mix(paint, brass, gold);
	METALLIC = 0.68 * gold;
	ROUGHNESS = 0.255 + (fine_detail ? 0.034*grain : 0.0) + 0.07*caulk;
	CLEARCOAT = fine_detail ? 0.74 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.16;
}
