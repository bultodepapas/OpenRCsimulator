// Adapted from Boujie Water Shader by Zach Bernal and contributors (MIT).
// Source: assets/landscape/lake/water-source/boujie_water.gdshader
// Commit: 25f3c2da458e0a4f65bdb5903dc068b050930c06
//
// Finite freshwater surface for Godot 4.7.2. The basin renderer supplies UV2.x
// as signed nearest-shore distance in metres and a horizontal mesh at the mean
// water level. Water geometry uses only the shared lake-physics analytic
// height; no Gerstner or horizontal vertex displacement.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	, specular_occlusion_disabled // LGT-45: it follows unexposed light, so the water turned dark after sunset
#endif
	;

global uniform float sim_clock;
#include "res://render/rotor/surface_wash.gdshaderinc"

#ifdef OPENRC_LAKE_CAPTURE
// M3 diagnostics are compiled only for still captures.
// 1 removes transmission, 2 body scatter, 3 direct lights, 4 fog, 5 separates radiance.
uniform int lake_term = 0;

float water_fresnel(float cosine) {
	const float eta = 1.333;
	float ct = sqrt(1.0 - (1.0 - cosine * cosine) / (eta * eta));
	float rs = (cosine - eta * ct) / (cosine + eta * ct);
	float rp = (eta * cosine - ct) / (eta * cosine + ct);
	return 0.5 * (rs * rs + rp * rp);
}
#endif

// SA-16: the ground's spatial cloud shade also removes the sun's direct light from the water. Same field, same
// shared tile (render/cloud_shadow_map.gd) and the same uniforms the atmosphere already commits to the ground;
// strength 0 (the default, Cloud shadows Off, or no clouds) skips it, leaving the transmission at 1.
#include "res://render/cloud_sunlight.gdshaderinc"
#include "res://render/world/air.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
// Optional native High capture; the normal probe path stays active by default.
uniform bool planar_reflection_enabled = false;
// Mirror the haze near the horizon where neither a probe nor the sky map can be used (lake_reflection.gd).
uniform bool mirror_haze = false;
// The adapter supplies linear HDR, not an sRGB/display-referred image.
uniform sampler2D reflection_texture : repeat_disable, filter_linear;

uniform vec4 shallow_color : source_color = vec4(0.20, 0.43, 0.40, 1.0);
uniform vec4 deep_color : source_color = vec4(0.025, 0.115, 0.15, 1.0);
uniform vec4 foam_color : source_color = vec4(0.70, 0.82, 0.78, 1.0);
uniform float absorption_per_m : hint_range(0.05, 2.0) = 0.46;
uniform float deep_reference_depth_m : hint_range(1.0, 12.0) = 5.0;
uniform float refraction_strength : hint_range(0.0, 0.025) = 0.006;
uniform float shore_fade_m : hint_range(0.1, 12.0) = 5.5;
uniform float shore_foam_start_m : hint_range(0.0, 1.0) = 0.02;
uniform float shore_foam_end_m : hint_range(0.1, 2.0) = 0.48;
uniform float water_roughness : hint_range(0.0, 1.0) = 0.22;
// Optional fine reflection detail for near-surface cameras. No displacement.
uniform float ripple_gain = 0.0;
uniform bool aerial_ripples = false;
uniform sampler2D ripple_slopes : repeat_enable, filter_linear_mipmap;
uniform float water_specular : hint_range(0.0, 1.0) = 0.76;

// x amplitude (m), y wavelength (m), z period (s), w heading (rad);
// phase is parallel in wave_phase_rad. These come from the same wave config
// and positive-up function as lake physics. Authored periods are 1024/N s so
// ShaderClock's [0, 1024) wrap remains phase-continuous.
uniform int wave_count = 0;
uniform vec4 wave_params[2];
uniform float wave_phase_rad[2];

// The existing atmosphere owns sky, directional light, haze, and time-of-day.
// This shader mirrors the ground shader's haze uniforms for its custom FOG.
uniform vec3 haze_lin = vec3(0.584, 0.768, 0.846);
uniform vec3 sun_dir = vec3(0.0, 0.707, 0.707);
uniform vec3 sun_lin = vec3(3.14159);
uniform float sun_scatter = 0.0;
uniform vec3 lobe_lin = vec3(0.0);
uniform vec3 lobe_dir = vec3(1.0, 0.0, 0.0);
uniform float lobe_k = 8.0;
uniform float lobe_height = 1.5708;
uniform float beta = 0.00017;

