// VQ-01d / CAM-22. One controlled comparison on the stock Stik wing film.
// Keep the authored UVs, sag, roughness and lighting on the moving surfaces.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D artwork : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D film : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float sag;
uniform float film_roughness;
uniform bool bands;
uniform vec3 red : source_color;
uniform vec3 ivory : source_color;
uniform vec3 ink : source_color;
varying float face;

void vertex() {
	// The panel and its aileron both have mesh-local Y up, even when inverted.
	face = NORMAL.y;
}

float coverage(float x, float width, float lo, float hi) {
	return clamp((hi - x) / width + 0.5, 0.0, 1.0)
		- clamp((lo - x) / width + 0.5, 0.0, 1.0);
}

void fragment() {
	vec3 color = texture(artwork, UV).rgb;
	if (bands) {
		// Integrate both mirrored bands across the pixel footprint. Match mean
		// linear luminance 0.187483 of atlas rows 32..479 before shading.
		float width = max(fwidth(UV.x), 0.00001);
		float white = coverage(UV.x, width, 0.285, 0.418599) + coverage(UV.x, width, 0.581401, 0.715);
		float black = coverage(UV.x, width, 0.23, 0.285) + coverage(UV.x, width, 0.715, 0.77);
		vec3 paint = red + white * (ivory - red) + black * (ink - red);
		color = mix(color, paint, 1.0 - step(0.0, face));
	}
	ALBEDO = color;
	ROUGHNESS = film_roughness;
	NORMAL_MAP = texture(film, UV).rgb;
	NORMAL_MAP_DEPTH = sag;
}
