shader_type spatial;
// P-51D "Iwo Jima" in the manner of the 45th Fighter Squadron, 15th Fighter Group, 1945: bare metal with green diagonal bands edged
// in black on fuselage, wings and tail. Number and serial are made up.
#include "res://aircraft/p51d_skin.gdshaderinc"

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	face = mat3(paint_to_model) * NORMAL;
}

uniform vec3 green : source_color = vec3(0.112, 0.443, 0.248);

void stripe(inout Coat c, float d, float half_width, float edge) {
	paint(c, ink, 0.5, band(d, half_width + edge));
	paint(c, green, 0.45, band(d, half_width));
}

void scheme(vec3 p, vec3 n, inout Coat c) {
	c.wear = 0.75;
	if (part == GLARE) paint(c, olive, 0.74, 1.0);
	if (part == SPINNER) {
		paint(c, ink, 0.45, inside(p.z + 0.560));
		paint(c, green, 0.40, inside(p.z + 0.572));
	}
	if (part == FUSELAGE || part == PLAIN) stripe(c, p.z - 0.55 * p.y - 1.215, 0.050, 0.011);
	if (vertical_tail(p)) {
		float d = max(0.318 + 0.55 * (p.z - 1.590), 0.240) - p.y;
		paint(c, ink, 0.5, inside(d));
		paint(c, green, 0.45, inside(d + 0.011));
		letters(c, MARK_SERIAL_IWO, flank(p, vec2(1.625, 0.208)), 0.050, ink);
	} else if (tail_skin(p)) {
		stripe(c, abs(p.x) - 0.60 * (p.z - 1.480) - 0.330, 0.038, 0.009);
	} else if (lifting()) {
		stripe(c, abs(p.x) - 0.60 * (p.z - 0.230) - 1.262, 0.045, 0.011);
		if (p.x * n.y < 0.0) insignia(c, plan(p, n, vec2(p.x < 0.0 ? -0.900 : 0.900, 0.232)), 0.127, 0.5);
		if (n.y > 0.0) stencil(c, MARK_NO_STEP, plan(p, n, vec2(p.x < 0.0 ? -0.300 : 0.300, 0.560)), 0.012, ink);
	} else if (part == FUSELAGE || part == PLAIN) {
		insignia(c, flank(p, vec2(0.900, 0.004)), 0.095, 0.5);
		letters(c, MARK_N51, flank(p, vec2(0.575, 0.0)), 0.125, ink);
		if (p.x < 0.0) stencil(c, MARK_DATA, flank(p, vec2(0.128, 0.012)), 0.026, ink);
	}
}

#include "res://aircraft/p51d_skin_surface.gdshaderinc"
