// LGT-17: glow authored at the fixed Day. Night exposure is thousands of times higher, so a fixed EMISSION burns white.
// Pass every authored EMISSION of a shaded material through one of these. By day they return it unchanged.
#include "res://render/world/engine_srgb.gdshaderinc"
global uniform float world_exposure;
const float GLOW_DAY_EXPOSURE = 0.6; // render/world/exposure.gd DAY

// 1 by day, then the share of the Day light that reaches the same level on the screen.
float glow_gain() {
	return min(1.0, GLOW_DAY_EXPOSURE / world_exposure);
}

vec3 scale_glow(vec3 authored, float gain) {
	return gain == 1.0 ? authored : encode_lit_for_engine(decode_from_engine(authored) * gain);
}

// A lamp, a screen or luminous paint: it keeps its Day brightness on the screen at every hour.
vec3 steady_glow(vec3 authored) {
	return scale_glow(authored, glow_gain());
}

// A lift that only keeps paint or glass readable. It makes no light, so on the screen it leaves with the daylight.
vec3 daylight_lift(vec3 authored) {
	return scale_glow(authored, glow_gain() * glow_gain());
}

// steady_glow for the ALBEDO of an unshaded material, which the engine does not scale (stored_light.gd).
vec3 steady_unshaded(vec3 authored) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return steady_glow(authored);
#else
	return steady_glow(authored) / EXPOSURE;
#endif
}
