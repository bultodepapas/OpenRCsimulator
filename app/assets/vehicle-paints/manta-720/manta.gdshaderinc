// Rest space in millimetres. Hull enamels 01..05 include relief graphics,
// so paint across their seams and pick out the cast lettering separately.
uniform mat4 paint_to_model;
uniform int part;
uniform bool fine_detail = true;
varying vec3 mm;

void vertex() {
	mm = (paint_to_model * vec4(VERTEX, 1.0)).xyz * 1000.0;
}

bool wing(vec3 p) {
	return p.y > 105.0 && p.z > 195.0;
}

bool tail_panel(vec3 p) {
	return wing(p) || (p.y > 49.0 && p.z > 100.0 && abs(p.x) > 96.0);
}

bool fin_number(vec3 p) {
	return part == 3 && abs(p.y - 78.0) < 21.0 && abs(p.z - 213.0) < 36.0
			&& abs(abs(p.x) - 113.0) < 13.0;
}

bool wordmark(vec3 p) {
	return part == 5 && (wing(p) || (abs(p.x) > 158.0 && abs(p.z) < 65.0 && p.y < 18.0));
}

float coverage(float distance_mm, float aa) {
	return 1.0 - smoothstep(-aa, aa, distance_mm);
}
