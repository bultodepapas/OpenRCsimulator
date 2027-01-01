shader_type particles;
render_mode disable_velocity;

const int MAX_BIRTH_EVENTS = 32;

uniform vec3 segment_begin;
uniform vec3 segment_end;
uniform vec2 trail_m; // SM-30: metres of smoke line laid at the two ends of the segment
uniform vec3 direction_begin;
uniform vec3 direction_end;
uniform vec3 carrier_velocity;
uniform vec3 carrier_acceleration; // SM-30
uniform vec3 wind_velocity;
uniform float interval_s = 0.0166667;
uniform float amount = 1.0;
uniform float lod = 1.0;
uniform float opacity = 0.58;
uniform float width_m = 0.22;
uniform int shape_mode = 0;
uniform float size_growth = 0.55;
uniform float buoyancy = 0.24;
uniform float jet_speed = 0.65;
uniform bool legacy_motion = false;
uniform float presentation_time_s = 0.0;
uniform float field_seed = 0.0;
uniform float density = 1.0;
uniform float rate_fraction = 1.0;
uniform float bore_radius_m = 0.005;
uniform float jet_speed_mps = 0.65;
uniform float dispersion_m2_s = 0.1;
uniform float buoyancy_mps = 0.27;
uniform float turbulence_mps = 0.22;
uniform float drag_s = 0.4;
uniform float velocity_inheritance = 1.0;
// Puffs born each second at full level and nearby. With the carrier's speed it gives the gap between two births.
uniform float birth_rate_hz = 48.0;
// Smoke that each puff carries when the shared pool cannot hold the requested rate.
uniform float mass_scale = 1.0;
// Dynamic engine exhaust physics: x = enabled (>0.5 for v2+ source exhaust only),
// y = gas energy (0..1), z = thermal heat (0..1), w = low-RPM chug/puff spread (0..1).
// All show emitters and v1 profiles keep exhaust_params = vec4(0.0).
uniform vec4 exhaust_params = vec4(0.0);
uniform vec4 birth_event_next_states[MAX_BIRTH_EVENTS];
uniform float birth_event_transitions[MAX_BIRTH_EVENTS];
uniform vec3 birth_event_wash[MAX_BIRTH_EVENTS];
uniform int birth_event_count = 0;
uniform float birth_event_times[MAX_BIRTH_EVENTS];
uniform vec4 birth_event_states[MAX_BIRTH_EVENTS];
uniform float birth_event_levels[MAX_BIRTH_EVENTS];

// SM-29: the air that flying smoke meets (smoke_air.gd). Without it the count and the age step are 0.
const int MAX_AIR_NODES = 40;
// What changes each frame comes in one array, because every stream needs all of it: rows 0-2 are the wing as it is drawn
// now, 3 how far the wind has carried the path and the path's clock, 4 how far it has carried the visual eddies and the
// stir, and 5-8 the wind along the plume, newest first, with the ground's height.
uniform vec4 air_now[9];
uniform float air_age_step_s = 0.0;            // between rows 5-8; 0 = wind_velocity everywhere
uniform vec2 air_jet;                          // radius of the propeller's jet, and its distance from the middle
uniform int air_node_count = 0;
uniform vec4 air_nodes[MAX_AIR_NODES * 3];     // place, time | airspeed, circulation | half span, jet speed

float random_value(uint n) {
	n = (n ^ (n >> 16u)) * 73244475u;
	n = (n ^ (n >> 16u)) * 73244475u;
	return float(n ^ (n >> 16u)) / 4294967295.0;
}

// SM-28: thinned births keep an even spacing (golden-ratio sequence). Independent draws left random holes.
float even_value(uint n) {
	return float(n * 2654435769u) / 4294967296.0;
}

vec3 finite_direction(vec3 a, vec3 b, float fraction) {
	// Great-circle interpolation has an explicit deterministic antipodal arc.
	// Linear blending of opposite outlet directions would normalize zero.
	a = length(a) > 0.00001 ? normalize(a) : vec3(0.0, 0.0, -1.0);
	b = length(b) > 0.00001 ? normalize(b) : a;
	float alignment = clamp(dot(a, b), -1.0, 1.0);
	if (alignment > 0.9995) { return normalize(mix(a, b, fraction)); }
	vec3 orthogonal = b - a * alignment;
	if (length(orthogonal) < 0.0001) {
		orthogonal = cross(a, abs(a.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0));
	}
	float angle = acos(alignment) * fraction;
	return normalize(a * cos(angle) + normalize(orthogonal) * sin(angle));
}

