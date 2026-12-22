// S09. One field for every sun receiver. Use the selected layer and drift from
// Atmosphere, even when the cache misses. Leave sky fill, lamps and haze alone.
#include "res://render/cloud_field.gdshaderinc"
#include "res://render/cloud_shadow_map.gdshaderinc"

global uniform vec2 cloud_drift_offset;
global uniform vec3 openrc_cloud_phase;
uniform float cloud_coverage = 0.35;
uniform float cloud_scale = 6.0;
uniform uint cloud_seed = 1253u;
uniform float cluster_strength = 0.0;
uniform float cloud_deck_m = 1500.0;
uniform float cloud_shadow_strength = 0.0;
uniform bool appearance_cloud_shadow = false;
uniform bool appearance_shadow_stratus = false;
uniform float appearance_shadow_scale_m = 250.0;
uniform float appearance_shadow_coverage = 0.35;
uniform float appearance_shadow_density = 1.0;
uniform uint appearance_shadow_seed = 1253u;
uniform float appearance_shadow_cluster = 0.0;
varying float cloud_transmission;

float cloud_sunlight(vec3 point, vec3 sun) {
	if (cloud_shadow_strength <= 0.0 || cloud_coverage <= 0.0 || sun.y <= 0.01 || point.y >= cloud_deck_m) {
		return 1.0;
	}
	vec2 deck = cloud_intercept(point, sun, cloud_deck_m);
	float density;
	if (appearance_cloud_shadow) {
		density = cloud_shadow_density(deck / max(appearance_shadow_scale_m, 1.0) + cloud_drift_offset + openrc_cloud_phase.xy,
			appearance_shadow_seed, appearance_shadow_coverage, appearance_shadow_cluster);
		if (appearance_shadow_stratus) density = stratus_body(density, sun.y, appearance_shadow_coverage);
		density *= appearance_shadow_density;
	} else {
		density = cloud_shadow_density(deck * (cloud_scale / cloud_deck_m) + cloud_drift_offset + openrc_cloud_phase.xy,
			cloud_seed, cloud_coverage, cluster_strength);
	}
	return 1.0 - clamp(cloud_shadow_strength * density, 0.0, 1.0) * smoothstep(0.01, 0.1, sun.y);
}
