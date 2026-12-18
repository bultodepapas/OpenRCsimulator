// FIELD-WORLD-PLAN FW-33/FW-35: a self-luminous point (LED, lamp, beacon) as a camera-facing quad.
// Physical core: `size_m` across at `radiance` (scene-linear, sun irradiance = 1). Far away the quad is held at
// `min_px` pixels in the current camera and its radiance scaled down by the area ratio, so flux is conserved: a
// navigation LED vanishes in daylight but blazes under the night exposure, as real ones do.
// `display_cap` / `world_exposure` limits the on-screen value after exposure, so a saturated LED keeps its hue instead of
// clipping to white under the night exposure (ACES desaturates very bright values); it never brightens anything.
// Optional flashing on sim_clock (never TIME): `flash` = (period s, pulse s, second pulse offset s, 1) for hard strobe
// pulses, or (period s, rise s, fall s, 2) for a soft anti-collision beacon (smooth swell and fade, as a rotating
// beacon's lobe sweeping past the eye); periods must be multiples of 1/1024 s so the clock wrap is seamless.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://render/world/engine_srgb.gdshaderinc"

global uniform float sim_clock;
global uniform float world_exposure; // the eye's current adaptation (render/world/exposure.gd)
global uniform bool aircraft_reduced_flashes;
uniform bool aircraft_emitter = false;

uniform vec3 light_color : source_color = vec3(1.0);
uniform float radiance = 2.0;
uniform float size_m = 0.02;
// Reference aperture for unresolved flux. Zero preserves the original size-dependent response.
uniform float halo_reference_m = 0.0;
uniform float min_px = 2.5;
uniform vec4 flash = vec4(1.0, 0.0, 0.0, 0.0);
uniform float display_cap = 1.5;

varying float gain;
varying float physical_lens;
uniform vec4 landing_cone = vec4(0.0); // local beam axis and cosine of half-angle
varying float lens_gain;

void vertex() {
	physical_lens = UV2.x;
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, size_m * 0.55 * UV2.y, 0.0, 1.0)).xyz;
	lens_gain = 1.0;
	if (landing_cone.w > 0.0) {
		// Soft spill from the lens outside the bright forward cone, no glare through the housing.
		vec3 eye = PROJECTION_MATRIX[3][3] == 0.0 ? normalize(-MODELVIEW_MATRIX[3].xyz) : vec3(0.0, 0.0, 1.0);
		float facing = max(dot(normalize(mat3(MODELVIEW_MATRIX) * landing_cone.xyz), eye), 0.0);
		lens_gain = mix(0.18 * facing, 1.0, smoothstep(landing_cone.w, 1.0, facing));
	}
	float depth_scale = PROJECTION_MATRIX[3][3] == 0.0 ? max(-center.z, 0.001) : 1.0;
	float metres_per_pixel = 2.0 * depth_scale / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	// Project the scaled lens footprint onto both view axes, retaining generic sprite sizing.
		vec2 projected_scale = vec2(length(vec3(MODELVIEW_MATRIX[0].x, MODELVIEW_MATRIX[1].x, MODELVIEW_MATRIX[2].x)),
			length(vec3(MODELVIEW_MATRIX[0].y, MODELVIEW_MATRIX[1].y, MODELVIEW_MATRIX[2].y)));
		vec2 physical_size = size_m * mix(vec2(1.0), projected_scale, UV2.y);
		vec2 size = max(physical_size, vec2(min_px * metres_per_pixel));
	if (physical_lens > 0.5) {
		VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
		gain = 1.0;
	} else {
		VERTEX = center + vec3(VERTEX.xy * size, 0.0);
		NORMAL = vec3(0.0, 0.0, 1.0);
		vec2 flux_size = halo_reference_m > 0.0 ? vec2(halo_reference_m) : physical_size;
		gain = (flux_size.x * flux_size.y) / (size.x * size.y);
		// The physical dome supplies close detail. Keep the old footprint for unresolved lamps.
		gain *= mix(1.0, 1.0 - smoothstep(3.0, 12.0, max(physical_size.x, physical_size.y) / metres_per_pixel), UV2.y);
	}
	if (flash.w > 0.5 && !(aircraft_emitter && aircraft_reduced_flashes)) {
		float t = mod(sim_clock, flash.x);
		if (flash.w > 1.5) {
			gain *= t < flash.y ? smoothstep(0.0, flash.y, t) : 1.0 - smoothstep(flash.y, flash.y + flash.z, t);
		} else {
			gain *= (t < flash.y || (flash.z > 0.0 && t >= flash.z && t < flash.z + flash.y)) ? 1.0 : 0.0;
		}
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float shape = 1.0;
	if (physical_lens > 0.5) {
		if (!FRONT_FACING) { discard; }
		shape = 0.4 + 0.6 * sqrt(max(dot(normalize(NORMAL), normalize(VIEW)), 0.0));
	}
	float cap = physical_lens > 0.5 ? min(display_cap, 0.9) : display_cap;
	ALBEDO = encode_for_engine(light_color * min(radiance * gain, cap / world_exposure) * shape);
	ALPHA = lens_gain * (physical_lens > 0.5 ? 1.0 : exp(-4.0 * dot(p, p)));
}