vec3 coherent_curl(vec3 p, float time_s) {
	// Analytic curl of three sinusoidal vector potentials. Each term is
	// divergence-free; division by the sum of mode magnitudes bounds speed.
	vec3 k0 = vec3(0.73, 0.31, -0.47);
	vec3 k1 = vec3(-0.28, 0.67, 0.41);
	vec3 k2 = vec3(0.37, -0.43, 0.59);
	vec3 c0 = cross(k0, vec3(0.0, 0.8, 0.6));
	vec3 c1 = cross(k1, vec3(0.7, 0.0, -0.7));
	vec3 c2 = cross(k2, vec3(0.6, 0.8, 0.0));
	return (c0 * cos(dot(k0, p) + time_s * 0.41 + field_seed)
		+ c1 * cos(dot(k1, p) - time_s * 0.29 + field_seed * 1.37)
		+ c2 * cos(dot(k2, p) + time_s * 0.19 + field_seed * 0.73))
		/ (length(c0) + length(c1) + length(c2));
}

vec4 air_row(int node, int row) {
	return node < air_node_count ? air_nodes[node * 3 + row] : air_now[row];
}

// Turns `from` around a vortex by the exact angle of this step, so a tight spiral neither grows nor shrinks with the
// frame rate. The core turns like a solid (Burnham and Hallock).
vec2 around(vec2 from, float circulation, float core2, float step_s) {
	float angle = circulation * step_s / (TAU * (dot(from, from) + core2));
	float c = cos(angle);
	float s = sin(angle);
	return vec2(from.x * c - from.y * s, from.x * s + from.y * c) - from;
}

// How far the wake shed on one stretch of the path moves a puff in this step. `spread` gains the mixing of the jet.
vec3 wake_step(int node, vec3 at, float ground_m, bool jet, float step_s, inout float spread) {
	vec4 a = air_row(node, 0);
	vec4 b = air_row(node + 1, 0);
	vec4 va = air_row(node, 1);
	vec4 vb = air_row(node + 1, 1);
	float span_s = max(b.w - a.w, 0.0001);
	vec3 chord = b.xyz - a.xyz;
	float u = clamp(dot(at - a.xyz, chord) / max(dot(chord, chord), 0.0001), 0.0, 1.0);
	// The path is a cubic with the speeds at its ends. Two steps find its nearest point.
	vec3 place = a.xyz;
	vec3 speed = va.xyz;
	for (int i = 0; i < 3; i++) {
		float u2 = u * u;
		float u3 = u2 * u;
		place = a.xyz * (2.0 * u3 - 3.0 * u2 + 1.0) + b.xyz * (3.0 * u2 - 2.0 * u3)
			+ (va.xyz * (u3 - 2.0 * u2 + u) + vb.xyz * (u3 - u2)) * span_s;
		speed = chord * (6.0 * (u - u2)) / span_s + va.xyz * (3.0 * u2 - 4.0 * u + 1.0) + vb.xyz * (3.0 * u2 - 2.0 * u);
		if (i < 2) { u = clamp(u + dot(at - place, speed) / max(dot(speed, speed) * span_s, 0.0001), 0.0, 1.0); }
	}
	float v = length(speed);
	float age = air_now[3].w - 0.5 * step_s - mix(a.w, b.w, u);
	// A newborn puff flies along just behind the wing. There a rounding error is not smoke ahead of the airplane.
	if (v < 1.0 || age <= (jet ? 0.0 : -step_s)) { return vec3(0.0); }
	age = max(age, 0.0);
	vec3 ahead = speed / v;
	vec4 wing = mix(air_row(node, 2), air_row(node + 1, 2), u);
	vec3 right = wing.xyz - ahead * dot(wing.xyz, ahead);
	float half_span = length(right);
	if (half_span < 0.05) { return vec3(0.0); }
	right /= half_span;
	vec3 up = cross(right, ahead);
	vec3 off = at - place;
	// Past the ends of the path, and beyond three half spans, there is no wake.
	float share = 1.0 - smoothstep(0.3, 1.0, abs(dot(off, ahead)) / half_span);
	vec2 across = vec2(dot(off, right), dot(off, up));
	share *= 1.0 - smoothstep(2.0, 3.0, length(across) / half_span);
	if (share <= 0.0) { return vec3(0.0); }

	// The sheet behind the wing rolls up into two vortices that draw in to pi/4 of the span and carry each other down.
	float circulation = mix(va.w, vb.w, u);
	float strong = max(abs(circulation), 0.0001);
	float rolled = 1.0 - exp(-age * strong / (0.71 * half_span * half_span));
	float apart = half_span * mix(1.0, 0.785, rolled);
	float sink = strong / (2.0 * TAU * apart);
	float fallen = sink * age;
	// Near the ground they stop at about half their distance.
	fallen = min(fallen, max((place.y + air_now[3].y - ground_m - apart) / max(abs(up.y), 0.2), 0.0)) * sign(circulation);
	// The core grows by its own turbulence (Squire; Bhagwat and Leishman's coefficient).
	// A puff turns with the mean of the air it covers, which acts as a wider core. Births are too far apart to draw
	// the tight spiral inside it.
	float core2 = 0.0064 * half_span * half_span + 5.03 * (0.000015 + 0.0002 * strong) * age + 0.01 * width_m * width_m;
	float left = circulation * mix(0.5, 1.0, rolled) * exp(-age * sink / (8.0 * apart)) * share;
	vec2 centre = across + vec2(0.0, fallen);
	// Each vortex turns the puff where the other one has carried it halfway (a symmetric split, exact to second order).
	vec2 near = centre - vec2(apart, 0.0);
	vec2 far = centre + vec2(apart, 0.0);
	vec2 by_far = around(far, -left, core2, step_s);
	vec2 by_near = around(near + 0.5 * by_far, left, core2, step_s);
	vec2 moved = by_near + around(far + 0.5 * by_near, -left, core2, step_s);
	vec3 result = right * moved.x + up * moved.y;

	// The propeller's jet: it keeps its momentum, so it slows as it takes in air and widens.
	if (jet && wing.w > 0.0 && air_jet.x > 0.0) {
		float radius2 = air_jet.x * air_jet.x;
		float width = pow(air_jet.x * radius2 + 0.45 * wing.w * radius2 * age, 1.0 / 3.0);
		float blow = wing.w * radius2 / (width * width);
		vec2 one = across - vec2(air_jet.y, 0.0);
		vec2 two = across + vec2(air_jet.y, 0.0);
		float inside = exp(-min(dot(one, one), dot(two, two)) / (width * width)) * share;
		result -= ahead * blow * inside * step_s;
		spread += 0.2 * blow * width * inside * step_s;
	}
	return result;
}

