// LGT-27: one sum of sunlight and sky light on Compatibility. The engine draws a light that casts shadows in a second pass
// and adds it to the first on the screen, after the tone curve (Godot #90259). Two halves of white then make far more than
// white: sunlit grass came out twice as bright as on High, and white film burned out. Every light() ends with
// OPENRC_SUN_BLEND, which gives the sun only what is missing between the sky-lit surface and the correct sum.
// sun_blend.gd sends the values. Haze is part of that sum too: fragment() reports it (air_veil.gdshaderinc). High and
// Mobile add light before the tone curve and compile nothing here.
#include "res://render/world/air_veil.gdshaderinc"
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
global uniform vec4 openrc_blend_fill; // the sky's light on surfaces times exposure; a: exposure, for the sun
global uniform vec4 openrc_blend_sun;  // xyz: toward the light, or zero when there is nothing to correct; w: factor on the result

vec3 openrc_sun_share(vec3 sunlight, vec3 albedo, vec4 veil) {
	// ACES followed by the sRGB curve is close to y / (y + KNEE). With that shape the correct sum needs no pow().
	const float KNEE = 0.23;
	// ACES also mixes the channels. A quarter of its matrix fits saturated paint best.
	const mat3 BLEED = mat3(vec3(0.8993, 0.0886, 0.0121), vec3(0.0190, 0.9771, 0.0039), vec3(0.0071, 0.0335, 0.9594));
	vec3 sky = (openrc_blend_fill.rgb * albedo * veil.a + veil.rgb * openrc_blend_fill.a / openrc_blend_sun.w) * BLEED;
	vec3 sun = sunlight * openrc_blend_fill.a * veil.a * BLEED;
	vec3 below = sky + KNEE;
	return openrc_blend_sun.w * KNEE * KNEE / (below * below + sky * sun);
}

#define OPENRC_SUN_BLEND if (LIGHT_IS_DIRECTIONAL && dot(LIGHT, mat3(VIEW_MATRIX) * openrc_blend_sun.xyz) > 0.9999) { vec3 os_share = openrc_sun_share(DIFFUSE_LIGHT * (1.0 - METALLIC) * ALBEDO + SPECULAR_LIGHT, ALBEDO, openrc_air_veil); DIFFUSE_LIGHT *= os_share; SPECULAR_LIGHT *= os_share; }
#else
#define OPENRC_SUN_BLEND
#endif
