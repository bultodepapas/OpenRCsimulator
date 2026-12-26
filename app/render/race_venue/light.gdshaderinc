// DR-42: light of the drone race ground, in on-screen terms so it holds under eye adaptation in every renderer.
// `venue_light(v)` is the scene radiance that the current exposure shows as v.
#include "res://render/world/engine_srgb.gdshaderinc"
global uniform float world_exposure;
global uniform float sim_clock;
uniform sampler2D fixture_light : hint_default_black, filter_linear, repeat_disable; // square-root encoded, bake_ground.py
uniform vec4 region = vec4(26.0, -84.0, 66.0, 62.0); // render x and z of the north-west corner, size (m)
const float FIXTURE_LEVEL = 1.5;

uniform float lamps_on = 0.0; // 1 when the crew has switched the lamps on (render/lighting/dusk.gd, group "building")

// How much the light of the lamps counts beside the light of the hour: 0 by day, 1 on a dark night.
float venue_night() {
	return smoothstep(0.35, 1.6, log(max(world_exposure, 1.0e-3)) / log(10.0));
}

vec3 venue_light(vec3 on_screen) {
	return on_screen / max(world_exposure, 1.0e-3);
}

// Baked light of masts, arch and pylons at a render-space position.
vec3 fixture_at(vec3 world) {
	vec3 root = textureLod(fixture_light, (world.xz - region.xy) / region.zw, 0.0).rgb;
	return root * root * FIXTURE_LEVEL * venue_night();
}

// --- The gates' LED frames as light sources ---------------------------------------------------------------------
// Each gate lights its surroundings from the four LED edges it really has, in the colour those LEDs show now
// (race_venue_view.gd copies both from race_course_visual.gd).
const int GATES_MAX = 16;
const float GATE_REACH_M = 9.0;
const float GATE_LEVEL = 0.60; // on-screen light per metre of LED strip, one metre away
uniform int gate_count = 0;
uniform vec4 gate_centre[16]; // render-space centre, half width
uniform vec4 gate_axis[16]; // across the gate (x, z), half height, share of the calm LEDs' slow swell
uniform vec4 gate_colour[16]; // linear light colour times its level

// Share of a gate's light that arrives from all round: a wide milky strip and the ground it lights are no sharp source.
const float GATE_WRAP = 0.22;

// Light that a glowing line sends to a surface: the exact integral of dot(n, l) / r^2 along it, plus the wrap. `a` = its
// start seen from the surface, `d` = its direction. `thin` = how much light from behind shows through (cloth, cord).
float line_light(vec3 a, vec3 d, float len, vec3 n, float thin) {
	float b = dot(a, d);
	float h2 = max(dot(a, a) - b * b, 0.0025);
	float c = b * b + h2;
	float r0 = sqrt(c);
	float r1 = sqrt(len * len + 2.0 * b * len + c);
	vec3 flow = (a * ((len + b) / r1 - b / r0) - d * ((c + b * len) / r1 - r0)) / h2;
	float e = dot(n, flow);
	return mix(e > 0.0 ? e : -e * thin, length(flow), GATE_WRAP);
}

// Mirror highlight of the same line: the point on it nearest the reflected ray stands for all of it.
float line_glint(vec3 a, vec3 d, float len, vec3 mirror, float sharp) {
	float rd = dot(mirror, d);
	float t = clamp((dot(mirror, a) * rd - dot(a, d)) / max(1.0 - rd * rd, 1.0e-3), 0.0, len);
	vec3 to = a + d * t;
	float dist = max(length(to), 0.05);
	return pow(max(dot(mirror, to / dist), 0.0), sharp) / dist;
}

// Returns the diffuse light on a surface; `glint` receives the highlight when `sharp` is above zero.
vec3 gates_at(vec3 world, vec3 n, float thin, vec3 mirror, float sharp, out vec3 glint) {
	vec3 sum = vec3(0.0);
	glint = vec3(0.0);
	float night = venue_night();
	if (night <= 0.0) {
		return sum;
	}
	for (int i = 0; i < min(gate_count, GATES_MAX); i++) {
		vec3 to = gate_centre[i].xyz - world;
		float far = dot(to, to) / (GATE_REACH_M * GATE_REACH_M);
		if (far >= 1.0) {
			continue;
		}
		vec3 across = vec3(gate_axis[i].x, 0.0, gate_axis[i].y);
		vec3 up = vec3(0.0, 1.0, 0.0);
		float w = gate_centre[i].w;
		float h = gate_axis[i].z;
		vec3 low = to - across * w - up * h;
		vec3 high = to + across * w + up * h;
		float swell = 1.0 + gate_axis[i].w * sin(sim_clock * 6.283185307179586 * 277.0 / 1024.0);
		vec3 colour = gate_colour[i].rgb * swell * (1.0 - far) * (1.0 - far);
		sum += colour * (line_light(low, across, 2.0 * w, n, thin) + line_light(low, up, 2.0 * h, n, thin)
			+ line_light(high, -across, 2.0 * w, n, thin) + line_light(high, -up, 2.0 * h, n, thin));
		if (sharp > 0.0) {
			glint += colour * (line_glint(low, across, 2.0 * w, mirror, sharp) + line_glint(low, up, 2.0 * h, mirror, sharp)
				+ line_glint(high, -across, 2.0 * w, mirror, sharp) + line_glint(high, -up, 2.0 * h, mirror, sharp));
		}
	}
	glint *= GATE_LEVEL * night;
	return sum * GATE_LEVEL * night;
}

// What a surface with this colour (linear), roughness and metalness shows of the gates.
vec3 gates_on(vec3 world, vec3 n, vec3 eye, vec3 albedo, float roughness, float metallic, float thin) {
	float gloss = 1.0 - roughness;
	float sharp = mix(4.0, 220.0, gloss * gloss);
	vec3 glint;
	vec3 light = gates_at(world, n, thin, reflect(normalize(world - eye), n), sharp, glint);
	return light * albedo * (1.0 - 0.8 * metallic) + glint * mix(vec3(0.05), albedo, metallic) * (0.35 + 1.5 * gloss);
}
