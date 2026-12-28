// Sprint 460 · Marea Eléctrica. The original enamel colours are face masks.
// Glass, blades, steel and the automatic shaft blur retain their own finishes.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform mat4 paint_to_model;
uniform int part;
uniform bool fine_detail = true;
varying vec3 mm;

const vec3 INK = vec3(0.004, 0.008, 0.034);
const vec3 INDIGO = vec3(0.066, 0.007, 0.38);
const vec3 BLUE = vec3(0.009, 0.073, 0.93);
const vec3 SURF = vec3(0.005, 0.88, 0.92);
const vec3 CITRON = vec3(0.65, 1.0, 0.005);
const vec3 PEARL = vec3(0.93, 0.99, 1.0);

void vertex() {
	mm = (paint_to_model * vec4(VERTEX, 1.0)).xyz * 1000.0;
}

// Analytic edges fade with distance, including at the oblique onboard angle.
float edge(float d) {
	float aa = max(0.035, 0.6 * fwidth(d));
	return smoothstep(-aa, aa, d);
}

vec3 stripe(vec3 base, float spine, float amount) {
	vec3 lined = mix(base, INK, edge(11.0-abs(spine)) * amount);
	lined = mix(lined, CITRON, edge(6.5-abs(spine)) * amount);
	return mix(lined, SURF, edge(1.7-abs(spine-14.0)) * amount);
}

void fragment() {
	float x = mm.x;
	float s = 147.2 - mm.z;
	float z = mm.y;
	float beam = abs(x);
	// Use broad thresholds so both linear and sRGB vertex colours classify alike.
	bool enamel = COLOR.r > 0.65 && COLOR.b < 0.45;
	bool white = COLOR.r > 0.65 && COLOR.b > 0.65;
	bool mint = COLOR.r < 0.25 && COLOR.g > 0.38;
	vec3 coat = white ? PEARL : (mint ? SURF : INK);
	// Wrap the factory waterline stripes into the same side graphic. Keep the
	// raised number plates, gunwale edging and stern reflectors separate.
	float deck = 36.0 + 6.0*s/460.0;
	bool side = part == 1 && s > -0.04 && deck-z > 4.1 && (s > 61.0 || z > 15.0);
	enamel = enamel || (side && (white || mint));
	if (enamel) {
		coat = BLUE;
		if (part == 1) {
			// Fold one lightning stroke across the gunwale. Both flanks read
			// towards the bow. The stroke cuts back twice along the deck.
			float q = beam + max(0.0, deck-z);
			float bolt = s + 2.9*q - 7.6*max(q-36.0, 0.0)
				+ 8.4*max(q-55.0, 0.0) - 1.9*max(q-67.0, 0.0);
			coat = mix(INDIGO, BLUE, smoothstep(40.0, 280.0, s));
			coat = mix(coat, INK, edge(bolt-309.0));
			coat = mix(coat, SURF, edge(bolt-322.0));
			coat = mix(coat, INK, edge(bolt-346.0));
			coat = mix(coat, CITRON, edge(bolt-356.0));
			// Three raked cuts aft of the cyan leading edge.
			for (int i = 0; i < 3; i++) {
				float mark = abs(bolt - (282.0 - 20.0*float(i)));
				coat = mix(coat, PEARL, edge(5.0-mark) * edge(q-66.0));
			}
			if (fine_detail) {
				vec2 grid = vec2(s + 0.52*z, z) / 8.0;
				vec2 footprint = fwidth(grid);
				float fade = 1.0 - smoothstep(0.28, 0.85, max(footprint.x, footprint.y));
				float flag = mod(floor(grid.x) + floor(grid.y), 2.0);
				float tail = (1.0-smoothstep(56.0, 137.0, s)) * edge(q-69.0);
				coat = mix(coat, INK, flag * fade * tail * 0.79);
				coat = mix(coat, SURF, edge(1.6-abs(bolt-299.0)));
			}
			// Carry the canopy stripe over the transom deck and taper it into the bow plate.
			float spine = x + 5.5 + 0.05*(s-150.0);
			float on_deck = edge(z-deck+1.0) * (1.0-smoothstep(324.0, 340.0, s));
			coat = stripe(coat, spine, on_deck);
		} else if (part == 2) {
			// Offset centre stripe keeps port and starboard distinguishable.
			float spine = x + 5.5 + 0.05*(s-150.0);
			coat = mix(INDIGO, BLUE, smoothstep(45.0, 210.0, s));
			coat = stripe(coat, spine, 1.0);
		}
	}
	ALBEDO = coat;
	METALLIC = enamel ? 0.23 : 0.09;
	ROUGHNESS = enamel ? 0.245 : 0.33;
	CLEARCOAT = fine_detail ? 0.44 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.18;
}
