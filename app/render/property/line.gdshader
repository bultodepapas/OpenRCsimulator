// SC-26: the conductors of the village power line (property_view.gd). A wire thinner than a pixel is drawn one pixel wide
// and as faint as the share of the pixel that it covers, so a distant line stays whole instead of breaking into dashes.
// Position and normal are enough, because a damaged cell is rebuilt from those (scenery/damage_batches.gd).
shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled, world_vertex_coords;

// Half the drawn width of a conductor (m), fence_parts.gd.
uniform float half_width = 0.008;

varying float cover;

void vertex() {
	float depth = max(-(VIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.01);
	float half_pixel = depth / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float drawn = max(half_width, 1.6 * half_pixel);
	VERTEX += NORMAL * (drawn - half_width);
	cover = half_width / drawn;
}

void fragment() {
	ALBEDO = vec3(0.10, 0.11, 0.11);
	METALLIC = 0.0;
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	ALPHA = min(1.0, 1.25 * cover);
}
