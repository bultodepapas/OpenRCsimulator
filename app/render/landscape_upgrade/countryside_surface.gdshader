// LU-28: bounded countryside surface, one shared material for spatial batches.
// UV is metres: (across rows/road, along rows/road). UV2 is (kind, extent m):
// row length for fields (0, 1, 6..9), full width for roads/yards (2..5).
// COLOR carries the field palette; its alpha is the width across the rows at that
// point (m) / 255. Licensed photographs provide surface variation.
shader_type spatial;
render_mode cull_back;

global uniform bool openrc_ground_ultra;
#include "res://render/treeline_ground.gdshaderinc"
#include "res://render/gusts.gdshaderinc"

#include "res://render/cloud_sunlight.gdshaderinc"
#include "res://render/world/air.gdshaderinc"
#include "res://render/world/sun_blend.gdshaderinc"

uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

// Physical source footprints: Grass001 1.4 m, Dirt 2 m, Aerial Asphalt 01 30 m.
uniform float grass_tile_m = 1.4;
uniform float soil_tile_m = 2.0;
uniform float asphalt_tile_m = 30.0;
// Values come from the same bake metadata as parcel/entrance validation.
uniform float headland_m = 6.0;
uniform float headland_fraction = 0.18;
uniform float harvested_length_m = 24.0;

// LU-16 shared directional haze. Keep defaults and fragment equations aligned
// with app/render/landscape_upgrade/ridge_haze.gdshader.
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

// The bake stores hex colours divided by 255 in vertex data. Unlike source_color textures, these values arrive as
// numbers, so the renderers that light in linear colour must convert them. Without it soil and roads look chalky.
vec3 farm_colour(vec3 s) {
	return OUTPUT_IS_SRGB ? s : s * (s * (0.305306011 * s + 0.682171111) + 0.012522878);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Bounded projected offset: keep X/Y coverage at the unbiased render position
	// while separating flat overlays from the 21 km depth buffer at aerial distance.
	vec4 view_position = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float offset_m = min(6.0, view_position.z * view_position.z * 0.0000015);
	// Crop IDs above 5 remain below roads, including in distant aerial views.
	float priority = UV2.x >= 2.0 && UV2.x < 6.0 ? 1.15 : 1.0;
	view_position.xyz *= max(0.0, 1.0 - offset_m * priority / max(length(view_position.xyz), 0.01));
	POSITION = PROJECTION_MATRIX * view_position;
}

float luminance(vec3 linear_rgb) {
	return dot(linear_rgb, vec3(0.2126, 0.7152, 0.0722));
}

// Keep photographic color from replacing the field palette; use it only as
// restrained, mip-filtered luminance variation.
float photo_value(vec3 linear_rgb) {
	return mix(0.86, 1.14, clamp(luminance(linear_rgb) * 2.0, 0.0, 1.0));
}

// Coverage-filtered periodic stripes fade to their mean coverage below pixel
// resolution, avoiding row and dash flicker as the camera moves away.
float band_integral(float coordinate, float period, float band_width) {
	return floor(coordinate / period) * band_width + clamp(mod(coordinate, period), 0.0, band_width);
}

float periodic_band(float coordinate, float period, float band_width) {
	float span = max(fwidth(coordinate), 1e-4);
	float centre = coordinate + band_width * 0.5;
	return clamp((band_integral(centre + span * 0.5, period, band_width)
		- band_integral(centre - span * 0.5, period, band_width)) / span, 0.0, 1.0);
}

float solid_line(float cross_m, float center_m, float width_m) {
	float span = max(fwidth(cross_m), 1e-4);
	return clamp((min(cross_m + span * 0.5, center_m + width_m * 0.5)
		- max(cross_m - span * 0.5, center_m - width_m * 0.5)) / span, 0.0, 1.0);
}

float symmetric_line(float cross_m, float center_m, float width_m) {
	return clamp(solid_line(cross_m, center_m, width_m)
		+ solid_line(cross_m, -center_m, width_m), 0.0, 1.0);
}

// End distances use the parent parcel's row coordinates across every 32 m cell.
// Filter before mixing, so zoom and receding rows converge to area coverage.
float field_interior(float along_m, float row_length_m) {
	float end_m = min(headland_m, row_length_m * headland_fraction);
	float feather = max(fwidth(along_m), 0.35);
	return smoothstep(end_m - feather, end_m + feather, along_m)
		* (1.0 - smoothstep(row_length_m - end_m - feather,
			row_length_m - end_m + feather, along_m));
}

