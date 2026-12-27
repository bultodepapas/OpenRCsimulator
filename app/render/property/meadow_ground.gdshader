// SC-26: the solid middle of the hay meadow (meadow_common.gdshaderinc).
shader_type spatial;
render_mode cull_back, specular_disabled;

#include "res://render/property/meadow_common.gdshaderinc"

void fragment() {
	float fray;
	ALBEDO = meadow_colour(max(fwidth(world_pos.x), fwidth(world_pos.z)), fray);
	ROUGHNESS = 1.0;
}
