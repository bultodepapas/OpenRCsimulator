// Reconstruct a short smoke history on the GPU. Each puff stays at its emission
// point as the toy moves. Once it hits, only the existing puffs finish fading.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
#include "res://render/world/engine_srgb.gdshaderinc"

global uniform float sim_clock;
global uniform float world_exposure;
uniform vec3 wind;
uniform vec3 boost;
uniform float drag;
uniform float burn_s;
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

// Integrals of exp(-drag * t). The fuse burns for at most 1.1 s (x <= 0.11).
// Evaluate the series directly to avoid cancellation in float32 near ignition.
vec2 response(float t) {
	float x = t * drag;
	float q = t * t * (0.5 - x * (1.0 / 6.0 - x * (1.0 / 24.0 - x * (1.0 / 120.0 - x / 720.0))));
	return vec2(t - drag * q, q);
}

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
	float t = max(0.0, birth);
	vec2 fq = response(t);
	vec2 motor = fq - response(max(0.0, t - burn_s));
	vec3 gravity = vec3(0.0, -9.81, 0.0);
	vec3 point = wind * t + (velocity - wind) * fq.x + gravity * fq.y + boost * motor.y;
	vec3 axis = wind + (velocity - wind) * (1.0 - drag * fq.x) + gravity * fq.x + boost * motor.x;
	float speed = length(axis);
	axis /= max(speed, 0.001);
	point -= axis * toy_scale * (rocket ? 0.15 : 0.115);
	float size;
	float turn = birth * 123.0 + phase;
	vec2 quad = VERTEX.xy;
	if (kind == 0) {
		float keep = (1.0 - life) * (1.0 - life);
		// Leave the nozzle clear in the close follow view, also on the
		// first frame of an emission interval.
		point -= axis * (speed * interval + toy_scale * (rocket ? 0.125 : 0.055));
		point += (vec3(sin(turn), 1.6, cos(turn * 0.73)) * 0.22 + clamp(wind * 0.35, vec3(-5.0), vec3(5.0))) * (age - birth);
		// Fill the gap along the projected path instead of inflating the entire
		// billboard. End-on views keep a small cross section even at high speed.
		vec2 along = (MODELVIEW_MATRIX * vec4(axis, 0.0)).xy;
		float projection = length(along);
		vec2 tangent = projection > 0.001 ? along / projection : vec2(1.0, 0.0);
		size = sqrt(toy_scale) * (rocket ? 0.56 : 0.41) * (0.22 + 0.86 * sqrt(life));
		size *= 1.0 + 0.1 * sin(56.0 * birth + phase);
		float spacing = projection * speed * interval;
		float stretch = max(1.0, 2.1 * spacing / max(size, 0.01));
		quad = tangent * quad.x * stretch + vec2(-tangent.y, tangent.x) * quad.y;
		if (birth < 0.0 || life >= 1.0) { size = 0.0; }
		tint = vec4(encode_for_engine(vec3(0.88, 0.91, 0.98) * heat), keep * clamp(speed * interval * 1.8, 0.045, 0.43) * (rocket ? 1.0 : 0.78));
	} else {
		float fraction = (id - float(puff_count)) / 11.0;
		float pulse = 1.0 + 0.12 * sin(age * 53.0 + phase);
		point -= axis * toy_scale * fraction * pulse * (rocket ? 0.32 : 0.115);
		size = toy_scale * (rocket ? 0.077 : 0.053) * (1.0 - 0.84 * fraction) * pulse;
		vec2 along = (MODELVIEW_MATRIX * vec4(axis, 0.0)).xy;
		quad += along * dot(along, quad) * (1.0 + fraction * 2.8);
		size *= 1.0 - smoothstep(stop_s - 0.065, stop_s, age);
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
