shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;
#include "res://render/world/engine_srgb.gdshaderinc"
global uniform float world_exposure;
global uniform bool aircraft_reduced_flashes;
uniform float haze_density = 0.0;
varying float gain;
varying vec3 tint;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float metres_per_pixel = 2.0 * max(-center.z, 0.001) / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float core = max(0.003, 1.7 * metres_per_pixel);
	// Quad spans four core diameters. Both kernels have unit area in core coordinates.
	VERTEX = center + vec3(VERTEX.xy * 4.0 * core, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	float aperture = 0.003 / core;
	gain = INSTANCE_CUSTOM.r * aperture * aperture * exp(-length(center) * haze_density);
	tint = mix(vec3(1.0, 0.81, 0.16), vec3(0.82, 0.94, 0.14), INSTANCE_CUSTOM.g);
}
void fragment() {
	vec2 p = 4.0 * (UV - vec2(0.5));
	float r2 = dot(p,p);
	float core = 4.0 * exp(-4.0 * r2);
	float halo = exp(-r2);
	float signal = aircraft_reduced_flashes ? 0.0 : gain * (0.9 * core + 0.1 * halo) / PI;
	ALBEDO = encode_for_engine(tint * min(7.0 * signal, 0.75 / max(0.001, world_exposure)));
	ALPHA = 1.0;
}
