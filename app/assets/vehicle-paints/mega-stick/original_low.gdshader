shader_type spatial;
render_mode cull_disabled;
#include "res://assets/vehicle-paints/mega-stick/original.gdshaderinc"

void fragment() {
	float metal;
	vec4 film = finish(metal);
	ALBEDO = film.rgb;
	METALLIC = metal;
	ROUGHNESS = mix(0.356 - film_polish((cloth.x + 1.45) * 0.206), 0.074, metal);
}
