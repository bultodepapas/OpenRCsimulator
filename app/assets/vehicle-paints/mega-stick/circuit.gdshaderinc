// Original heat-shrink schemes. Rest coordinates in metres relative to thrust height.
// Single and double wing panels share their marks with the moving trailing edge.
uniform mat4 paint_to_model;
uniform int part = 0;
uniform bool fine_detail = true;
varying vec3 rest;
varying float underside;

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	underside = (mat3(paint_to_model) * NORMAL).y;
}

float band(float d, float half_width, float aa) {
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(d));
}

vec4 scheme(bool front) {
	vec3 navy = vec3(0.008, 0.022, 0.066);
	vec3 ivory = vec3(0.94, 0.94, 0.83);
	vec3 orange = vec3(1.0, 0.105, 0.009);
	bool solar = part == 1;
	vec3 base = solar ? vec3(1.0, 0.53, 0.012) : vec3(0.012, 0.19, 0.65);
	vec3 accent = solar ? navy : ivory;
	float x = abs(rest.x);
	float z = rest.z;
	bool tail = z > 0.86;
	bool wing = x > 0.078 && z < 0.62;
	bool plane = wing || (tail && x > 0.032);
	// The asymmetric underside bars distinguish a bank from inverted flight.
	bool belly = plane && (front ? underside : -underside) < -0.4;
	float span = tail ? 0.26 : 0.74;
	float scale = tail ? 0.43 : 1.0;
	float sweep = solar ? -0.38 : 0.68;
	float along = (x - span + sweep * (z - (tail ? 1.06 : 0.17))) / scale;
	float side = rest.y - 0.029 * z;
	float d = plane ? along : (tail ? (rest.y - 0.162 + 0.52 * (z - 1.10)) * 2.8 : side * 4.8);
	float aa = max(fwidth(d) * 0.6, 0.0004);
	float stripe = band(d, 0.083, aa);
	float trim = band(d - 0.135, 0.027, aa);
	if (fine_detail) {
		trim = max(trim, band(d + 0.115, 0.009, aa) * (1.0 - smoothstep(0.008, 0.028, aa)));
	}
	float tip = smoothstep(0.24 - aa, 0.24 + aa, d);
	vec3 paint = mix(base, accent, stripe);
	paint = mix(paint, orange, trim);
	paint = mix(paint, solar ? orange : navy, tip);
	float mask = max(max(stripe, trim), tip);
	float width = max(fwidth(x) * 0.6, 0.0004);
	float bars = band(x - span, 0.078 * scale, width);
	if (rest.x > 0.0) {
		bars = max(bars, band(x - span + 0.21 * scale, 0.047 * scale, width));
	}
	if (belly) {
		paint = mix(navy, ivory, bars);
		mask = 1.0;
	}
	return vec4(paint, mix(plane ? 0.54 : 0.79, 1.0, mask));
}
