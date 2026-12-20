// V109_Skin on the owner's Ultra Stick. Coordinates are in the original
// 206 mm units. All measurements precede hinge animation and aircraft pose.
uniform mat4 paint_to_model;
uniform int part = 45;
uniform bool fine_detail = true;
// Section (body, wing, horizontal tail, fin), chord origin, sweep, span ratio.
uniform vec4 cut;
varying vec3 cloth;

void vertex() {
	vec3 rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	float span = abs(rest.x);
	float aft = rest.z - (cut.x == 1.0 ? span * cut.z : 0.0);
	cloth = vec3(aft, span, rest.y) / 0.206 + vec3(cut.y, 0.0, 1.27);
}

float edge(float distance_to_edge, float aa) {
	return smoothstep(-aa, aa, distance_to_edge);
}

// V69 curved four-arm stencil. Preserve the round proportions on the glider.
float cross_mask(vec2 p) {
	vec2 d = abs(p);
	float radius = max(d.x, d.y);
	float half_width = 0.06 + 0.225 * pow(min(radius, 1.0), 2.3);
	float inside = min(1.0 - radius, half_width - min(d.x, d.y));
	return edge(inside, max(fwidth(inside) * 0.55, 0.0014));
}

// V58 polyester swatches in scene-linear RGB. No factory lettering.
vec4 prisma(vec3 p) {
	vec4 honey = vec4(0.90466, 0.40724, 0.04092, 0.50);
	vec4 lagoon = vec4(0.01096, 0.59720, 0.59720, 0.54);
	vec4 coral = vec4(0.95597, 0.11697, 0.09531, 0.58);
	vec4 violet = vec4(0.28744, 0.12744, 0.75294, 0.58);
	vec4 petrol = vec4(0.02217, 0.07421, 0.16203, 0.87);
	vec4 gold = vec4(1.0, 0.76052, 0.35640, 0.95);
	if (cut.x == 0.0) {
		float u = p.x - 1.6 * p.z + 2.08;
		float a = max(0.001, 0.55 * fwidth(u));
		vec4 c = mix(lagoon, coral, edge(u + 2.36, a));
		c = mix(c, honey, edge(u + 1.73, a));
		c = mix(c, lagoon, edge(u - 0.73, a));
		c = mix(c, honey, edge(u - 1.855, a));
		c = mix(c, violet, edge(u - 3.15, a));
		float trim = min(abs(u + 2.36), abs(u + 1.73));
		trim = min(trim, abs(u - 1.855));
		c = mix(c, gold, edge(0.037 - trim, a));
		float keel = p.z - (0.047 * p.x + 1.078);
		if (fine_detail) {
			c = mix(c, petrol, edge(0.015 - abs(keel), max(0.001, 0.55 * fwidth(keel))));
		}
		return mix(c, petrol, edge(0.030 - abs(u - 0.73), a));
	}
	float u = p.y / cut.w + 0.55 * p.x + 0.275;
	vec3 seams = vec3(1.595, 3.0075, 3.8975);
	if (cut.x == 2.0) {
		u = 3.0 * (p.y + 0.39 * p.x - 1.3884);
		seams = vec3(1.57, 3.05, 3.89);
	} else if (cut.x == 3.0) {
		u = 3.95 * p.z - 0.62 * p.x - 2.779;
		seams = vec3(1.4675, 3.14, 3.94);
	}
	float a = max(0.001, 0.55 * fwidth(u));
	vec4 c = mix(honey, lagoon, edge(u - seams.x, a));
	c = mix(c, coral, edge(u - seams.y, a));
	c = mix(c, violet, edge(u - seams.z, a));
	c = mix(c, gold, edge(0.031 - abs(u - seams.x), a));
	if (cut.x == 1.0) {
		float nose = p.x - 0.008 * p.y / cut.w + 1.308;
		float width = max(0.001, 0.55 * fwidth(nose));
		c = mix(c, petrol, edge(0.028 - abs(u - seams.y), a));
		c = mix(c, gold, edge(0.028 - abs(u - seams.z), a));
		c = mix(c, gold, edge(0.028 - nose, width));
		c = mix(c, petrol, edge(-nose, width));
	}
	return c;
}

vec4 finish(out float metal) {
	metal = 0.0;
	vec4 clear_film = vec4(0.995, 0.966, 0.874, 0.16);
	if (part == 3) { return clear_film; }
	if (part == 2) { return prisma(cloth); }
	bool crystal = part == 45;
	vec4 red = vec4(0.610496, 0.008568, 0.019382, part == 6 ? 1.0 : 0.50);
	vec4 panel = crystal ? clear_film : vec4(0.913099, 0.887923, 0.822786, 1.0);
	if (cut.x == 2.0) { return red; }
	float field = 1.0;
	float trim = 0.0;
	vec2 uv;
	if (cut.x == 1.0) {
		float span = cloth.y * 0.2 / cut.w;
		float a = max(0.0001, 0.55 * fwidth(span));
		field = edge(min(span - 0.508, 0.910 - span), a);
		trim = edge(min(span - 0.501, 0.916 - span), a) - field;
		uv = vec2(cloth.y * 1.355014 - 4.818428 * cut.w, cloth.x * 1.355014 + 0.612466);
		// V276 moves the i45 marks 18 mm outboard and 12 mm forward.
		if (crystal) { uv += vec2(-0.118399, 0.078933); }
	} else if (cut.x == 3.0) {
		uv = cloth.xz * 3.623188 - vec2(13.492754, 7.264493);
	} else {
		float a = max(0.0001, 0.55 * fwidth(cloth.x));
		field = edge(min(cloth.x - 0.639, 1.157 - cloth.x), a);
		uv = cloth.xy * 4.926108 - vec2(4.408867, 0.0);
	}
	float ink = clamp(trim + field * cross_mask(uv), 0.0, 1.0);
	vec3 pigment = vec3(0.008023, 0.008568, 0.009721);
	if (part == 44) {
		// Home and flight omit sky reflections on Compatibility. Keep a
		// diffuse share so chrome stays distinct from the black i45 stencil.
		metal = 0.65 * ink;
		pigment = vec3(0.88, 0.905, 0.94);
	}
	return mix(mix(red, panel, field), vec4(pigment, 1.0), ink);
}
