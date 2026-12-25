// LGT-24: cloud shade for a surface that has no light() of its own. cloud_shade.gd adds this text, and one of the two
// endings below, to the compiled copy of the material's shader. The light() here repeats the engine's own surface model
// (Godot 4.8-beta2, scene_forward_lights_inc.glsl and drivers/gles3/shaders/scene.glsl): Burley or Lambert diffuse,
// GGX highlights, backlight and clear coat. tests/check_cloud_shade.gd draws both and compares them. Only the sun or
// moon is shaded. Lamps, sky fill, reflections and glow pass through unchanged.
#include "res://render/cloud_field.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"

global uniform vec4 openrc_shade_sun;  // toward the light, and how much of it the thickest cloud takes (0 = no shade)
global uniform vec4 openrc_shade_deck; // height (m), noise cells per metre, coverage, clusters
global uniform vec4 openrc_shade_look; // drift (cells), 1 for closed stratus, density of the deck
global uniform uint openrc_shade_seed;
global uniform sampler2D openrc_shade_tile : filter_linear, repeat_enable;

// light() declares only os_ names: Godot refuses a local name that the shader uses for a uniform or varying.
varying vec3 openrc_shade_point;
varying float openrc_shade_specular;
#ifdef OPENRC_SHADE_COAT
varying vec3 openrc_shade_coat_normal;
varying vec2 openrc_shade_coat;
#endif

// The same shade as cloud_sunlight.gdshaderinc, from the tile only.
float openrc_cloud_shade(vec3 point) {
	if (point.y >= openrc_shade_deck.x) return 1.0;
	vec3 sun = openrc_shade_sun.xyz;
	vec2 cells = cloud_intercept(point, sun, openrc_shade_deck.x) * openrc_shade_deck.y + openrc_shade_look.xy;
	float noise = textureLod(openrc_shade_tile, cells / float(CLOUD_FIELD_PERIOD), 0.0).r;
	float density = cloud_field_threshold(noise, cloud_cluster_coverage(cells, openrc_shade_seed, openrc_shade_deck.z, openrc_shade_deck.w));
	if (openrc_shade_look.z > 0.5) density = stratus_body(density, sun.y, openrc_shade_deck.z);
	return 1.0 - clamp(openrc_shade_sun.w * density * openrc_shade_look.w, 0.0, 1.0) * smoothstep(0.01, 0.1, sun.y);
}

float openrc_shade_fresnel(float u) {
	float m = 1.0 - u;
	float m2 = m * m;
	return m2 * m2 * m;
}

float openrc_shade_ggx(vec3 normal, vec3 halfway, float alpha) {
	float a = clamp(dot(normal, halfway), 0.0, 1.0) * alpha;
	vec3 across = cross(normal, halfway); // exact near the peak, where 1 - cos^2 is not
	float k = alpha / (dot(across, across) + a * a);
	return k * k / PI;
}

void light() {
	vec3 os_beam = LIGHT_COLOR * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL && openrc_shade_sun.w > 0.0 && dot(LIGHT, mat3(VIEW_MATRIX) * openrc_shade_sun.xyz) > 0.9999) {
		os_beam *= openrc_cloud_shade(openrc_shade_point);
	}
	float os_n_dot_l = min(dot(NORMAL, LIGHT), 1.0);
	float os_lit = max(os_n_dot_l, 0.0);
	float os_n_dot_v = max(dot(NORMAL, VIEW), 1e-4);
	vec3 os_halfway = normalize(VIEW + LIGHT);
	float os_l_dot_h = clamp(dot(LIGHT, os_halfway), 0.0, 1.0);
	float os_l_dot_h5 = openrc_shade_fresnel(os_l_dot_h);
	float os_under_coat = 1.0;
#ifdef OPENRC_SHADE_COAT
	float os_coat_fresnel = mix(0.04, 1.0, os_l_dot_h5) * openrc_shade_coat.x;
	os_under_coat = 1.0 - os_coat_fresnel;
	SPECULAR_LIGHT += os_beam * SPECULAR_AMOUNT * openrc_shade_ggx(openrc_shade_coat_normal, os_halfway, mix(0.001, 0.1, openrc_shade_coat.y))
		* 0.25 / (os_l_dot_h * os_l_dot_h + 1e-4) * os_coat_fresnel * clamp(dot(openrc_shade_coat_normal, LIGHT), 0.0, 1.0);
#endif
	if (METALLIC < 1.0) {
#if defined(OPENRC_SHADE_WRAP)
		float os_diffuse = max(0.0, (os_n_dot_l + ROUGHNESS) / ((1.0 + ROUGHNESS) * (1.0 + ROUGHNESS))) / PI;
#elif defined(OPENRC_SHADE_BURLEY)
		float os_edge = 2.0 * os_l_dot_h * os_l_dot_h * ROUGHNESS - 0.5;
		float os_diffuse = (1.0 + os_edge * openrc_shade_fresnel(os_n_dot_v)) * (1.0 + os_edge * openrc_shade_fresnel(os_lit)) * os_lit / PI;
#else
		float os_diffuse = os_lit / PI;
#endif
		DIFFUSE_LIGHT += os_beam * os_diffuse * os_under_coat;
#ifdef OPENRC_SHADE_BACKLIGHT
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		DIFFUSE_LIGHT += os_beam * (1.0 / PI - os_diffuse) * BACKLIGHT * os_under_coat;
#else
		DIFFUSE_LIGHT += os_beam * (1.0 / PI - os_diffuse) * BACKLIGHT;
#endif
#endif
	}
#ifndef OPENRC_SHADE_NO_SPECULAR
	if (ROUGHNESS > 0.0) {
		float os_alpha = ROUGHNESS * ROUGHNESS;
		vec3 os_f0 = mix(vec3(0.16 * openrc_shade_specular * openrc_shade_specular), ALBEDO, METALLIC);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY && defined(OPENRC_SHADE_COAT)
		os_f0 = mix(os_f0, clamp(os_f0 * (os_f0 * (0.941892 - 0.263008 * os_f0) + 0.346479) - 0.0285998, 0.0, 1.0), openrc_shade_coat.x);
#endif
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		float os_f90 = clamp(50.0 * os_f0.g, 0.0, 1.0);
#else
		float os_f90 = clamp(dot(os_f0, vec3(50.0 * 0.33)), METALLIC, 1.0);
#endif
		float os_visible = 0.5 / mix(2.0 * os_lit * os_n_dot_v, os_lit + os_n_dot_v, os_alpha);
		vec3 os_highlight = os_lit * openrc_shade_ggx(NORMAL, os_halfway, os_alpha) * os_visible * (os_f0 + (os_f90 - os_f0) * os_l_dot_h5);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
		// High returns the light that rough metal scatters more than once. The engine reads it from a table that shaders
		// cannot reach (integrate_dfg.glsl). This is a fit to it, within 2% of the highlight on average and 10% at the edge.
		float os_r = ROUGHNESS;
		vec3 os_fit = vec3(1.0, os_r, os_r * os_r) * mat3(vec3(3.166, -5.799, 3.221), vec3(-9.677, 24.071, -12.769), vec3(7.306, -22.223, 14.928));
		os_highlight *= 1.0 + os_f0 * max(os_r * dot(os_fit, vec3(1.0, os_n_dot_v, os_n_dot_v * os_n_dot_v)), 0.0);
#endif
		SPECULAR_LIGHT += os_highlight * os_beam * os_under_coat * SPECULAR_AMOUNT;
	}
#endif
	OPENRC_SUN_BLEND
}
