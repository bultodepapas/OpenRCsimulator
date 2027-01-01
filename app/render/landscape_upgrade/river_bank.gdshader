// Club Field gravel and damp-turf river bank skirts.
// Feathers outward in ALPHA so riverbanks blend smoothly into meadows and woodland.
shader_type spatial;
render_mode cull_back;

#include "res://render/cloud_sunlight.gdshaderinc"
#include "res://render/world/air.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"

uniform sampler2D gravel_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 view_position = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float offset_m = min(6.0, view_position.z * view_position.z * 0.0000015);
	view_position.xyz *= max(0.0, 1.0 - offset_m * 1.04 / max(length(view_position.xyz), 0.01));
	POSITION = PROJECTION_MATRIX * view_position;
}

void fragment() {
	cloud_transmission = cloud_sunlight(world_pos, sun_dir);
	vec3 gravel = texture(gravel_tex, world_pos.xz / 3.2).rgb;
	vec3 soil = texture(soil_tex, world_pos.xz / 4.5).rgb;
	float edge = UV.x;
	float pebble_mix = 1.0 - smoothstep(0.18, 0.72, edge);
	vec3 bank_col = mix(soil * vec3(0.68, 0.65, 0.48), gravel * vec3(0.76, 0.74, 0.68), pebble_mix);
	float wet = 1.0 - smoothstep(0.0, 0.32, edge);
	bank_col *= mix(1.0, 0.66, wet);
	ALBEDO = bank_col;
	ROUGHNESS = mix(0.95, 0.55, wet);
	SPECULAR = mix(0.08, 0.25, wet);
	ALPHA = 1.0 - smoothstep(0.42, 1.0, edge);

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
	OPENRC_SUN_BLEND
}
