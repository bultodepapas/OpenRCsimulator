shader_type spatial;
render_mode cull_disabled;

// Base, and the opaque cowl and wheel pants of Transparent.
#include "res://assets/vehicle-paints/big-gasser-123/sunburst.gdshaderinc"

void fragment() {
	vec3 q = plan_mm(rest);
	float wood;
	vec3 paint = sunburst(q, rest.x < 0.0 ? -1.0 : 1.0, upper_side(), wood).rgb;
	if (fine_detail) {
		paint *= 0.965 + 0.05*wood;
		if (part == 0) paint *= 1.0 - 0.55*line(q.z-13.2, 0.3)*step(479.0, q.x)*step(q.x, 785.5);
	}
	bool outer = outer_face(FRONT_FACING, NORMAL);
	if (part == 2 || part == 3) { NORMAL = plate(NORMAL, VERTEX); }
	ALBEDO = outer ? paint : inside();
	ROUGHNESS = outer ? (part < 4 ? 0.19 : 0.09) : 0.8; // film over balsa, or lacquer on a mould
	METALLIC = 0.0;
	SPECULAR = 0.5;
	// One polyester gloss layer over the pigment, or lacquer on the moulded parts.
	CLEARCOAT = outer ? 0.5 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.06;
}
