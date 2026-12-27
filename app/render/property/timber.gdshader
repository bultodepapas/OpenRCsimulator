// SC-26: weathered posts, rails, gates and poles of the club property, one material per cell.
// Everything comes from position, normal and colour, because a damaged cell is rebuilt from those alone
// (scenery/damage_batches.gd). COLOR.a names the surface: 1 upright wood; 0.1 to 0.6 a rail, 0.1 plus half its compass
// angle in half turns; 0.02 galvanised steel or wire.
shader_type spatial;
render_mode world_vertex_coords, diffuse_burley, specular_schlick_ggx;

#include "res://scenery/vertex_color_linear.gdshaderinc"

uniform sampler2D wood : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 world;
varying vec3 paint;
varying flat float surface;

void vertex() {
	world = VERTEX;
	paint = vertex_color_to_linear(COLOR.rgb);
	surface = COLOR.a;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	bool upright = surface > 0.8;
	float angle = (surface - 0.1) * 2.0 * PI;
	vec3 axis = upright ? vec3(0.0, 1.0, 0.0) : vec3(cos(angle), 0.0, sin(angle));
	vec3 across = normalize(cross(axis, abs(dot(axis, n)) > 0.8 ? vec3(0.37, 0.2, 0.9) : n));
	vec3 grain = texture(wood, vec2(dot(world, across) * 2.2, dot(world, axis) * 0.55)).rgb;
	float value = dot(grain, vec3(0.3, 0.6, 0.1));
	float mean = OUTPUT_IS_SRGB ? 0.314 : 0.085; // of weathered_rails_color.jpg
	if (surface > 0.06) {
		vec3 bare = paint * clamp(value / mean, 0.45, 1.6);
		// Damp and green algae climb from the ground and lie on every face that looks up.
		float damp = 1.0 - smoothstep(0.0, 0.42, world.y + 0.25 * (value - mean));
		float moss = clamp(max(damp * 0.55, smoothstep(0.55, 0.95, n.y) * 0.35), 0.0, 1.0);
		ALBEDO = mix(bare, bare * vec3(0.62, 0.78, 0.42), moss) * mix(1.0, 0.62, damp);
		ROUGHNESS = 0.93;
		SPECULAR = 0.15;
	} else {
		ALBEDO = paint * mix(0.85, 1.1, clamp(value / mean * 0.5, 0.0, 1.0));
		METALLIC = 0.55;
		ROUGHNESS = 0.55;
		SPECULAR = 0.4;
	}
}
