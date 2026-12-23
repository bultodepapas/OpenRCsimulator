shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://render/world/steady_glow.gdshaderinc"
#include "flutter.gdshaderinc"

void vertex() {
	float t = atan(motion.y,motion.x);
	pigment = spectrum(INSTANCE_CUSTOM.z);
	float stroke, effort, bank;
	vec3 centre = flight(INSTANCE_CUSTOM,t,stroke,effort,bank);
	float p = INSTANCE_CUSTOM.y*TAU;
	float yaw = 0.78*sin(t+p*2.0) - 0.36*bank;
	float roll = bank + 0.095*effort*cos(stroke);
	vec3 v = VERTEX;
	float beat = 0.16;
	if (UV.x >= 0.0) {
		// Delayed tips and trailing edges, with a shorter downstroke.
		float phase = stroke - 0.54*UV.y + 0.21*v.y;
		float swing = sin(phase-0.19*sin(phase));
		beat += effort*(0.24 + 0.91*swing + 0.12*bank*sign(v.z));
		v.x += abs(v.z)*sin(beat);
		v.z *= cos(beat);
	}
	pulse = 0.93 + 0.13*sin(3.0*t+p) + 0.13*effort*cos(stroke);
	v.yz = mat2(vec2(cos(roll),sin(roll)),vec2(-sin(roll),cos(roll)))*v.yz;
	v.xz = mat2(vec2(cos(yaw),sin(yaw)),vec2(-sin(yaw),cos(yaw)))*v.xz;
	float taper = 1.0-0.23*smoothstep(1.36,1.95,abs(centre.z+0.22));
	VERTEX = centre + v*(0.073+0.081*INSTANCE_CUSTOM.w)*taper;
}

void fragment() {
	// Recover the angular coordinate of the fan without seams at the veins.
	float r = UV.y;
	float u = max(0.0, UV.x)/max(0.001,r);
	float detail = 1.0-smoothstep(0.033,0.16,fwidth(r));
	float ray = fract(u*7.0);
	float vein = smoothstep(0.015,0.14,min(ray,1.0-ray));
	float edge = 1.0-smoothstep(0.73,0.81,r);
	float pearl = 1.0-smoothstep(0.038,0.085,length(vec2((ray-0.5)*0.37,r-0.88)));
	vec3 ink = vec3(0.012,0.005,0.049);
	vec3 silk = mix(pigment.brg+0.14,pigment,smoothstep(0.05,0.57,r));
	vec3 wing = mix(ink,silk*mix(1.48,0.74+0.9*vein,detail),edge);
	wing += pearl*(0.65+pigment)*(0.22+0.78*detail) + smoothstep(0.93,1.0,r)*pigment*0.48;
	// A dark pupil, gold iris and pinprick highlight on each lobe.
	vec2 eye = (vec2(u,r)-vec2(0.5,0.59))*vec2(1.17,1.0);
	float dist = length(eye);
	vec3 motif = mix(wing,ink,1.0-smoothstep(0.15,0.19,dist));
	motif += vec3(1.5,0.96,0.26)*(1.0-smoothstep(0.015,0.046,abs(dist-0.112)));
	motif += vec3(1.7)*(1.0-smoothstep(0.015,0.055,length(eye-vec2(0.025,0.03))));
	ALBEDO = steady_unshaded(UV.x < 0.0 ? ink : mix(wing,motif,detail)*pulse);
}
