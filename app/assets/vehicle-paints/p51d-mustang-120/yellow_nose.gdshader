shader_type spatial;
// P-51D "Yellow Nose": 44-13926, E2-S of the 375th Fighter Squadron, 361st Fighter Group, July 1944, after the U.S. Air Force
// photograph of it in flight. Olive drab sprayed over the bare metal by hand, with scallops at the wing root and round the serial.
#include "res://aircraft/p51d_skin.gdshaderinc"

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	face = mat3(paint_to_model) * NORMAL;
}

uniform vec3 camo : source_color = vec3(0.262, 0.278, 0.196);

void scheme(vec3 p, vec3 n, inout Coat c) {
	c.wear = 0.85;
	float hand = fine_detail ? 0.010 * (noise(p.zy * 24.0) - 0.5) : 0.0;
	if (part == SPINNER || ((part == FUSELAGE || part == GLARE) && p.z < -0.4423)) {
		paint(c, yellow, 0.42, 1.0);
	} else if (lifting()) {
		// The spray went a little way round the leading edge.
		paint(c, camo, 0.78, smoothstep(-0.45, -0.25, n.y + 6.0 * hand));
		if (part == WING) chip(c, p.xz, 0.55 * smoothstep(0.75, 0.25, abs(p.x)) * smoothstep(0.050, 0.0, p.z - le_z_tip * abs(p.x) / half_span) + 0.25 * smoothstep(0.24, 0.14, abs(p.x)));
		if (p.x * n.y < 0.0) insignia(c, plan(p, n, vec2(p.x < 0.0 ? -0.900 : 0.900, 0.232)), 0.127, 0.6);
	} else if (part == RUDDER || vertical_tail(p)) {
		// A bare panel stayed round the serial.
		float lobes = 0.020 * abs(sin(p.z * 31.0 + 0.4)) - 0.008;
		float bare = max(abs(p.y - 0.212) - 0.058 + lobes, 1.492 - p.z);
		paint(c, camo, 0.78, 1.0 - sprayed(bare + hand, 0.007));
		letters(c, MARK_SERIAL_E2S, flank(p, vec2(1.625, 0.208)), 0.050, ink);
	} else {
		// Invasion stripes stayed on the belly: white, with two black ones.
		float stripes = max(p.y + 0.036, abs(p.z - 0.900) - 0.250) + 0.4 * hand;
		if (part == FUSELAGE || p.z > 0.6) {
			paint(c, chalk * 0.92, 0.72, inside(stripes));
			paint(c, ink, 0.72, inside(max(stripes, abs(abs(p.z - 0.900) - 0.100) - 0.050 + 0.2 * hand)));
			chip(c, p.zy, 0.22);
		}
		float top = 0.054 + 0.010 * smoothstep(-0.44, 0.06, p.z) - 0.012 * smoothstep(0.10, 0.50, p.z) + 0.022 * smoothstep(1.10, 1.32, p.z);
		float spray = top - p.y;
		// Four puffs climb the flank above the wing root and one wraps round its leading edge.
		for (int i = 0; i < 4; i++) spray = min(spray, length((p.zy - vec2(0.070 + 0.125 * float(i), -0.112)) * vec2(1.0, 1.1)) - 0.066);
		spray = min(spray, length(p.zy - vec2(-0.050, -0.135)) - 0.062);
		if (wing_skin(p)) spray = n.y > -0.1 ? -1.0 : 1.0;
		if (tail_skin(p)) spray = -1.0;
		paint(c, camo, 0.78, part == GLARE ? 1.0 : sprayed(spray + hand, 0.006));
		insignia(c, flank(p, vec2(0.900, 0.004)), 0.095, 0.6);
		vec2 q = flank(p, vec2(0.900, 0.0));
		letters(c, MARK_E2, q + vec2(0.303, 0.0), 0.108, ink);
		letters(c, MARK_S, q - vec2(0.260, 0.004), 0.108, ink);
		if (p.x < 0.0) stencil(c, MARK_DATA, flank(p, vec2(0.128, 0.012)), 0.026, ink);
	}
}

#include "res://aircraft/p51d_skin_surface.gdshaderinc"
