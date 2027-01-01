shader_type spatial;

// All boards and fittings share one surface. Vertex alpha selects a cut from the timber atlas.
#include "res://scenery/vertex_color_linear.gdshaderinc"
uniform sampler2D timber : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
instance uniform bool traced = false;
uniform sampler2D silhouette : filter_linear, repeat_disable;
uniform vec2 shadow_center;
uniform float shadow_scale;
uniform float shadow_strength;
uniform vec2 contacts[4];
uniform vec2 half_deck;
uniform float engine_x;
varying vec2 local_xz;
varying vec2 world_xz;
varying flat float deck;
varying flat float end_cut;
varying float local_y;

void vertex() {
	local_xz = VERTEX.xz;
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	local_y = VERTEX.y;
	// Five long-grain directions, then three end-grain planes. Keep the cut
	// constant on a whole face, even along the mitred knees and eased edges.
	float tag = floor(COLOR.a * 96.0);
	float axis = floor(tag / 8.0);
	float cut = mod(tag, 8.0);
	deck = float(VERTEX.y > 0.815 && NORMAL.y > 0.9 && axis == 0.0);
	end_cut = float(axis >= 5.0 && axis < 8.0);
	vec2 grain = vec2(VERTEX.x, abs(NORMAL.y) > 0.6 ? VERTEX.z : VERTEX.y);
	if (axis == 1.0) {
		grain = vec2(VERTEX.y, abs(NORMAL.x) > 0.6 ? VERTEX.z : VERTEX.x);
	} else if (axis == 2.0) {
		grain = vec2(VERTEX.z, abs(NORMAL.y) > 0.6 ? VERTEX.x : VERTEX.y);
	} else if (axis == 3.0 || axis == 4.0) {
		float y = axis == 3.0 ? VERTEX.y : -VERTEX.y;
		grain = vec2(VERTEX.x + y, VERTEX.x - y) * 0.7071;
	} else if (end_cut > 0.5) {
		grain = axis == 5.0 ? VERTEX.zy : (axis == 6.0 ? VERTEX.xz : VERTEX.xy);
	}
	UV = grain * vec2(0.49, 0.71) + vec2(cut * 0.371, cut * 0.239);
}

// A wiped patch and a few old drops. Break their edges with the board's own pores.
float oil_mark(vec2 p, float pores) {
	vec2 q = (p + vec2(0.02, 0.009)) * vec2(7.8, 14.0);
	float wipe = 0.44 * (1.0 - smoothstep(0.1, 1.15, dot(q, q) + pores));
	float drop = min(length(p - vec2(0.029, 0.017)) * 48.0, length(p + vec2(0.012, 0.029)) * 74.0);
	drop = min(drop, length(p - vec2(0.053, 0.044)) * 140.0);
	return max(wipe, 1.0 - smoothstep(0.43, 1.2, drop + pores));
}

// Compact contact shading in board space. Each pair is the local X axis of a prop.
vec2 frame(vec2 p, vec2 axis) {
	return vec2(dot(p, axis), dot(p, vec2(-axis.y, axis.x)));
}

float footprint(vec2 p, vec2 half_size, float softness) {
	vec2 delta = abs(p) - half_size;
	return 1.0 - smoothstep(-softness, softness, max(delta.x, delta.y));
}

