shader_type spatial;
render_mode cull_disabled;
#include "res://assets/vehicle-paints/mega-stick/circuit.gdshaderinc"

void fragment() {
	vec4 paint = scheme(FRONT_FACING);
	ALBEDO = paint.rgb;
	ROUGHNESS = 0.38;
	SPECULAR = 0.32;
}