// The wake a puff was born in, and the nearest one of an airplane that came through later.
vec3 wake_shift(vec3 at, float born_s, float ground_m, float step_s, inout float spread) {
	int own = -1;
	int later = -1;
	float own_m2 = 1.0e12;
	float later_m2 = 1.0e12;
	for (int i = 0; i < air_node_count; i++) {
		vec4 a = air_row(i, 0);
		vec4 b = air_row(i + 1, 0);
		if (b.w < born_s - 0.02) { continue; }
		vec3 chord = b.xyz - a.xyz;
		vec3 off = at - a.xyz;
		off -= chord * clamp(dot(off, chord) / max(dot(chord, chord), 0.0001), 0.0, 1.0);
		float m2 = dot(off, off);
		if (a.w <= born_s + 0.5) {
			if (m2 < own_m2) { own_m2 = m2; own = i; }
		} else if (m2 < later_m2) { later_m2 = m2; later = i; }
	}
	vec3 result = vec3(0.0);
	if (own >= 0) { result += wake_step(own, at, ground_m, false, step_s, spread); }
	if (later >= 0) { result += wake_step(later, at, ground_m, true, step_s, spread); }
	return result;
}

vec3 eddies(vec3 at, float step_s) {
	vec3 p = at - air_now[4].xyz;
	return (coherent_curl(p, presentation_time_s - step_s * 0.5) + 0.4 * coherent_curl(p.zxy * 3.1, presentation_time_s * 1.7)) / 1.4;
}

vec3 srgb_to_linear(vec3 color) {
	return mix(color / 12.92, pow((color + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), color));
}
vec3 linear_to_srgb(vec3 color) {
	return mix(color * 12.92, 1.055 * pow(max(color, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), color));
}

