// The finite tyre gap is the larger of the tread and end-cap gaps.
// Each is convex along the segment. Its minimum, or the crossing between
// the two minima, gives the deepest contact. All dimensions are metres.
vec2 tyre_gap(vec3 delta, vec3 segment, vec4 tyre, vec4 axle) {
	float axial = dot(delta, axle.xyz);
	float travel = dot(segment, axle.xyz);
	vec3 radial = delta - axle.xyz * axial;
	vec3 step_r = segment - axle.xyz * travel;
	float t = clamp(-dot(radial, step_r) / max(dot(step_r, step_r), 1e-12), 0.0, 1.0);
	vec3 p = radial + step_r * t;
	float x = axial + travel * t;
	float rim = length(p) - tyre.w;
	float cap = abs(x) - axle.w;
	if (rim >= cap || abs(travel) < 1e-7) return vec2(max(rim, cap), x);

	float u = clamp(-axial / travel, 0.0, 1.0);
	vec3 q = radial + step_r * u;
	float y = axial + travel * u;
	float end_cap = abs(y) - axle.w;
	if (length(q) - tyre.w <= end_cap) return vec2(end_cap, y);

	// Between t and u the cap distance is linear. Solve |radial|² =
	// (radius + cap)² in Bernstein form, using the stable root on each side.
	float r0 = tyre.w + cap;
	float r1 = tyre.w + end_cap;
	float a = max(r0 * r0 - dot(p, p), 0.0);
	float b = dot(p, q) - r0 * r1;
	float c = max(dot(q, q) - r1 * r1, 0.0);
	float d = sqrt(b * b + a * c);
	float blend = b >= 0.0 ? a / max(a + b + d, 1e-16) : (d - b) / max(c + d - b, 1e-16);
	return vec2(mix(cap, end_cap, blend), mix(x, y, blend));
}

// Test a radius in the flower's own plane towards the closest point on
// the finite tyre. An edge-on head has almost no span across the sidewall.
// Preserve the unprojected normal even for tilted stalks between rollers.
vec2 flower_gap(vec3 tip_delta, vec4 head, vec4 tyre, vec4 axle) {
	vec3 rim = tip_delta - head.xyz * (0.27 * head.w);
	float x = dot(rim, axle.xyz);
	vec3 radial = rim - axle.xyz * x;
	vec3 away = radial * max(0.0, 1.0 - tyre.w / max(length(radial), 1e-7))
		+ axle.xyz * (x - clamp(x, -axle.w, axle.w));
	vec3 tangent = away - head.xyz * dot(away, head.xyz);
	vec3 edge = rim - tangent * (head.w / max(length(tangent), 1e-6));
	return tyre_gap(tip_delta, edge - tip_delta, tyre, axle);
}

vec4 brush(vec3 root, vec3 joint, vec3 tip, float reach, bool straight,
		vec2 shoulder, vec4 head, vec4 tyre, vec4 axle) {
	vec3 delta = root - tyre.xyz;
	// Bound the actual leaf, including its LOD fade, before either segment test.
	float bound = reach + tyre.w + 0.040;
	if (dot(delta, delta) > bound * bound || abs(dot(delta, axle.xyz)) > reach + axle.w + 0.021) {
		return vec4(0.0);
	}
	vec2 nearest = tyre_gap(delta, straight ? tip : joint, tyre, axle);
	if (!straight) {
		vec2 upper = tyre_gap(delta + joint, tip - joint, tyre, axle);
		if (upper.x < nearest.x) nearest = upper;
	}
	// Rosette leaves are widest at the joint, basal triangles at the root.
	if (dot(shoulder, shoulder) > 0.0 && nearest.x > -0.003) {
		vec3 span = vec3(shoulder.x, 0.0, shoulder.y);
		vec3 centre = straight ? delta : delta + joint;
		vec2 edge = tyre_gap(centre - span, 2.0 * span, tyre, axle);
		if (edge.x < nearest.x) nearest = edge;
	}
	if (head.w > 0.0 && nearest.x > -0.003 && nearest.x < head.w * 1.04 + 0.021) {
		vec2 petals = flower_gap(delta + tip, head, tyre, axle);
		if (petals.x < nearest.x) nearest = petals;
	}
	float touch = 1.0 - smoothstep(-0.003, 0.002, nearest.x);
	// Keep pressure at the centre while reversing the lateral bend smoothly.
	float band = 0.25 * axle.w;
	float side = 2.0 * smoothstep(-band, band, nearest.y) - 1.0;
	float shade = 1.0 - smoothstep(0.0, 0.021, nearest.x);
	return vec4(axle.xz * (side * touch), shade, touch);
}

// Collapse the straight lower run onto the front roller. Clamping the projection
// retains the rounded ends. Project each leaf point so tilted tips can enter the run.
vec4 belt_brush(vec3 root, vec3 joint, vec3 tip, float reach, bool straight, vec2 shoulder, vec4 head,
		vec4 front, vec4 rear, vec4 axle) {
	vec3 offset = root - front.xyz;
	if (abs(dot(offset, axle.xyz)) > reach + axle.w + 0.021) return vec4(0.0);
	vec3 run = rear.xyz - front.xyz;
	vec3 along = run / max(dot(run, run), 1e-10);
	float start = dot(offset, along);
	float at = clamp(start, 0.0, 1.0);
	vec3 base = offset - run * at;
	float bound = reach + front.w + 0.040;
	if (dot(base, base) > bound * bound) return vec4(0.0);
	tip -= run * (clamp(start + dot(tip, along), 0.0, 1.0) - at);
	if (!straight) joint -= run * (clamp(start + dot(joint, along), 0.0, 1.0) - at);
	return brush(base, joint, tip, reach, straight, shoulder, head, vec4(0.0, 0.0, 0.0, front.w), axle);
}
