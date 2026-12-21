shader_type spatial;
render_mode cull_disabled, depth_draw_never;
#include "res://assets/vehicle-paints/mega-stick/circuit.gdshaderinc"

void fragment() {
	vec4 paint = scheme(FRONT_FACING);
	ALBEDO = paint.rgb;
	ROUGHNESS = 0.38 - film_polish(rest.z);
	SPECULAR = 0.32;
	ALPHA = paint.a;
}
