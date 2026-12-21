// LU-12. Original MIT procedural aggregate, in metres. No textures or wall clock.
// MeshKit's sRGB vertex colours arrive linear in Compatibility, as in motion.gdshader.
// Alpha is a material mask only: this shader never writes ALPHA and remains opaque.
shader_type spatial;
render_mode cull_back;

uniform float detail_strength : hint_range(0.0, 1.0) = 1.0;
uniform bool use_photo_aggregate = false;
uniform sampler2D aggregate_albedo : source_color, repeat_enable, filter_linear_mipmap;
uniform bool use_photo_worn = false;
uniform bool field_turf_enabled = false;
uniform bool club_field_detail = false;
uniform sampler2D worn_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
// L9b-R2: measured RGB means of the retained sparse_grass_Diffuse_2k.jpg.
// Use photographic variation around the authored turf palette, as on the field.
const vec3 WORN_MEAN_SRGB = vec3(0.31136046, 0.24076793, 0.08327645);
const vec3 WORN_MEAN_LINEAR = vec3(0.08250689, 0.04972764, 0.00894396);
varying vec3 ground_color;
varying vec2 ground_position;
varying float aggregate_mask;
varying float worn_mask;
varying float worn_shoulder;

// Reuse the project's integer cloud hash: stable across large/negative world coordinates.
#include "res://render/cloud_field.gdshaderinc"
#include "res://scenery/vertex_color_linear.gdshaderinc"
#include "res://render/grass_surface.gdshaderinc"
#include "res://render/turf_detail.gdshaderinc"
#include "res://render/rc_ground_detail.gdshaderinc"

float lattice(vec2 p) {
	return cloud_field_hash2(ivec2(p), 8137u);
}

float grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(lattice(cell), lattice(cell + vec2(1.0, 0.0)), f.x),
		mix(lattice(cell + vec2(0.0, 1.0)), lattice(cell + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	ground_color = vertex_color_to_linear(COLOR.rgb);
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	aggregate_mask = smoothstep(0.44, 0.50, COLOR.a) * clamp((1.0 - COLOR.a) * 2.0, 0.0, 1.0);
	worn_mask = clamp((0.45 - COLOR.a) * 2.2, 0.0, 1.0);
	worn_shoulder = clamp((COLOR.a - 0.18) / 0.25, 0.0, 1.0);
}

void fragment() {
	vec2 p = ground_position;
	// Fade before a stone is subpixel. Automatic fragment derivatives work in GLES3.
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	// Uniform branch: the shared turf functions compute derivatives internally.
	// Evaluate before any per-fragment worn-mask branch; keep explicit map gradients.
	vec2 turf_dx = dFdx(p);
	vec2 turf_dy = dFdy(p);
	vec3 field_color = vec3(0.0);
	if (field_turf_enabled) {
		field_color = club_turf(rough_grass_colour(p), p, club_field_detail);
	}
	// These detail fetches use explicit gradients and have no internal derivatives.
	// Skip them on gravel/access surfaces and the fully worn center of the tread.
	if (field_turf_enabled && worn_mask > 0.01 && worn_shoulder > 0.0) {
		float camera_distance = length(VERTEX);
		float photo_weight = grass_photo_enabled ? rc_near_weight(turf_dx, turf_dy, camera_distance) : 0.0;
		float turf_weight_value = turf_weight(turf_dx, turf_dy, camera_distance) * (1.0 - photo_weight);
		if (turf_weight_value > 0.0) {
			field_color *= 1.0 + (turf_sample(p, turf_dx, turf_dy).b - 0.5) * 0.9 * turf_weight_value;
		}
		if (photo_weight > 0.0) {
			vec2 a;
			vec2 b;
			float blend;
			rc_uvs(p, 1.4, a, b, blend);
			vec3 photo = mix(textureGrad(rc_grass_albedo, a, turf_dx / 1.4, turf_dy / 1.4).rgb,
				textureGrad(rc_grass_albedo, b, turf_dx / 1.4, turf_dy / 1.4).rgb, blend);
			vec3 source_mean = OUTPUT_IS_SRGB ? RC_GRASS_MEAN_SRGB : RC_GRASS_MEAN_LINEAR;
			field_color *= mix(vec3(1.0), clamp(photo / source_mean, vec3(0.25), vec3(2.4)), photo_weight * 0.7);
		}
	}
	float fine_filter = 1.0 - smoothstep(0.012, 0.05, footprint);
	float broad_filter = 1.0 - smoothstep(0.06, 0.22, footprint);
	float amount = aggregate_mask * detail_strength;
	float fine = grain(p * 23.0) - 0.5;
	float broad = grain(p * mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * 6.0) - 0.5;
	float variation = amount * (0.32 * fine * fine_filter + 0.12 * broad * broad_filter);
	vec3 base = ground_color * (1.0 + variation);
	// The source pebbles are seen only on gravel interiors. World UVs keep neighbouring
	// patch cells seamless; a partial blend preserves the hand laid shoulder colour.
	if (use_photo_aggregate && amount > 0.01) {
		vec3 scanned = texture(aggregate_albedo, p / 2.9).rgb * vec3(0.88, 0.91, 0.82);
		base = mix(base, scanned, amount * 0.56 * broad_filter);
	}
	if (use_photo_worn && worn_mask > 0.01) {
		vec3 sparse = texture(worn_albedo, p / 2.0).rgb;
		vec3 source_mean = OUTPUT_IS_SRGB ? WORN_MEAN_SRGB : WORN_MEAN_LINEAR;
		// Transfer value detail without amplifying the scan's very small blue mean.
		vec3 value_weights = vec3(0.2126, 0.7152, 0.0722);
		float worn_variation = clamp(dot(sparse, value_weights) / dot(source_mean, value_weights), 0.45, 1.8);
		base *= mix(1.0, worn_variation, worn_mask * 0.65 * broad_filter);
	}
	if (field_turf_enabled && worn_mask > 0.01) {
		float shoulder = worn_shoulder;
		if (club_field_detail && !openrc_ground_simple) {
			// Break up the soil boundary with the existing filtered grains. Hold both endpoints fixed.
			float flecks = (0.86 * broad * broad_filter + 0.40 * fine * fine_filter) * detail_strength;
			float scuff = 0.49 + 0.46 * broad * broad_filter + 0.32 * fine * fine_filter;
			base = club_wear(base, scuff * detail_strength);
			shoulder += 4.0 * shoulder * (1.0 - shoulder) * flecks;
			field_color = club_wear(field_color, (1.0 - clamp(shoulder, 0.0, 1.0)) * 0.83);
		}
		base = mix(base, field_color, smoothstep(0.0, 1.0, shoulder));
	}
	ALBEDO = base;
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
	// A submillimetre bump conveys grain without moving the actual ground plane.
	float height = amount * 0.0006 * fine;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 rx = cross(dy, NORMAL);
	vec3 ry = cross(NORMAL, dx);
	float determinant = dot(dx, rx);
	// Differentiate only the spatial signal; applying the footprint afterwards avoids
	// undefined higher-order derivatives of fine_filter.
	float hx = dFdx(height) * fine_filter;
	float hy = dFdy(height) * fine_filter;
	if (abs(determinant) > 0.00000001) {
		NORMAL = normalize(abs(determinant) * NORMAL - sign(determinant) * (hx * rx + hy * ry));
	}
}
