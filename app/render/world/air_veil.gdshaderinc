// What the air does to a surface on Compatibility, for sun_blend.gdshaderinc: the light of the haze in front of it, and
// the share of its own light that comes through. fragment() must set it: with OPENRC_AIR, or here for a surface without haze.
#ifndef OPENRC_AIR_VEIL
#define OPENRC_AIR_VEIL
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
varying vec4 openrc_air_veil;
#define OPENRC_NO_AIR openrc_air_veil = vec4(0.0, 0.0, 0.0, 1.0);
#else
#define OPENRC_NO_AIR
#endif
#endif
