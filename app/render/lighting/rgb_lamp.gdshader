// Per-instance aircraft lamp and bounded VFX material.
// Billboard mode replaces the legacy sim_clock/world_exposure globals with local supplied values.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "res://render/world/engine_srgb.gdshaderinc"
global uniform bool aircraft_reduced_flashes;

uniform vec3 light_color : source_color = vec3(1.0);
uniform float radiance = 2.0;
uniform float effect_gain = 1.0;
uniform float size_m = 0.02;
// Reference aperture for unresolved flux. Zero preserves the original size-dependent response.
uniform float halo_reference_m = 0.0;
uniform float min_px = 2.5;
uniform vec4 flash = vec4(1.0, 0.0, 0.0, 0.0); // period, pulse, second pulse offset, 1; or period, rise, fall, 2 (soft beacon)
uniform float display_cap = 1.5;
uniform float local_exposure = 1.0;
uniform float local_clock = 0.0;
uniform float vfx_mode = 0.0; // 0 = projection-aware billboard, 1 = pre-oriented VFX instances
uniform float radial_shape = 1.0; // VFX only: 1 = spark, 0 = ribbon
uniform float ribbon_min_width_px = 1.25;
uniform float ribbon_max_width_m = 0.35;

varying float billboard_gain;
varying float physical_lens;
uniform vec4 landing_cone = vec4(0.0); // local beam axis and cosine of half-angle
varying float lens_gain;

vec3 to_linear_srgb(vec3 c) {
	vec3 low = c / 12.92;
	vec3 high = pow((c + vec3(0.055)) / 1.055, vec3(2.4));
	return mix(high, low, lessThanEqual(c, vec3(0.04045)));
}

void vertex() {
	physical_lens = vfx_mode < 0.5 ? UV2.x : 0.0;
	vec3 centre = (MODELVIEW_MATRIX * vec4(0.0, vfx_mode < 0.5 ? size_m * 0.55 * UV2.y : 0.0, 0.0, 1.0)).xyz;
	lens_gain = 1.0;
	if (landing_cone.w > 0.0) {
		// Soft spill from the lens outside the bright forward cone, no glare through the housing.
		vec3 eye = PROJECTION_MATRIX[3][3] == 0.0 ? normalize(-MODELVIEW_MATRIX[3].xyz) : vec3(0.0, 0.0, 1.0);
		float facing = max(dot(normalize(mat3(MODELVIEW_MATRIX) * landing_cone.xyz), eye), 0.0);
		lens_gain = mix(0.18 * facing, 1.0, smoothstep(landing_cone.w, 1.0, facing));
	}
	float gain = 1.0;
	if (vfx_mode < 0.5) {
		float depth_scale = PROJECTION_MATRIX[3][3] == 0.0 ? max(-centre.z, 0.001) : 1.0;
		float metres_per_pixel = 2.0 * depth_scale / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
		// Project the scaled lens footprint onto both view axes, retaining generic sprite sizing.
		vec2 projected_scale = vec2(length(vec3(MODELVIEW_MATRIX[0].x, MODELVIEW_MATRIX[1].x, MODELVIEW_MATRIX[2].x)),
			length(vec3(MODELVIEW_MATRIX[0].y, MODELVIEW_MATRIX[1].y, MODELVIEW_MATRIX[2].y)));
		vec2 physical_size = size_m * mix(vec2(1.0), projected_scale, UV2.y);
		vec2 size = max(physical_size, vec2(min_px * metres_per_pixel));
		if (physical_lens > 0.5) {
			VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
			NORMAL = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
		} else {
			VERTEX = centre + vec3(VERTEX.xy * size, 0.0);
			vec2 flux_size = halo_reference_m > 0.0 ? vec2(halo_reference_m) : physical_size;
			gain = (flux_size.x * flux_size.y) / (size.x * size.y);
			gain *= mix(1.0, 1.0 - smoothstep(3.0, 12.0, max(physical_size.x, physical_size.y) / metres_per_pixel), UV2.y);
		}
		if (flash.w > 0.5 && flash.x > 0.0 && !aircraft_reduced_flashes) {
			float t = mod(max(local_clock, 0.0), flash.x);
			if (flash.w > 1.5) { // soft beacon: (period, rise, fall, 2), as light_sprite.gdshader
				gain *= t < flash.y ? smoothstep(0.0, flash.y, t) : 1.0 - smoothstep(flash.y, flash.y + flash.z, t);
			} else {
				bool on = t < flash.y || (flash.z > 0.0 && t >= flash.z && t < flash.z + flash.y);
				gain *= on ? 1.0 : 0.0;
			}
		}
	} else {
		vec3 position = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		if (radial_shape < 0.5) {
			vec3 side_axis_view = (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
			float side_width_m = length(side_axis_view);
			if (side_width_m > 0.000001) {
				float depth_scale = PROJECTION_MATRIX[3][3] == 0.0 ? max(-centre.z, 0.001) : 1.0;
				float metres_per_pixel = 2.0 * depth_scale / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
				float requested_width_m = max(side_width_m, ribbon_min_width_px * metres_per_pixel);
				float maximum_width_m = max(ribbon_max_width_m, side_width_m);
				float expanded_width_m = min(requested_width_m, maximum_width_m);
				if (expanded_width_m > side_width_m) {
					position += side_axis_view * VERTEX.y * (expanded_width_m / side_width_m - 1.0);
					gain = side_width_m / expanded_width_m;
				}
			}
		}
		VERTEX = position;
	}
	if (physical_lens < 0.5) { NORMAL = vec3(0.0, 0.0, 1.0); }
	billboard_gain = gain;
}

void fragment() {
	// A resolved lens keeps its curved shading below clipping; the distant halo retains its original cap.
	float cap = max(physical_lens > 0.5 ? min(display_cap, 0.9) : display_cap, 0.0) / max(local_exposure, 0.001);
	if (vfx_mode > 0.5) {
		vec2 p = UV * 2.0 - 1.0;
		float spark_mask = exp(-5.0 * dot(p, p));
		float ribbon_mask = 1.0 - smoothstep(0.62, 1.0, abs(p.y));
		float mask = mix(ribbon_mask, spark_mask, clamp(radial_shape, 0.0, 1.0));
		ALBEDO = encode_for_engine(to_linear_srgb(COLOR.rgb) * min(max(radiance, 0.0), cap) * max(effect_gain, 0.0));
		ALPHA = mask * COLOR.a * (radial_shape < 0.5 ? billboard_gain : 1.0);
	} else {
		vec2 p = UV * 2.0 - 1.0;
		float shape = 1.0;
		if (physical_lens > 0.5) {
			if (!FRONT_FACING) { discard; }
			shape = 0.4 + 0.6 * sqrt(max(dot(normalize(NORMAL), normalize(VIEW)), 0.0));
		}
		ALBEDO = encode_for_engine(light_color * min(max(radiance * billboard_gain, 0.0), cap) * max(effect_gain, 0.0) * shape);
		ALPHA = lens_gain * (physical_lens > 0.5 ? 1.0 : exp(-4.0 * dot(p, p)));
	}
}