vec3 cultivated_field(vec3 palette, float kind, float row_length_m, float row_width_m, vec2 field_uv) {
	vec3 grass = texture(grass_tex, field_uv / max(grass_tile_m, 0.001)).rgb;
	float broad = texture(grass_tex, (world_pos.xz + vec2(417.0, 783.0)) / 85.0).g;
	vec3 field = palette * photo_value(grass) * (0.83 + 0.50 * broad);
	// Leaning ears and blades turn their paler side up.
	float gust = gust_wave(world_pos.xz, max(fwidth(world_pos.x), fwidth(world_pos.z)));
	if (kind > 6.5 && kind < 7.5) {
		// Pasture keeps broad mowing swaths rather than cereal rows or tramlines.
		return field * (1.0 - 0.035 * periodic_band(field_uv.x, 6.0, 3.0)) * (1.0 + 0.07 * gust);
	}
	float interior = field_interior(field_uv.y, row_length_m);
	bool maize = kind > 5.5 && kind < 6.5;
	float rows = periodic_band(field_uv.x, maize ? 0.76 : 0.18, maize ? 0.22 : 0.035);
	float tramlines = clamp(periodic_band(field_uv.x, 14.0, 0.20)
		+ periodic_band(field_uv.x - 0.55, 14.0, 0.20), 0.0, 1.0);
	float outer = 0.0;
	if (!openrc_ground_ultra && min(row_width_m, row_length_m) > 70.0) {
		// The sprayer drives one round along the hedge first, and its passes end at that round. Outside it the crop is
		// trodden, shaded and sown twice, so it stays a little greener. Ultra draws the turns instead (field_finish).
		float inside = min(min(field_uv.x, row_width_m - field_uv.x), min(field_uv.y, row_length_m - field_uv.y));
		outer = clamp((14.0 - inside) / max(fwidth(inside), 0.2) + 0.5, 0.0, 1.0);
		tramlines = max(tramlines * (1.0 - outer), solid_line(inside, 14.0, 0.20) + solid_line(inside, 14.55, 0.20));
	}
	float harvested = kind > 7.5 && kind < 8.5 ? 1.0 : 0.0;
	if (kind > 8.5) {
		// One existing wheat parcel: its first passes have been cut. Shared UVs keep
		// tramlines continuous; this internal boundary creates no false headland.
		float feather = max(fwidth(field_uv.y), 0.25);
		harvested = 1.0 - smoothstep(harvested_length_m - feather, harvested_length_m + feather, field_uv.y);
	}
	vec3 stubble = farm_colour(vec3(0.51, 0.43, 0.28)) * photo_value(grass) * (0.83 + 0.50 * broad);
	float windrow = periodic_band(field_uv.x, 5.5, 0.45);
	stubble *= 1.0 + 0.18 * windrow - 0.06 * rows;
	field *= (1.0 - (maize ? 0.23 : 0.10) * rows) * (1.0 + (maize ? 0.08 : 0.13) * gust) * mix(vec3(1.0), vec3(0.88, 0.95, 0.84), outer);
	field = mix(field, stubble, harvested);
	if (openrc_ground_ultra) {
		// Alternate the direction of adjacent 14 m passes.
		float swath = periodic_band(field_uv.x - 0.275, 28.0, 14.0);
		field *= 1.0 + (0.10 * (swath - 0.5) - 0.38 * tramlines) * interior;
	} else {
		field *= 1.0 - 0.20 * tramlines * interior;
	}
	vec3 headland = mix(farm_colour(vec3(0.35, 0.40, 0.23)), palette, 0.28) * photo_value(grass);
	return mix(headland, field, interior);
}

