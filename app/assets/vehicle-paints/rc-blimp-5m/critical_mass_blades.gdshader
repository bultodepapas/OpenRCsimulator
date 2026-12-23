shader_type spatial;
render_mode cull_disabled;
#include "res://render/world/steady_glow.gdshaderinc"

uniform bool fine_detail = true;
varying vec3 blade;

void vertex() {
	blade = VERTEX;
}

void fragment() {
	// The lateral shaft is smaller and spins around X. All four blade
	// meshes have their origins at the shaft and minimal axial thickness.
	float radius = length(blade);
	float edge = smoothstep(0.056,0.061,radius);
	float band = 1.0-smoothstep(0.002,0.0035,abs(radius-0.043));
	float chrome = smoothstep(0.0,0.35,1.0-abs(dot(NORMAL,VIEW)));
	vec3 alloy = mix(vec3(0.13,0.18,0.19),vec3(0.68,0.83,0.86),chrome);
	if (fine_detail) {
		alloy *= 0.92 + 0.08*sin(radius*3800.0);
	}
	ALBEDO = mix(alloy,vec3(0.012,0.022,0.018),edge);
	float amber = 1.0-smoothstep(0.001,0.0025,abs(radius-0.062));
	EMISSION = steady_glow(vec3(0.28,1.0,0.008)*(1.6*band + 0.18*edge) + vec3(1.0,0.37,0.003)*amber)
		+ daylight_lift(alloy*0.19*(1.0-edge));
	METALLIC = 0.9-0.6*edge;
	ROUGHNESS = 0.21+0.17*edge;
}
