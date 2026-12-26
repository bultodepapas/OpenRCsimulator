shader_type spatial;
render_mode depth_prepass_alpha;

// Transparent: the same drawing in tinted clear film. The frame behind it is real geometry.
#include "res://assets/vehicle-paints/big-gasser-123/sunburst.gdshaderinc"

void fragment() {
	float wood;
	vec3 q = plan_mm(rest);
	vec4 film = sunburst(q, rest.x < 0.0 ? -1.0 : 1.0, upper_side(), wood);
	ALBEDO = film.rgb;
	// Bonded to the sheeted foredeck the film loses its clarity.
	if (part >= 2) film.a = mix(film.a, 1.0, 0.45); // tail: both skins and the sheet between them read denser
	if (part == 0) film.a = mix(film.a, 0.93, smoothstep(478.0, 482.0, q.x)*step(0.0, q.z));
	// Forward+ and Mobile blend light, which lets white balsa wash out dyed film. Real film filters the wood twice.
	ALPHA = OUTPUT_IS_SRGB ? film.a : 1.0 - pow(1.0 - film.a, 1.5);
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
