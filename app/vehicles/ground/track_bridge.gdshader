// Club crossover. In local metres the deck runs along X, with its top at Y=0.
shader_type spatial;
render_mode cull_back;

uniform sampler2D timber : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float lane_half_width = 1.6;
uniform float half_span = 4.3;
uniform vec3 steel : source_color = vec3(0.26, 0.305, 0.32);
uniform vec3 amber : source_color = vec3(0.98, 0.56, 0.095);
uniform vec3 chalk : source_color = vec3(0.92, 0.85, 0.67);
uniform vec3 clay : source_color = vec3(0.57, 0.32, 0.18);
#include "res://render/wheel_impressions.gdshaderinc"
varying vec2 deck_xz;
varying vec3 local;
varying flat vec3 face;
varying flat vec3 part;

void vertex() {
	local = VERTEX;
	deck_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	face = NORMAL;
	part = COLOR.rgb;
}

void fragment() {
	vec3 p = local;
	vec3 pixel = max(fwidth(p), vec3(0.0003));
	float across = abs(p.z);
	float station = (p.x + half_span) * 5.0;
	float plank = floor(station);
	float joint = abs(fract(station + 0.5) - 0.5) * 0.20;
	// Adjacent boards use different regions of the Club's CC0 Wood050 tile.
	// Take derivatives before the per-board offset so the grain stays sharp.
	vec2 uv = (abs(face.y) > 0.5 ? p.zx : (abs(face.z) > 0.5 ? p.yx : p.zy)) / 0.8;
	vec3 grain = textureGrad(timber, uv + fract(plank * vec2(0.373, 0.719)),
		dFdx(uv), dFdy(uv)).rgb;
	if (part.r + part.b < 0.5 && face.y > 0.5) {
		float seam = 1.0 - smoothstep(0.001, 0.006 + pixel.x * 0.4, joint);
		float fine = 1.0 - smoothstep(0.018, 0.11, pixel.x);
		float lateral = abs(p.z + sin(1.15 * p.x) * 0.042);
		float track = 1.0 - smoothstep(0.05, 0.21, abs(lateral - 0.245));
		float apron = smoothstep(half_span - 1.6, half_span, abs(p.x));
		vec3 boards = grain * (0.85 + 0.17 * fract(plank * 0.618));
		// A fresh pair of muddy prints over the diffuse wear at both ramp toes.
		float lug = cos(74.0 * (abs(p.x) + 0.5 * abs(lateral - 0.245)));
		float imprint = (1.0 - smoothstep(0.05, 0.085, abs(lateral - 0.245)))
			* smoothstep(-0.4, 0.4, lug) * (1.0 - smoothstep(0.01, 0.045, pixel.x));
		boards = mix(boards, clay, 0.31 * apron + 0.30 * track * apron);
		boards *= 1.0 - 0.28 * imprint * (0.35 + 0.65 * apron);
		boards *= 1.0 - 0.25 * track - 0.32 * smoothstep(lane_half_width - 0.22, lane_half_width, across);
		float stripe = 1.0 - smoothstep(0.028, 0.036 + pixel.z, abs(across - lane_half_width + 0.15));
		boards = mix(boards, chalk, 0.8 * stripe * (1.0 - smoothstep(0.025, 0.11, pixel.z)));
		float fixing = length(vec2(joint - 0.038, across - lane_half_width + 0.065));
		float bolt = 1.0 - smoothstep(0.008, 0.013 + pixel.x, fixing);
		ALBEDO = mix(boards * (1.0 - 0.69 * seam * fine), steel, bolt * fine);
		ROUGHNESS = 0.83 - 0.1 * track;
		if (wheel_region.z > 0.0) {
			wheel_finish(deck_xz, dFdx(deck_xz), dFdy(deck_xz), mat3(VIEW_MATRIX), OUTPUT_IS_SRGB, ALBEDO, NORMAL, ROUGHNESS);
		}
	} else {
		// The Blender tags distinguish the inset web, galvanised diagonals,
		// flanges and striped rubber cap. Keep the underside in soft shade.
		vec3 metal = steel * (part.b > 0.5 ? 1.12 : 0.49);
		if (part.r + part.b > 1.5) {
			float pitch = abs(mod(p.x + 0.5275, 1.055) - 0.5275);
			float bolt = length(vec2(pitch, abs(p.y - 0.078) - 0.031));
			float rim = 1.0 - smoothstep(0.009, 0.014 + pixel.x, bolt);
			metal = mix(vec3(0.51, 0.28, 0.15), chalk, rim * (1.0 - smoothstep(0.01, 0.05, pixel.x)));
		}
		bool cap = part.g > 0.5;
		if (cap) {
			float pitch = (p.x + half_span + p.y * 0.72) / 0.68;
			float stripe = smoothstep(0.21, 0.25, abs(fract(pitch) - 0.5));
			stripe = mix(stripe, 0.54, smoothstep(0.08, 0.4, pixel.x));
			metal = mix(steel * 0.47, amber, stripe);
		}
		if (part.r + part.b < 0.5) {
			// End grain and the exposed plank backs between the stringers.
			metal = grain * (0.72 + 0.09 * fract(plank * 0.618));
			metal *= 1.0 - 0.42 * (1.0 - smoothstep(0.002, 0.009 + pixel.x, joint));
		}
		float grime = dot(grain, vec3(0.21, 0.72, 0.07));
		float occlusion = mix(0.58, 1.0, smoothstep(-0.17, 0.12, p.y));
		ALBEDO = metal * occlusion * (0.77 + 0.38 * grime) * (face.y < -0.5 ? 0.68 : 1.0);
		ROUGHNESS = cap ? 0.82 : 0.64;
		METALLIC = part.b > 0.5 ? 0.34 : 0.0;
	}
}
