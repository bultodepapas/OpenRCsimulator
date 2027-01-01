// LU-16. Distant terrain shares the ground/sky directional haze, not only engine uniform fog.
// Original MIT. No artificial ground-rim fade: ridge height and distance retain their depth cues.
shader_type spatial;
render_mode cull_back;

uniform vec3 haze_lin = vec3(0.584, 0.768, 0.846);
uniform vec3 sun_dir = vec3(0.0, 0.707, 0.707);
uniform vec3 sun_lin = vec3(3.14159);
uniform float sun_scatter = 0.0;
uniform vec3 lobe_lin = vec3(0.0);
uniform vec3 lobe_dir = vec3(1.0, 0.0, 0.0);
uniform float lobe_k = 8.0;
uniform float lobe_height = 1.5708;
uniform float beta = 0.00017;
// LU-16-R1: offline source-derived normals/cavities, shared by all four chunks.
// Data texture (not sRGB); no displacement, parallax or per-frame terrain work.
#include "res://render/cloud_sunlight.gdshaderinc"
#define OPENRC_AIR_GLOWS
#include "res://render/world/air.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"

uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;
// LU-16-R2: offline habitat classification + two shared CC0 photographic tiles.
uniform sampler2D habitat : filter_linear_mipmap_anisotropic, repeat_disable;
// These photographs drive the authored sRGB modulation/coverage recipe below,
// rather than supplying linear surface color. Sample their encoded values on
// both renderers: source_color would decode only on RD and flatten the recipe.
uniform sampler2D grass_rock : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rocks : filter_linear_mipmap_anisotropic, repeat_enable;
// LGT-32: the sky behind the ridge, in place of the horizon's colour, which is brighter than the sky higher up.
// cloud_shade.gd copies the sky's own uniforms here, and turns this on.
uniform bool sky_behind = false;
uniform float daylight_relief = 0.0;
// LGT-34: sunlight on the tops after it has left the field (twilight.gd summits()).
uniform vec4 summit_low = vec4(0.0);
uniform vec3 summit_high = vec3(0.0);
uniform vec3 summit_main = vec3(0.0);
uniform vec3 summit_toward = vec3(0.0, 1.0, 0.0);
varying vec3 world_pos;
varying vec3 air_light;
varying vec3 last_light;

vec3 haze(vec3 v) {
	return openrc_air_toward(v, haze_lin, sun_dir, sun_lin * sun_scatter, lobe_lin, lobe_dir, lobe_k, lobe_height);
}

#include "res://render/world/clear_sky.gdshaderinc"

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (sky_behind) air_light = clear_sky(normalize(world_pos - CAMERA_POSITION_WORLD));
	last_light = vec3(0.0);
	if (summit_high.r > 0.0) {
		float height = max(world_pos.y, 0.0);
		float disc = smoothstep(-0.27, 0.27, summit_low.w + 0.03213 * sqrt(height)); // the horizon lies lower from up there
		last_light = max(mix(summit_low.rgb, summit_high, min(height / 1500.0, 1.0)) * disc - summit_main, vec3(0.0));
	}
}

