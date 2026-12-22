shader_type spatial;
render_mode cull_disabled, depth_draw_never;
#include "res://assets/vehicle-paints/mega-stick/layout.gdshaderinc"
#include "res://assets/vehicle-paints/mega-stick/display.gdshaderinc"

void fragment() {
#include "res://assets/vehicle-paints/mega-stick/lacquer.gdshaderinc"
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	ALPHA = mix(paint.a, 1.0, 0.49 * rim * rim * rim);
}
