// Lit pit only. Use local metres so the grain stays fixed to the fuel.
shader_type spatial;
render_mode cull_disabled;

#include "res://render/world/engine_srgb.gdshaderinc"

uniform bool wood;
uniform float heat = 1.0;
uniform float exposure_value = 1.0;
uniform float visual_scale = 3.6;
varying vec3 local_m;
varying float facing_fire;

void vertex() {
	local_m = VERTEX * visual_scale;
	// Bounced light reaches inward slopes and stone tops most strongly.
	facing_fire = max(dot(NORMAL, normalize(vec3(0.0, 0.44, 0.0) - local_m)), 0.0);
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1.0,0.0)), f.x),
		mix(hash(i + vec2(0.0,1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = local_m.xz + local_m.y * vec2(0.63, 0.91);
	float footprint = length(fwidth(uv));
	float coarse = grain(uv * 24.0);
	float detail = 1.0 - smoothstep(0.003, 0.016, footprint);
	float fine = 0.5;
	if (detail > 0.0) {
		fine = mix(fine, grain(uv * 133.0 + coarse * 2.0), detail);
	}
	float r = length(local_m.xz);
	float ash = coarse * 0.58 + fine * 0.42;
	vec3 albedo;
	vec3 glow;
	if (wood) {
		float charred = 1.0 - smoothstep(0.09, 0.34, r + 0.14 * (ash - 0.5));
		float cracks = mix(0.14, 1.0 - smoothstep(0.012, 0.055, abs(ash - 0.48)), detail);
		float hot = charred * (0.085 + cracks * 0.54 + 0.23 * fine) * heat;
		albedo = mix(vec3(0.32,0.135,0.056), vec3(0.068,0.05,0.04), charred) * (0.45 + ash);
		glow = vec3(0.86,0.076,0.006) * hot + vec3(0.042, 0.008, 0.001) * (0.22 + facing_fire) * heat;
	} else {
		albedo = vec3(0.30,0.28,0.26) * (0.46 + ash);
		float bounce = 0.17 + 0.48 * local_m.y + 1.45 * facing_fire;
		glow = vec3(0.105, 0.032, 0.006) * bounce * (0.32 + ash) * heat;
	}
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	albedo = pow(albedo, vec3(2.2));
#endif
	ALBEDO = albedo;
	ROUGHNESS = 0.94;
	EMISSION = encode_lit_for_engine(glow / max(exposure_value, 1.0));
}
