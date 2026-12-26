// 28x10 carbon propeller: lacquered blades, off-white tips and a red band, as on real giant-scale propellers.
// Radial bands, so the stopped blade, the fading blade and the swept disc agree at any angle.
uniform mat4 paint_to_pivot;
uniform vec4 blade : source_color = vec4(0.155, 0.160, 0.170, 1.0);
uniform vec4 tip : source_color = vec4(0.900, 0.890, 0.850, 1.0);
uniform vec4 band : source_color = vec4(0.700, 0.080, 0.080, 1.0);
#ifdef ROTOR_FADE
uniform bool swept_disc = false; // the blur observer's annulus, in metres around the shaft
uniform float rotor_opacity = 1.0;
#endif
varying vec2 at; // share of the tip radius

void vertex() {
	at = (paint_to_pivot * vec4(VERTEX, 1.0)).xy / 0.29343; // the donor's mount scales the blade by 1.21189
#ifdef ROTOR_FADE
	if (swept_disc) { at = VERTEX.xy / 0.3556; }
#endif
}

void fragment() {
	float r = length(at);
	float aa = max(fwidth(r), 0.002);
	vec3 paint = mix(blade.rgb, tip.rgb, smoothstep(0.90 - aa, 0.90 + aa, r));
	ALBEDO = mix(paint, band.rgb, 1.0 - smoothstep(0.013, 0.013 + aa, abs(r - 0.865)));
	SPECULAR = 0.5;
	ROUGHNESS = 0.17; // carries the gloss: Compatibility gives CLEARCOAT no sky reflection
#ifdef ROTOR_FADE
	ALPHA = rotor_opacity * (swept_disc ? COLOR.a : 1.0);
#else
	CLEARCOAT = 0.6;
	CLEARCOAT_ROUGHNESS = 0.05;
#endif
}
