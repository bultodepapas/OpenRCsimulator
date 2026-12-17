uniform vec4 motion = vec4(1.0,0.0,0.0,0.0);
uniform mat3 pond_basis = mat3(1.0);
uniform bool fine_detail = true;

float wave(vec2 p) {
	return -0.076 + 0.018 * sin(5.0*p.y + TAU*motion.w*2.0)
		+ 0.009 * sin(9.0*p.x - 3.0*p.y - TAU*motion.w*3.0);
}

vec3 caustic(vec2 p) {
	float u = TAU*motion.w;
	vec2 flow = 11.0*p + vec2(motion.y, motion.z);
	float lace = abs(sin(flow.x + sin(flow.y + u)) + cos(flow.y*1.5 + sin(flow.x - u)));
	return vec3(0.17,0.83,0.76) * (1.0-smoothstep(0.0,0.26,lace));
}
