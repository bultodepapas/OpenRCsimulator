// SC-26: the cut-outs of the club property's hedges and shrubs (hedge_kit.gd): the ragged top and, near the camera,
// separate leaf sprays and the uncut grass at the foot. The body has its own solid shader (hedge_body.gdshader).
// UV2.x is the part: 1 leaves, 2 grass or flowers at a hedge, 3 the hay meadow (meadow.gd). UV2.y is the height in
// the hedge or plant, 0 to 1. sprays.png and meadow.png keep their cover in every mipmap (import settings).
shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_burley, specular_schlick_ggx;

#include "res://scenery/vertex_color_linear.gdshaderinc"
#include "res://render/property/hedge_common.gdshaderinc"

uniform sampler2D sprays : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Cut-outs shrink into the body as they reach this distance (m), towards the point in CUSTOM0.
uniform float card_range = 100.0;

varying vec3 leaf_tint;
varying vec3 outward;
varying vec3 at;
varying vec2 bloom;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float shrink = smoothstep(0.70 * card_range, card_range, distance(centre, CAMERA_POSITION_WORLD));
	vec3 foot = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
	bool leaves = UV2.x < 1.5;
	if (!leaves && UV2.x < 2.5) {
		// Grass keeps its own size at the foot of a large bush.
		VERTEX = foot + (VERTEX - foot) / vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz)).xyx;
	}
	if (UV2.x > 2.5) {
		UV.y += 0.5 * COLOR.a; // the ripe half of meadow.png
		// Upright cards look like sticks from overhead, so the meadow lies down there and its ground takes over.
		vec3 eye = CAMERA_POSITION_WORLD - foot;
		float over = smoothstep(2.0, 6.0, eye.y);
		shrink = max(shrink, smoothstep(mix(0.30, 0.06, over), mix(0.65, 0.26, over), eye.y / max(length(eye), 0.01)));
	}
	VERTEX = mix(VERTEX, foot, shrink);
	if (leaves) {
		VERTEX = swollen(VERTEX, centre, row_direction(MODEL_MATRIX[0].xyz), UV2.y);
	}
	// Grass bows and leaf sprays tremble. Cycles are multiples of 1/1024 Hz.
	float gust = 0.65 + 0.35 * sin(6.28318530718 * (sim_clock * (leaves ? 1433.0 : 1126.0) / 1024.0 + dot(VERTEX.xz, vec2(0.21, 0.17))));
	float wave = leaves ? 0.0 : gust_wave(foot.xz, 0.0); // the same one that runs over the ground of the meadow
	outward = NORMAL;
	leaf_tint = leaves ? bush_tint(VERTEX) : vec3((1.0 + 0.12 * swell(VERTEX.xz * 0.27)) * (1.0 + 0.12 * wave));
	at = VERTEX;
	bloom = leaves ? flowering(VERTEX) : vec2(0.0);
	VERTEX.xz += wind_vec.xz * (0.016 * (leaves ? 0.25 : 1.0) * UV2.y * max(gust + 0.9 * wave, 0.0));
	leaf_tint *= vertex_color_to_linear(COLOR.rgb);
}

void fragment() {
	vec4 leaf = texture(sprays, UV);
	ALBEDO = leaf.rgb * leaf_tint * (UV2.x < 1.5 ? mix(0.82, 1.08, UV2.y) : UV2.x < 2.5 ? mix(0.74, 1.0, UV2.y) : mix(0.90, 1.03, UV2.y));
	if (bloom.x + bloom.y > 0.01) {
		ALBEDO = in_flower(ALBEDO, at, bloom, UV2.y, pixel_m(-VERTEX.z, PROJECTION_MATRIX, VIEWPORT_SIZE));
	}
	ALPHA = leaf.a;
	if (UV2.x > 1.5) {
		// Grass cards seen along their own plane would draw as spikes.
		ALPHA *= smoothstep(0.10, 0.50, abs(dot(VIEW, normalize(cross(dFdx(VERTEX), dFdy(VERTEX))))));
	}
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	BACKLIGHT = vec3(0.30, 0.34, 0.16);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(outward), 0.0)).xyz);
	ROUGHNESS = 0.9;
	SPECULAR = 0.12;
}