varying vec2 world_ne;
varying float shore_distance_m;
varying vec3 world_position;

vec2 shore_fade_data(float distance_m) {
	if (distance_m <= 0.0) {
		return vec2(0.0);
	}
	if (distance_m >= shore_fade_m) {
		return vec2(1.0, 0.0);
	}
	float t = distance_m / shore_fade_m;
	return vec2(t * t * (3.0 - 2.0 * t), 6.0 * t * (1.0 - t) / shore_fade_m);
}


// Return the unfaded wave height and its exact north/east derivatives. This
// is the core physics sum: amp*sin(k·(north,east) - frequency*time + phase).
float wave_height_raw(vec2 north_east, out vec2 gradient_ne) {
	float height = 0.0;
	gradient_ne = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		if (i >= wave_count) {
			break;
		}
		vec4 wave = wave_params[i];
		float amplitude = wave.x;
		float wavelength = max(wave.y, 0.001);
		float period = max(wave.z, 0.001);
		vec2 direction_ne = vec2(cos(wave.w), sin(wave.w));
		float wave_number = TAU / wavelength;
		float phase = wave_number * dot(direction_ne, north_east)
			- TAU * sim_clock / period + wave_phase_rad[i];
		float sine = sin(phase);
		float cosine = cos(phase);
		height += amplitude * sine;
		gradient_ne += amplitude * wave_number * cosine * direction_ne;
	}
	return height;
}


// The air along `ray`: what the water fades into, and what it mirrors just above the horizon.
vec3 air_toward(vec3 ray, float scatter) {
	return openrc_air_toward(ray, haze_lin, sun_dir, sun_lin * scatter, lobe_lin, lobe_dir, lobe_k, lobe_height);
}


void vertex() {
	vec3 mean_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_ne = vec2(-mean_world_position.z, mean_world_position.x);
	shore_distance_m = UV2.x;
	vec2 ignored_gradient;
	float raw_height = wave_height_raw(world_ne, ignored_gradient);
	VERTEX.y += raw_height * shore_fade_data(shore_distance_m).x;
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}


float view_depth_at(vec2 screen_uv, mat4 inverse_projection) {
	float raw_depth = textureLod(depth_texture, screen_uv, 0.0).r;
	// Compatibility is OpenGL: depth [0,1] maps to NDC Z [-1,1]. Forward+ and
	// Mobile use [0,1] directly; their projection matrices include reverse Z.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(screen_uv * 2.0 - 1.0, raw_depth * 2.0 - 1.0);
#else
	vec3 ndc = vec3(screen_uv * 2.0 - 1.0, raw_depth);
#endif
	vec4 view_position = inverse_projection * vec4(ndc, 1.0);
	return -view_position.z / max(view_position.w, 1e-6);
}


vec2 shore_distance_gradient_ne(vec2 north_east, float distance_m) {
	// Recover the distance-field gradient from screen derivatives. UV2.x is a
	// linearly interpolated nearest-shore distance on the water mesh.
	vec2 north_east_dx = dFdx(north_east);
	vec2 north_east_dy = dFdy(north_east);
	float distance_dx = dFdx(distance_m);
	float distance_dy = dFdy(distance_m);
	float determinant = north_east_dx.x * north_east_dy.y - north_east_dy.x * north_east_dx.y;
	if (abs(determinant) < 1e-8) {
		return vec2(0.0);
	}
	return vec2(
		(distance_dx * north_east_dy.y - distance_dy * north_east_dx.y) / determinant,
		(north_east_dx.x * distance_dy - north_east_dy.x * distance_dx) / determinant
	);
}


