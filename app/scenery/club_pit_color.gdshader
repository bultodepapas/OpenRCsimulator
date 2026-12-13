// Decode linear GLTF swatches once per vertex for Compatibility.
shader_type spatial;
uniform float roughness;
uniform float metallic;

void vertex() {
	COLOR.rgb = mix(1.055 * pow(COLOR.rgb, vec3(1.0 / 2.4)) - 0.055, 12.92 * COLOR.rgb,
		lessThanEqual(COLOR.rgb, vec3(0.0031308)));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
