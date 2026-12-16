shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

#include "res://render/shadow_core_depth.gdshaderinc"
#include "res://render/flag_deformation.gdshaderinc"
#include "res://render/windsock_deformation.gdshaderinc"

uniform bool flag = false;

void vertex() {
	vec3 point = flag ? cloth(UV) : windsock_deform_fabric_position(UV);
	float depth;
	POSITION = shadow_position(MODEL_MATRIX * vec4(point, 1.0), depth);
	light_depth = depth;
}

void fragment() {
	ALBEDO = shadow_digits(light_depth);
}
