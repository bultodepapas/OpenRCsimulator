// Reconstruct a short smoke history on the GPU. Each puff stays at its emission
// point as the toy moves. Once it hits, only the existing puffs finish fading.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
#include "res://render/world/engine_srgb.gdshaderinc"

global uniform float sim_clock;
global uniform float world_exposure;
global uniform vec3 wind_vec;
uniform sampler2D smoke : source_color, filter_linear, repeat_disable;
uniform sampler2D flame : source_color, filter_linear, repeat_disable;
uniform float launch_clock;
uniform float stop_s;
uniform float smoke_life;
uniform float toy_scale = 1.0;
uniform int puff_count;
uniform int slot;
uniform vec3 velocity;
uniform bool rocket;
varying flat int kind;
varying vec4 tint;

void vertex() {
	float age = mod(sim_clock - launch_clock, 1024.0);
	float until = min(age, stop_s);
	float heat = 0.6 / max(world_exposure, 0.6);
	float id = float(INSTANCE_ID);
	// The last twelve quads make a tapering amber flame with a hot centre.
	kind = INSTANCE_ID < puff_count ? 0 : 1;
	float interval = smoke_life / float(puff_count);
	float dt = (float(puff_count - 1) - id) * interval;
	// Stagger smoke emission between stations, keeping past puffs anchored.
	float phase = float(slot) * 2.399963;
	float offset = fract(float(slot) * 0.618034);
	float birth = kind == 0 ? (floor(until / interval - offset) + offset) * interval - dt : until;
	float life = clamp((age - birth) / smoke_life, 0.0, 1.0);
	vec3 point = velocity * birth - vec3(0.0, 4.905 * birth * birth, 0.0);
	vec3 axis = velocity - vec3(0.0, 9.81 * birth, 0.0);
	float speed = length(axis);
	axis /= max(speed, 0.001);
	point -= axis * toy_scale * (rocket ? 0.15 : 0.115);
	float size;
	float turn = birth * 123.0 + phase;
	vec2 quad = VERTEX.xy;
	if (kind == 0) {
		float keep = (1.0 - life) * (1.0 - life);
		point += (vec3(sin(turn), 1.6, cos(turn * 0.73)) * 0.22 + clamp(wind_vec * 0.35, vec3(-5.0), vec3(5.0))) * (age - birth);
		quad = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * quad;
		size = sqrt(toy_scale) * (rocket ? 0.88 : 0.59) * (0.26 + 0.98 * sqrt(life));
		size *= 1.0 + 0.12 * sin(56.0 * birth + phase);
		if (birth < 0.0 || life >= 1.0) { size = 0.0; }
		tint = vec4(encode_for_engine(vec3(0.88, 0.91, 0.98) * heat), keep * clamp(speed * interval * 2.0, 0.065, 0.5) * (rocket ? 1.0 : 0.78));
	} else {
		float fraction = (id - float(puff_count)) / 11.0;
		float pulse = 1.0 + 0.12 * sin(age * 53.0 + phase);
		point -= axis * toy_scale * fraction * pulse * (rocket ? 0.54 : 0.14);
		size = toy_scale * (rocket ? 0.15 : 0.075) * (1.0 - 0.84 * fraction) * pulse;
		vec2 along = (MODELVIEW_MATRIX * vec4(axis, 0.0)).xy;
		quad += along * dot(along, quad) * (1.0 + fraction * 2.8);
		if (age >= stop_s) { size = 0.0; }
		tint = vec4(encode_for_engine(mix(vec3(3.5, 2.6, 1.2), vec3(2.3, 0.19, 0.01), fraction) * heat),
			0.95 - 0.63 * fraction);
	}
	VERTEX = (MODELVIEW_MATRIX * vec4(point, 1.0)).xyz + vec3(quad * size, 0.0);
}

void fragment() {
	if (kind == 0) {
		float cloud = texture(smoke, UV).a;
		ALBEDO = tint.rgb * (0.63 + 0.37 * cloud);
		ALPHA = tint.a * cloud;
	} else {
		vec4 gas = texture(flame, UV);
		ALBEDO = tint.rgb * mix(vec3(1.0), gas.rgb, 0.46);
		ALPHA = tint.a * gas.a;
	}
}
