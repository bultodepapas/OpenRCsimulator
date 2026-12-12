shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://scenery/vertex_color_linear.gdshaderinc"

uniform sampler2D wood_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metalness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D zinc_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D zinc_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D zinc_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D zinc_metalness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float barrier_height_m = 0.65;
uniform float gate_post_x = 3.04;
varying flat float is_wood;
varying flat float is_fitting;
varying flat float patina;
varying vec3 local_m;
varying float upward;
varying float end_face;
varying float row_offset;

void vertex() {
	// Vertex colours are retained by the damage mesh rebuild, including the board identity.
	local_m = VERTEX;
	is_wood = step(COLOR.b * 1.3, COLOR.r);
	is_fitting = (1.0 - step(0.25, COLOR.g)) * (1.0 - is_wood);
	upward = NORMAL.y;
	end_face = step(0.9, abs(NORMAL.x));
	vec3 along = mix(vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), end_face);
	TANGENT = normalize(along - NORMAL * dot(NORMAL, along));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
	float pitch = (barrier_height_m - 0.30) / 3.0;
	row_offset = VERTEX.y - (0.24 + clamp(round((VERTEX.y - 0.24) / pitch), 0.0, 3.0) * pitch);
	if (is_wood > 0.5) {
		float cut = clamp((COLOR.r - 0.54) / 0.22, 0.0, 0.999);
		patina = clamp((COLOR.g - 0.37) / 0.16, 0.0, 1.0);
		// Eight separate 1.8 m board faces. Keep the cross section within one strip,
		// including its bowed edges. Offset the cut along the grain on each piece.
		vec3 section = vec3(0.0, row_offset, VERTEX.z);
		float across = clamp(dot(section, BINORMAL) / 0.1125, -0.47, 0.47);
		UV = vec2(dot(VERTEX, along) / 1.8 + fract(cut * 13.71),
				(floor(cut * 8.0) + 0.5 + across) / 8.0);
	} else {
		patina = clamp((COLOR.b - 0.40) / 0.16, 0.0, 1.0);
		UV = vec2(dot(VERTEX, along), dot(VERTEX, BINORMAL)) / 0.35;
	}
}

void fragment() {
	if (is_wood > 0.5) {
		vec3 scan = texture(wood_color, UV).rgb;
		float rough = texture(wood_roughness, UV).r;
		float luma = dot(scan, vec3(0.2126, 0.7152, 0.0722));
		// Sheltered faces keep more of the brown stain; exposed fibres go silver.
		float exposure = clamp(0.13 + patina * 0.74 + max(upward, 0.0) * 0.22, 0.0, 1.0);
		vec3 grain = mix(scan, vec3(luma), 0.35);
		vec3 stain = mix(grain * vec3(1.07, 1.00, 0.94), vertex_color_to_linear(vec3(0.31, 0.25, 0.19)), 0.27);
		vec3 silver = mix(vec3(luma), vertex_color_to_linear(vec3(0.38, 0.36, 0.325)), 0.38);
		vec3 wood = mix(stain, silver, exposure);
		// A sawn end exposes curved growth lines across the section.
		float rings = length(vec2(local_m.z + 0.052, row_offset * 0.85 + 0.014)) * 1500.0;
		float end_grain = cos(rings + rough * 1.8) * (1.0 - smoothstep(0.4, 2.5, fwidth(rings)));
		ALBEDO = wood * mix(1.0, 0.86 + 0.10 * end_grain, end_face);
		ROUGHNESS = clamp(rough * 0.43 + 0.43 + exposure * 0.07, 0.55, 0.98);
		METALLIC = 0.0;
		NORMAL_MAP = texture(wood_normal, UV).rgb;
		NORMAL_MAP_DEPTH = mix(0.44, 0.12, end_face);
	} else {
		vec3 zinc = texture(zinc_color, UV).rgb;
		float zinc_rough = texture(zinc_roughness, UV).r;
		float splash = 1.0 - smoothstep(0.025, 0.19, local_m.y);
		vec2 oxide_uv = UV * 0.76;
		float oxide_rough = texture(metal_roughness, oxide_uv).r;
		float corrosion = 0.47 * splash * smoothstep(0.38, 0.79, oxide_rough) * (1.0 - is_fitting);
		vec3 steel = mix(zinc * 0.94 + vertex_color_to_linear(vec3(0.135)), texture(metal_color, oxide_uv).rgb, corrosion);
		// A faded ochre brush mark identifies the two ends of the pedestrian opening.
		float below_cap = barrier_height_m - local_m.y;
		float ragged = (oxide_rough - 0.5) * 0.013;
		float band = smoothstep(0.034, 0.038, below_cap + ragged) * (1.0 - smoothstep(0.106, 0.111, below_cap + ragged));
		float paint = float(abs(abs(local_m.x) - gate_post_x) < 0.041) * (1.0 - is_fitting)
				* band * smoothstep(0.42, 0.81, oxide_rough) * 0.78;
		ALBEDO = mix(steel, vertex_color_to_linear(vec3(0.53, 0.47, 0.32)) * (0.82 + 0.25 * zinc_rough), paint);
		ROUGHNESS = clamp(0.42 + 0.34 * zinc_rough + 0.15 * corrosion - is_fitting * (0.07 + 0.10 * patina) + 0.2 * paint, 0.30, 0.94);
		METALLIC = mix(texture(zinc_metalness, UV).r * 0.92, texture(metalness, oxide_uv).r, corrosion) * (1.0 - paint);
		NORMAL_MAP = mix(texture(zinc_normal, UV).rgb, texture(metal_normal, oxide_uv).rgb, corrosion);
		NORMAL_MAP_DEPTH = mix(0.25, 0.13, is_fitting);
	}
}
