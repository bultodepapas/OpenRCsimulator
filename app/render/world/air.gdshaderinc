// LGT-32: one law of haze for everything that is drawn. Air scatters blue light more than red, so far ridges separate by
// colour and not only by brightness. A surface shader ends its fragment() with OPENRC_AIR(light, through).
// cloud_shade_shaders.gd adds the same to every other lit shader (air_object.gdshaderinc).
#include "res://render/world/dark_haze.gdshaderinc"
#include "res://render/world/air_light.gdshaderinc"
#include "res://render/world/air_veil.gdshaderinc"

global uniform vec4 openrc_air_colour; // extinction of red, green and blue, against green (air.gd). Equal: grey haze
global uniform vec4 openrc_air_mist;   // morning mist (air_light.gdshaderinc). x = 0: none
global uniform vec4 openrc_air_glow2;  // the fainter glow while sun and moon both have one; how narrow it is
global uniform vec4 openrc_air_glow2_at; // toward it; its height (radians)

vec3 openrc_air_toward(vec3 oa_v, vec3 oa_haze, vec3 oa_sun, vec3 oa_beam, vec3 oa_glow, vec3 oa_at, float oa_narrow, float oa_height) {
	return openrc_air_light(oa_v, oa_haze, oa_sun, oa_beam, oa_glow, oa_at, oa_narrow, oa_height)
		+ openrc_air_glow(oa_v, openrc_air_glow2.rgb, openrc_air_glow2_at.xyz, openrc_air_glow2.w, openrc_air_glow2_at.w);
}

// The share of each colour that comes through `oa_path` metres of air. `oa_beta`: extinction of green light (1/m).
vec3 openrc_air_through(float oa_beta, vec3 oa_eye, vec3 oa_v, float oa_path) {
	return exp(-oa_beta * oa_path * openrc_air_colour.rgb) * openrc_mist_to_point(openrc_air_mist, oa_eye.y, oa_v.y, oa_path);
}

// FOG has one amount for all colours. It gets that of the colour which comes through best. The surface itself is dimmed
// in the others, and the haze gets as much more of them.
vec4 openrc_air_fog(vec3 oa_light, vec3 oa_through, inout vec3 oa_paint, inout vec3 oa_glow) {
	float oa_clear = max(oa_through.r, max(oa_through.g, oa_through.b));
	vec3 oa_dim = oa_through / max(oa_clear, 1e-5);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	oa_dim = pow(oa_dim, vec3(0.4545)); // ALBEDO and EMISSION are still encoded here
#endif
	oa_paint *= oa_dim;
	oa_glow *= oa_dim;
	return haze_fog(oa_light * (1.0 - oa_through) / max(1.0 - oa_clear, 1e-6), 1.0 - oa_clear, oa_glow);
}

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define OPENRC_AIR(OA_LIGHT, OA_THROUGH) { vec3 oa_paint = ALBEDO; vec3 oa_glow = EMISSION; FOG = openrc_air_fog(OA_LIGHT, OA_THROUGH, oa_paint, oa_glow); ALBEDO = oa_paint; EMISSION = oa_glow; openrc_air_veil = vec4(OA_LIGHT * (1.0 - OA_THROUGH), max(OA_THROUGH.r, max(OA_THROUGH.g, OA_THROUGH.b))); }
#elif defined(OPENRC_AIR_GLOWS)
#define OPENRC_AIR(OA_LIGHT, OA_THROUGH) { vec3 oa_paint = ALBEDO; vec3 oa_glow = EMISSION; FOG = openrc_air_fog(OA_LIGHT, OA_THROUGH, oa_paint, oa_glow); ALBEDO = oa_paint; EMISSION = oa_glow; }
#else
#define OPENRC_AIR(OA_LIGHT, OA_THROUGH) { vec3 oa_paint = ALBEDO; vec3 oa_glow = vec3(0.0); FOG = openrc_air_fog(OA_LIGHT, OA_THROUGH, oa_paint, oa_glow); ALBEDO = oa_paint; }
#endif
