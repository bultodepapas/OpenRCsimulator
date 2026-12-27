// SC-26: the dense body of a hedge or bush (hedge_kit.gd), the part that every quality shows at every distance.
// It is solid geometry without cut-outs, so the depth and shadow passes run no texture and hidden ground stays cheap.
// Joined modules share one continuous, uneven line. UV2.y is the height in the hedge, 0 to 1.
shader_type spatial;
render_mode cull_back, world_vertex_coords, diffuse_burley, specular_schlick_ggx;

#include "res://render/property/hedge_common.gdshaderinc"

uniform sampler2D wall : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float wall_m = 2.4;
// Zero leaves out the relief of the leaves and its texture (Low).
uniform float relief = 0.9;

varying vec3 leaf_tint;
varying vec2 wall_uv;
varying vec3 along;
varying vec3 outward;
varying vec3 at;
varying vec2 bloom;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	along = row_direction(MODEL_MATRIX[0].xyz);
	VERTEX = swollen(VERTEX, centre, along, UV2.y);
	outward = NORMAL;
	leaf_tint = bush_tint(VERTEX);
	at = VERTEX;
	bloom = flowering(VERTEX);
	// A hedge carries its texture along the row, a bush around itself (COLOR.a 0, UV.x in metres).
	wall_uv = vec2(COLOR.a > 0.5 ? dot(VERTEX, along) : UV.x + dot(centre, vec3(0.37, 0.0, 0.61)), UV.y) / wall_m;
}

void fragment() {
	vec4 leaves = texture(wall, wall_uv);
	vec3 facing = normalize(outward);
	if (relief > 0.0) {
		vec3 bump = texture(wall_normal, wall_uv).xyz * 2.0 - 1.0;
		facing = normalize(facing + relief * (along * bump.x + cross(facing, along) * bump.y));
	}
	ALBEDO = leaves.rgb * leaf_tint * (1.18 * mix(0.62, 1.0, smoothstep(0.0, 0.7, UV2.y)));
	if (bloom.x + bloom.y > 0.01) {
		ALBEDO = in_flower(ALBEDO, at, bloom, UV2.y, pixel_m(-VERTEX.z, PROJECTION_MATRIX, VIEWPORT_SIZE));
	}
	AO = mix(1.0, leaves.a, 0.7);
	AO_LIGHT_AFFECT = 0.35;
	// Sun through the leaves, so a hedge against the light is dark green and not black.
	BACKLIGHT = vec3(0.30, 0.34, 0.16);
	NORMAL = normalize((VIEW_MATRIX * vec4(facing, 0.0)).xyz);
	ROUGHNESS = 0.9;
	SPECULAR = 0.12;
}
