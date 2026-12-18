// FW-70: directional optical face for field luminaires; aircraft sprites retain their own shader.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;
#include "res://render/world/engine_srgb.gdshaderinc"
global uniform float world_exposure;
uniform vec3 light_color : source_color = vec3(1.0);
uniform vec3 source_direction = vec3(0.0, -1.0, 0.0);
uniform float radiance = 2.0;
uniform vec2 face_size = vec2(0.0);
uniform float size_m = 0.24;
uniform float min_px = 3.0;
uniform float display_cap = 2.0;
varying float gain;
varying float facing;
varying float resolved;
void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 eye = PROJECTION_MATRIX[3][3] == 0.0 ? normalize(-center) : vec3(0.0, 0.0, 1.0);
	float cosine = dot(eye, mat3(VIEW_MATRIX) * source_direction);
	facing = smoothstep(0.0, 0.3, cosine);
	float depth_scale = PROJECTION_MATRIX[3][3] == 0.0 ? max(-center.z, 0.001) : 1.0;
	float units_per_pixel = 2.0 * depth_scale / max(VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]), 1.0);
	float core = max(size_m, min_px * units_per_pixel);
	// Blend from the real rectangular diffuser to a small unresolved halo in the same draw.
	resolved = smoothstep(3.0, 10.0, face_size.y / units_per_pixel);
	vec3 lens = (MODELVIEW_MATRIX * vec4(VERTEX.xy * face_size, 0.0, 1.0)).xyz;
	vec3 halo = center + vec3(VERTEX.xy * core * 1.8, 0.12);
	VERTEX = mix(halo, lens, resolved);
	if (face_size.x > 0.0) {
		facing *= mix(0.18, 1.0, smoothstep(0.0, 0.95, cosine));
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
	gain = size_m * size_m / (core * core);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	float core = 1.0 - smoothstep(0.25, 0.52, radius);
	float halo = exp(-7.0 * dot(p, p)) * 0.12;
	ALBEDO = encode_for_engine(light_color * min(radiance * gain, display_cap / max(world_exposure, 0.001)));
	float distant = clamp(core * 0.85 + halo, 0.0, 1.0) * (1.0 - smoothstep(0.85, 1.0, radius));
	float rim = max(abs(p.x), abs(p.y));
	// Resolve individual reflector cups only while their centers are several pixels apart.
	vec2 cells = UV * vec2(8.0, 6.0);
	float detail = 1.0 - smoothstep(0.12, 0.32, length(fwidth(cells)));
	vec2 local = fract(cells) - 0.5;
	float cup = exp(-7.0 * dot(local, local));
	float diffuser = (1.0 - smoothstep(0.92, 1.0, rim)) * (0.81 + detail * 0.35 * (cup - 0.4));
	ALPHA = mix(distant, diffuser, resolved) * facing;
}
