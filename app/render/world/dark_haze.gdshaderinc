// LGT-18: haze that survives the dark on Compatibility.
// That renderer packs FOG into 16-bit floats before exposure (drivers/gles3/shaders/scene.glsl, Godot 4.8-beta2). A
// channel under 0.000061 loses steps and then vanishes, so late twilight turned far land red, blue or black in bands.
// Dark haze is therefore drawn as EMISSION in full precision, and FOG only dims the surface behind it:
//   lit * (1 - a) + haze * a  ==  (lit + haze * a / (1 - a)) * (1 - a)
// By day this is the plain custom FOG. High and Mobile store night light multiplied by a factor (stored_light.gd), and the
// engine applies it to lamps and emission but not to a custom FOG. EXPOSURE is its inverse, and 1 by day. Without it the
// haze was missing from sunset on, and far mountains turned black.
#include "res://render/world/engine_srgb.gdshaderinc"

const float DARK_HAZE = 0.0002; // three times the smallest normal 16-bit float

// The oa_ names avoid the uniforms of the shaders around it (air_light.gdshaderinc).
vec4 haze_fog(vec3 oa_haze, float oa_amount, inout vec3 oa_emission) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	if (min(oa_haze.r, min(oa_haze.g, oa_haze.b)) < DARK_HAZE) {
		// The engine rounds the amount as well, so use the rounded one. Below 1, or nothing would be left to divide by.
		float oa_a = unpackHalf2x16(packHalf2x16(vec2(min(oa_amount, 0.998), 0.0))).x;
		oa_emission = encode_lit_for_engine(decode_from_engine(oa_emission) + oa_haze * (oa_a / (1.0 - oa_a)));
		return vec4(vec3(0.0), oa_a);
	}
	return vec4(oa_haze, oa_amount);
#else
	return vec4(oa_haze / EXPOSURE, oa_amount);
#endif
}
