// A single leaf crown per stool, cropped from the existing oak and beech atlas.
// Keep the crown upright in a bank. Its projected depth replaces height overhead.
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, specular_disabled;

#include "res://render/tree_wind.gdshaderinc"
global uniform float sim_clock;
global uniform vec3 wind_vec;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 foliage;
varying vec3 crown_offset;
varying vec3 to_eye;
varying float crown_y;
varying vec3 up_view;

void vertex() {
	vec2 size = INSTANCE_CUSTOM.xy * 16.0;
	float seed = INSTANCE_CUSTOM.z;
	float hue = INSTANCE_CUSTOM.w;
	up_view = VIEW_MATRIX[1].xyz;
	// Aim from the raised crown. Using the root tilts a close shrub away from a low eye.
	vec3 centre = MODELVIEW_MATRIX[3].xyz + up_view * (size.y * 0.42);
	to_eye = length(centre) > 0.0001 ? normalize(-centre) : VIEW_MATRIX[2].xyz;
	vec3 side = cross(up_view, to_eye);
	float horizontal = length(side);
	// At the pole use world east. A camera roll cannot rotate the atlas on the ground.
	side = horizontal > 0.001 ? side / horizontal : VIEW_MATRIX[0].xyz;
	vec3 top = cross(to_eye, side);
	float depth = size.x * dot(up_view, to_eye);
	float span = length(vec2(horizontal * size.y, depth));
	VERTEX = centre + VERTEX.x * size.x * side + VERTEX.y * span * top;
	// The same bounded wind response as the mature treeline. Shorter
	// shoots flex less. The lower edge stays fixed even at full wind.
	if (dot(wind_vec.xz, wind_vec.xz) > 0.0) {
		vec3 shoot = vec3(0.0, size.y * (1.0 - UV.y), 0.0);
		vec3 lean = tree_bend(shoot, wind_vec.xz, 12.0, uint(seed * 65520.0), sim_clock);
		VERTEX += mat3(VIEW_MATRIX) * (lean - shoot);
	}
	// Use the card basis for the rounded crown, including an off-axis or banked view.
	vec2 crown = 2.0 * UV - 1.0;
	crown_y = crown.y;
	crown_offset = side * crown.x - top * crown.y;
	float beech = step(0.55, seed);
	vec2 tile = mix(vec2(0.90, 0.67), vec2(0.74, 0.72), beech);
	vec2 local = vec2(0.5, 0.389) + 0.5 * crown * tile;
	if (fract(seed * 7.0) > 0.5) local.x = 1.0 - local.x;
	UV = (local + vec2(beech, 0.0)) * 0.5;
	foliage = mix(vec3(0.53, 0.69, 0.65), vec3(1.29, 1.04, 0.61), hue);
}

void fragment() {
	vec4 leaf = texture(atlas, UV);
	float height = 1.0 - smoothstep(-0.65, 0.95, crown_y);
	ALBEDO = leaf.rgb * foliage * (0.49 + 0.51 * height);
	float relief = sqrt(max(0.0, 1.0 - dot(crown_offset, crown_offset)));
	NORMAL = normalize(crown_offset + to_eye * relief + up_view * 0.72);
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.16);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
}
