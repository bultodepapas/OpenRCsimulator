// A single leaf crown per stool, cropped from the existing oak and beech atlas.
// Keep the crown upright in a bank. Its projected depth replaces height overhead.
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, specular_disabled;

#include "res://render/tree_wind.gdshaderinc"
global uniform float sim_clock;
global uniform vec3 wind_vec;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 foliage;
varying vec2 crown;
varying vec3 up_view;

void vertex() {
	vec2 size = INSTANCE_CUSTOM.xy * 16.0;
	float seed = INSTANCE_CUSTOM.z;
	float hue = INSTANCE_CUSTOM.w;
	vec3 centre = MODELVIEW_MATRIX[3].xyz;
	up_view = VIEW_MATRIX[1].xyz;
	vec3 view = normalize(-centre + vec3(0.0, 0.0, 0.0001));
	vec3 side = cross(up_view, view);
	float horizontal = length(side);
	side = horizontal > 0.001 ? side / horizontal : vec3(1.0, 0.0, 0.0);
	vec3 top = cross(view, side);
	float depth = size.x * dot(up_view, view);
	float span = length(vec2(horizontal * size.y, depth));
	centre += up_view * (size.y * 0.42);
	VERTEX = centre + VERTEX.x * size.x * side + VERTEX.y * span * top;
	// The same bounded wind response as the mature treeline. Shorter
	// shoots flex less. The lower edge stays fixed even at full wind.
	if (dot(wind_vec.xz, wind_vec.xz) > 0.0) {
		vec3 shoot = vec3(0.0, size.y * (1.0 - UV.y), 0.0);
		vec3 lean = tree_bend(shoot, wind_vec.xz, 12.0, uint(seed * 65520.0), sim_clock);
		VERTEX += mat3(VIEW_MATRIX) * (lean - shoot);
	}
	crown = 2.0 * UV - 1.0;
	float beech = step(0.55, seed);
	vec2 tile = mix(vec2(0.90, 0.67), vec2(0.74, 0.72), beech);
	vec2 local = vec2(0.5, 0.389) + 0.5 * crown * tile;
	if (fract(seed * 7.0) > 0.5) local.x = 1.0 - local.x;
	UV = (local + vec2(beech, 0.0)) * 0.5;
	foliage = mix(vec3(0.53, 0.69, 0.65), vec3(1.29, 1.04, 0.61), hue);
}

void fragment() {
	vec4 leaf = texture(atlas, UV);
	float height = 1.0 - smoothstep(-0.65, 0.95, crown.y);
	ALBEDO = leaf.rgb * foliage * (0.49 + 0.51 * height);
	vec2 q = vec2(crown.x, -crown.y);
	NORMAL = normalize(vec3(q, sqrt(max(0.0, 1.0 - dot(q, q)))) + up_view * 0.72);
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.16);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
}
