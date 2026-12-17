// XPL-09: heat-shrink covering film for the explorer's see-through mode. The film is clear-ish where it faces
// the eye and closes up toward grazing angles, as real film over a built-up frame does. No TIME.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform vec3 film_color : source_color = vec3(0.6, 0.05, 0.05);
uniform float face_opacity : hint_range(0.0, 1.0) = 0.32;
uniform float edge_opacity : hint_range(0.0, 1.0) = 0.92;
uniform float film_metallic : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 3.0);
	ALBEDO = film_color;
	METALLIC = film_metallic;
	ROUGHNESS = 0.14;
	SPECULAR = 0.6;
	CLEARCOAT = 0.5;
	CLEARCOAT_ROUGHNESS = 0.06;
	ALPHA = mix(face_opacity, edge_opacity, fresnel);
}