void fragment() {
	vec2 raw_gradient_ne;
	float raw_height = wave_height_raw(world_ne, raw_gradient_ne);
	vec2 shore_fade = shore_fade_data(shore_distance_m);
	vec2 shore_gradient_ne = shore_distance_gradient_ne(world_ne, shore_distance_m);
	vec2 gradient_ne = shore_fade.x * raw_gradient_ne + raw_height * shore_fade.y * shore_gradient_ne;
	// From above, the two coherent slopes read as parallel stripes. Blend
	// towards a broader mip-filtered sample of the boat ripple map. Keep the
	// displaced surface, shore fade and close reflection geometry unchanged.
	float eye_height = CAMERA_POSITION_WORLD.y - MODEL_MATRIX[3].y;
	if (aerial_ripples && ripple_gain == 0.0 && eye_height > 8.0) {
		vec2 uv = world_ne / 32.0 - vec2(fract(sim_clock * 0.046875), 0.0);
		vec2 detail = texture(ripple_slopes, uv).rg - 0.5;
		gradient_ne = mix(gradient_ne, 0.073 * detail * shore_fade.x, 0.78 * smoothstep(8.0, 26.0, eye_height));
	}
	vec3 wave_normal_world = normalize(vec3(-gradient_ne.y, 1.0, gradient_ne.x));
	if (ripple_gain > 0.0) {
		// Two crossing bands near 16 cm and 7 cm. Advect at approximately
		// sqrt(g/k + tension*k/density), quantized to the shared clock wrap.
		// Mip filtering attenuates unresolved slopes in the distance.
		vec2 uv = world_ne / 3.2 - vec2(fract(sim_clock * 0.15625), 0.0);
		mat2 turn = mat2(vec2(0.6, -0.8), vec2(0.8, 0.6));
		vec2 cross_uv = turn * world_ne / 1.44 - vec2(fract(sim_clock * 0.234375), 0.0);
		vec2 slope = texture(ripple_slopes, uv).rg - 0.5;
		slope += 0.65 * transpose(turn) * (texture(ripple_slopes, cross_uv).rg - 0.5);
		vec3 normal_offset = vec3(-slope.y, 0.0, slope.x) * (0.19 * ripple_gain * shore_fade.x);
		wave_normal_world = normalize(wave_normal_world + normal_offset);
	}
	// Small, outward-running ripples perturb reflection and refraction.
	// The analytic wave mesh, shore crossing and depth stay untouched.
	float wash_roughness = 0.0;
	if (openrc_rotor_wash.w > 0.0) {
		vec2 flow = rotor_outflow(world_position.xz, sim_clock) * shore_fade.x;
		float pixel = max(length(dFdx(world_position.xz)), length(dFdy(world_position.xz)));
		float resolved = 1.0 - smoothstep(0.03, 0.085, pixel / openrc_rotor_wash.z);
		if (dot(flow, flow) > 0.0) {
			// Short crossing wave trains shear the outgoing wavefront into
			// patches. Their slope stays in the lake's world XZ frame.
			vec2 p = (world_position.xz - openrc_rotor_wash.xy) / openrc_rotor_wash.z;
			vec2 eddy = sin(vec2(dot(p, vec2(4.2, 7.2)), dot(p, vec2(-6.4, 3.1)))
				+ TAU * fract(vec2(0.625, 0.875) * sim_clock));
			vec2 q = p + 0.067 * eddy;
			vec2 chop = sin(vec2(dot(q, vec2(23.0, -16.0)), dot(q, vec2(11.0, 37.0)))
				- TAU * fract(vec2(2.75, 3.5) * sim_clock));
			float crest = sin(36.0 * length(p + 0.035 * eddy) + 1.2 * chop.x + 0.8 * chop.y - TAU * fract(4.5 * sim_clock));
			vec2 slope = flow * (0.073 * crest) + 0.052 * chop * length(flow);
			wave_normal_world = normalize(wave_normal_world + vec3(slope.x, 0.0, slope.y) * resolved);
			wash_roughness = dot(flow, flow) * (0.16 - 0.08 * resolved);
		}
	}
	vec3 wave_normal_view = normalize(mat3(VIEW_MATRIX) * wave_normal_world);
	NORMAL = wave_normal_view;

	float surface_depth_view = -VERTEX.z;
	float scene_depth_view = view_depth_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float water_depth_m = clamp(scene_depth_view - surface_depth_view, 0.0, 12.0);
	float depth_fraction = clamp(water_depth_m / deep_reference_depth_m, 0.0, 1.0);
	float absorption = 1.0 - exp(-water_depth_m * absorption_per_m);
	vec3 depth_tint = mix(shallow_color.rgb, deep_color.rgb, depth_fraction);

	vec2 refracted_uv = SCREEN_UV + wave_normal_view.xy * refraction_strength
		* clamp(water_depth_m / 1.2, 0.0, 1.0);
	refracted_uv = clamp(refracted_uv, vec2(0.001), vec2(0.999));
	if (view_depth_at(refracted_uv, INV_PROJECTION_MATRIX) + 0.015 < surface_depth_view) {
		refracted_uv = SCREEN_UV;
	}
	// EXPOSURE takes out the factor that night light is stored with (world/stored_light.gd). It is 1 by day.
	vec3 scene_color = textureLod(screen_texture, refracted_uv, 0.0).rgb * EXPOSURE;
#ifdef OPENRC_LAKE_CAPTURE
	if (lake_term == 1) {
		scene_color = vec3(0.0);
	}
	if (lake_term == 2) {
		depth_tint = vec3(0.0);
	}
#endif
	vec3 transmitted_color = mix(scene_color, depth_tint, absorption);

	float fresnel = pow(1.0 - clamp(dot(normalize(wave_normal_view), normalize(VIEW)), 0.0, 1.0), 5.0);
	float transmission = 1.0 - 0.76 * fresnel;
	ALBEDO = mix(depth_tint, transmitted_color, transmission);
	METALLIC = 0.0;
	ROUGHNESS = min(1.0, water_roughness + wash_roughness);
	SPECULAR = water_specular;
	ALPHA = 1.0;
	if (planar_reflection_enabled) {
		// Use the existing analytic wave slopes for a bounded ripple distortion.
		vec3 flat_normal_view = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
		vec2 reflection_uv = clamp(SCREEN_UV + (wave_normal_view.xy - flat_normal_view.xy) * 0.025,
			vec2(0.001), vec2(0.999));
		// Replace environment radiance, retaining the engine's Fresnel and direct sun.
		RADIANCE = vec4(texture(reflection_texture, reflection_uv).rgb, 1.0);
	} else if (mirror_haze) {
		vec3 mirrored = reflect(-normalize(VIEW), wave_normal_view);
		RADIANCE = vec4(air_toward(mat3(INV_VIEW_MATRIX) * mirrored, 0.0) / EXPOSURE, 1.0);
	}

	float shore_band = 1.0 - smoothstep(shore_foam_start_m, shore_foam_end_m, max(shore_distance_m, 0.0));
	float crest_weight = smoothstep(-0.015, 0.045, raw_height * shore_fade.x);
	float foam_amount = shore_band * (0.025 + 0.055 * crest_weight);
#ifdef OPENRC_LAKE_CAPTURE
#ifdef OPENRC_LAKE_SPLIT
	// Screen radiance has already gone through exposure and the air segment.
	// The matched Forward+ trial reads it after surface fog, with no second DFG.
	float screen_weight = 0.0;
#endif
	if (lake_term == 5) {
		// Screen colour already contains lighting. Approximate path length
		// along the sampled view ray and light only the scattered body colour.
		float path = max(view_depth_at(refracted_uv, INV_PROJECTION_MATRIX) - surface_depth_view, 0.0);
		path = min(path / max(normalize(VIEW).z, 0.001), 12.0);
		float transmittance = exp(-path * absorption_per_m);
		float transmitted = 1.0 - water_fresnel(clamp(dot(wave_normal_view, normalize(VIEW)), 0.0, 1.0));
#ifdef OPENRC_LAKE_SPLIT
		screen_weight = transmitted * transmittance * (1.0 - foam_amount);
		IRRADIANCE = vec4(scene_color * screen_weight, 0.0);
#else
		EMISSION = scene_color * (transmitted * transmittance * (1.0 - foam_amount));
#endif
		ALBEDO = depth_tint * (transmitted * (1.0 - transmittance));
	}
#endif
	ALBEDO = mix(ALBEDO, foam_color.rgb, foam_amount);

	vec3 to_fragment = world_position - CAMERA_POSITION_WORLD;
	float camera_distance = length(to_fragment);
	vec3 view_ray = to_fragment / max(camera_distance, 1e-3);
	vec3 air_light = air_toward(view_ray, sun_scatter);
	vec3 air_through = openrc_air_through(beta, CAMERA_POSITION_WORLD, view_ray, camera_distance);
	OPENRC_AIR(air_light, air_through)

#ifdef OPENRC_LAKE_CAPTURE
#ifdef OPENRC_LAKE_SPLIT
	FOG.rgb *= 1.0 - screen_weight;
#endif
	if (lake_term == 4) {
		FOG.a = 0.0;
	}
#endif
	// SA-16: the ground's cloud transmission (render/ground.gdshader), evaluated at the water surface.
	cloud_transmission = cloud_sunlight(world_position, sun_dir);
}