void fragment() {
	cloud_transmission = cloud_sunlight(world_pos, sun_dir);
	// The curved outer foothills carry the source UV and local east vector.
	// The original northern range retains its exact world-space projection.
	bool curved = dot(UV2, UV2) > 0.5;
	vec2 terrain_uv = curved ? UV : vec2((world_pos.x + 6500.0) / 13000.0, (-world_pos.z - 1600.0) / 7000.0);
	vec4 detail = texture(relief, terrain_uv);
	vec3 terrain_normal = normalize(detail.rgb * 2.0 - 1.0);
	if (curved) {
		terrain_normal.xz = mat2(UV2, vec2(-UV2.y, UV2.x)) * terrain_normal.xz;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(terrain_normal, 0.0)).xyz);
	vec3 biome = texture(habitat, terrain_uv).rgb;
	// World coordinates keep all chunk edges continuous. Different orientations
	// and footprints break alignment between the vegetation and scree patterns.
	vec3 grass = texture(grass_rock, world_pos.xz / 125.0).rgb;
	vec3 forest_detail = texture(grass_rock, world_pos.xz / 42.0 + vec2(0.37, 0.71)).rgb;
	vec2 rock_uv = vec2(world_pos.x * 0.8 + world_pos.z * 0.6,
		-world_pos.x * 0.6 + world_pos.z * 0.8) / 180.0;
	vec3 stone = texture(rocks, rock_uv).rgb;
	float grass_value = dot(grass, vec3(0.299, 0.587, 0.114));
	float canopy_mottle = dot(forest_detail, vec3(0.299, 0.587, 0.114));
	float stone_value = dot(stone, vec3(0.299, 0.587, 0.114));
	// Stratified biomes: valley pasture -> dark mottled mountain woodland -> alpine meadow -> rock/scree crests.
	vec3 meadow = mix(vec3(0.16, 0.23, 0.095), vec3(0.29, 0.275, 0.145), biome.b);
	vec3 woodland = vec3(0.052, 0.105, 0.062) * mix(0.72, 1.32, clamp(canopy_mottle * 2.4, 0.0, 1.0));
	vec3 vegetation = mix(meadow, woodland, biome.g * 0.86);
	vegetation *= clamp(grass_value * 3.0, 0.56, 1.44);
	float slope_rock = 1.0 - clamp(terrain_normal.y, 0.0, 1.0);
	vec3 outcrop = mix(vec3(0.22, 0.21, 0.19), vec3(0.33, 0.31, 0.28), smoothstep(700.0, 1080.0, world_pos.y));
	outcrop *= clamp(stone_value * 2.8, 0.54, 1.48);
	float rock_cover = smoothstep(0.14, 0.72, biome.r + slope_rock * 0.32 + (stone_value - 0.3) * 0.34);
	// Subtle dry alpine scree lightening on high exposed shoulders.
	float crest_fade = smoothstep(720.0, 1120.0, world_pos.y);
	outcrop = mix(outcrop, vec3(0.39, 0.37, 0.34) * clamp(stone_value * 2.4, 0.75, 1.25), crest_fade * 0.30);
	// Blend the lowest mountain base softly into valley pasture tones so no hard seam meets the plain.
	float base_blend = 1.0 - smoothstep(0.0, 88.0, world_pos.y);
	vegetation = mix(vegetation, vec3(0.27, 0.34, 0.17) * clamp(grass_value * 2.8, 0.74, 1.22), base_blend * 0.65);
	rock_cover *= 1.0 - base_blend * 0.85;
	// Low, sheltered spurs merge with the brighter valley grass.
	if (curved) {
		float pasture = 1.0 - smoothstep(32.0, 178.0, world_pos.y);
		vegetation = mix(vegetation, vec3(0.31, 0.38, 0.19) * clamp(grass_value * 3.0, 0.68, 1.26), pasture * 0.74);
		rock_cover *= 1.0 - pasture;
	}
	ALBEDO = mix(vegetation, outcrop, rock_cover) * detail.a;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Match the existing Compatibility material response. GLES3 applies this
	// cubic to ALBEDO after fragment(); Forward+ expects linear ALBEDO already.
	ALBEDO = ALBEDO * (ALBEDO * (ALBEDO * 0.305306011 + 0.682171111) + 0.012522878);
#endif
	ROUGHNESS = 1.0;
	SPECULAR = 0.12;
	if (last_light.r > 0.0) {
		// The paint above is some four times darker than rock and dry grass really are, which keeps the ridge apart from the
		// haze by day. With it this light would be lost in the haze.
		EMISSION = encode_lit_for_engine(4.0 * decode_from_engine(ALBEDO) * last_light * max(dot(terrain_normal, summit_toward), 0.0));
	}
	vec3 to_frag = world_pos - CAMERA_POSITION_WORLD;
	float d = length(to_frag);
	vec3 v = to_frag / max(d, 1e-3);
	vec3 light = haze(v);
	vec3 air_through = openrc_air_through(beta, CAMERA_POSITION_WORLD, v, d);
	if (sky_behind) {
		// Far haze has the colour of the sky behind it. Mist lies in front, and has that of the horizon.
		float mist = openrc_mist_to_point(openrc_air_mist, CAMERA_POSITION_WORLD.y, v.y, d);
		light = (air_light * (mist - air_through) + light * (1.0 - mist)) / max(1.0 - air_through, 1e-6);
	}
	OPENRC_AIR(light, air_through)
}

// Match the field's dry diffuse response; distant rock does not need specular work.
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * max(dot(NORMAL, LIGHT), 0.0) * (1.0 / PI) * ATTENUATION
		* (LIGHT_IS_DIRECTIONAL && dot(LIGHT, mat3(VIEW_MATRIX) * sun_dir) > 0.9999 ? cloud_transmission : 1.0);
	OPENRC_SUN_BLEND
}
