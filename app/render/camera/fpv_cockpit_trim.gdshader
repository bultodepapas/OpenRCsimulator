shader_type spatial;
render_mode cull_disabled;

uniform uint selection_mask;
uniform uint cockpit_layer;
uniform bool back_faces_only = false;
uniform vec4 finish : source_color = vec4(1.0);

void fragment() {
	if ((CAMERA_VISIBLE_LAYERS & selection_mask) != cockpit_layer || (back_faces_only && FRONT_FACING)) {
		discard;
	}
	ALBEDO = COLOR.rgb * finish.rgb;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
}
