shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_lambert_wrap, specular_disabled, world_vertex_coords;

// One instance per accepted deposit. Clock and local timestamps freeze on pause.
uniform bool tunnel_hull = false;
uniform float ride_seconds;
uniform float trail_seconds;
uniform float mean_y;
uniform sampler2D froth : repeat_enable, filter_linear_mipmap;
uniform float shore_fade;
uniform int wave_count;
uniform vec4 wave0;
uniform vec4 wave1;
uniform float phase0;
uniform float phase1;
varying float strength;
varying vec2 foam_uv;
varying float kind;
varying float freshness;
varying vec2 bubble_flow;

float height_at(vec4 wave, vec2 ne, float phase) {
	return wave.w * sin(dot(wave.xy, ne) - ride_seconds * wave.z + phase);
}

float hash21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	float age = max(trail_seconds - INSTANCE_CUSTOM.x, 0.0);
	float speed = INSTANCE_CUSTOM.y;
	float drive = INSTANCE_CUSTOM.z;
	float room = INSTANCE_CUSTOM.w;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float part = round(VERTEX.y - origin.y);
	vec2 corner = UV - 0.5;
	vec3 right = MODEL_MATRIX[0].xyz;
	vec3 aft = MODEL_MATRIX[2].xyz;
	float side = mod(part, 2.0) * 2.0 - 1.0;
	// MultiMesh colour is numeric contact data. R/G are the wet fractions
	// of the port/starboard half-beams and B is positive entry strength.
	float span = side < 0.0 ? COLOR.r : COLOR.g;
	float entry = COLOR.b;
	float energy = smoothstep(0.12, 4.6, speed);
	float sheet = energy * smoothstep(0.0, 0.90, span);
	// If only one side is wet, the keel is clear. That strip reaches
	// inward from the chine, so its outer edge stays at full beam.
	float root = 0.0675 * (min(COLOR.r, COLOR.g) > 0.0 ? span : 1.0);
	if (tunnel_hull) {
		root = 0.128 + 0.02449 * span;
	}
	bool airborne = part > 2.5;
	bool wash = part < 0.5;
	kind = airborne ? (part < 4.5 ? 3.0 : 2.0) : (wash ? 0.0 : 1.0);
	freshness = 1.0 - smoothstep(0.0, 0.8, age);
	foam_uv = vec2(0.0);
	bubble_flow = vec2(0.0);
	strength = 0.0;
	VERTEX = origin;
	NORMAL = vec3(0.0, 1.0, 0.0); // Foam takes the light of the scene, like the impact spray.

	// Collapse exhausted quads before rasterization, especially the short-lived spray.
	float life = kind > 2.5 ? 0.155 : (airborne ? 0.42 : 1.8);
	bool jet = part > 6.5;
	float activity = jet ? drive : (wash ? max(energy, drive) : sheet);
	if (age < life && activity > 0.001) {
		vec3 offset;
		// A Manta deposit remembers the hinge angle at emission in alpha.
		// The shaft sits 83 mm aft of a pivot 14 mm behind the shoes.
		vec3 jet_axis = aft;
		vec3 hub = aft * 0.033;
		if (tunnel_hull && (jet || wash)) {
			float helm = (COLOR.a - 0.5) * 1.04719755;
			jet_axis = aft * cos(helm) + right * sin(helm);
			hub = aft * 0.014 + jet_axis * 0.083;
		}
		float up = 0.0;
		if (!airborne) {
			// Limit transverse crest speed at high Froude numbers. The angle
			// then narrows with speed while old deposits retain the turn.
			float width = wash ? 0.106 + 0.39 * age : 0.058 + 0.054 * span + 0.21 * age;
			float slope = min(0.335, 0.76 / max(0.12, speed));
			float segment = corner.y * (0.25 + age * 0.11);
			// Shear each crest along its path so adjacent samples overlap
			// along the V instead of forming a row of scallops.
			float spread = wash ? 0.0 : side * (root + (age * speed + segment) * slope);
			offset = right * (spread + width * corner.x) + aft * segment;
			offset += wash ? hub + jet_axis * (0.018 + 0.085 * drive * age) : -aft * 0.014;
			float fade = 1.0 - smoothstep(0.05, 1.8, age);
			strength = wash ? drive * 0.86 + energy * 0.09 : (0.18 * energy + 0.72 * sheet);
			strength *= fade * mix(wash ? 0.17 : 0.36, 1.0, freshness);
			// Drift only the small pockets. The large wake keeps its turn.
			vec3 drift = wash ? jet_axis * (0.31 * drive) : right * side * (0.12 * sheet);
			bubble_flow = vec2(-drift.z, drift.x) * age / (1.0 + 2.0 * age);
		} else {
			// Launch sheets at the two chines and a narrower aerated jet at
			// the prop. The source cannot change when timestamps are rebased.
			vec2 key = vec2(float(INSTANCE_ID), part) + origin.xz;
			float a = hash21(key);
			float b = hash21(key + 17.73);
			float c = hash21(key + 41.02);
			float rise = jet ? drive * (0.40 + 1.45 * b)
				: min(1.95, (0.50 + 0.50 * span) * energy * (0.32 + 1.13 * b + entry));
			up = age * (rise - 4.905 * age);
			float lateral = activity * (jet ? a * 0.38 : 0.58 + a * 1.32);
			float rearward = jet ? drive * (0.65 + 1.85 * a) : 0.13 + b * 0.58;
			vec3 velocity = right * side * lateral + jet_axis * rearward;
			offset = right * side * (jet ? 0.009 : root) + (jet ? hub : -aft * 0.095 * c) + velocity * age;
			// Extend along the projected flight path. A head-on drop stays
			// round and the elongation changes sign smoothly at the apex.
			velocity.y = rise - 9.81 * age;
			vec2 path = (mat3(VIEW_MATRIX) * velocity).xy;
			float size = part < 4.5 ? 0.033 + 0.027 * c : 0.0018 + 0.0045 * c * c;
			vec2 streak = corner + path * dot(path, corner) * inversesqrt(0.25 + dot(path, path)) * 0.64;
			offset += (INV_VIEW_MATRIX[0].xyz * streak.x + INV_VIEW_MATRIX[1].xyz * streak.y) * size;
			strength = activity * (0.48 + a * 0.48);
			foam_uv = vec2(a, b);
			if (kind > 2.5) {
				strength *= 1.0 - smoothstep(0.045, 0.155, age);
			}
		}
		vec2 ne = vec2(-origin.z - offset.z, origin.x + offset.x);
		float surface = mean_y;
		if (wave_count > 0) {
			float elevation = height_at(wave0, ne, phase0);
			if (wave_count > 1) {
				elevation += height_at(wave1, ne, phase1);
			}
			surface += smoothstep(0.0, shore_fade, room) * elevation;
		}
		// A drop keeps its launch height. Kill it at the moving surface.
		if (airborne) {
			strength *= smoothstep(0.0, 0.009, origin.y + up - surface);
			offset.y += up;
		} else {
			origin.y = surface + 0.005;
			foam_uv = ne;
		}
		VERTEX = origin + offset;
		strength *= smoothstep(0.0, 0.12, room - length(offset.xz));
	}
}

