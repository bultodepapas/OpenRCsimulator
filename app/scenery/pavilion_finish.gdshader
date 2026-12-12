shader_type spatial;
render_mode cull_back;

#include "res://scenery/vertex_color_linear.gdshaderinc"

uniform sampler2D plaster : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D timber : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

varying flat float finish;
varying vec3 local_m;

void vertex() {
	local_m = VERTEX;
	finish = COLOR.b > 0.5 ? 3.0 : (COLOR.g > 0.5 ? (COLOR.r > 0.5 ? 2.0 : 1.0) : 0.0);
	if (finish == 0.0 || finish == 2.0) {
		TANGENT = normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL));
		BINORMAL = vec3(0.0, 1.0, 0.0);
		UV = vec2(dot(VERTEX, TANGENT), VERTEX.y);
	} else {
		TANGENT = vec3(1.0, 0.0, 0.0);
		BINORMAL = normalize(cross(TANGENT, NORMAL));
		UV = VERTEX.xz;
	}
}

void fragment() {
	SPECULAR = 0.26;
	if (finish == 0.0) {
		// One metre of real plaster. Cool, damp splash marks are strongest low on the exposed walls.
		vec3 tile = texture(plaster, UV).rgb;
		float cloud = texture(plaster, UV * 0.29 + vec2(0.31, 0.63)).b;
		float fleck = (tile.b - 0.53) * 0.34 + (cloud - 0.53) * 0.12;
		float wet = (1.0 - smoothstep(0.63, 1.15, local_m.y + (cloud - 0.53) * 1.2))
			* (local_m.z < -2.99 ? 0.12 : 0.40);
		vec3 limewash = mix(vec3(0.89, 0.878, 0.84), vec3(0.68, 0.68, 0.63), wet);
		ALBEDO = vertex_color_to_linear(clamp(limewash + fleck, 0.0, 1.0));
		vec2 n = (tile.rg * 2.0 - 1.0) * 0.36;
		NORMAL_MAP = vec3(n * 0.5 + 0.5, sqrt(max(0.0, 1.0 - dot(n, n))) * 0.5 + 0.5);
		ROUGHNESS = 0.88;
	} else if (finish < 2.5) {
		vec2 uv = UV * 0.64;
		vec3 aggregate = texture(concrete, uv).rgb;
		NORMAL_MAP = texture(concrete_normal, uv).rgb;
		NORMAL_MAP_DEPTH = 0.45;
		float seam = 0.0;
		if (finish == 1.0 && local_m.z < -3.04) {
			float d = abs(abs(local_m.x) - 1.7);
			float aa = max(fwidth(local_m.x), 0.0005);
			seam = (1.0 - smoothstep(0.002, 0.006 + aa, d)) * min(1.0, 0.009 / aa);
		}
		ALBEDO = aggregate * vertex_color_to_linear(finish == 2.0 ? vec3(0.67, 0.65, 0.60) : vec3(0.95, 0.93, 0.89))
			* (1.0 - 0.43 * seam);
		ROUGHNESS = 0.87;
	} else {
		// Fascia-to-wall runs of 110 mm tongue-and-groove boards, with filtered beads at distance.
		float course = local_m.x / 0.11;
		float board = floor(course);
		float cut = fract(board * 0.618034);
		vec2 uv = vec2(local_m.z * 0.52 + cut, local_m.x * 0.35 + cut * 0.71);
		vec3 grain = textureGrad(timber, uv, dFdx(local_m.zx) * vec2(0.52, 0.35),
			dFdy(local_m.zx) * vec2(0.52, 0.35)).rgb;
		float d = abs(fract(course + 0.5) - 0.5);
		float aa = max(fwidth(course), 0.001);
		float bead = (1.0 - smoothstep(0.012, 0.034 + aa, d)) * min(1.0, 0.09 / aa);
		ALBEDO = mix(grain, vertex_color_to_linear(vec3(0.78, 0.69, 0.53)), 0.40)
			* (0.93 + 0.08 * cut - 0.28 * bead);
		ROUGHNESS = 0.74;
	}
}
