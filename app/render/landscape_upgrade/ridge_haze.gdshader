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
#include "res://render/world/dark_haze.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"

uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;
// LU-16-R2: offline habitat classification + two shared CC0 photographic tiles.
uniform sampler2D habitat : filter_linear_mipmap_anisotropic, repeat_disable;
// These photographs drive the authored sRGB modulation/coverage recipe below,
// rather than supplying linear surface color. Sample their encoded values on
// both renderers: source_color would decode only on RD and flatten the recipe.
uniform sampler2D grass_rock : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rocks : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	vec2 rock_uv = vec2(world_pos.x * 0.8 + world_pos.z * 0.6,
		-world_pos.x * 0.6 + world_pos.z * 0.8) / 180.0;
	vec3 stone = texture(rocks, rock_uv).rgb;
	float grass_value = dot(grass, vec3(0.299, 0.587, 0.114));
	float stone_value = dot(stone, vec3(0.299, 0.587, 0.114));
	vec3 meadow = mix(vec3(0.17, 0.24, 0.095), vec3(0.29, 0.275, 0.15), biome.b);
	vec3 vegetation = mix(meadow, vec3(0.065, 0.13, 0.075), biome.g * 0.8);
	vegetation *= clamp(grass_value * 3.0, 0.55, 1.45);
	vec3 outcrop = vec3(0.24, 0.225, 0.20) * clamp(stone_value * 2.6, 0.6, 1.4);
	float rock_cover = smoothstep(0.18, 0.8, biome.r + (stone_value - 0.3) * 0.3);
	// Low, sheltered spurs merge with the brighter valley grass.
	if (curved) {
		float pasture = 1.0 - smoothstep(32.0, 178.0, world_pos.y);
		vegetation = mix(vegetation, vec3(0.32, 0.39, 0.20) * clamp(grass_value * 3.0, 0.68, 1.26), pasture * 0.76);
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
	vec3 to_frag = world_pos - CAMERA_POSITION_WORLD;
	float d = length(to_frag);
	vec3 v = to_frag / max(d, 1e-3);
	float h = max(length(v.xz), 1e-4);
	float az = max(dot(v.xz / h, normalize(lobe_dir.xz + vec2(1e-6, 0.0))), 0.0);
	vec3 lobe = lobe_lin * pow(az, lobe_k) * exp(-max(asin(clamp(v.y, -1.0, 1.0)), 0.0) / lobe_height);
	vec3 haze = haze_lin + sun_lin * pow(max(dot(v, sun_dir), 0.0), 8.0) * sun_scatter + lobe;
	vec3 glow = vec3(0.0);
	FOG = haze_fog(haze, 1.0 - exp(-beta * d), glow);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	EMISSION = glow;
#endif
}

// Match the field's dry diffuse response; distant rock does not need specular work.
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * max(dot(NORMAL, LIGHT), 0.0) * (1.0 / PI) * ATTENUATION
		* (LIGHT_IS_DIRECTIONAL && dot(LIGHT, mat3(VIEW_MATRIX) * sun_dir) > 0.9999 ? cloud_transmission : 1.0);
	OPENRC_SUN_BLEND
}
