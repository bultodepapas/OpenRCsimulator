shader_type spatial;
render_mode cull_disabled;
#include "res://render/world/steady_glow.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 motion = vec4(1.0, 0.0, 0.0, 0.0);
uniform mat4 paint_to_model;
uniform bool fine_detail = true;
varying vec3 hull;

void vertex() {
	hull = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
}

const vec3 INK = vec3(0.006, 0.009, 0.044);
const vec3 HONEY = vec3(1.0, 0.57, 0.045);
const vec3 LIME = vec3(0.51, 0.93, 0.035);
const vec3 PINE = vec3(0.005, 0.24, 0.11);
const vec3 PINK = vec3(1.0, 0.054, 0.2);
const vec3 CREAM = vec3(1.0, 0.96, 0.53);

float oval(vec2 p, vec2 r) {
	return (length(p / r) - 1.0) * min(r.x, r.y);
}

float stroke(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	return length(p - a - ab * clamp(dot(p - a, ab) / max(dot(ab, ab), 0.000001), 0.0, 1.0));
}

void layer(inout vec3 c, vec3 paint, float distance_to_edge, float aa) {
	c = mix(c, paint, 1.0 - smoothstep(-aa, aa, distance_to_edge));
}

void outlined(inout vec3 c, vec3 paint, float d, float aa) {
	layer(c, INK, d - 0.012, aa);
	layer(c, paint, d, aa);
}

// A lotus seen from water level, with two pairs of tilted petals.
void flower(inout vec3 c, vec2 p, float aa) {
	p.x = abs(p.x);
	layer(c, PINK, oval(vec2(p.x - 0.1, p.y - p.x * 0.35), vec2(0.11, 0.04)), aa);
	layer(c, vec3(1.0, 0.22, 0.48), oval(vec2(p.x - 0.11 * p.y, p.y - 0.08), vec2(0.051, 0.1)), aa);
	layer(c, vec3(1.0, 0.55, 0.72), oval(p - vec2(0.0, 0.09), vec2(0.045, 0.127)), aa);
	layer(c, HONEY, oval(p, vec2(0.073, 0.034)), aa);
}

void frog(inout vec3 c, vec2 p, vec2 target, float blink, float breath, float open, float aa) {
	vec2 q = vec2(abs(p.x), p.y);
	// Folded hind legs, cream throat and two gripping hands.
	outlined(c, PINE, oval(q - vec2(0.242, -0.18), vec2(0.119, 0.089)), aa);
	layer(c, LIME, oval(q - vec2(0.271, -0.151), vec2(0.066, 0.029)), aa);
	outlined(c, vec3(0.11, 0.64, 0.043), oval(q + vec2(0.0, 0.109), vec2(0.225, 0.163)), aa);
	layer(c, CREAM, oval(q + vec2(0.0, 0.123), vec2(0.143 + 0.035 * breath, 0.136)), aa);
	outlined(c, LIME, stroke(q, vec2(0.184, -0.084), vec2(0.16, -0.244)) - 0.035, aa);
	for (int i = -1; i <= 1; i++) {
		vec2 toe = vec2(0.16 + float(i) * 0.046, -0.262 + abs(float(i)) * 0.009);
		layer(c, HONEY, length(q - toe) - 0.025, aa);
	}

	// The head rises with each breath. Mirror the face but aim each eye independently.
	float lift = 0.017 * breath;
	p.y -= lift;
	q.y -= lift;
	vec2 eye = q - vec2(0.164, 0.161);
	float face = min(oval(q - vec2(0.0, 0.048), vec2(0.304, 0.166)), length(eye) - 0.133);
	outlined(c, mix(vec3(0.024, 0.55, 0.063), LIME, smoothstep(-0.12, 0.18, q.y)), face, aa);
	layer(c, PINE, length(q - vec2(0.055, 0.054)) - 0.009, aa);
	layer(c, vec3(1.0, 0.18, 0.09), oval(q - vec2(0.229, 0.009), vec2(0.04, 0.018)), aa);
	float smile = abs(q.y + 0.049 - 1.65 * q.x * q.x);
	layer(c, INK, max(smile - 0.008 - open * 0.038, q.x - 0.162), aa);
	vec2 gaze = normalize(target - vec2(sign(p.x) * 0.164, 0.161 + lift));
	gaze.x *= sign(p.x);
	float lid = 1.0 - blink;
	float window = max(length(eye) - 0.104, abs(eye.y) - 0.11 * lid);
	layer(c, INK, window - 0.011, aa);
	vec2 pupil = eye - gaze * 0.034;
	vec3 iris = mix(HONEY, vec3(1.0, 0.22, 0.014), smoothstep(-0.08, 0.06, eye.y));
	layer(iris, INK, length(pupil) - 0.065, aa);
	layer(iris, vec3(1.0), length(pupil - vec2(-0.024 * sign(p.x), 0.025)) - 0.02, aa);
	layer(iris, CREAM, length(pupil + vec2(0.0, 0.035)) - 0.008, aa);
	layer(c, iris, window + 0.005, aa);
}