// Reuse the soil map's low frequencies as a moisture pattern across parcels.
// The long pass runs in the crop's own metre coordinates, continuous at cell
// boundaries. Limit the 2K soil map to broad tones, then filter further as
// each pixel covers more ground. Keep raw soil grain at its natural scale.
vec3 field_finish(vec3 base, float kind, vec2 p, float row_length, float row_width, vec2 span) {
	float footprint = max(span.x, span.y);
	if (footprint >= 32.0) return base;
	float moisture_lod = log2(max(48.0, footprint * (2048.0 / 475.0)));
	vec2 rows = vec2(82.0, 390.0);
	vec2 pixels = span * 2048.0 / rows;
	float grain_lod = log2(max(20.0, max(pixels.x, pixels.y)));
	float moisture = textureLod(soil_tex, world_pos.xz / 475.0, moisture_lod).r;
	float grain = textureLod(soil_tex, p / rows + vec2(0.32, 0.81), grain_lod).r;
	float mean = OUTPUT_IS_SRGB ? 0.386 : 0.126;
	float variation = clamp((moisture - mean) * 8.0 + (grain - mean) * 5.0, -0.32, 0.32);
	float resolved = 1.0 - smoothstep(6.0, 32.0, footprint);
	float strength = (OUTPUT_IS_SRGB ? 0.46 : 1.0) * resolved;
	vec3 tint = vec3(1.0, 0.74, 0.45);
	bool soil = kind == 1.0;
	bool pasture = kind == 7.0;
	if (soil) tint = vec3(0.80, 0.77, 0.72);
	if (pasture || kind == 6.0) tint = vec3(1.10, 0.54, 0.24);
	// Cross-row extent comes from the same parcel as the longitudinal UVs.
	// Vary the grass lip on all four sides, keeping the tractor lanes inside it.
	vec2 edge = min(p, vec2(row_width, row_length) - p);
	float end = min(edge.x, edge.y);
	float width = max(0.36, 0.55 * footprint);
	float lip = 1.3 + 3.5 * variation;
	float cover = 1.0 - smoothstep(lip - width, lip + width, end);
	float bank = 1.0 - smoothstep(0.0, 3.0 + width, abs(end - lip - 0.85));
	vec3 verge = farm_colour(vec3(0.38, 0.45, 0.26));
	if (pasture) {
		base = mix(base, verge, 0.36 * resolved);
	} else {
		base = mix(base, farm_colour(vec3(0.39, 0.315, 0.19)), bank * 0.42 * resolved);
	}
	base = mix(base, verge, cover * (1.0 - smoothstep(2.0, 10.0, footprint)));
	// Larger, irregular islands of mature crop and cool, damp soil. Retain
	// the orientation of the finer harvested passes and avoid cell seams.
	float damp = clamp((moisture - mean) * 15.0, -0.5, 0.5);
	vec3 ripeness = soil ? vec3(0.68, 0.61, 0.52) : vec3(1.0, 0.43, 0.08);
	vec3 result = base * (1.0 + (tint * variation + ripeness * damp) * strength);
	// Paired tyre arcs join the 14 m tramlines. Offset alternate ends
	// by one lane, so each turn leads to the next pass on the way back.
	if (!pasture && !soil && footprint < 1.8) {
		float depth = min(headland_m, row_length * headland_fraction);
		float turn_depth = depth - min(p.y, row_length - p.y);
		if (turn_depth > 0.0) {
			float lane = p.y > row_length * 0.5 ? 14.0 : 0.0;
			float across = mod(p.x + 6.725 + lane, 28.0) - 14.0;
			float radius = length(vec2(across, turn_depth * 1.55));
			float tyre = abs(abs(radius - 7.0) - 0.275);
			float width = max(0.10, 0.5 * (span.x + 1.55 * span.y));
			float track = clamp((width + 0.10 - tyre) / (2.0 * width), 0.0, 0.10 / width);
			track *= smoothstep(0.0, 0.5, turn_depth) * (1.0 - smoothstep(0.12, 1.8, footprint));
			result *= 1.0 - strength * (0.31 + 0.16 * variation) * track;
		}
	}
	return result;
}

