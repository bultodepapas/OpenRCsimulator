// The finite shower stays behind the Club's ridge mesh. Ordinary depth testing
// hides its feet and keeps foreground aircraft, terrain and trees in front.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://render/world/engine_srgb.gdshaderinc"
#include "res://render/cloud_field.gdshaderinc"
#include "res://render/weather/solar_spectrum.gdshaderinc"

uniform sampler2D shaft_texture : filter_linear_mipmap, repeat_enable;
uniform float water;
uniform vec3 sun_direction;
uniform vec3 direct_rgb;
uniform float haze_density;
global uniform float sim_clock;
global uniform vec3 openrc_cloud_phase;
uniform bool layered;
uniform int appearance_layer_count;
uniform vec4 appearance_layer_parameters[8];
uniform vec4 appearance_layer_motion[8];
uniform int appearance_layer_seeds[8];
uniform float appearance_cloud_density;
uniform float cloud_deck_m;
uniform float cloud_scale;
uniform vec2 cloud_offset;
uniform int cloud_seed;
uniform float cloud_coverage;
uniform float cluster_strength;
uniform float cirrus_strength;
uniform float cirrus_coverage;
varying vec3 world_p;
varying float transmission;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 slope = sun_direction.xz / max(sun_direction.y, 0.035);
	float clear = 1.0;
	if (layered) {
		for (int i = 0; i < appearance_layer_count; i++) {
			vec4 layer = appearance_layer_parameters[i];
			if (world_p.y >= layer.x) { continue; }
			vec4 flow = appearance_layer_motion[i];
			vec2 cells = (world_p.xz + slope * (layer.x - world_p.y)) / layer.y + flow.xy;
			if (i == int(openrc_cloud_phase.z)) cells += openrc_cloud_phase.xy;
			uint seed = uint(appearance_layer_seeds[i]);
			float density = int(round(flow.w)) == 1
					? cloud_stretched_density(cells, seed, layer.z, vec2(3.0, 51.0) / 64.0)
					: cloud_density(cells, seed, layer.z, flow.z);
			if (int(round(flow.w)) == 3) density = stratus_body(density, sun_direction.y, layer.z);
			clear *= 1.0 - clamp(density * layer.w * appearance_cloud_density, 0.0, 1.0);
		}
	} else if (world_p.y < cloud_deck_m) {
		vec2 cells = (world_p.xz + slope * (cloud_deck_m - world_p.y)) * cloud_scale / cloud_deck_m
				+ cloud_offset + openrc_cloud_phase.xy;
		clear -= cloud_density(cells, uint(cloud_seed), cloud_coverage, cluster_strength);
		clear -= cirrus_strength * cloud_stretched_density(cells, uint(cloud_seed) + 15485863u,
				cirrus_coverage, vec2(3.0, 51.0) / 64.0);
	}
	transmission = exp(-8.0 * (1.0 - clear));
}

void fragment() {
	vec3 sight = world_p - CAMERA_POSITION_WORLD;
	float theta = acos(clamp(dot(normalize(sight), -sun_direction), -1.0, 1.0));
	vec2 spectral_uv = solar_spectrum_uv(theta);
	vec2 dx = dFdx(spectral_uv);
	vec2 dy = dFdy(spectral_uv);
	vec2 streak_uv = vec2(UV.x * 2.3 + UV.y * 0.10, UV.y * 0.64 - sim_clock * (3.0 / 1024.0));
	vec2 streak_dx = dFdx(streak_uv);
	vec2 streak_dy = dFdy(streak_uv);
	if (theta >= radians(78.0)) { discard; }
	vec3 spectrum = textureGrad(bow_lut, spectral_uv, dx, dy).rgb;
	// Broad support keeps a complete bow possible. Drifting wet strands and
	// feathered edges break its symmetry without moving the optical cone.
	float strands = textureGrad(shaft_texture, streak_uv, streak_dx, streak_dy).a;
	float edge = 1.0 - smoothstep(0.70, 1.0, abs(2.0 * UV.x - 1.0));
	float top = smoothstep(0.0, 0.22, UV.y);
	float column = mix(0.10, 0.28, strands) * edge * top;
	ALBEDO = encode_for_engine(spectrum * direct_rgb * SPECTRAL_RESPONSE
			* transmission * exp(-haze_density * length(sight)));
	ALPHA = water * column;
}
