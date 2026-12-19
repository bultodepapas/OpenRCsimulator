shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://render/world/engine_srgb.gdshaderinc"

global uniform float sim_clock;
uniform sampler2D flame_atlas : source_color, filter_linear;
uniform int flame_count = 5;
uniform float heat = 1.0;
uniform float exposure_value = 1.0;
uniform vec3 wind_mps = vec3(0.0);

varying flat float spark;
varying flat vec2 atlas_origin;
varying flat float phase;
varying flat vec3 radiance;

void vertex() {
	// The world clock wraps at 1024 seconds. Use whole cycles per wrap.
	float cycle = sim_clock / 1024.0;
	float id = float(INSTANCE_ID);
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	vec3 up = VIEW_MATRIX[1].xyz;
	vec3 wind = mat3(VIEW_MATRIX) * wind_mps;
	vec2 p = VERTEX.xy;
	float gain = 1.0 / max(exposure_value, 0.001);
	spark = INSTANCE_ID < flame_count ? 0.0 : 1.0;
	if (spark < 0.5) {
		// The second bank of 40 frames on the padded 8 x 10 sheet is reversed.
		float age = fract(cycle * (1249.0 - id * 81.0) + id * 0.217);
		float frame = min(floor(age * 40.0), 39.0);
		atlas_origin = vec2(mod(frame, 8.0), floor(frame / 8.0)) * vec2(145.0,187.0) + vec2(32.5);
		phase = TAU * fract(cycle * (875.0 + id * 49.0) + id * 0.31);
		float height = (id == 0.0 ? 0.92 : 0.72) * (0.55 + heat * 0.45) + 0.085 * sin(phase);
		float h = p.y + 0.5;
		// Keep the foot among the logs. Wind displaces the tip in world space.
		// Retain a small projected footprint when looking almost straight down.
		vec3 rise = up * height + wind * 0.039;
		vec2 side = length(up.xy) > 0.01 ? normalize(vec2(up.y, -up.x)) : vec2(1.0, 0.0);
		VERTEX = center + rise * h + vec3(side * p.x * 0.46, 0.0);
		VERTEX.xy += vec2(-side.y, side.x) * (p.y * 0.38 * up.z * up.z);
		radiance = vec3(min(1.05, 1.1 * gain));
	} else {
		float life = fract(cycle * (318.0 + 13.0 * id) + id * 0.618);
		float t = min(life * 2.55, 1.0);
		float angle = id * 2.4 + 2.8 * t;
		vec3 drift = vec3(cos(angle), 0.0, sin(angle)) * (0.08 + 0.13 * t);
		float lift = 0.36 + (1.0 - 0.4 * t) * t * (1.46 + 0.25 * sin(id));
		vec3 path = mat3(VIEW_MATRIX) * drift + up * lift + wind * (0.072 * t * t);
		vec3 streak = up * (0.041 - 0.028 * t) + wind * (0.0018 * t);
		float extent = length(streak.xy);
		vec2 axis = extent > 0.0001 ? streak.xy / extent : vec2(0.0, 1.0);
		vec2 shape = vec2(axis.y, -axis.x) * p.x * 0.011 + axis * p.y * (extent + 0.011);
		VERTEX = center + path + vec3(shape, 0.0);
		float fade = smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.58, 1.0, t));
		radiance = encode_for_engine(vec3(1.0, mix(0.53, 0.045, t), 0.012) * min(0.4 * gain, 0.7) * fade);
		if (t >= 1.0) {
			VERTEX = center;
		}
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (spark > 0.5) {
		ALBEDO = radiance;
		ALPHA = 1.0 - smoothstep(0.04, 1.0, dot(p,p));
	} else {
		float h = 1.0 - UV.y;
		float plume = textureLod(flame_atlas, (atlas_origin + UV * vec2(80.0, 122.0)) / vec2(textureSize(flame_atlas, 0)), 0.0).a;
		float x = p.x * 1.15 + h * 0.26 * sin(phase - h * 8.0);
		float density = 0.87 - abs(x) - h * 0.98 + (plume - 0.26) * 0.97;
		float edge = smoothstep(0.0, 0.2, density) * (1.0 - smoothstep(0.83, 1.0, h));
		edge *= 1.0 - smoothstep(0.84, 1.0, abs(p.x));
		vec3 tint = mix(vec3(0.88, 0.052, 0.003), vec3(1.0, 0.31, 0.018), smoothstep(0.0, 0.68, density));
		tint = mix(tint, vec3(1.0, 0.74, 0.22), smoothstep(0.64, 1.08, density));
		ALBEDO = encode_for_engine(tint * radiance);
		ALPHA = edge * heat * (0.14 + 0.38 * plume) * smoothstep(0.0, 0.14, h);
	}
}
