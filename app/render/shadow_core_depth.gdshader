shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://render/shadow_core_depth.gdshaderinc"

uniform mat3 aircraft_basis = mat3(1.0);
uniform bool field_geometry = false;
uniform sampler2D leaf_texture : hint_default_white, filter_linear;
uniform float leaf_cutoff = 0.0;
uniform mat3 part_basis = mat3(1.0);
uniform vec3 part_origin = vec3(0.0);

void vertex() {
	vec4 p = field_geometry ? MODEL_MATRIX * vec4(VERTEX, 1.0)
		: vec4(aircraft_basis * (part_basis * VERTEX + part_origin), 1.0);
	float depth;
	POSITION = shadow_position(p, depth);
	light_depth = depth;
}

void fragment() {
	if (leaf_cutoff > 0.0 && textureLod(leaf_texture, UV, 0.0).a < leaf_cutoff) { discard; }
	ALBEDO = shadow_digits(light_depth);
}
