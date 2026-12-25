// FW-83 cloud impostors; unchanged CC0 cloud images by WickedInsignia.
// Distinct world centres provide parallax. Only each small lobe faces the camera.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;
#include "res://render/world/engine_srgb.gdshaderinc"
#include "res://render/world/air_light.gdshaderinc"
uniform sampler2D cloud_texture : filter_linear_mipmap, repeat_disable;
uniform vec3 cloud_lin = vec3(0.8);
uniform vec3 haze_lin = vec3(0.6, 0.7, 0.8);
uniform float haze_density = 0.00005;
uniform float bank_base = 1450.0;
uniform float bank_top = 6200.0;
uniform vec3 flash_source = vec3(0.0);
uniform float flash_radiance = 0.0;
// LGT-37: a side in the sun and a side in the shade. Twilight.tower() shares out cloud_lin at the foot and at the top.
uniform float relit = 0.0; // 0: the flat light of the fixed Day
uniform vec3 bank_centre = vec3(0.0);
uniform vec3 bank_half = vec3(1.0); // half of its width, height and depth
uniform vec3 storm_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 storm_moon = vec3(0.0, 1.0, 0.0);
uniform float moon_share = 0.0;
uniform vec3 sun_low = vec3(0.0);
uniform vec3 sun_high = vec3(0.0);
uniform vec3 fill_low = vec3(1.0);
uniform vec3 fill_high = vec3(1.0);
// The glow at the horizon, as in the sky behind. Most of it comes from air behind the tower.
const float NEAR_GLOW = 0.35;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_lin = vec3(0.0);
uniform float sun_scatter = 0.0;
uniform vec3 lobe_lin = vec3(0.0);
uniform vec3 lobe_dir = vec3(1.0, 0.0, 0.0);
uniform float lobe_k = 8.0;
uniform float lobe_height = 1.5708;
varying vec3 world_position;
varying flat vec3 to_right;

void vertex() {
	vec2 facing = CAMERA_POSITION_WORLD.xz - MODEL_MATRIX[3].xz;
	vec3 right = length(facing) > 0.001 ? normalize(vec3(facing.y, 0.0, -facing.x)) : vec3(1.0, 0.0, 0.0);
	to_right = right;
	world_position = MODEL_MATRIX[3].xyz + right * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(world_position, 1.0)).xyz;
}

// Light from one side on a lobe of the tower: 0 in the shade, about 1 in the sun. `rise` compares the painted cloud here
// with the cloud a little nearer to the light, so that each billow has a lit and a shaded edge of its own.
float side_lit(vec3 normal, vec3 light, float here, vec2 uv) {
	float nearer = texture(cloud_texture, uv + 0.03 * vec2(dot(light, to_right), -light.y), 1.0).a;
	float rise = clamp((here - nearer) * 3.0, -1.0, 1.0);
	return clamp(smoothstep(-0.45, 0.85, dot(normal, light)) * (1.0 + 0.55 * rise) + 0.10 * rise, 0.0, 1.4);
}

vec3 tower_colour(vec2 uv, float here, float opacity, float height, float shade, vec3 view) {
	vec2 at = (uv - 0.5) * vec2(2.0, -2.0);
	vec3 toward_eye = vec3(-to_right.z, 0.0, to_right.x);
	vec3 lobe = to_right * at.x + vec3(0.0, at.y, 0.0) + toward_eye * sqrt(max(1.0 - dot(at, at), 0.0));
	vec3 in_bank = (world_position - bank_centre) / bank_half;
	vec3 normal = normalize(0.8 * lobe + in_bank);
	vec3 sun = mix(sun_low, sun_high, height);
	// Skylight reaches the top freely, and the foot and the folds less.
	vec3 lit = mix(fill_low, fill_high, height) * shade;
	lit += 1.15 * sun * side_lit(normal, storm_sun, here, uv);
	// The thin outline of the tower sends the light of a sun behind it onwards.
	float outline = smoothstep(0.45, 0.95, max(abs(dot(in_bank * bank_half, to_right)) / bank_half.x, in_bank.y));
	float edge = 4.0 * opacity * (1.0 - opacity) * outline;
	lit += 1.5 * sun * edge * pow(max(dot(view, storm_sun), 0.0), 12.0);
	if (moon_share > 0.0) lit += 1.15 * moon_share * side_lit(normal, storm_moon, here, uv);
	return cloud_lin * lit;
}

void fragment() {
	vec4 shape = texture(cloud_texture, UV);
	float opacity = min(shape.a * 1.45, 0.98);
	if (opacity < 0.008) { discard; }
	float height = clamp((world_position.y - bank_base) / (bank_top - bank_base), 0.0, 1.0);
	float relief = smoothstep(0.015, 0.46, dot(shape.rgb, vec3(0.3333)));
	float shade = mix(0.20, 0.95, relief) * mix(0.44, 1.12, smoothstep(0.05, 0.85, height));
	vec3 color = cloud_lin * shade;
	vec3 air = haze_lin;
	if (relit > 0.0) {
		vec3 view = normalize(world_position - CAMERA_POSITION_WORLD);
		color = tower_colour(UV, shape.a, opacity, height, shade, view);
		air = openrc_air_light(view, haze_lin, sun_dir, sun_lin * sun_scatter, NEAR_GLOW * lobe_lin, lobe_dir, lobe_k, lobe_height);
	}
	vec3 flash_delta = (world_position - flash_source) / vec3(2500.0, 1900.0, 2500.0);
	float flash_weight = exp(-dot(flash_delta, flash_delta)) * mix(0.30, 1.0, relief);
	color += vec3(0.64, 0.78, 1.0) * flash_radiance * flash_weight;
	float transmission = exp(-length(CAMERA_POSITION_WORLD - world_position) * haze_density);
	ALBEDO = encode_for_engine(mix(air, color, transmission));
	ALPHA = opacity;
}
