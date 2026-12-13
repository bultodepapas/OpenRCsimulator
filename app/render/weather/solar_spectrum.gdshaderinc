// Peak-normalized primary and secondary lobes baked by the native RainbowLab.
uniform sampler2D bow_lut : repeat_disable, filter_linear_mipmap;
const float SPECTRAL_RESPONSE = 3.0;
vec2 solar_spectrum_uv(float theta) {
	return vec2(theta * (2.0 / PI), 0.5);
}
