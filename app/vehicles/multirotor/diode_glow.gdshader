// One instance per ION bank. The glass and individual dies supply the close-up detail.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://render/world/engine_srgb.gdshaderinc"
global uniform float world_exposure;
varying vec3 radiance;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	bool perspective = PROJECTION_MATRIX[3][3] == 0.0;
	float depth = perspective ? max(-center.z, 0.001) : 1.0;
	float pixel = 2.0 * depth / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	vec3 eye = perspective ? normalize(-center) : vec3(0.0, 0.0, 1.0);
	float facing = max(dot(-normalize(MODELVIEW_MATRIX[2].xyz), eye), 0.0);
	float size = max(0.004, 4.0 * pixel);
	float area = 0.004 / size;
	float unresolved = 1.0 - smoothstep(0.6, 2.0, 0.0012 / pixel);
	radiance = INSTANCE_CUSTOM.rgb * min(1.5 * area * area, 1.2 / world_exposure) * facing * unresolved;
	VERTEX = center;
	if (facing * unresolved > 0.0) {
		VERTEX.xy += (UV - 0.5) * size;
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	ALBEDO = encode_for_engine(radiance);
	ALPHA = exp(-4.0 * dot(p, p));
}
