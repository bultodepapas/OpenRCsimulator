shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://scenery/vertex_color_linear.gdshaderinc"

uniform sampler2D wood_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D metal_roughness : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 station_size_m = vec3(1.5, 0.75, 1.2);
varying flat float material_id;
varying flat float variation;
varying flat float edge;
varying flat float upward;
varying vec3 local_m;

void vertex() {
	if (COLOR.b > 0.8 && COLOR.r < 0.1) { material_id = 0.0; }
	else if (COLOR.r > 0.5 && COLOR.g < 0.5) { material_id = 1.0; }
	else if (COLOR.g > 0.7) { material_id = 2.0; }
	else if (COLOR.r < 0.03) { material_id = 3.0; }
	else if (COLOR.a < 0.5) { material_id = 5.0; }
	else { material_id = 4.0; }
	local_m = VERTEX;
	upward = NORMAL.y;
	vec3 n = abs(NORMAL);
	edge = 1.0 - smoothstep(0.76, 0.98, max(n.x, max(n.y, n.z)));
	// Separate fixed bays share the same surface. Slide their saw cuts along different boards.
	float bay = fract(dot(MODEL_MATRIX[3].xz, vec2(0.137, 0.293)));
	variation = clamp((COLOR.r - 0.62) / 0.18, 0.0, 1.0);
	vec3 grain = material_id == 1.0 && COLOR.b > 0.2 ? vec3(0, 0, 1) : vec3(1, 0, 0);
	vec3 cross_axis = grain.zyx;
	bool end = abs(dot(grain, NORMAL)) > 0.9;
	vec3 axis = end ? cross_axis : grain;
	TANGENT = normalize(axis - NORMAL * dot(axis, NORMAL));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
	if (material_id == 1.0) {
		// The atlas contains eight 1.8 m x 0.1125 m horizontal strips. Measure across
		// the fitted plank, including its top and bevels, from its own cross-section centre.
		float centre_y = mix(0.13, station_size_m.y - 0.13, COLOR.a);
		float side_m = dot(VERTEX, cross_axis);
		float centre_side = sign(side_m) * (0.5 * dot(station_size_m, cross_axis) - 0.035);
		vec3 section = cross_axis * (side_m - centre_side) + vec3(0, VERTEX.y - centre_y, 0);
		float cut = fract(variation * 0.937 + bay);
		float along_m = end ? dot(section, axis) : dot(VERTEX, grain);
		float across = clamp(dot(section, BINORMAL) / 0.1125, -0.45, 0.45);
		UV = vec2(along_m / 1.8 + fract(cut * 7.31), (floor(cut * 8.0) + 0.5 + across) / 8.0);
	} else {
		UV = vec2(dot(VERTEX, TANGENT), dot(VERTEX, BINORMAL));
		UV /= material_id == 0.0 ? vec2(1.1, 0.55) : vec2(0.25);
		UV += vec2(bay, bay * 0.37);
	}
}

void fragment() {
	METALLIC = 0.0;
	if (material_id < 0.5) {
		vec3 stone = texture(concrete_color, UV).rgb;
		float rough = texture(concrete_roughness, UV).r;
		vec2 inset = station_size_m.xz * 0.5 - abs(local_m.xz);
		float pores = smoothstep(0.465, 0.555, rough);
		float rim = 1.0 - smoothstep(0.018, 0.090, min(inset.x, inset.y) + 0.025 * pores);
		float anchor = 1.0 - smoothstep(0.040, 0.12, length(inset - vec2(0.035)) + pores * 0.026);
		// Foot traffic brightens the entrance; fine dirt collects at the grass edge and post feet.
		float tread = (1.0 - smoothstep(0.12, 0.46, abs(local_m.x))) * smoothstep(-0.28, 0.26, local_m.z);
		float dirt = clamp((0.55 * rim + 0.60 * anchor) * (0.55 + 0.45 * pores) * (1.0 - tread * 0.58), 0.0, 1.0);
		ALBEDO = stone * mix(vec3(0.89, 0.87, 0.83) + vec3(0.06 * tread), vec3(0.55, 0.47, 0.34), dirt);
		ROUGHNESS = clamp(0.66 + rough * 0.44 - tread * 0.06 + dirt * 0.07, 0.70, 1.0);
		NORMAL_MAP = texture(concrete_normal, UV).rgb;
		NORMAL_MAP_DEPTH = 0.34 - tread * 0.08;
	} else if (material_id < 1.5) {
		vec3 wood = texture(wood_color, UV).rgb;
		float grey = dot(wood, vec3(0.2126, 0.7152, 0.0722));
		float exposure = clamp(0.10 + 0.26 * variation + 0.32 * max(upward, 0.0), 0.0, 1.0);
		ALBEDO = mix(wood, vec3(grey) * 1.22, exposure);
		ROUGHNESS = 0.49 + 0.44 * texture(wood_roughness, UV).r + 0.06 * exposure;
		NORMAL_MAP = texture(wood_normal, UV).rgb;
		NORMAL_MAP_DEPTH = 0.52;
	} else if (material_id < 2.5) {
		ALBEDO = vertex_color_to_linear(vec3(0.55, 0.60, 0.62));
		METALLIC = 0.92;
		ROUGHNESS = 0.24 + texture(metal_roughness, UV).r * 0.28;
		NORMAL_MAP = texture(metal_normal, UV).rgb;
		NORMAL_MAP_DEPTH = 0.12;
	} else if (material_id < 3.5) {
		ALBEDO = vertex_color_to_linear(vec3(0.018, 0.023, 0.024));
		ROUGHNESS = 0.95;
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	} else if (material_id < 4.5) {
		float rough = texture(metal_roughness, UV).r;
		vec2 at_post = abs(local_m.xz) - (station_size_m.xz * 0.5 - vec2(0.035));
		float splash = (1.0 - smoothstep(0.035, 0.14, local_m.y)) * (1.0 - smoothstep(0.03, 0.065, length(at_post)));
		float scuff = edge * smoothstep(0.412, 0.447, rough);
		float dirt = splash * smoothstep(0.382, 0.432, rough);
		vec3 paint = vertex_color_to_linear(vec3(0.035, 0.105, 0.125));
		paint = mix(paint, vertex_color_to_linear(vec3(0.29, 0.30, 0.28)), scuff * 0.74);
		ALBEDO = mix(paint, vertex_color_to_linear(vec3(0.24, 0.18, 0.12)), dirt * 0.66);
		ROUGHNESS = 0.43 + rough * 0.20 + dirt * 0.26;
		METALLIC = scuff * (1.0 - dirt);
		NORMAL_MAP = texture(metal_normal, UV).rgb;
		NORMAL_MAP_DEPTH = 0.15;
	} else {
		float dry_tip = smoothstep(0.045, 0.095, local_m.y);
		ALBEDO = mix(vertex_color_to_linear(COLOR.rgb), vertex_color_to_linear(vec3(0.51, 0.48, 0.27)), dry_tip * 0.32);
		ROUGHNESS = 0.95;
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	}
}
