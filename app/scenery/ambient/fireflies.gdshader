// SC-FIREFLY-RT: a firefly's lit lantern as a camera-facing point (scenery/ambient/fireflies.gd).
// Physical core, as render/world/light_sprite.gdshader: a disc `size_m` across at `radiance` (scene-linear, sun
// irradiance = 1, from the flash's luminous intensity). Far away the quad is held at `min_px` pixels and its
// radiance scaled down by the area ratio, so the flux is conserved: a flash 200 m away is a faint point under the
// night exposure, one at arm's length a bright yellow-green spark. Haze dims far lights.
// Unresolved points: the eye resolves about one arcminute, a 1080p pixel at 50 deg about three, so spreading the
// flux over the drawn pixels would show a distant flash ~10-30x dimmer than a person sees it. Like a star, the flux is
// therefore concentrated over the eye's acuity footprint (`acuity_rad` x distance), never over less than the lantern.
// Never reads TIME: the native population gives each instance its brightness for the presented simulation time.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://render/world/engine_srgb.gdshaderinc"

global uniform float world_exposure;
global uniform bool aircraft_reduced_flashes;

uniform float radiance = 0.00625;
uniform float size_m = 0.004;
uniform float min_px = 1.8;
uniform float display_cap = 1.6;
uniform float haze_density = 0.0;
uniform float acuity_rad = 0.000291; // one arcminute
// Lantern colours, display-referred: males yellow-green (about 565 nm), perched females a little more amber.
uniform vec3 male_color : source_color = vec3(0.78, 1.0, 0.22);
uniform vec3 female_color : source_color = vec3(1.0, 0.86, 0.24);

varying float gain;
varying vec3 tint;

void vertex() {
	vec3 center = MODELVIEW_MATRIX[3].xyz;
	float depth = max(-center.z, 0.001);
	float metres_per_pixel = 2.0 * depth / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	float size = max(size_m, min_px * metres_per_pixel);
	// The quad spans three core widths so the Gaussian falls off inside it.
	VERTEX = center + vec3(VERTEX.xy * 3.0 * size, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	float footprint = max(size_m, acuity_rad * depth);
	float area = (size_m * size_m) / (footprint * footprint);
	gain = INSTANCE_CUSTOM.r * area * exp(-length(center) * haze_density);
	tint = INSTANCE_CUSTOM.g > 0.5 ? female_color : male_color;
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 3.0;
	// Unit-area core (the lantern) plus a faint 10 % scatter halo from the cuticle and the air.
	float r2 = dot(p, p);
	float shape = 0.9 * exp(-4.0 * r2) * 4.0 / 3.14159265 + 0.1 * exp(-r2) / 3.14159265;
	float signal = aircraft_reduced_flashes ? 0.0 : radiance * gain * shape;
	ALBEDO = encode_for_engine(tint * min(signal, display_cap / max(world_exposure, 1e-6)));
	ALPHA = 1.0;
}
