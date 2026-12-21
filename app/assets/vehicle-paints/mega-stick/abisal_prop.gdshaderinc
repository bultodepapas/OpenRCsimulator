// The blur observer uses a pivot-local XY annulus with coverage in COLOR.a.
// Keep the same radial gradient through the static, faded and swept phases.
uniform mat4 paint_to_pivot;
#ifdef ROTOR_FADE
uniform bool swept_disc = false;
uniform float rotor_opacity = 1.0;
#endif
varying vec2 blade;

void vertex() {
	blade = (paint_to_pivot * vec4(VERTEX, 1.0)).yz;
#ifdef ROTOR_FADE
	if (swept_disc) {
		blade = VERTEX.xy;
	}
#endif
}

void fragment() {
	float radius = length(blade);
	vec3 claw = mix(vec3(0.00402, 0.03071, 0.05448), vec3(0.38643, 0.60383, 0.65837),
			smoothstep(0.58, 0.897, radius / 0.3302));
	ALBEDO = mix(vec3(0.19, 0.083, 0.038), claw, smoothstep(0.055, 0.078, radius));
	METALLIC = 0.075;
	ROUGHNESS = 0.32;
#ifdef ROTOR_FADE
	ALPHA = rotor_opacity * (swept_disc ? COLOR.a : 1.0);
#endif
}