void fragment() {
	vec3 color = vertex_color_to_linear(COLOR.rgb);
	bool tool = COLOR.a > 0.82 && COLOR.a < 0.86;
	bool metal = tool || (COLOR.a > 0.87 && COLOR.a < 0.94);
	float roughness = metal ? 0.36 : 0.64;
	float pores = 0.0;
	if (COLOR.a < 0.7) {
		vec3 wood = texture(timber, UV).rgb;
		pores = (wood.g - (OUTPUT_IS_SRGB ? 0.56 : 0.28)) * 1.85;
		color *= wood;
		roughness = clamp(0.73 - pores * 0.21, 0.54, 0.9);
		if (end_cut > 0.5) {
			float rings = length(UV * vec2(1.0, 1.6)) * 820.0;
			float fade = 1.0 - smoothstep(1.0, 3.0, fwidth(rings));
			color *= 0.98 + 0.095 * sin(rings + pores) * fade;
		}
		// Slight damp darkening at the foot and shelter from light below the deck.
		color *= 0.79 + 0.21 * smoothstep(0.02, 0.15, local_y);
	}
	if (local_y < 0.775) {
		float occlusion = smoothstep(0.1, 0.26, local_y) * (1.0 - smoothstep(0.58, 0.775, local_y));
		color *= 1.0 - 0.20 * occlusion;
	}
	if (abs(local_y - 0.262) < 0.0005 && COLOR.a < 0.7) {
		// The three footprints follow tools/ui/bake_home_shelf.py.
		vec2 box = frame(local_xz - vec2(-0.361, 0.013), vec2(0.9976, 0.0698));
		vec2 radio = frame(local_xz - vec2(0.022, 0.018), vec2(0.9135, -0.4067));
		vec2 starter = frame(local_xz - vec2(0.422, 0.079), vec2(0.9272, 0.3746));
		float shade = footprint(box, vec2(0.229, 0.125), 0.045);
		shade = max(shade, footprint(radio, vec2(0.106, 0.096), 0.021));
		shade = max(shade, footprint(starter, vec2(0.11, 0.03), 0.036));
		color *= 1.0 - shade * 0.52;
	}
	if (deck > 0.5) {
		vec2 cloth = frame(local_xz - vec2(half_deck.x - 0.162, 0.17 - half_deck.y), vec2(0.9856, 0.1692));
		color *= 1.0 - 0.39 * footprint(cloth, vec2(0.11, 0.10), 0.013);
		float oil = oil_mark(local_xz - vec2(engine_x, 0.0), pores);
		color *= vec3(1.0) - oil * vec3(0.32, 0.43, 0.53);
		roughness = mix(roughness, 0.39, oil);
		if (traced) {
			// The deck UV axes are local +X and +Z. MeshKit has no tangent stream.
			vec2 relief = texture(grain_normal, UV).xy * 2.0 - 1.0;
			NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX * MODEL_MATRIX) * vec3(relief.x, 0.0, relief.y) * 0.32);
			// A thin oil film catches a local reflection. Keep dry boards diffuse.
			roughness = mix(clamp(0.53 - 0.20 * pores, 0.39, 0.67), 0.18, oil);
		}
		vec2 edge = half_deck - abs(local_xz);
		float rub = (1.0 - smoothstep(0.002, 0.022, min(edge.x, edge.y))) * clamp(0.48 + pores, 0.0, 1.0);
		color = mix(color, vec3(0.91, 0.76, 0.54), rub * 0.24);
		roughness -= rub * 0.11;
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
	// Small tools sit on the folded cloth. Darken the nap directly under their grips.
	if (abs(local_y - 0.8305) < 0.0002) {
		vec2 cloth = frame(local_xz - vec2(half_deck.x - 0.162, 0.17 - half_deck.y), vec2(0.9856, 0.1692));
		vec2 wrench = frame(cloth - vec2(0.018, -0.034), vec2(0.936, -0.352));
		float shade = footprint(cloth - vec2(-0.043, 0.049), vec2(0.045, 0.012), 0.009);
		shade = max(shade, footprint(cloth - vec2(0.046, 0.049), vec2(0.046, 0.006), 0.011));
		shade = max(shade, footprint(wrench, vec2(0.06, 0.007), 0.009));
		shade = max(shade, footprint(wrench.yx, vec2(0.06, 0.007), 0.009));
		color *= 1.0 - 0.42 * shade;
	}
	ALBEDO = color;
	// Worn tool steel has a broader highlight and a diffuse component from
	// its surface finish. A mirror here mostly sees the unlit field.
	METALLIC = traced && metal ? (tool ? 0.68 : 1.0) : 0.0;
	ROUGHNESS = traced && metal ? (tool ? 0.31 : 0.20) : roughness;
	SPECULAR = metal ? 0.7 : 0.27;
}
