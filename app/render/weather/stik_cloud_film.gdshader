// S09. Opaque dielectric covering on the Classic Red Stik only.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://render/cloud_sunlight.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"

uniform sampler2D film : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float relief_depth;
uniform float film_roughness;
uniform vec3 sun_dir;
varying vec3 film_position;

void vertex() {
	film_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = texture(film, UV).rgb;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = relief_depth;
	ROUGHNESS = film_roughness;
	SPECULAR = 0.5;
	cloud_transmission = cloud_sunlight(film_position, sun_dir);
	OPENRC_NO_AIR // cloud_shade_shaders.gd adds the haze
}

float grazing(float cosine) {
	float x = 1.0 - cosine;
	return x * x * x * x * x;
}

// Point-sized lights only. Stock indirect lighting stays in the renderer.
// Compare against stock film before promotion. Forward+ does not expose the
// lookup for multiscatter compensation to a custom light function.
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (nl > 0.0 && (LIGHT_IS_DIRECTIONAL || ATTENUATION > 0.00006103515625)) {
		float nv = clamp(dot(NORMAL, VIEW), 0.0001, 1.0);
		vec3 h = normalize(LIGHT + VIEW);
		float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
		float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
		// Burley diffuse and isotropic GGX with a dielectric F0 of 0.04.
		float edge = 2.0 * ROUGHNESS * lh * lh - 0.5;
		float diffuse = (1.0 + edge * grazing(nv)) * (1.0 + edge * grazing(nl));
		float alpha = max(ROUGHNESS * ROUGHNESS, 0.0001);
		float width = alpha * nh;
		float lobe = alpha / (1.0 - nh * nh + width * width);
		float visibility = 0.5 / mix(2.0 * nl * nv, nl + nv, alpha);
		float reflectance = mix(0.04, 1.0, grazing(lh));
		// The fair-weather field has one sun. Coincident directional lights cannot be distinguished.
		vec3 delta = LIGHT - mat3(VIEW_MATRIX) * sun_dir;
		bool primary = LIGHT_IS_DIRECTIONAL && dot(delta, delta) < 0.000004;
		vec3 incident = LIGHT_COLOR * (ATTENUATION * nl * (primary ? cloud_transmission : 1.0) / PI);
		DIFFUSE_LIGHT += incident * diffuse;
		SPECULAR_LIGHT += incident * lobe * lobe * visibility * reflectance * SPECULAR_AMOUNT;
	}
	OPENRC_SUN_BLEND
}
