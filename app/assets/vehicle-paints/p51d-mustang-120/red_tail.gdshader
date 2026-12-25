shader_type spatial;
// P-51D "Red Tail" in the manner of the 332nd Fighter Group, Fifteenth Air Force, Italy 1944-45: bare metal, red tail surfaces and
// spinner, chequered nose of the 99th Fighter Squadron with its white trim tabs, yellow wing bands. Number and serial are made up.
#include "res://aircraft/p51d_skin.gdshaderinc"

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	face = mat3(paint_to_model) * NORMAL;
}

uniform vec3 red : source_color = vec3(0.694, 0.100, 0.118);
uniform vec3 blue : source_color = vec3(0.112, 0.235, 0.485);

void scheme(vec3 p, vec3 n, inout Coat c) {
	c.wear = 0.75;
	if (part == GLARE) paint(c, olive, 0.74, 1.0);
	if (part == SPINNER) paint(c, red, 0.38, 1.0);
	if ((part == FUSELAGE || part == GLARE) && p.z < -0.35) {
		// Three rows of chequers behind the spinner, closed by a red line.
		vec2 k = vec2((p.z + 0.4985) / 0.0350, atan(p.x, p.y + 0.035) * 16.0 / TAU);
		vec2 e = abs(fract(k) - 0.5) - 0.5;
		float d = max(e.x * 0.0350, e.y * 0.0400);
		float odd = mod(floor(k.x) + floor(k.y), 2.0);
		float nose = p.z + 0.3935;
		paint(c, mix(chalk, blue, mix(0.5, odd, clamp(0.5 - d / max(0.7 * length(vec2(length(dFdx(p)), length(dFdy(p)))), 1e-6), 0.5, 1.0))), 0.45, inside(nose));
		paint(c, red, 0.45, band(nose, 0.0045));
	}
	if (tail_skin(p) || vertical_tail(p)) {
		paint(c, trim_tab(p) ? chalk : red, 0.42, 1.0);
		if (vertical_tail(p)) letters(c, MARK_SERIAL_TAIL, flank(p, vec2(1.610, 0.200)), 0.046, yellow);
	} else if (lifting()) {
		float span = abs(p.x);
		paint(c, yellow, 0.45, band(span - 1.243, 0.038));
		paint(c, red, 0.42, inside(1.318 - span));
		if (p.x * n.y < 0.0) insignia(c, plan(p, n, vec2(p.x < 0.0 ? -0.900 : 0.900, 0.232)), 0.127, 0.5);
		if (n.y > 0.0) stencil(c, MARK_NO_STEP, plan(p, n, vec2(p.x < 0.0 ? -0.300 : 0.300, 0.560)), 0.012, ink);
	}
	if (part == FUSELAGE || part == PLAIN) {
		insignia(c, flank(p, vec2(0.900, 0.004)), 0.095, 0.5);
		letters(c, MARK_N24, flank(p, vec2(0.565, 0.0)), 0.120, ink);
		if (p.x < 0.0) stencil(c, MARK_DATA, flank(p, vec2(0.128, 0.012)), 0.026, ink);
	}
}

#include "res://aircraft/p51d_skin_surface.gdshaderinc"