void fragment() {
	// Metres in rest space keep the illustration upright on both flanks.
	vec2 p = vec2(hull.z + 0.28, hull.y);
	float aa = clamp(0.65 * length(fwidth(p)), 0.0008, 0.04);
	float t = motion.w;
	float breath = 0.5 + 0.5 * motion.z;
	float bob = 0.014 * motion.y;
	vec3 c = mix(vec3(0.015, 0.014, 0.105), vec3(0.27, 0.019, 0.28), 1.0 - smoothstep(0.0, 0.43, abs(p.y + 0.14)));
	float moon = length(p - vec2(0.0, 0.014));
	layer(c, HONEY, abs(moon - 0.438) - 0.004, aa);
	layer(c, mix(PINK, HONEY, smoothstep(-0.18, 0.41, p.y)), moon - 0.405, aa);
	float water = p.y + 0.205 + 0.025 * sin(9.0 * p.x + TAU * t);
	layer(c, vec3(0.004, 0.13, 0.23), water, aa);
	layer(c, vec3(0.04, 0.85, 0.76), abs(water) - 0.005, aa);
	if (fine_detail) {
		vec2 sky = p * vec2(5.0, 6.0) + vec2(0.0, 0.09 * motion.y);
		vec2 star = abs(fract(sky) - 0.5);
		float seed = fract(dot(floor(sky), vec2(0.618, 0.32)));
		float ray = max(star.x, star.y) + 3.0 * min(star.x, star.y);
		layer(c, CREAM, max(0.46 - moon, ray - 0.18 * seed), aa * 5.0);
		float wave = abs(fract(17.0 * water + 0.29 * motion.x) - 0.5);
		layer(c, vec3(0.028, 0.46, 0.57), max(water + 0.056, (wave - 0.058) / 17.0), aa);
	}
	// Reeds in silhouette frame the pond at either end.
	vec2 bank = vec2(abs(p.x - 0.11) - 1.57, p.y);
	if (bank.x > -0.48) {
		for (int i = 0; i < 4; i++) {
			float f = float(i);
			vec2 leaf = vec2(bank.x + 0.34 - 0.22 * f + bank.y * (0.45 - 0.25 * f + 0.06 * motion.y), bank.y + 0.16 - 0.043 * f);
			float edge = oval(leaf, vec2(0.112, 0.31));
			layer(c, mix(PINE, vec3(0.0, 0.52, 0.42), f * 0.32), edge, aa);
			layer(c, LIME, max(abs(leaf.x) - 0.004, edge + 0.018), aa);
		}
	}
	if (abs(bank.x + 0.47) < 0.24) {
		flower(c, vec2(bank.x + 0.47, p.y + 0.149 + bob), aa);
	}
	vec2 pad = p - vec2(0.0, bob - 0.274);
	// Include the outline and the widest antialiasing fringe of both ellipses.
	if (abs(pad.x) < 0.92 && abs(pad.y) < 0.14) {
		outlined(c, PINE, oval(pad, vec2(0.54, 0.078)), aa);
		layer(c, vec3(0.23, 0.81, 0.095), oval(pad - vec2(0.0, 0.018), vec2(0.52, 0.055)), aa);
	}

	// Track, strike, gulp, then hop. The firefly reappears from the reeds.
	float strike = smoothstep(0.427, 0.49, t) * (1.0 - smoothstep(0.505, 0.568, t));
	float gulp = 1.0 - smoothstep(0.0, 0.068, abs(t - 0.594));
	float blink = max(gulp, 1.0 - smoothstep(0.0, 0.031, abs(t - 0.19)));
	float jump_time = (t - 0.815) * 13.0;
	float hop = max(0.0, 1.0 - jump_time * jump_time);
	float crouch = 1.0 - smoothstep(0.0, 0.044, abs(abs(t - 0.815) - 0.077));
	vec2 body = p - vec2(0.0, bob + 0.102 * hop);
	vec2 bug = vec2(0.98 + 0.32 * motion.x + 0.17 * motion.z, 0.13 + 0.11 * sin(6.0 * TAU * t) + 0.047 * motion.y);
	vec2 mouth = p - body + vec2(0.0, -0.049 + 0.017 * breath);
	if (abs(body.x) < 0.41) {
		vec2 pose = body;
		pose.y = (pose.y + 0.26) * (1.0 + 0.13 * crouch) - 0.26;
		pose.x *= 1.0 - 0.065 * crouch;
		frog(c, pose, bug - (p - body), blink, breath + gulp, strike, aa);
	}
	if (strike > 0.001 && p.x > -0.10 && p.x < bug.x + 0.10) {
		vec2 tip = mix(mouth, bug, strike);
		float tongue = min(stroke(p, mouth, tip) - 0.018, length(p - tip) - 0.042);
		outlined(c, PINK, tongue, aa);
		layer(c, vec3(1.0, 0.53, 0.54), abs(tongue + 0.009) - 0.003, aa);
	}
	float visible = 1.0 - smoothstep(0.485, 0.506, t) + smoothstep(0.71, 0.81, t);
	vec2 fly = p - bug;
	if (visible > 0.0 && abs(fly.x) < 0.32 && abs(fly.y) < 0.32) {
		vec3 insect = c + vec3(1.0, 0.6, 0.018) * max(0.0, 1.0 - length(fly) * 3.5) * 0.53;
		vec2 wing = vec2(abs(fly.x) - 0.043, fly.y - 0.037 - 0.017 * sin(24.0 * TAU * t));
		layer(insect, vec3(0.55, 1.0, 1.0), oval(wing, vec2(0.035, 0.018)), aa);
		layer(insect, INK, length(fly - vec2(0.0, 0.026)) - 0.026, aa);
		layer(insect, vec3(1.5, 1.14, 0.055), length(fly) - 0.035, aa);
		c = mix(c, insect, visible);
	}
	ALBEDO = c * tint.rgb;
	EMISSION = daylight_lift(ALBEDO * 0.34);
	ROUGHNESS = 0.46;
}
