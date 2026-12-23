shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
#include "res://render/world/steady_glow.gdshaderinc"
#include "flutter.gdshaderinc"

void vertex() {
	float t = atan(motion.y,motion.x);
	pigment = spectrum(INSTANCE_CUSTOM.z);
	pulse = 0.78 + 0.22*sin(3.0*t + INSTANCE_CUSTOM.y*TAU);
	float stroke, effort, bank;
	vec3 centre = flight(INSTANCE_CUSTOM,t,stroke,effort,bank);
	pulse += 0.11*effort*cos(stroke);
	vec3 eye = (MODELVIEW_MATRIX * vec4(centre,1.0)).xyz;
	eye.xy += VERTEX.xy * (0.21+0.23*INSTANCE_CUSTOM.w);
	POSITION = PROJECTION_MATRIX * vec4(eye,1.0);
}

void fragment() {
	vec2 d = UV*2.0-1.0;
	float falloff = max(0.0,1.0-dot(d,d));
	ALBEDO = steady_unshaded(pigment);
	ALPHA = 0.47*pulse*falloff*falloff*falloff;
}
