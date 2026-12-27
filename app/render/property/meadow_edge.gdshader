// SC-26: the edge of the hay meadow, where the mower turns (meadow_common.gdshaderinc).
shader_type spatial;
render_mode cull_back, depth_draw_never, specular_disabled;

#include "res://render/property/meadow_common.gdshaderinc"

void fragment() {
	float pixel = max(fwidth(world_pos.x), fwidth(world_pos.z));
	float fray;
	vec3 grass = meadow_colour(pixel, fray);
	float inside = UV2.x + 0.12 * fray;
	// Full before the solid middle starts (meadow.gd SOLID_M), at any range.
	float standing = smoothstep(-0.05 - min(pixel, 1.0), 0.20 + min(pixel, 1.0), inside);
	// The tall grass shades the mown edge beside it.
	float shade = 0.30 * smoothstep(-0.55, 0.0, inside) * (1.0 - smoothstep(0.1, 1.2, pixel));
	ALBEDO = grass * standing;
	ALPHA = max(standing, shade);
	ROUGHNESS = 1.0;
}
