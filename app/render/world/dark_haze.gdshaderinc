// LGT-18: haze that survives the dark on Compatibility.
// That renderer packs FOG into 16-bit floats before exposure (drivers/gles3/shaders/scene.glsl, Godot 4.8-beta2). A
// channel under 0.000061 loses steps and then vanishes, so late twilight turned far land red, blue or black in bands.
// Dark haze is therefore drawn as EMISSION in full precision, and FOG only dims the surface behind it:
//   lit * (1 - a) + haze * a  ==  (lit + haze * a / (1 - a)) * (1 - a)
// By day, and on the other renderers (stored_light.gd keeps their light large), this is the plain custom FOG.
#include "res://render/world/engine_srgb.gdshaderinc"

const float DARK_HAZE = 0.0002; // three times the smallest normal 16-bit float

vec4 haze_fog(vec3 haze, float amount, inout vec3 emission) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	if (min(haze.r, min(haze.g, haze.b)) < DARK_HAZE) {
		// The engine rounds the amount as well, so use the rounded one. Below 1, or nothing would be left to divide by.
		float a = unpackHalf2x16(packHalf2x16(vec2(min(amount, 0.998), 0.0))).x;
		emission = encode_lit_for_engine(decode_from_engine(emission) + haze * (a / (1.0 - a)));
		return vec4(vec3(0.0), a);
	}
#endif
	return vec4(haze, amount);
}
