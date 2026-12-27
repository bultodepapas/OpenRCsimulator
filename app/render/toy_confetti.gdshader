// A single instanced batch of tumbling foil, ribbons and stars. World-space paper
// stays in place as the camera orbits. The accepted flight clock also holds it on pause.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://render/world/engine_srgb.gdshaderinc"

global uniform float sim_clock;
global uniform float world_exposure;
global uniform vec3 wind_vec;
uniform float impact_clock;
uniform int slot;
uniform float duration;
uniform float floor_offset;
uniform bool rocket;
varying flat int shape;
varying vec3 foil;

vec3 palette(int i) {
	switch (i % 8) {
		case 0: return vec3(1.0, 0.035, 0.10);
		case 1: return vec3(1.0, 0.58, 0.012);
		case 2: return vec3(0.01, 0.71, 1.0);
		case 3: return vec3(0.98, 0.028, 0.50);
		case 4: return vec3(0.08, 1.0, 0.37);
		case 5: return vec3(0.40, 0.10, 1.0);
		case 6: return vec3(1.0, 0.92, 0.58);
		default: return vec3(1.0, 0.21, 0.025);
	}
}

void vertex() {
	float t = min(mod(sim_clock - impact_clock, 1024.0), duration);
	// Interleave six disjoint streams, then scramble within each rack position.
	float index = float(INSTANCE_ID * 6 + slot + 1);
	float id = index + 0.43 * sin(index * 2.714 + float(slot) * 4.13);
	vec3 randoms = fract(vec3(0.75487767, 0.56984029, 0.438579) * id);
	float angle = id * 2.399963 + 0.37 * sin(id * 1.86);
	float phase = TAU * randoms.y;
	vec2 radial = vec2(cos(angle), sin(angle));
	// Drag brakes the outward motion quickly. Light paper then drifts and flutters down.
	float spread = 1.0 - exp(-3.8 * t);
	float radius = spread * (0.55 + 3.6 * randoms.x);
	float lift = (rocket ? 1.65 : 2.25) + 3.3 * randoms.z - 0.85 * randoms.x;
	vec3 p = vec3(radial.x * radius, lift * spread - (0.9 + randoms.y) * t, radial.y * radius);
	p.xz += spread * (vec2(sin(phase + t * 6.0), cos(angle + t * 5.0)) * 0.21
		+ clamp(wind_vec.xz * 0.13, vec2(-1.0), vec2(1.0)) * t);
	p.y = max(floor_offset, p.y);
	float spin = phase + t * (4.0 + 6.0 * randoms.z);
	float tilt = angle + t * (6.0 + 7.0 * randoms.y);
	vec3 tangent = vec3(cos(spin), 0.0, sin(spin));
	vec3 bitangent = vec3(-tangent.z * sin(tilt), cos(tilt), tangent.x * sin(tilt));
	float roll = id * 0.73 + t * (randoms.x - 0.5) * 12.0;
	vec3 right = cos(roll) * tangent + sin(roll) * bitangent;
	vec3 up = cos(roll) * bitangent - sin(roll) * tangent;
	shape = INSTANCE_ID % 11;
	vec2 size = shape == 0 ? vec2(0.27) : (shape < 4 ? vec2(0.065, 0.39) : vec2(0.12, 0.19));
	// Strips shoot out radially, then tumble as their speed drops.
	if (shape > 0 && shape < 4) {
		float kick = 1.0 - smoothstep(0.07, 0.36, t);
		up = mix(up, p / max(length(p), 0.01), kick);
		size.y *= 1.0 + 2.6 * kick;
	}
	float fade = 1.0 - smoothstep(duration * (0.57 + 0.27 * randoms.x), duration, t);
	float scale = fade * smoothstep(0.0, 0.045, t) * (0.72 + 0.56 * randoms.y);
	// Keep the strips legible from the pilot station without growing them indefinitely.
	scale *= clamp(length(MODELVIEW_MATRIX[3].xyz) * 0.018, 1.0, 2.4);
	VERTEX = p + scale * (right * VERTEX.x * size.x + up * VERTEX.y * size.y);
	float glint = pow(abs(dot(cross(right, up), vec3(0.36, 0.8, 0.48))), 12.0);
	vec3 color = shape == 0 ? vec3(1.0, 0.72, 0.06) : palette(INSTANCE_ID);
	foil = encode_for_engine((color * (1.15 + 0.65 * abs(cos(tilt))) + 0.72 * glint)
		* (0.6 / max(world_exposure, 0.6)));
}

void fragment() {
	if (shape == 0) {
		vec2 p = abs(UV - 0.5);
		if (min(p.x, p.y) + 0.32 * max(p.x, p.y) > 0.16) { discard; }
	}
	ALBEDO = foil;
}
