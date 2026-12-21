shader_type spatial;
render_mode cull_disabled, depth_draw_never;
#include "res://assets/vehicle-paints/mega-stick/original.gdshaderinc"

void fragment() {
	float metal;
	vec4 film = finish(metal);
	ALBEDO = film.rgb;
	METALLIC = metal;
	ROUGHNESS = mix(0.356 - film_polish((cloth.x + 1.45) * 0.206), 0.074, metal);
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	ALPHA = mix(film.a, 1.0, 0.48 * rim * rim * rim);
}