// Lake-space eddies join neighbouring deposits. Fine pockets drift relative
// to this field and open as the fresh surface film loses coverage.
void fragment() {
	vec2 c = UV - 0.5;
	float coverage;
	if (kind > 1.5) {
		coverage = 1.0 - smoothstep(0.045, 0.25, dot(c,c));
		if (kind > 2.5) {
			float mist = texture(froth, foam_uv + UV * 0.44).b;
			coverage *= 0.76 * smoothstep(0.59, 0.91, mist);
		}
		ALBEDO = vec3(0.88, 0.98, 1.0);
	} else {
		mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
		vec3 eddy = texture(froth, turn * foam_uv * 0.78).rgb;
		vec2 pockets = turn * (foam_uv - bubble_flow);
		float micro = texture(froth, pockets.yx * 3.15 + 0.032 * eddy.rg).b;
		float band = abs(c.x + (eddy.r - 0.5) * 0.26);
		float edge = 1.0 - smoothstep(0.04, 0.31 + 0.20 * eddy.g, band);
		float ends = 1.0 - smoothstep(0.10, 0.50, abs(c.y));
		// A second, thinner line separates from the expanding shoulder.
		float crest = 0.0;
		if (kind > 0.5) {
			float outer = abs(c.x + (eddy.g - 0.5) * 0.10);
			crest = 0.36 * (1.0 - smoothstep(0.0, 0.068, abs(band - 0.22)))
				+ 0.22 * (1.0 - smoothstep(0.0, 0.037, abs(outer - 0.39)));
		}
		float foam = smoothstep(0.44 - 0.29 * freshness, 0.84, 0.42 * eddy.b + 0.58 * micro);
		coverage = ends * (edge * (0.13 + 0.87 * foam) + crest * (0.46 + 0.44 * eddy.b));
		float white = 0.25 * freshness + 0.74 * foam;
		ALBEDO = mix(vec3(0.10, 0.36, 0.43), vec3(0.89, 0.98, 1.0), white);
	}
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.4);
	ALPHA = min(1.0, coverage * strength);
}
