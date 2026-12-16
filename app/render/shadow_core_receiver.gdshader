shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D depth_buffer : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D light_map : repeat_disable, filter_nearest;
uniform vec3 aircraft_origin;
uniform vec4 light_u;
uniform vec4 light_v;
uniform vec4 light_z;
uniform float opacity;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = textureLod(depth_buffer, SCREEN_UV, 0.0).r;
	if (depth <= 0.0) { discard; }
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ndc.z = depth * 2.0 - 1.0;
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 relative = mat3(INV_VIEW_MATRIX) * (view.xyz / view.w)
		+ (INV_VIEW_MATRIX[3].xyz - aircraft_origin);
	vec4 p = vec4(relative, 1.0);
	vec2 uv = vec2(dot(p, light_u), dot(p, light_v));
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) { discard; }
	vec4 texel = textureLod(light_map, uv, 0.0);
	float nearest = dot(round(texel.rgb * 15.0), vec3(256.0, 16.0, 1.0)) / 4095.0;
	// Bias in metres plus one depth code. Ground receivers can be beyond the caster volume.
	if (texel.a < 0.5 || dot(p, light_z) <= nearest + 0.003 * length(light_z.xyz) + 1.0 / 4095.0) { discard; }
	ALBEDO = vec3(0.0);
	ALPHA = opacity;
}
