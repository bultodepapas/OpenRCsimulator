uniform vec3 cloth_points[45];
uniform vec2 cloth_phase = vec2(0.0);
uniform float cloth_energy = 0.0;

vec3 cloth(vec2 uv) {
	vec2 cell = clamp(uv, vec2(0.0), vec2(1.0)) * vec2(8.0, 4.0);
	ivec2 i = min(ivec2(floor(cell)), ivec2(7, 3));
	vec2 f = cell - vec2(i);
	int n = i.y * 9 + i.x;
	vec3 p = mix(mix(cloth_points[n], cloth_points[n+1], f.x),
		mix(cloth_points[n+9], cloth_points[n+10], f.x), f.y);
	// Small detail only; the 2D surface owns the silhouette and attachment.
	float clearance = smoothstep(0.065, 0.13, length(p.xz - vec2(-0.06, 0.0)));
	p.z += clearance * uv.x * uv.x * cloth_energy * 0.004 *
		(sin(uv.x*39.0 + uv.y*13.0 - cloth_phase.x) + 0.45*sin(uv.x*67.0-uv.y*17.0-cloth_phase.y));
	return p;
}
