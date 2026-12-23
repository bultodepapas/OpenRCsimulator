shader_type spatial;
render_mode cull_disabled, depth_draw_never;
#include "res://render/world/steady_glow.gdshaderinc"
#include "pond.gdshaderinc"
varying vec3 point;
varying vec2 pool;

void vertex() {
	pool = VERTEX.xz;
	vec3 up = vec3(0.0,1.0,0.0);
	if (reactor) {
		vec3 sample_wave = coolant_wave(pool);
		VERTEX.y = sample_wave.x;
		up = normalize(vec3(-sample_wave.y,1.0,-sample_wave.z));
	} else {
		VERTEX.y = wave(pool);
	}
	point = pond_basis * VERTEX;
	VERTEX = point;
	NORMAL = pond_basis * up;
}

void fragment() {
	// Squared radii of Histórico's envelope at 1/32-length stations.
	const float profile[33] = {0.00000, 0.04385, 0.08167, 0.11539, 0.14439, 0.16757, 0.18724, 0.20279, 0.21583, 0.22679, 0.23205, 0.23744, 0.23880, 0.23867, 0.23847, 0.23803, 0.23564, 0.23108, 0.22582, 0.21892, 0.20982, 0.19907, 0.18573, 0.16962, 0.15209, 0.13195, 0.11013, 0.08694, 0.06361, 0.04127, 0.02226, 0.00717, 0.00041};
	float station = (point.z+2.56022)*6.4;
	int i = clamp(int(station),0,31);
	float inside = mix(profile[i],profile[i+1],fract(station)) - dot(point.xy,point.xy);
	if (station < 0.0 || station > 32.0 || inside < 0.0) { discard; }
	float edge = 1.0 - smoothstep(0.0,0.015,inside);
	if (reactor) {
		float t = atan(motion.y,motion.x);
		float energy = turbulence();
		vec2 stream = pool + coolant_flow.xy*vec2(0.09,0.28);
		float eddy = 0.5 + 0.5*sin(stream.y*9.0 + 2.8*sin(stream.x*8.0 + t) + motion.z);
		// Small expanding rings where bubbles break the free surface.
		vec2 cell = floor(pool*3.5);
		float seed = fract(dot(cell,vec2(0.378,0.754)));
		float age = fract(seed + 3.0*t/TAU);
		vec2 delta = fract(pool*3.5)-0.5 + 0.11*vec2(sin(t+seed*TAU),cos(t+seed*TAU));
		float pop = (1.0-smoothstep(0.0,0.055,abs(length(delta)-age*0.36)))*(1.0-age);
		ALBEDO = mix(vec3(0.03,0.42,0.001),vec3(0.19,0.82,0.003),eddy);
		vec3 glow = ALBEDO*0.95 + vec3(0.6,1.0,0.12)*(edge*(1.0+energy)+pop);
		float fresnel = pow(1.0-clamp(abs(dot(normalize(NORMAL),VIEW)),0.0,1.0),4.0);
		EMISSION = steady_glow(glow + vec3(0.22,0.39,0.12)*fresnel);
		ROUGHNESS = 0.095+energy*0.13;
	} else {
		float ripple = length(pool - vec2(0.055*motion.z,0.23*motion.y));
		float rings = sin(64.0*ripple-TAU*motion.w*4.0);
		vec3 water = mix(vec3(0.004,0.29,0.48),vec3(0.05,0.9,0.76),0.45 + 0.35*sin(pool.y*5.0+motion.z));
		if (fine_detail) {
			water += caustic(pool)*0.3 + vec3(0.42,0.9,0.84)*smoothstep(0.88,1.0,rings)*(1.0-smoothstep(0.3,0.67,ripple));
		}
		ALBEDO = water + edge*0.48;
		EMISSION = daylight_lift(ALBEDO*0.31);
		ROUGHNESS = 0.23;
	}
	ALPHA = 0.67 + edge*0.25;
}
