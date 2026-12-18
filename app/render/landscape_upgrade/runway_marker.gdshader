// LU-09: original, batched runway-marker optics; no external texture or art asset.
// The 50 mm lens size comes from the existing field-lights data. Core/halo screen sizes and display cap are
// art-directed readability estimates. Direction cues borrow the FAA AIM 2-1-4 red-inward/green-outward scheme;
// this is a visual cue for an RC club field, not a claim of full-size airport compliance.
// Reference: https://www.faa.gov/air_traffic/publications/aim_html/chap2_section_1.html . Original shader/geometry
// is covered by the repository MIT license; no external assets, textures, or plugins are used.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://render/world/engine_srgb.gdshaderinc"

global uniform float world_exposure;

uniform vec3 edge_color : source_color = vec3(0.93, 0.75, 0.52);
uniform vec3 threshold_green : source_color = vec3(0.48, 0.88, 0.58);
uniform vec3 threshold_red : source_color = vec3(1.0, 0.40, 0.31);
uniform float radiance = 0.08;
uniform float size_m = 0.05;
// Clear the socket rim (33 mm radius, 18–23 mm below the centre) at grazing angles.
const float SOCKET_CLEARANCE_M = 0.041;
uniform float core_min_px = 3.8;
uniform float halo_min_px = 12.0;
uniform float display_cap = 1.0;
uniform float readability_gain_floor = 0.0025;
uniform float distance_fade_start_m = 300.0;
uniform float distance_fade_end_m = 600.0;
uniform float night_factor = 0.0;
uniform bool threshold_mode = false;

varying float core_radius_uv;
varying vec3 lamp_color;
varying float detail;
varying vec3 world_up_view;

void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float distance_to_camera = length(center);
	float view_depth = max(-center.z, 0.001);
	// Derive world size from this camera's projection and render target, so FOV/resolution changes keep
	// the authored pixel readability estimate stable.
	float projected_pixels = max(VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]), 1.0);
	float depth_scale = PROJECTION_MATRIX[3][3] == 0.0 ? view_depth : 1.0;
	float units_per_pixel = (2.0 * depth_scale) / projected_pixels;
	float core_diameter = max(size_m, core_min_px * units_per_pixel);
	float halo_diameter = max(core_diameter * 3.0, halo_min_px * units_per_pixel);
	// Move just ahead of the socket along the sightline. A fixed view-Z bias
	// makes off-axis lights slide away from their sockets in wide views.
	float clearance = max(size_m * 0.52, SOCKET_CLEARANCE_M);
	float front = min(clearance, view_depth * 0.5);
	float scale = PROJECTION_MATRIX[3][3] == 0.0 ? 1.0 - front / view_depth : 1.0;
	VERTEX = vec3((center.xy + VERTEX.xy * halo_diameter) * scale, center.z + front);
	detail = smoothstep(6.0, 22.0, size_m / units_per_pixel);
	world_up_view = VIEW_MATRIX[1].xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	core_radius_uv = core_diameter / halo_diameter;
	float inverse_square_gain = (size_m * size_m) / (core_diameter * core_diameter);
	float core_gain = max(inverse_square_gain, readability_gain_floor);
	float distance_fade = 1.0 - smoothstep(distance_fade_start_m, distance_fade_end_m, distance_to_camera);
	vec3 marker_world = (INV_VIEW_MATRIX * vec4(center, 1.0)).xyz;
	float marker_east = marker_world.x;
	float outward_view = sign(marker_east) * (CAMERA_POSITION_WORLD.x - marker_east) / max(distance_to_camera, 0.001);
	vec3 tint = edge_color;
	if (threshold_mode) {
		tint = outward_view >= 0.0 ? threshold_green : threshold_red;
		// Fade through the divider between the two opposing 83 degree beams.
		tint *= smoothstep(0.0, 0.12, abs(outward_view));
	}
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// Compatibility supplies source colours in sRGB. The exposure cap is linear.
	tint = tint * (tint * (0.305306011 * tint + 0.682171111) + 0.012522878);
#endif
	// Cap after the size gain, scale that cap with dusk, then fade the capped output with range. Applying
	// the range fade after the cap keeps the 300–600 m transition visible even at high FW exposure.
	float exposure_cap = display_cap * night_factor / max(world_exposure, 0.001);
	float emission = min(radiance * core_gain, exposure_cap) * distance_fade;
	lamp_color = encode_for_engine(tint * emission);
}

void fragment() {
	vec2 disc = (UV * 2.0 - 1.0) * vec2(1.0, -1.0) / core_radius_uv;
	float r2 = dot(disc, disc);
	float radius = sqrt(r2);
	float core = 1.0 - smoothstep(mix(0.55, 0.94, detail), 1.0, radius);
	float halo = (0.24 * exp(-0.68 * r2) + 0.07 * exp(-0.31 * r2)) * (1.0 - smoothstep(2.4, 3.0, radius));
	if (detail > 0.0 && r2 < 1.0) {
		// The prism bands follow world height as the camera banks. Filter them
		// away before the lens becomes a point on screen.
		float depth = sqrt(1.0 - r2);
		float latitude = dot(vec3(disc, depth), world_up_view);
		float ribs = 0.5 + 0.5 * cos(latitude * 28.0);
		float glass = (0.34 + 0.54 * depth + 0.115 * ribs) * smoothstep(-0.76, -0.66, latitude);
		core *= mix(1.0, glass, detail);
	}
	ALBEDO = lamp_color;
	halo *= 1.0 - detail * core;
	ALPHA = clamp(core + halo, 0.0, 1.0);
}
