// Shared by the Big Gasser finishes that draw their design on the airframe. Lengths are model metres.
// The game mirrors the real sky on every renderer, so nothing here paints a reflection.
uniform mat4 paint_to_model; // each articulated mesh keeps its own transform
uniform int part = 0; // fuselage, wing, stabilizer, fin, cowl, wheel pants
uniform bool fine_detail = true;
uniform sampler2D decals : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

varying vec3 rest;
varying vec3 face;
varying flat float mirrored;

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	face = normalize(mat3(paint_to_model) * NORMAL);
	mirrored = determinant(mat3(MODEL_MATRIX)) < 0.0 ? 1.0 : 0.0;
}

// Compatibility reads ALBEDO as sRGB, High and Mobile as light. A `source_color` uniform fits both; a number written
// in the code does not. Pass such a number, given as light, through lin().
vec3 lin(vec3 light) { return OUTPUT_IS_SRGB ? pow(light, vec3(1.0 / 2.2)) : light; }

// Cowl and wheel pants are moulded shells with a modelled inner wall, bare like the rest of the inside.
bool inner_wall() {
	if (part < 4) return false;
	vec2 out_from_axis = rest.xy - (part == 4 ? vec2(0.0, 0.042) : vec2(0.253 * sign(rest.x), -0.26));
	return dot(out_from_axis, face.xy) < -0.25 * length(out_from_axis);
}

// True on painted skin. The right wheel pant is a mirrored copy: once culling is off, the engine reads it inside out.
bool outer_face(bool front, inout vec3 normal) {
	if (mirrored > 0.5) normal = -normal;
	return front != (mirrored > 0.5) && !inner_wall();
}

// Servo bays and hatches are open: their far walls show the unlit inside of the skin, never the sky.
vec3 inside() { return lin(vec3(0.050, 0.043, 0.034)); }

// The upper covering laps 4 mm under the leading edge. Wing and stabilizer are symmetric and flat, so height alone
// separates the two sides; vertex normals would step from triangle to triangle there. 1 above, 0 below.
float upper_side() {
	if (part == 1) return step(-0.004, rest.y);
	if (part == 2) return step(0.157, rest.y);
	return step(0.0, face.y);
}

// The fin and stabilizer are flat plates whose vertex normals lean at the hinge. Straighten the plate, keep its edges.
vec3 plate(vec3 n, vec3 vertex) {
	vec3 flat_n = normalize(cross(dFdx(vertex), dFdy(vertex)));
	flat_n *= sign(dot(flat_n, n));
	return normalize(mix(n, flat_n, smoothstep(0.72, 0.9, dot(n, flat_n))));
}

float hash1(vec2 cell) { return fract(dot(cell, vec2(0.38197, 0.71803)) + 0.5 * fract(dot(cell, vec2(0.1373, 0.2719)))); }

// Bend a view-space normal by a surface gradient, given as screen derivatives of the height.
// Take the slope of a tilted sheet analytically (uv never jumps), or each seam sparkles in the distance.
vec3 bend(vec3 n, vec3 vertex, vec2 dh) {
	vec3 dx = dFdx(vertex);
	vec3 dy = dFdy(vertex);
	vec3 a = cross(dy, n);
	vec3 b = cross(n, dx);
	float det = dot(dx, a);
	return normalize(n - (a * dh.x + b * dh.y) * sign(det) / max(abs(det), 1e-10));
}

vec2 on_screen(vec2 slope, vec2 uv) { return vec2(dot(slope, dFdx(uv)), dot(slope, dFdy(uv))); }

// 2x2 twill, one tow = `tow` metres (3K cloth: 0.002 to 0.0025). xy: slope of the round tow, z: +1 warp, -1 weft.
// Gone before a tow is two pixels wide, so it cannot beat against the screen.
vec3 twill(vec2 uv, float tow) {
	vec2 q = uv / tow;
	vec2 wide = fwidth(q);
	float seen = 1.0 - smoothstep(0.22, 0.5, max(wide.x, wide.y));
	vec2 f = fract(q) - 0.5;
	float warp = step(mod(floor(q.x) - floor(q.y), 4.0), 1.5);
	return vec3(f.x * warp, f.y * (1.0 - warp), 2.0 * warp - 1.0) * seen;
}
