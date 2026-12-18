uniform vec4 motion = vec4(1.0,0.0,0.0,0.0);
uniform mat3 pond_basis = mat3(1.0);
uniform bool fine_detail = true;

uniform bool reactor = false;

// Surface-frame slope rates in X/Z and volume-corrected height in metres.
uniform vec3 coolant_flow = vec3(0.0,0.0,0.145);

float turbulence() {
	return smoothstep(0.015,0.54,length(coolant_flow.xy));
}

// Height and its analytical derivatives. Secondary standing waves respond
// to the signed surge rate and decay with it. Only fine ripples persist.
vec3 coolant_wave(vec2 p) {
	vec2 drive = clamp(coolant_flow.xy,vec2(-0.66),vec2(0.66));
	float energy = turbulence();
	float t = TAU*motion.w;
	vec2 phase = vec2(5.0*p.y+2.0*t,9.0*p.x-3.0*p.y-3.0*t);
	vec2 amp = vec2(0.0035,0.002) + energy*vec2(0.009,0.005);
	vec2 slope = amp*cos(phase);
	vec2 modes = vec2(6.8*p.x,2.1*(p.y+0.22));
	vec2 scale = drive*vec2(0.019,0.046);
	float height = coolant_flow.z + dot(scale,sin(modes)) + dot(amp,sin(phase));
	vec2 gradient = scale*vec2(6.8,2.1)*cos(modes)
		+ vec2(9.0*slope.y,5.0*slope.x-3.0*slope.y);
	return vec3(height,gradient);
}

float wave(vec2 p) {
	if (reactor) { return coolant_wave(p).x; }
	return -0.076 + 0.018 * sin(5.0*p.y + TAU*motion.w*2.0)
		+ 0.009 * sin(9.0*p.x - 3.0*p.y - TAU*motion.w*3.0);
}

vec3 caustic(vec2 p) {
	float u = TAU*motion.w;
	vec2 flow = 11.0*p + vec2(motion.y, motion.z);
	float lace = abs(sin(flow.x + sin(flow.y + u)) + cos(flow.y*1.5 + sin(flow.x - u)));
	return vec3(0.17,0.83,0.76) * (1.0-smoothstep(0.0,0.26,lace));
}
