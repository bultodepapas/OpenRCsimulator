shader_type spatial;
// P-51D "Sunburst Racer": an original OpenRC pylon racer. White and gold rays above, dark blue with white chevrons below, so the
// attitude reads at a distance; blue scallops run back from the nose. It copies no real aircraft or brand.
#include "res://aircraft/p51d_skin.gdshaderinc"

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	face = mat3(paint_to_model) * NORMAL;
}

uniform vec3 white : source_color = vec3(0.906, 0.906, 0.891);
uniform vec3 gold : source_color = vec3(0.896, 0.610, 0.086);
uniform vec3 blue : source_color = vec3(0.070, 0.176, 0.403);

// Rays from the given point (span and z), one every step_angle.
void rays(inout Coat c, vec2 q, vec2 from, float step_angle) {
	vec2 r = q - from;
	float k = atan(r.y, r.x) / step_angle + 0.5;
	float d = (abs(fract(k) - 0.5) - 0.25) * step_angle * length(r);
	paint(c, gold, 0.30, inside(d));
	paint(c, blue, 0.30, band(d, 0.0022));
}

void chevrons(inout Coat c, float d, float size) {
	paint(c, white, 0.30, band(d, 0.040 * size));
	paint(c, gold, 0.30, band(d - 0.066 * size, 0.012 * size));
}

void scheme(vec3 p, vec3 n, inout Coat c) {
	float span = abs(p.x);
	c.gloss = 0.9;
	paint(c, white, 0.30, 1.0);
	if (part == SPINNER) {
		paint(c, gold, 0.25, 1.0);
		paint(c, blue, 0.30, inside(p.z + 0.600));
		paint(c, white, 0.30, band(p.z + 0.597, 0.003));
	} else if (part == GLARE) {
		c.gloss = 0.0;
		paint(c, blue * 0.45, 0.80, 1.0);
	} else if (vertical_tail(p)) {
		paint(c, blue, 0.30, 1.0);
		float d = p.y - 0.60 * (p.z - 1.600) - 0.300;
		paint(c, gold, 0.30, band(d, 0.026));
		paint(c, white, 0.30, band(d + 0.040, 0.005));
		if (trim_tab(p)) paint(c, gold, 0.30, 1.0);
		letters(c, MARK_N120, flank(p, vec2(1.622, 0.190)), 0.060, white);
	} else if (tail_skin(p)) {
		if (n.y > 0.0) {
			rays(c, vec2(span, p.z), vec2(0.0, 1.780), 0.150);
		} else {
			paint(c, blue, 0.30, 1.0);
			chevrons(c, p.z - 1.405 - 0.30 * span, 0.62);
		}
	} else if (wing_skin(p)) {
		float lead = p.z - le_z_tip * span / half_span;
		if (n.y > 0.0) {
			rays(c, vec2(span, p.z), vec2(0.0, 0.860), 0.150);
			paint(c, gold, 0.30, inside(lead - 0.034));
			paint(c, blue, 0.30, inside(lead - 0.028));
		} else {
			paint(c, blue, 0.30, 1.0);
			chevrons(c, p.z - 0.075 - 0.30 * span, 1.0);
			chevrons(c, p.z + 0.125 - 0.30 * span, 1.0);
		}
	} else {
		// Belly blue rises towards the tail; three scallops run back from the blue nose.
		float belly = p.y + 0.128 - 0.150 * smoothstep(0.60, 1.60, p.z);
		float run = p.z + 0.442;
		float d = min(belly, run);
		vec3 rows = vec3(0.070, -0.006, -0.088);
		vec3 reach = vec3(0.52, 1.02, 0.62);
		for (int i = 0; i < 3; i++) {
			float across = p.y - rows[i] - 0.010 * run;
			d = min(d, run < reach[i] ? abs(across) - 0.036 * sqrt(1.0 - max(run, 0.0) / reach[i]) : length(vec2(run - reach[i], across)));
		}
		if (part == PLAIN && p.y > 0.0) d = -1.0;
		paint(c, gold, 0.30, inside(d - 0.0065));
		paint(c, blue, 0.30, inside(d));
		if (p.y < -0.10) chevrons(c, p.z - 0.075 - 0.30 * span, 1.0);
		letters(c, MARK_N120, flank(p, vec2(0.920, 0.016)), 0.125, blue);
		letters(c, MARK_OPENRC, flank(p, vec2(1.215, 0.045)), 0.034, blue);
	}
}

#include "res://aircraft/p51d_skin_surface.gdshaderinc"