void start() {
	float born_at_s = clamp(interval_s - DELTA, 0.0, interval_s);
	vec4 birth_state = vec4(0.0);
	float birth_level = 0.0;
	vec3 wash = vec3(0.0);
	for (int i = 0; i < MAX_BIRTH_EVENTS; i++) {
		if (i >= birth_event_count) { break; }
		if (birth_event_times[i] <= born_at_s + 0.0000005) {
			birth_state = birth_event_states[i];
			float transition = birth_event_transitions[i];
			if (transition > 0.0) {
				float weight = clamp((born_at_s - birth_event_times[i]) / transition, 0.0, 1.0);
				vec4 next = birth_event_next_states[i];
				birth_state.rgb = linear_to_srgb(mix(srgb_to_linear(birth_state.rgb), srgb_to_linear(next.rgb), weight));
				birth_state.a = mix(birth_state.a, next.a, weight);
			}
			birth_level = birth_event_levels[i];
			wash = birth_event_wash[i];
		}
	}
	float seed = random_value(NUMBER + RANDOM_SEED);
	float pick = legacy_motion ? random_value(NUMBER + RANDOM_SEED + 103u) : even_value(NUMBER);
	bool is_exhaust = !legacy_motion && exhaust_params.x > 0.5;
	float birth_pick_limit = is_exhaust ? (amount * lod * rate_fraction) : (birth_level * amount * lod * rate_fraction);
	if (birth_level <= 0.0 || birth_state.a <= 0.0 || density <= 0.0 || pick > birth_pick_limit) {
		ACTIVE = false;
	}
	float fraction = clamp(1.0 - DELTA / max(interval_s, 0.000001), 0.0, 1.0);
	vec3 direction = finite_direction(direction_begin, direction_end, fraction);
	vec3 position = mix(segment_begin, segment_end, fraction);
	vec3 right = normalize(cross(direction, abs(direction.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 up = normalize(cross(right, direction));
	float disk_angle = random_value(NUMBER + RANDOM_SEED + 17u) * TAU;
	float disk_radius = sqrt(random_value(NUMBER + RANDOM_SEED + 29u)) * bore_radius_m;
	if (!legacy_motion) { position += (right * cos(disk_angle) + up * sin(disk_angle)) * disk_radius; }
	float spread = (seed * 2.0 - 1.0) * width_m * 0.35;
	if (legacy_motion && shape_mode == 1) {
		position += (right * (seed - 0.5) + up * (random_value(NUMBER + RANDOM_SEED + 17u) - 0.5)) * width_m;
	} else if (shape_mode == 2) {
		direction = normalize(direction + right * spread + up * (random_value(NUMBER + RANDOM_SEED + 29u) - 0.5) * width_m * 0.18);
	}
	float gap_s = 1.0 / max(birth_rate_hz * lod, 1.0);
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = position;
	// The outlet's own speed when this puff left. The mean of the frame would move each frame's puffs together.
	vec3 carrier = carrier_velocity + carrier_acceleration * (fraction - 0.5) * interval_s;
	if (is_exhaust) {
		float ex_energy = clamp(exhaust_params.y * 0.75 + birth_level * 0.35, 0.0, 1.0);
		float ex_jet = jet_speed_mps * mix(0.42, 1.85, ex_energy);
		float cone = mix(0.07, 0.22, exhaust_params.w);
		float cone_phi = random_value(NUMBER + RANDOM_SEED + 41u) * TAU;
		float cone_r = sqrt(random_value(NUMBER + RANDOM_SEED + 53u)) * cone;
		vec3 ex_dir = normalize(direction + (right * cos(cone_phi) + up * sin(cone_phi)) * cone_r);
		VELOCITY = carrier * velocity_inheritance + ex_dir * ex_jet + wash;
		float stream_speed = max(length(carrier - wind_velocity), length(carrier - VELOCITY) * 0.65);
		float line_blend = smoothstep(4.5, 10.5, stream_speed);
		if (line_blend < 0.05) {
			TRANSFORM[0].xyz = vec3(0.0);
			TRANSFORM[1].xyz = vec3(0.0, mass_scale / max(lod, 0.05), mix(trail_m.x, trail_m.y, fraction));
			TRANSFORM[2].xyz = vec3(0.0); // in_line = false -> pure soft billowing 3D cloud puff
			USERDATA1 = vec4(0.0, 0.0, 0.0, gap_s);
		} else {
			TRANSFORM[0].xyz = (carrier - VELOCITY) * gap_s * line_blend;
			TRANSFORM[1].xyz = vec3(0.0, mass_scale / max(lod, 0.05), mix(trail_m.x, trail_m.y, fraction));
			TRANSFORM[2].xyz = vec3(0.0, max(length(carrier), 2.0) * gap_s, 0.0);
			USERDATA1 = vec4((carrier_acceleration * velocity_inheritance
				+ (direction_end - direction_begin) / max(interval_s, 0.001) * ex_jet) * drag_s * gap_s * line_blend + VELOCITY * gap_s * line_blend, gap_s);
		}
	} else {
		VELOCITY = (legacy_motion ? carrier_velocity : carrier) * velocity_inheritance + direction * (legacy_motion ? jet_speed : jet_speed_mps) + wash;
		if (!legacy_motion) {
			// The draw shader reads these columns: [0] the line from the previous puff, [1].x size, [1].y mass,
			// [1].z its place along the smoke line, [2].x spread so far, [2].y how much smoke line lies between the two births.
			TRANSFORM[0].xyz = (carrier - VELOCITY) * gap_s;
			TRANSFORM[1].xyz = vec3(0.0, mass_scale / max(lod, 0.05), mix(trail_m.x, trail_m.y, fraction));
			TRANSFORM[2].xyz = vec3(0.0, max(length(carrier), 2.0) * gap_s, 0.0);
		}
		// SM-30: what still moves the two puffs apart while the air slows them down. Each has the speed that it left with,
		// the older one has slowed down for longer, and in a turn they left in different directions. .w is the time between them.
		USERDATA1 = vec4((carrier_acceleration * velocity_inheritance
			+ (direction_end - direction_begin) / max(interval_s, 0.001) * jet_speed_mps) * drag_s * gap_s + VELOCITY * gap_s, gap_s);
	}
	CUSTOM = vec4(seed * TAU, 0.0, seed, opacity * birth_level * birth_state.a);
	COLOR = vec4(birth_state.rgb, 0.0);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	float age = CUSTOM.y * LIFETIME;
	vec3 wind = wind_velocity;
	float ground_m = -1.0e6;
	if (air_age_step_s > 0.0) {
		float along = clamp(age / air_age_step_s, 0.0, 3.0);
		int point = min(int(along), 2);
		vec4 here = mix(air_now[5 + point], air_now[6 + point], along - float(point));
		wind = here.xyz;
		ground_m = max(air_now[5 + point].w, air_now[6 + point].w);
	}
	// No shader TIME: this clock is supplied only by accepted presentation ticks.
	// A midpoint sample is consistent for newborn fractional and residual steps.
	bool is_exhaust = !legacy_motion && exhaust_params.x > 0.5;
	vec3 detail = legacy_motion
		? vec3(sin(age * 2.3 + CUSTOM.x), sin(age * 1.7 + CUSTOM.x * 1.3), cos(age * 2.1 + CUSTOM.x))
		: eddies(TRANSFORM[3].xyz, DELTA);
	float rise = is_exhaust
		? buoyancy_mps * (1.0 + 0.8 * exhaust_params.z) * exp(-age / max(LIFETIME * 0.35, 0.12))
		: (legacy_motion ? buoyancy : buoyancy_mps * exp(-age / max(LIFETIME * 0.6, 0.1)));
	float turbulence = is_exhaust
		? turbulence_mps * air_now[4].w * (1.0 + 0.65 * exhaust_params.y) * smoothstep(0.0, 0.12, age)
		: (legacy_motion ? 0.22 : turbulence_mps * air_now[4].w * smoothstep(0.0, 0.3, age));
	vec3 target = wind + vec3(0.0, rise, 0.0) + detail * turbulence;
	float tau = legacy_motion ? mix(0.12, 0.65, smoothstep(0.0, 0.7, age)) : drag_s;
	float decay = exp(-DELTA / tau);
	// SM-30: the line to the previous birth is carried by the same air and the same start as its two ends, so a trail
	// that turns or curls up bends and thins instead of breaking into steps.
	vec3 line = TRANSFORM[0].xyz;
	bool in_line = !legacy_motion && TRANSFORM[2].y > 0.0;
	if (in_line) {
		line += (detail - eddies(TRANSFORM[3].xyz - line, DELTA)) * turbulence * DELTA
			+ (USERDATA1.xyz - wind * USERDATA1.w) * (exp(-max(age - DELTA, 0.0) / tau) - exp(-age / tau));
	}
	vec3 moved = target * DELTA + (VELOCITY - target) * tau * (1.0 - decay);
	TRANSFORM[3].xyz += moved;
	VELOCITY = target + (VELOCITY - target) * decay;
	// SM-30: smoke already thins as it spreads. The fade only hides the end of its life.
	float fade = is_exhaust
		? (1.0 - smoothstep(0.10, mix(0.95, 0.72, exhaust_params.y), CUSTOM.y))
		: (1.0 - smoothstep(legacy_motion ? 0.12 : 0.4, 1.0, CUSTOM.y));
	float onset = smoothstep(0.0, is_exhaust ? 0.018 : 0.035, age);
	if (legacy_motion) {
		float initial_size = max(width_m * 0.025, 0.004);
		float size = initial_size + size_growth * width_m * sqrt(max(age, 0.0));
		if (shape_mode == 1) { size *= 1.35; }
		TRANSFORM[0].xyz = vec3(size, 0.0, 0.0);
		TRANSFORM[1].xyz = vec3(0.0, size, 0.0);
		TRANSFORM[2].xyz = vec3(0.0, 0.0, size);
		COLOR.a = CUSTOM.w * onset * fade * fade / (1.0 + age * 0.65);
	} else {
		// SM-29: spread by turbulence (Taylor). A puff first grows with its age, while the eddies still carry it whole,
		// and later with the square root. [2].x holds the variance, so changing air never resizes old smoke at once.
		float before = max(age - DELTA, 0.0);
		TRANSFORM[2].x += 2.0 * dispersion_m2_s * air_now[4].w * (age - before + 0.4 * (exp(-age / 0.4) - exp(-before / 0.4)));
		if (air_node_count > 0) {
			// Place and time in the middle of the step. A puff leaves with the airplane's speed, so half a frame too far
			// along the wake would turn puffs by where in the frame they were born, and the trail would break into steps.
			vec3 at = TRANSFORM[3].xyz - moved * 0.5 - air_now[3].xyz + wind_velocity * DELTA * 0.5;
			vec3 shift = wake_shift(at, air_now[3].w - age, ground_m, DELTA, TRANSFORM[2].x);
			TRANSFORM[3].xyz += shift;
			if (in_line) {
				float unused = 0.0;
				line += shift - wake_shift(at - (TRANSFORM[0].xyz + line) * 0.5, air_now[3].w - age - USERDATA1.w, ground_m, DELTA, unused);
			}
		}
		if (in_line) { TRANSFORM[0].xyz = line * min(1.0, 2.0 * max(TRANSFORM[2].y, length(wind) * USERDATA1.w) / max(length(line), 0.0001)); }
		// SM-28: a thin jet at the outlet that mixes to the plume's core width in a few tenths of a second. No two
		// puffs grow alike.
		float core = is_exhaust ? (width_m * width_m * 0.10) : (width_m * width_m * 0.04);
		float mix_tau = is_exhaust ? 0.12 : 0.22;
		float mixed = 1.0 - exp(-age / mix_tau);
		float size = sqrt(core * mix(is_exhaust ? 0.06 : 0.05, 1.0, mixed) + TRANSFORM[2].x);
		float cloud_mul = shape_mode == 1 ? (is_exhaust ? 1.15 : 1.35) : 1.0;
		size *= mix(is_exhaust ? 0.85 : 0.94, is_exhaust ? 1.16 : 1.06, fract(CUSTOM.z * 7.31)) * cloud_mul;
		float gap = length(TRANSFORM[0].xyz) * 1.7;
		TRANSFORM[1].x = size;
		TRANSFORM[3].y = max(TRANSFORM[3].y, ground_m + 0.3 * size); // smoke rolls along the ground
		// One puff's smoke spread over the area it covers. Thinner births carry more each, so the line keeps its look.
		float ref_span = is_exhaust ? max(size, min(gap, size * 2.2)) : max(size, gap);
		float dilution = core / max(size * ref_span, 0.000001);
		float optical_depth = density * CUSTOM.w * (is_exhaust ? 3.2 : 4.0) * dilution * TRANSFORM[1].y * fade * fade;
		if (is_exhaust) { optical_depth *= onset; }
		COLOR.a = 1.0 - exp(-min(optical_depth, is_exhaust ? 1.55 : 5.0));
	}
	if (CUSTOM.y >= 1.0) { ACTIVE = false; }
}
