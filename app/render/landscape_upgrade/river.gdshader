// Club Field valley river & creek surface shader.
// Adapted from app/landscapes/kyoto_pontocho/kyoto_water.gdshader; animates on sim_clock (never TIME).
// Shares the field's directional haze, cloud sunlight and bounded aerial depth offset.
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float sim_clock;

#include "res://render/cloud_sunlight.gdshaderinc"
#include "res://render/world/air.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"

uniform sampler2D gravel_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 haze_lin = vec3(0.584, 0.768, 0.846);
uniform vec3 sun_dir = vec3(0.0, 0.707, 0.707);
uniform vec3 sun_lin = vec3(3.14159);
uniform float sun_scatter = 0.0;
uniform vec3 lobe_lin = vec3(0.0);
uniform vec3 lobe_dir = vec3(1.0, 0.0, 0.0);
uniform float lobe_k = 8.0;
uniform float lobe_height = 1.5708;
uniform float beta = 0.00017;

varying vec3 world_pos;

float lattice(vec2 cell) {
	vec3 h = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

vec2 eddies(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = lattice(i);
	float b = lattice(i + vec2(1.0, 0.0));
	float c = lattice(i + vec2(0.0, 1.0));
	float d = lattice(i + vec2(1.0));
	return 6.0 * f * (1.0 - f) * vec2(mix(b - a, d - c, u.y), mix(c - a, d - b, u.x));
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Bounded depth offset just above the bank skirts (1.05) and below roads/bridges (1.15).
	vec4 view_position = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float offset_m = min(6.0, view_position.z * view_position.z * 0.0000015);
	view_position.xyz *= max(0.0, 1.0 - offset_m * 1.10 / max(length(view_position.xyz), 0.01));
	POSITION = PROJECTION_MATRIX * view_position;
}

void fragment() {
	cloud_transmission = cloud_sunlight(world_pos, sun_dir);
	vec2 p = world_pos.xz;
	float t = sim_clock;
	float dist_to_bank = UV.x;
	float along_m = UV.y;
	float fade = smoothstep(0.0, 2.2, dist_to_bank);

	vec2 flow = vec2(0.0, t * 0.34);
	vec2 bend = eddies(vec2(along_m * 0.08, dist_to_bank * 0.14));
	vec2 slope = 0.024 * eddies(vec2(dist_to_bank * 0.65, along_m * 0.25 - flow.y) + 0.6 * bend);
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float detail = 1.0 - smoothstep(0.15, 0.9, footprint);
	if (detail > 0.0) {
		slope += detail * 0.018 * eddies(p * vec2(1.3, 1.0) - vec2(0.0, t * 0.65) + bend * 0.4);
	}
	vec3 surface_normal = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize(mat3(VIEW_MATRIX) * surface_normal);

	float current = clamp(0.50 + 0.35 * eddies(vec2(dist_to_bank * 0.07, along_m * 0.02)).x, 0.0, 1.0);
	// Deep valley-river teal-slate shifting lighter over sunlit shoals.
	vec3 deep_water = vec3(0.055, 0.115, 0.135);
	vec3 mid_water = vec3(0.095, 0.175, 0.185);
	ALBEDO = mix(deep_water, mid_water, current);
	if (dist_to_bank < 3.6) {
		vec3 bed = texture(gravel_tex, p * 0.35 + surface_normal.xz * 0.22).rgb;
		float shoal = (1.0 - smoothstep(0.15, 3.6, dist_to_bank)) * 0.72;
		ALBEDO = mix(ALBEDO, bed * vec3(0.52, 0.56, 0.44), shoal);
	}
	// Sky-blue Fresnel glint so the winding river reads unmistakably from aerial views.
	float ndv = clamp(dot(surface_normal, normalize(CAMERA_POSITION_WORLD - world_pos)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.5);
	vec3 sky_tint = mix(haze_lin, vec3(0.28, 0.44, 0.62), 0.35);
	ALBEDO = mix(ALBEDO, clamp(sky_tint * 0.65, vec3(0.08), vec3(0.55)), fresnel * 0.62);

	ROUGHNESS = mix(0.26, 0.10, fade) + 0.04 * current;
	SPECULAR = 0.68;

	vec3 to_frag = world_pos - CAMERA_POSITION_WORLD;
	float d = length(to_frag);
	vec3 v = to_frag / max(d, 1e-3);
	vec3 air_light = openrc_air_toward(v, haze_lin, sun_dir, sun_lin * sun_scatter, lobe_lin, lobe_dir, lobe_k, lobe_height);
	vec3 air_through = openrc_air_through(beta, CAMERA_POSITION_WORLD, v, d);
	OPENRC_AIR(air_light, air_through)
}

void light() {
	float transmission = LIGHT_IS_DIRECTIONAL && dot(LIGHT, mat3(VIEW_MATRIX) * sun_dir) > 0.9999 ? cloud_transmission : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * max(dot(NORMAL, LIGHT), 0.0) * (1.0 / PI) * ATTENUATION * transmission;
	vec3 H = normalize(LIGHT + VIEW);
	float ndh = max(dot(NORMAL, H), 0.0);
	float spec = pow(ndh, mix(28.0, 96.0, 1.0 - ROUGHNESS)) * 0.68 * 0.45;
	SPECULAR_LIGHT += LIGHT_COLOR * spec * ATTENUATION * transmission;
	OPENRC_SUN_BLEND
}