void fragment() {
	cloud_transmission = cloud_sunlight(world_pos, sun_dir);
	float kind = floor(UV2.x + 0.5);
	float full_width_m = max(UV2.y, 0.001);
	float cross_m = UV.x;
	float along_m = UV.y;
	vec3 palette = farm_colour(COLOR.rgb);
	vec3 albedo = palette;
	vec3 paint = farm_colour(vec3(0.62, 0.61, 0.55));
	vec2 span = vec2(0.0);
	if (openrc_ground_ultra) {
		span = fwidth(UV);
	}

	if (kind < 0.5 || kind > 5.5) {
		albedo = cultivated_field(palette, kind, full_width_m, COLOR.a * 255.0, UV);
	} else if (kind < 1.5) {
		vec3 soil = texture(soil_tex, vec2(cross_m, along_m) / max(soil_tile_m, 0.001)).rgb;
		albedo *= photo_value(soil);
		albedo *= 0.86 + 0.42 * texture(soil_tex, world_pos.xz / 48.0).r;
		// Furrows 0.4 m apart melt into one tone with distance; the 2.8 m passes of a seven-furrow plough stay.
		float ridge = cos(15.7079632679 * cross_m + 5.0 * luminance(soil)) * (1.0 - smoothstep(0.08, 0.22, fwidth(cross_m)));
		float pass = periodic_band(cross_m, 5.6, 2.8) - 0.5;
		albedo *= 1.0 + (0.13 * ridge + 0.05 * pass) * field_interior(along_m, full_width_m);
	} else if (kind < 2.5) {
		vec3 asphalt = texture(asphalt_tex,
			vec2(cross_m, along_m) / max(asphalt_tile_m, 0.001)).rgb;
		vec3 road = palette * photo_value(asphalt);
		float median = 1.0 - smoothstep(2.0 - max(fwidth(cross_m), 1e-4),
			2.0 + max(fwidth(cross_m), 1e-4), abs(cross_m));
		vec3 grass = texture(grass_tex, vec2(cross_m, along_m) / max(grass_tile_m, 0.001)).rgb;
		vec3 median_palette = farm_colour(vec3(0.29, 0.34, 0.19));
		albedo = mix(road, median_palette * photo_value(grass), median);

		float half_width = full_width_m * 0.5;
		float shoulder = smoothstep(11.0 - max(fwidth(cross_m), 1e-4),
			11.0 + max(fwidth(cross_m), 1e-4), abs(cross_m));
		albedo *= mix(1.0, 0.91, shoulder);

		float solid = symmetric_line(cross_m, 2.5, 0.14)
			+ symmetric_line(cross_m, min(11.0, half_width), 0.16);
		float dashed = symmetric_line(cross_m, 6.5, 0.14)
			* periodic_band(along_m, 9.0, 3.0);
		albedo = mix(albedo, paint, clamp(solid + dashed, 0.0, 1.0));
	} else if (kind < 3.5) {
		vec3 asphalt = texture(asphalt_tex,
			vec2(cross_m, along_m) / max(asphalt_tile_m, 0.001)).rgb;
		albedo *= photo_value(asphalt);
		float edges = symmetric_line(cross_m, min(2.9, full_width_m * 0.5), 0.13);
		float center = solid_line(cross_m, 0.0, 0.11)
			* periodic_band(along_m, 9.0, 3.0);
		albedo = mix(albedo, paint, clamp(edges + center, 0.0, 1.0));
	} else if (kind < 4.5) {
		// Intersecting rut ribbons share one photograph phase, even when two
		// existing roads meet at exactly the same lift and depth priority.
		vec3 soil = texture(soil_tex, world_pos.xz / max(soil_tile_m, 0.001)).rgb;
		albedo = mix(palette * photo_value(soil), soil * vec3(1.05, 1.0, 0.90), 0.55);
	} else {
		// Reuse the CC0 river gravel already loaded around the club. World-space
		// sampling joins yard cells without texture restarts or extra draw calls.
		vec3 gravel = texture(gravel_tex, world_pos.xz / 2.9).rgb;
		albedo *= photo_value(gravel);
		if (openrc_ground_ultra) {
			// Dirt tracked across the gravel, continuous over yard cell joins.
			float dirt = texture(soil_tex, world_pos.xz / 54.0).r;
			float stain = smoothstep(0.08, 0.17, OUTPUT_IS_SRGB ? dirt * dirt : dirt);
			albedo *= mix(vec3(0.66, 0.61, 0.54), vec3(1.02), stain);
		}
	}

	if (openrc_ground_ultra && (kind < 1.5 || kind > 5.5)) {
		albedo = field_finish(albedo, kind, UV, full_width_m, COLOR.a * 255.0, span);
	}
	float direct_light;
	ALBEDO = grove_floor(albedo, world_pos.xz, sun_dir, direct_light);
	grove_light = direct_light;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;

	vec3 to_frag = world_pos - CAMERA_POSITION_WORLD;
	float d = length(to_frag);
	vec3 v = to_frag / max(d, 1e-3);
	vec3 air_light = openrc_air_toward(v, haze_lin, sun_dir, sun_lin * sun_scatter, lobe_lin, lobe_dir, lobe_k, lobe_height);
	vec3 air_through = openrc_air_through(beta, CAMERA_POSITION_WORLD, v, d);
	OPENRC_AIR(air_light, air_through)
}

void light() {
	float transmission = LIGHT_IS_DIRECTIONAL && dot(LIGHT, mat3(VIEW_MATRIX) * sun_dir) > 0.9999 ? cloud_transmission * grove_light : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * max(dot(NORMAL, LIGHT), 0.0) * (1.0 / PI) * ATTENUATION * transmission;
	OPENRC_SUN_BLEND
}
