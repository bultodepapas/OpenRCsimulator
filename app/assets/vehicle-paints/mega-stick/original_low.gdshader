shader_type spatial;
render_mode cull_disabled;
#include "res://assets/vehicle-paints/mega-stick/original.gdshaderinc"

void fragment() {
	float metal;
	vec4 film = finish(metal);
	ALBEDO = film.rgb;
	METALLIC = metal;
	ROUGHNESS = mix(0.356, 0.074, metal);
}
