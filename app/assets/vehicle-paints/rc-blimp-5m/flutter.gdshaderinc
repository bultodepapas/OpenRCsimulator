// Instance data stores longitudinal station, phase, hue and size.
// Every harmonic repeats on the accepted six-second paint clock.
uniform vec4 motion = vec4(1.0,0.0,0.0,0.0);
varying vec3 pigment;
varying float pulse;

// Flight and halo sample the same position. Integer harmonics keep the
// path and its velocity continuous across the atan wrap and clock reset.
vec3 flight(vec4 seed, float t, out float stroke, out float effort, out float bank) {
	float p = seed.y * TAU;
	float q = seed.w * TAU;
	float direction = seed.z < 0.5 ? -1.0 : 1.0;
	float climb = 2.0*t + p;
	float glide = smoothstep(0.49,0.94,sin(climb+q));
	effort = 1.0-0.91*glide;
	// Small butterflies flutter faster. Ease the cadence as the wings open.
	float beats = 25.0-floor(seed.w*7.0);
	stroke = t*beats + p*3.0 + 1.75*cos(climb+q) + 0.63*sin(4.0*t+p);
	float turn = (1.0+step(0.57,seed.w))*t + p + 0.45*sin(climb+q);
	float travel = 0.22 + 0.085*seed.z;
	float station = 3.78*(seed.x-0.55);
	float end = smoothstep(1.18,1.97,abs(station+0.22));
	float z = station + travel*(1.0-0.64*end)*sin(turn);
	bank = cos(turn)*(0.88-0.24*glide);
	float a = p + direction*t + 0.48*sin(3.0*t+q);
	float radius = (0.222-0.041*(z+0.26)*(z+0.26))*(0.86+0.14*cos(climb-q));
	float lift = 0.063*sin(climb+q-0.85) - 0.011*effort*cos(stroke);
	return vec3(radius*cos(a),radius*sin(a)+lift*(1.0-0.54*end),z);
}

vec3 spectrum(float hue) {
	vec3 color = 0.5 + 0.5*cos(TAU*(hue + vec3(0.0,0.667,0.333)));
	return color*color;
}
