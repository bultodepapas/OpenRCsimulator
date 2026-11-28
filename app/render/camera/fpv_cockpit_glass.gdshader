shader_type spatial;
render_mode cull_disabled, shadows_disabled;

// Other cameras can see all twenty layers. Only the cockpit camera carries this bit combination.
uniform uint selection_mask;
uniform uint cockpit_layer;
uniform float strength : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	if ((CAMERA_VISIBLE_LAYERS & selection_mask) != cockpit_layer) {
		discard;
	}
	float grazing = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 3.0);
	ALBEDO = vec3(0.61, 0.76, 0.82);
	ROUGHNESS = 0.16;
	SPECULAR = 0.7;
	METALLIC = 0.12;
	ALPHA = strength * (0.045 + 0.12 * grazing);
}
