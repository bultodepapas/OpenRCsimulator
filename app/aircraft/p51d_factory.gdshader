shader_type spatial;
// P-51D as delivered, after the photographs of 44-13256 in the pilot's manual (AN 01-60JE-1): bare metal, wing sprayed silver,
// olive drab in front of the pilot, national insignia and serial. p51d_finish.gd sets the uniforms.
#define PLAYER_SHEET
#include "res://aircraft/p51d_skin.gdshaderinc"

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	face = mat3(paint_to_model) * NORMAL;
}

void scheme(vec3 p, vec3 n, inout Coat c) {
	c.wear = 0.55;
	if (part == SPINNER || part == GLARE) paint(c, olive, 0.72, 1.0);
	if (part == FUSELAGE || part == PLAIN) {
		insignia(c, flank(p, vec2(0.900, 0.004)), 0.095, 0.5);
		if (p.x < 0.0) stencil(c, MARK_DATA, flank(p, vec2(0.128, 0.012)), 0.026, ink);
		stencil(c, MARK_LIFT, flank(p, vec2(1.420, -0.048)), 0.0045, ink);
		stencil(c, MARK_HOIST, flank(p, vec2(0.060, -0.040)), 0.0045, ink);
	}
	if (vertical_tail(p)) letters(c, MARK_SERIAL_FACTORY, flank(p, vec2(1.625, 0.212)), 0.052, ink);
	if (part == WING || part == CONTROL) {
		// Upper left and lower right only, as ordered from 1943.
		if (p.x * n.y < 0.0) insignia(c, plan(p, n, vec2(p.x < 0.0 ? -0.900 : 0.900, 0.232)), 0.127, 0.5);
		if (n.y > 0.0) {
			stencil(c, MARK_NO_STEP, plan(p, n, vec2(p.x < 0.0 ? -0.300 : 0.300, 0.560)), 0.012, ink);
			stencil(c, MARK_FUEL, plan(p, n, vec2(p.x < 0.0 ? -0.290 : 0.290, 0.150)), 0.010, ink);
		}
	}
}

#include "res://aircraft/p51d_skin_surface.gdshaderinc"

// procedural_skin.gd rewrites the text of two lines below for a player's own sheet: c becomes the sheet's colour, and the sheet's
// ALPHA follows the first SPECULAR. Keep both lines as they are, and do not quote them in a comment.
void fragment() {
	vec3 base = NO_SHEET;
	vec3 c = base;
	Skin s = skin(rest, normalize(face), VERTEX, NORMAL, c);
	ALBEDO = s.albedo;
	NORMAL = s.normal;
	METALLIC = s.metal;
	ROUGHNESS = s.rough;
	SPECULAR = 0.5;
	SPECULAR = s.specular;
}
