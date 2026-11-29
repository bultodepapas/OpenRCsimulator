shader_type spatial;
render_mode cull_disabled;

uniform uint selection_mask;
uniform uint cockpit_layer;
uniform bool back_faces_only = false;
uniform vec4 finish : source_color = vec4(1.0);

// The fittings palette is authored in sRGB, as on the exterior StandardMaterial3D.
void vertex() {
	if (!OUTPUT_IS_SRGB) {
		vec3 c = COLOR.rgb;
		COLOR.rgb = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
	}
}

void fragment() {
	if ((CAMERA_VISIBLE_LAYERS & selection_mask) != cockpit_layer || (back_faces_only && FRONT_FACING)) {
		discard;
	}
	ALBEDO = COLOR.rgb * finish.rgb;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
}
