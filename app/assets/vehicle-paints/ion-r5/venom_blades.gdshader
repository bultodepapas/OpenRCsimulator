shader_type spatial;
render_mode depth_prepass_alpha, cull_disabled, specular_schlick_ggx;
#include "res://render/world/steady_glow.gdshaderinc"

uniform int part;
uniform float rotor_opacity = 1.0;
uniform bool swept_disc = false;
uniform bool fine_detail = true;
varying vec3 mm;

void vertex() {
	mm = VERTEX * 1000.0;
}

void fragment() {
	// Imported blades lie in XZ. The blur observer builds its annulus in XY.
	float radius = length(swept_disc ? mm.xy : mm.xz);
	float grazing = 1.0 - clamp(dot(VIEW, normalize(NORMAL)), 0.0, 1.0);
	float shift = smoothstep(14.0, 61.0, radius + 11.0 * grazing);
	vec3 root = part == 1 ? vec3(0.32, 0.008, 0.93) : vec3(0.98, 0.006, 0.38);
	vec3 tip = part == 1 ? vec3(0.002, 0.93, 1.0) : vec3(1.0, 0.32, 0.005);
	vec3 film = mix(root, tip, shift);
	float aa = max(0.5 * fwidth(radius), 0.03);
	float stripe = 1.0 - smoothstep(0.91 - aa, 0.91 + aa, abs(radius - 56.0));
	if (fine_detail) {
		stripe = max(stripe, 1.0 - smoothstep(0.31 - aa, 0.31 + aa, abs(radius - 53.4)));
	}
	film = mix(film, vec3(1.0, 0.89, 0.52), stripe);
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(film) * 0.88 : film;
	EMISSION = daylight_lift(film * 0.09);
	ROUGHNESS = swept_disc ? 0.36 : 0.15;
	METALLIC = 0.48;
	CLEARCOAT = 0.72;
	CLEARCOAT_ROUGHNESS = 0.09;
	ALPHA = rotor_opacity * (swept_disc ? COLOR.a : 1.0);
}
