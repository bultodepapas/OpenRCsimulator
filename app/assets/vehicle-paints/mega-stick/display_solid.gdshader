shader_type spatial;
render_mode cull_disabled;
#define SOLID_SHELL
#include "res://assets/vehicle-paints/mega-stick/layout.gdshaderinc"
#include "res://assets/vehicle-paints/mega-stick/display.gdshaderinc"

void fragment() {
#include "res://assets/vehicle-paints/mega-stick/lacquer.gdshaderinc"
}
