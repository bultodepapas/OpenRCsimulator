shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D depth_buffer : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D light_map : repeat_disable, filter_nearest;
uniform vec3 aircraft_origin;
uniform vec4 light_u;
uniform vec4 light_v;
uniform vec4 light_z;
uniform float opacity = 0.0;
uniform sampler2D field_map : repeat_disable, filter_nearest;
uniform vec4 field_u;
uniform vec4 field_v;
uniform vec4 field_z;
uniform vec3 field_origin;
uniform float field_opacity = 0.0;

float compare_depth(sampler2D map, vec2 uv, float depth) {
	vec4 texel = textureLod(map, uv, 0.0);
	float nearest = dot(round(texel.rgb * 15.0), vec3(256.0, 16.0, 1.0)) / 4095.0;
	return texel.a >= 0.5 && depth > nearest ? 1.0 : 0.0;
}

float coverage(sampler2D map, vec4 p, vec4 u, vec4 v, vec4 z, float bias, bool filtered) {
	vec2 uv = vec2(dot(p, u), dot(p, v));
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) { return 0.0; }
	// Bias in metres plus one depth code. Receivers can be beyond the caster volume.
	float depth = dot(p, z) - bias * length(z.xyz) - 1.0 / 4095.0;
	if (!filtered) { return compare_depth(map, uv, depth); }
	// The larger field texels need bilinear filtering of the comparisons,
	// never of the packed digits themselves.
	vec2 size = vec2(textureSize(map, 0));
	vec2 f = fract(uv * size - 0.5);
	vec2 lo = uv - f / size;
	vec2 hi = lo + 1.0 / size;
	return mix(mix(compare_depth(map, lo, depth), compare_depth(map, vec2(hi.x, lo.y), depth), f.x),
		mix(compare_depth(map, vec2(lo.x, hi.y), depth), compare_depth(map, hi, depth), f.x), f.y);
}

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
	vec3 offset = mat3(INV_VIEW_MATRIX) * (view.xyz / view.w);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float shade = 0.0;
	if (opacity > 0.0) {
		shade = opacity * coverage(light_map, vec4(offset + (eye - aircraft_origin), 1.0),
			light_u, light_v, light_z, 0.003, false);
	}
	if (field_opacity > shade) {
		shade = max(shade, field_opacity * coverage(field_map, vec4(offset + (eye - field_origin), 1.0),
			field_u, field_v, field_z, 0.065, true));
	}
	if (shade == 0.0) { discard; }
	ALBEDO = vec3(0.0);
	ALPHA = shade;
}
