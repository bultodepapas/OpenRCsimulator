// TPD-19d: the glare of a toy's blinking beacon, a dot that always faces the eye. The view hides it between flashes.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://render/world/engine_srgb.gdshaderinc"

uniform vec3 light = vec3(0.0); // linear, already divided by exposure
uniform float min_px = 20.0;

const float SIZE_M = 0.42;
const float TOWARDS_EYE_M = 0.07; // in front of the figure that wears it

void vertex() {
	vec3 centre = MODELVIEW_MATRIX[3].xyz;
	bool perspective = PROJECTION_MATRIX[3][3] == 0.0;
	float pixel = 2.0 * (perspective ? max(-centre.z, 0.001) : 1.0) / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	centre -= (perspective ? normalize(centre) : vec3(0.0, 0.0, -1.0)) * TOWARDS_EYE_M;
	VERTEX = centre + vec3(VERTEX.xy * max(SIZE_M, min_px * pixel), 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float away = dot(p, p);
	float core = exp(-90.0 * away);
	// The middle burns out towards white. The colour stays in the ring around it.
	ALBEDO = encode_for_engine(mix(light, vec3(max(light.r, max(light.g, light.b))), 0.4 * core));
	ALPHA = clamp(core + 0.45 * exp(-24.0 * away) + 0.05 * exp(-5.0 * away) * (1.0 - smoothstep(0.0, 1.0, away)), 0.0, 1.0);
}
