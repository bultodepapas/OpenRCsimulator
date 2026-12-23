shader_type spatial;
render_mode specular_schlick_ggx;
#include "res://render/world/steady_glow.gdshaderinc"

// The green shell is translucent. A second, recessed pattern seen through
// it gives the six cells parallax without a screen copy or extra meshes.
uniform bool fine_detail = true;
varying vec3 mm;
varying vec3 local_view;

void vertex() {
	mm = VERTEX * 1000.0;
	local_view = -VERTEX - transpose(mat3(MODELVIEW_MATRIX)) * MODELVIEW_MATRIX[3].xyz;
}

void fragment() {
	float incidence = clamp(dot(VIEW, normalize(NORMAL)), 0.0, 1.0);
	float rim = pow(1.0 - incidence, 3.0);
	vec3 core = mm - normalize(local_view) * 3.4;
	float pitch = (core.z + 34.5) / 12.1;
	float cell = abs(fract(pitch) - 0.5);
	float aa = min(0.25, fwidth(pitch) * 0.5);
	float ribs = smoothstep(0.405 - aa, 0.46 + aa, cell);
	float plasma = 0.44 + 0.32 * cos(core.x * 0.45 + core.y * 0.57 + sin(core.z * 0.37));
	if (fine_detail) {
		float vein = core.y + core.x + sin(core.z * 0.29) * 2.1;
		plasma += 0.115 * sin(vein * 2.8) * (1.0 - smoothstep(0.25, 1.2, fwidth(vein)));
	}
	vec3 color = mix(vec3(0.001, 0.24, 0.088), vec3(0.048, 1.0, 0.026), plasma);
	color = mix(color, vec3(0.006, 0.095, 0.042), ribs);
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(color) : color;
	EMISSION = steady_glow(color * (0.58 + 0.26 * plasma) + vec3(0.1, 0.84, 0.52) * rim);
	ROUGHNESS = 0.115;
	CLEARCOAT = 0.88;
	CLEARCOAT_ROUGHNESS = 0.075;
	ALPHA = clamp(0.55 + 0.19 * plasma + 0.27 * ribs + 0.35 * rim, 0.4, 0.95);
}
