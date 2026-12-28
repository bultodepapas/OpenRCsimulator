shader_type spatial;
render_mode shadows_disabled;

// A second pass over the actual hull follows the chines and the painted deck
// across material boundaries. All distances are in model metres.
uniform vec3 contact;
uniform float severity;
varying vec3 offset_m;

void vertex() {
	offset_m = VERTEX - contact;
	VERTEX += NORMAL * 0.00025;
}

void fragment() {
	// Scrapes travel along the hull and climb the transom on keel strikes.
	vec3 reach = mix(vec3(0.027, 0.025, 0.043), vec3(0.095, 0.064, 0.105), sqrt(severity));
	vec3 q = offset_m / reach;
	float r2 = dot(q, q);
	if (r2 > 1.0) {
		discard;
	}
	float along = offset_m.z + offset_m.x * 0.33;
	float across = offset_m.y + offset_m.x * 0.59 - along * 0.17;
	float groove = across * 1100.0 + sin(along * 134.0) * 0.26;
	float fibers = sin(groove) * 0.45 + sin(groove * 1.62 + along * 54.0) * 0.31;
	float abrasion = fibers + 0.21 * sin(along * 370.0 + groove * 0.12) - r2;
	if (abrasion < -0.22) {
		discard;
	}
	// A dark groove with chipped gelcoat on one lip.
	ALBEDO = mix(vec3(0.041, 0.031, 0.024), vec3(0.83, 0.74, 0.57),
			smoothstep(0.02, 0.23, abrasion));
	ROUGHNESS = 0.87;
}
