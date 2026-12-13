shader_type spatial;
render_mode cull_back;

uniform float visibility_gain = 1.0;

void fragment() {
	// Fade the distant ends of the route by coverage. Opaque fragments write
	// depth so near skins, intake lips and fins occlude the far side correctly.
	if (visibility_gain < 1.0) {
		float threshold = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (threshold >= visibility_gain) {
			discard;
		}
	}
	ALBEDO = COLOR.rgb;
	// The detailed skin stores glazing in U. The Low mesh defaults to zero.
	ROUGHNESS = mix(0.66, 0.17, UV.x);
	METALLIC = 0.18;
}