// SA-16: the engine's own diffuse_burley + specular_schlick_ggx direct light (scene_forward_lights_inc.glsl and the
// GLES3 scene.glsl at the pinned 4.8-beta2), reproduced so only the directional term can carry the cloud
// transmission. The engine still multiplies DIFFUSE_LIGHT by albedo and (1 - metallic) afterwards. At water_specular
// f90 is 1 on both renderers. Forward+'s multiscatter energy compensation (a DFG lookup not exposed to shaders) and a
// soft directional light's size are not reproduced; the zero-strength render A/B bounds that difference.
float water_schlick(float u) {
	float m = 1.0 - u;
	float m2 = m * m;
	return m2 * m2 * m;
}

void light() {
	float transmission = LIGHT_IS_DIRECTIONAL && dot(LIGHT, mat3(VIEW_MATRIX) * sun_dir) > 0.9999 ? cloud_transmission : 1.0;
#ifdef OPENRC_LAKE_CAPTURE
	if (lake_term == 3) {
		transmission = 0.0;
	}
#endif
	float n_dot_l = min(dot(NORMAL, LIGHT), 1.0);
	float c_n_dot_l = max(n_dot_l, 0.0);
	float c_n_dot_v = max(dot(NORMAL, VIEW), 1e-4);
	if (LIGHT_IS_DIRECTIONAL || ATTENUATION > 6.103515625e-05) {
		vec3 h = normalize(VIEW + LIGHT);
		float c_l_dot_h = clamp(dot(LIGHT, h), 0.0, 1.0);
		float c_n_dot_h = clamp(dot(NORMAL, h), 0.0, 1.0);
		if (METALLIC < 1.0) {
			float fd90_minus_1 = 2.0 * c_l_dot_h * c_l_dot_h * ROUGHNESS - 0.5;
			float brdf = (1.0 / PI) * (1.0 + fd90_minus_1 * water_schlick(c_n_dot_v))
				* (1.0 + fd90_minus_1 * water_schlick(c_n_dot_l)) * c_n_dot_l;
			DIFFUSE_LIGHT += LIGHT_COLOR * brdf * ATTENUATION * transmission;
		}
		if (ROUGHNESS > 0.0) {
			float alpha_ggx = ROUGHNESS * ROUGHNESS;
			float a = c_n_dot_h * alpha_ggx;
			float k = alpha_ggx / (1.0 - c_n_dot_h * c_n_dot_h + a * a);
			float d = clamp(k * k * (1.0 / PI), 0.0, 1.0);
			float g = clamp(0.5 / mix(2.0 * c_n_dot_l * c_n_dot_v, c_n_dot_l + c_n_dot_v, alpha_ggx), 0.0, 1.0);
			vec3 f0 = mix(vec3(0.16 * water_specular * water_specular), ALBEDO, METALLIC);
			float f90 = clamp(dot(f0, vec3(50.0 * 0.33)), METALLIC, 1.0);
			vec3 fresnel = f0 + (vec3(f90) - f0) * water_schlick(c_l_dot_h);
#ifdef OPENRC_LAKE_SPLIT
			fresnel = vec3(water_fresnel(c_l_dot_h));
#endif
			SPECULAR_LIGHT += c_n_dot_l * d * fresnel * g * LIGHT_COLOR * ATTENUATION * SPECULAR_AMOUNT * transmission;
		}
	}
	OPENRC_SUN_BLEND
}
