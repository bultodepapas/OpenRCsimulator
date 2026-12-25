// FW-83 distant rain veil, using the same downloaded CC0 alpha as the cloud fragments.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, world_vertex_coords;
#include "res://render/world/engine_srgb.gdshaderinc"
#include "res://render/world/air_light.gdshaderinc"
uniform sampler2D cloud_texture : filter_linear_mipmap, repeat_disable;
uniform vec3 rain_lin = vec3(0.13, 0.15, 0.18);
uniform vec3 haze_lin = vec3(0.6, 0.7, 0.8);
uniform float haze_density = 0.00005;
uniform float opacity = 0.5;
uniform vec3 flash_source = vec3(0.0);
uniform float flash_radiance = 0.0;
uniform float relit = 0.0; // LGT-37, as in storm_bank.gdshader, with its NEAR_GLOW
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_lin = vec3(0.0);
uniform float sun_scatter = 0.0;
uniform vec3 lobe_lin = vec3(0.0);
uniform vec3 lobe_dir = vec3(1.0, 0.0, 0.0);
uniform float lobe_k = 8.0;
uniform float lobe_height = 1.5708;
varying vec3 world_position;
void vertex() { world_position = VERTEX; }
void fragment() {
	// Broad rain shafts have irregular edges, taper into the cloud base, and fade at ground level.
	float shaft = texture(cloud_texture, vec2(UV.x, 0.48 + UV.y * 0.12)).a;
	float fine = texture(cloud_texture, vec2(fract(UV.x * 3.0), 0.46)).a;
	float edge = smoothstep(0.0, 0.12, UV.x) * smoothstep(0.0, 0.12, 1.0 - UV.x);
	float vertical = smoothstep(0.0, 0.15, UV.y) * smoothstep(0.0, 0.20, 1.0 - UV.y);
	float alpha = (0.24 + shaft * 0.55 + fine * 0.21) * edge * vertical * opacity;
	float transmission = exp(-length(CAMERA_POSITION_WORLD - world_position) * haze_density);
	vec3 delta = (world_position - flash_source) / vec3(2800.0, 4500.0, 2800.0);
	vec3 lit_rain = rain_lin + vec3(0.64, 0.78, 1.0) * flash_radiance * exp(-dot(delta, delta));
	vec3 air = haze_lin;
	if (relit > 0.0) air = openrc_air_light(normalize(world_position - CAMERA_POSITION_WORLD), haze_lin, sun_dir,
			sun_lin * sun_scatter, 0.35 * lobe_lin, lobe_dir, lobe_k, lobe_height);
	ALBEDO = encode_for_engine(mix(air, lit_rain, transmission));
	ALPHA = alpha;
}
