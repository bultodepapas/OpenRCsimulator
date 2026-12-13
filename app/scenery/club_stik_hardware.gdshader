// Opaque fittings share a surface. UV stores the original metallic and roughness values.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenery/vertex_color_linear.gdshaderinc"

void vertex() {
	COLOR.rgb = vertex_color_to_linear(COLOR.rgb);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = UV.x;
	ROUGHNESS = UV.y;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
