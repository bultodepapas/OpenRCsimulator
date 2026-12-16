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
uniform float range_m = 300.0;
uniform bool soft_field = true;
uniform float field_opacity = 0.0;
uniform sampler2D bench_map : repeat_disable, filter_nearest;
uniform vec4 bench_u;
uniform vec4 bench_v;
uniform vec4 bench_z;
uniform vec3 bench_origin;
uniform float bench_opacity = 0.0;

uniform float grass_radius = 10.0;
uniform sampler2D grass_map : repeat_disable, filter_nearest;
uniform mat4 grass_fit;
uniform vec3 grass_origin;
uniform float grass_opacity = 0.0;
uniform sampler2D flag_map : repeat_disable, filter_nearest;
uniform mat4 flag_fit;
uniform vec3 flag_origin;
uniform float flag_opacity = 0.0;
uniform sampler2D sock_map : repeat_disable, filter_nearest;
uniform mat4 sock_fit;
uniform vec3 sock_origin;
uniform float sock_opacity = 0.0;
uniform sampler2D traffic0_map : repeat_disable, filter_nearest;
uniform mat4 traffic0_fit;
uniform vec3 traffic0_origin;
uniform float traffic0_opacity = 0.0;
uniform sampler2D traffic1_map : repeat_disable, filter_nearest;
uniform mat4 traffic1_fit;
uniform vec3 traffic1_origin;
uniform float traffic1_opacity = 0.0;
uniform sampler2D traffic2_map : repeat_disable, filter_nearest;
uniform mat4 traffic2_fit;
uniform vec3 traffic2_origin;
uniform float traffic2_opacity = 0.0;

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
	// No stored depth code is negative. Points in front of the map need no taps.
	if (depth <= 0.0) { return 0.0; }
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
	float distance_m = length(offset);
	float fade = 1.0 - smoothstep(0.85 * range_m, range_m, distance_m);
	if (fade <= 0.0) { discard; }
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float shade = 0.0;
	if (opacity > 0.0) {
		shade = opacity * coverage(light_map, vec4(offset + (eye - aircraft_origin), 1.0),
			light_u, light_v, light_z, 0.003, soft_field);
	}
	if (field_opacity > shade) {
		shade = max(shade, field_opacity * coverage(field_map, vec4(offset + (eye - field_origin), 1.0),
			field_u, field_v, field_z, 0.065, soft_field));
	}
	if (bench_opacity > shade) {
		shade = max(shade, bench_opacity * coverage(bench_map, vec4(offset + (eye - bench_origin), 1.0),
			bench_u, bench_v, bench_z, 0.0015, soft_field));
	}
	if (grass_opacity > shade && distance_m < grass_radius) {
		float blend = 1.0 - smoothstep(0.75 * grass_radius, grass_radius, distance_m);
		shade = max(shade, grass_opacity * blend * coverage(grass_map, vec4(offset + (eye - grass_origin), 1.0),
			grass_fit[0], grass_fit[1], grass_fit[2], 0.004, soft_field));
	}
	if (flag_opacity > shade) {
		shade = max(shade, flag_opacity * coverage(flag_map, vec4(offset + (eye - flag_origin), 1.0),
			flag_fit[0], flag_fit[1], flag_fit[2], 0.012, soft_field));
	}
	if (sock_opacity > shade) {
		shade = max(shade, sock_opacity * coverage(sock_map, vec4(offset + (eye - sock_origin), 1.0),
			sock_fit[0], sock_fit[1], sock_fit[2], 0.012, soft_field));
	}
	if (traffic0_opacity > shade) {
		shade = max(shade, traffic0_opacity * coverage(traffic0_map, vec4(offset + (eye - traffic0_origin), 1.0),
			traffic0_fit[0], traffic0_fit[1], traffic0_fit[2], 0.006, soft_field));
	}
	if (traffic1_opacity > shade) {
		shade = max(shade, traffic1_opacity * coverage(traffic1_map, vec4(offset + (eye - traffic1_origin), 1.0),
			traffic1_fit[0], traffic1_fit[1], traffic1_fit[2], 0.006, soft_field));
	}
	if (traffic2_opacity > shade) {
		shade = max(shade, traffic2_opacity * coverage(traffic2_map, vec4(offset + (eye - traffic2_origin), 1.0),
			traffic2_fit[0], traffic2_fit[1], traffic2_fit[2], 0.006, soft_field));
	}
	if (shade == 0.0) { discard; }
	ALBEDO = vec3(0.0);
	ALPHA = shade * fade;
}
