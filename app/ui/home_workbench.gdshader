shader_type spatial;

// All boards and fittings share one surface. Vertex alpha selects a cut from the timber atlas.
#include "res://scenery/vertex_color_linear.gdshaderinc"
uniform sampler2D timber : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D silhouette : filter_linear, repeat_disable;
uniform vec2 shadow_center;
uniform float shadow_scale;
uniform float shadow_strength;
uniform vec2 contacts[4];
varying vec2 local_xz;
varying vec2 world_xz;
varying flat float deck;

void vertex() {
	local_xz = VERTEX.xz;
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	deck = float(VERTEX.y > 0.815 && NORMAL.y > 0.9 && COLOR.a < 0.99);
	float cut = floor(COLOR.a * 8.0);
	vec2 grain = vec2(VERTEX.x, VERTEX.z);
	if (abs(NORMAL.y) < 0.6) {
		grain = abs(NORMAL.x) > 0.6 ? VERTEX.zy : VERTEX.xy;
		if (VERTEX.y < 0.72) {
			grain = grain.yx;
		}
	}
	UV = grain * vec2(0.49, 0.71) + vec2(cut * 0.371, cut * 0.239);
}

void fragment() {
	vec3 color = vertex_color_to_linear(COLOR.rgb);
	if (COLOR.a < 0.99) {
		color *= texture(timber, UV).rgb;
	}
	if (deck > 0.5) {
		float radius = 1.0;
		for (int i = 0; i < 4; i++) {
			vec2 d = local_xz - contacts[i];
			radius = min(radius, dot(d, d));
		}
		color *= 1.0 - 0.52 * (1.0 - smoothstep(0.0, 0.002, radius));
		// Reuse the parked plane's ground mask, intersecting the same light rays at deck height.
		if (shadow_strength > 0.0) {
			vec2 uv = (world_xz - shadow_center) * shadow_scale + 0.5;
			vec2 tap = vec2(0.006 * shadow_scale, 0.0);
			float shade = texture(silhouette, uv).a * 0.4;
			shade += (texture(silhouette, uv + tap).a + texture(silhouette, uv - tap).a
					+ texture(silhouette, uv + tap.yx).a + texture(silhouette, uv - tap.yx).a) * 0.15;
			color *= 1.0 - shade * shadow_strength;
		}
	}
	ALBEDO = color;
	ROUGHNESS = 0.76;
	SPECULAR = 0.27;
}
