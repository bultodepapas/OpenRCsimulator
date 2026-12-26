// DR-42: LED tubes, flood lenses and lit pylons. COLOR.rgb = light colour (linear); UV2 = on-screen level switched off
// and switched on. A pylon (UV2.x below zero marks fabric) glows from within: bright low down, dark along its sewn gores.
shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "res://render/race_venue/light.gdshaderinc"

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	bool fabric = UV2.x < 0.0;
	float level = mix(abs(UV2.x), UV2.y, lamps_on);
	vec3 colour = COLOR.rgb;
	vec3 reflected = vec3(0.0);
	float rim = abs(dot(normalize(NORMAL), normalize(VIEW)));
	if (fabric) {
		float gore = abs(fract(UV.x * 12.0) - 0.5) * 2.0;
		level *= mix(0.62, 1.0, smoothstep(0.02, 0.25, 1.0 - gore)) * mix(1.15, 0.6, UV.y) * mix(0.55, 1.0, rim);
		vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		reflected = gates_on(world, n, CAMERA_POSITION_WORLD, mix(colour, vec3(0.6), 0.4), 0.7, 0.0, 0.0);
	} else {
		colour = mix(colour, vec3(1.0), 0.55 * rim * rim); // the core of a tube burns toward white
	}
	ALBEDO = encode_for_engine(venue_light(colour * level + reflected));
}
