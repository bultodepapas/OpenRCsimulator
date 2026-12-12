// Shared opaque material for the merged open pit shelter surface.
// MeshKit vertex tags select the photographed steel roof and its timber lining and
// timber (red=X, green=Z, blue=Y, orange/azure=diagonal grain), and slab (yellow).
// Lower-intensity tags select zinc, plywood, rubber and the cut-foam saddles.
// Other geometry retains its authored vertex colour.
shader_type spatial;
render_mode cull_back;

#include "res://scenery/vertex_color_linear.gdshaderinc"

// MeshKit bakes each placement into the vertices. Origin X/Z and the horizontal
// local X axis restore the shelter frame for projected maps on rotated layouts.
uniform vec4 shelter_frame = vec4(0.0, 0.0, 1.0, 0.0);
uniform sampler2D zinc_roughness : repeat_enable, filter_linear_mipmap_anisotropic;

uniform sampler2D roof_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D roof_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D roof_arm : repeat_enable, filter_linear_mipmap_anisotropic;

// Existing CC0 ambientCG Wood050 maps in assets/landscape/pilot-station/.
uniform sampler2D wood_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
// No hint_normal here: preserve all three source channels from the shared
// lossless timber import for this custom tangent-frame shader.
uniform sampler2D wood_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wood_roughness : repeat_enable, filter_linear_mipmap_anisotropic;

// Reuse the CC0 ambientCG Concrete034 maps already installed for pilot stations.
uniform sampler2D slab_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slab_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D slab_roughness : repeat_enable, filter_linear_mipmap_anisotropic;

// Corrugated Iron 02 is 2.7 m wide. Its photographed ridges run along image V,
// roughly 0.25 m apart across U. Map U across local X and V down the local-Z slope.
uniform vec2 roof_tile_size_m = vec2(2.7, 2.7);
uniform float roof_normal_strength : hint_range(0.0, 1.0) = 0.72;
uniform float roof_weathering_strength : hint_range(0.0, 1.0) = 0.72;
uniform float roof_clean_roughness : hint_range(0.0, 1.0) = 0.42;
uniform float roof_clean_metallic : hint_range(0.0, 1.0) = 0.78;
uniform vec4 roof_clean_sheet_tint : source_color = vec4(0.64, 0.66, 0.68, 1.0);
uniform vec4 roof_top_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec3 roof_coating : source_color = vec3(0.48, 0.38, 0.30);

// Wood050 is a 0.8 m square tile. Its grain runs along image U, which maps up
// local Y on post sides; image V crosses the face. Top caps use local X/Z.
uniform vec2 wood_tile_size_m = vec2(0.8, 0.8);
uniform float wood_normal_strength : hint_range(0.0, 1.0) = 0.35;
uniform float wood_weathering_strength : hint_range(0.0, 1.0) = 0.24;
uniform float wood_weathered_roughness = 0.80;
uniform vec3 wood_weathering_tint : source_color = vec3(0.91, 0.90, 0.85);

// Concrete034's physical tile is 1.1 by 0.55 m. Low relief suits a level
// trowelled slab; its downloaded color and roughness supply fine variation.
uniform vec2 slab_tile_size_m = vec2(1.1, 0.55);
uniform float slab_normal_strength : hint_range(0.0, 1.0) = 0.32;
uniform vec3 slab_tint : source_color = vec3(0.88, 0.86, 0.82);

varying vec3 local_m;
varying flat float fitting;
varying flat float timber_cut;
varying flat float end_grain;
varying flat float shelter_seed;
varying float roof_surface_tag;
varying float roof_top_facing;
varying float wood_surface_tag;
varying float wood_grain_axis;
varying float wood_seed;
varying flat float face_up;
varying float slab_surface_tag;

void vertex() {
	// Material tags and tone seeds are raw packed metadata in both renderers.
	// Color transfer functions would change grain offsets and per-piece variation.
	vec3 mesh_color = COLOR.rgb;
	// Exact magenta top faces (1,0,1) and cyan underside faces (0,1,1).
	bool roof_top_tag = mesh_color.r == 1.0 && mesh_color.g == 0.0 && mesh_color.b == 1.0;
	bool roof_under_tag = mesh_color.r == 0.0 && mesh_color.g == 1.0 && mesh_color.b == 1.0;
	bool slab_tag = mesh_color.r == 1.0 && mesh_color.g == 1.0 && mesh_color.b == 0.0;
	// Timber tags: red (tone,0,0) means X grain, green (0,tone,0) means Z,
	// and blue (0,0,tone) means Y. The threshold separates these markers from
	// ordinary tints; it is not a color-space conversion boundary.
	bool wood_x_tag = mesh_color.r >= 0.45 && mesh_color.g < 0.02 && mesh_color.b < 0.02;
	bool wood_z_tag = mesh_color.r < 0.02 && mesh_color.g >= 0.45 && mesh_color.b < 0.02;
	bool wood_y_tag = mesh_color.r < 0.02 && mesh_color.g < 0.02 && mesh_color.b >= 0.45;
	// Pure red/blue endpoints keep the two diagonal markers distinct from
	// ordinary prop colours, roof markers, and the yellow concrete slab.
	bool wood_diag_pos_tag = mesh_color.r == 1.0 && mesh_color.b == 0.0 && mesh_color.g > 0.15 && mesh_color.g < 0.6;
	bool wood_diag_neg_tag = mesh_color.r == 0.0 && mesh_color.b == 1.0 && mesh_color.g > 0.15 && mesh_color.g < 0.6;
	bool wood_tag = wood_x_tag || wood_z_tag || wood_y_tag || wood_diag_pos_tag || wood_diag_neg_tag;

	roof_surface_tag = float(roof_top_tag || roof_under_tag);
	wood_surface_tag = float(wood_tag);
	slab_surface_tag = float(slab_tag);
	wood_grain_axis = 0.0;
	if (wood_z_tag) {
		wood_grain_axis = 1.0;
	} else if (wood_y_tag) {
		wood_grain_axis = 2.0;
	} else if (wood_diag_pos_tag) {
		wood_grain_axis = 3.0;
	} else if (wood_diag_neg_tag) {
		wood_grain_axis = 4.0;
	}
	float wood_tone = max(mesh_color.r, max(mesh_color.g, mesh_color.b));
	wood_seed = clamp((wood_tone - 0.5) * 2.0, 0.0, 1.0);

	// Exact byte tags keep the service fittings distinct from the timber palette.
	bool low_red = abs(mesh_color.r - 0.25) < 0.003;
	bool zinc = low_red && mesh_color.g == 0.0 && mesh_color.b == 0.0;
	bool ply = low_red && abs(mesh_color.g - 0.25) < 0.003 && mesh_color.b == 0.0;
	bool rubber = low_red && mesh_color.g == 0.0 && abs(mesh_color.b - 0.25) < 0.003;
	bool foam = abs(mesh_color.r - 0.30) < 0.003 && mesh_color.g == 0.0 && abs(mesh_color.b - 0.25) < 0.003;
	fitting = zinc ? 1.0 : (ply ? 2.0 : (rubber ? 3.0 : (foam ? 4.0 : 0.0)));

	vec2 x_axis = shelter_frame.zw;
	vec2 z_axis = vec2(-x_axis.y, x_axis.x);
	vec2 offset = VERTEX.xz - shelter_frame.xy;
	local_m = vec3(dot(offset, x_axis), VERTEX.y, dot(offset, z_axis));
	vec3 n = normalize(vec3(dot(NORMAL.xz, x_axis), NORMAL.y, dot(NORMAL.xz, z_axis)));
	face_up = abs(n.y);
	roof_top_facing = float(roof_top_tag);
	shelter_seed = fract(dot(shelter_frame.xy, vec2(0.0713, 0.1397)));

	// Grain and the tangent-space normal maps follow the same frame on every face.
	vec3 u = vec3(1.0, 0.0, 0.0);
	if (wood_z_tag || roof_under_tag || (slab_tag && abs(n.x) > 0.9)) {
		u = vec3(0.0, 0.0, 1.0);
	} else if (wood_y_tag) {
		u = vec3(0.0, 1.0, 0.0);
	} else if (wood_diag_pos_tag || wood_diag_neg_tag) {
		u = normalize(vec3(wood_diag_pos_tag ? 0.5 : -0.5, 0.65, 0.0));
	}
	end_grain = float(wood_tag && abs(dot(u, n)) > 0.95);
	if (abs(dot(u, n)) > 0.999) {
		u = abs(n.y) > 0.8 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	}
	u = normalize(u - n * dot(u, n));
	vec3 v = normalize(cross(n, u));
	if (slab_tag && face_up < 0.5) {
		// Wrap the aggregate around the 100 mm exposed slab edge.
		if (v.y < 0.0) { v = -v; }
		UV = vec2(dot(local_m, u), local_m.y) / slab_tile_size_m;
	} else if (roof_under_tag) {
		// The lining spans the purlins down the roof pitch. U follows the board length.
		if (v.x < 0.0) { v = -v; }
		UV = vec2(dot(local_m, u), local_m.x) / wood_tile_size_m;
	} else if (roof_top_tag || slab_tag) {
		if (v.z < 0.0) { v = -v; }
		UV = local_m.xz / (slab_tag ? slab_tile_size_m : roof_tile_size_m);
	} else {
		UV = vec2(dot(local_m, u), dot(local_m, v));
	}
	TANGENT = vec3(u.x * x_axis.x + u.z * z_axis.x, u.y, u.x * x_axis.y + u.z * z_axis.y);
	BINORMAL = vec3(v.x * x_axis.x + v.z * z_axis.x, v.y, v.x * x_axis.y + v.z * z_axis.y);

	timber_cut = 0.0;
	if (wood_tag || ply) {
		// Change the cut per post/rafter at 3.5 m framing centres. A longitudinal
		// beam takes one uninterrupted cut. Bench centres are spaced at 4.6 m.
		float member = wood_x_tag ? floor(local_m.z * 0.6 + 0.5) : floor(local_m.x / 3.5 + 0.5);
		if (ply) { member = floor((local_m.x + 11.6) / 4.6 + 0.5); }
		float row = wood_y_tag || wood_diag_pos_tag || wood_diag_neg_tag ? sign(local_m.z) : 0.0;
		timber_cut = fract(member * 0.618 + row * 0.271 + wood_seed * 0.31 + shelter_seed);
		UV = UV / wood_tile_size_m + vec2(timber_cut * 0.83, timber_cut * 0.93);
	} else if (zinc || rubber || foam) {
		UV = UV / (zinc ? 0.42 : 0.17) + vec2(shelter_seed);
	}
}

void fragment() {
	ALBEDO = vertex_color_to_linear(COLOR.rgb);
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
	SPECULAR = 0.3;
	AO = 1.0;
	NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	// Preserve mip selection at discontinuities between adjacent roof sheets.
	vec2 uv_dx = dFdx(UV);
	vec2 uv_dy = dFdy(UV);
	if (roof_top_facing > 0.5) {
		// Each of the 38 folded sheets takes its own lengthwise cut from the
		// galvanized-steel photograph. The ribs stay aligned down the slope.
		float course = (local_m.x + 14.3) * (38.0 / 28.6);
		float panel = clamp(floor(course), 0.0, 37.0);
		float cut = fract((panel + shelter_seed * 3.0) * 0.7548777);
		vec2 uv = UV + vec2(shelter_seed, cut);
		vec3 photo = textureGrad(roof_albedo, uv, uv_dx, uv_dy).rgb;
		vec3 arm = textureGrad(roof_arm, uv, uv_dx, uv_dy).rgb;
		float replaced = smoothstep(0.90, 0.98, cut);
		float runoff = smoothstep(1.6, 2.9, local_m.z);
		float weather = clamp(roof_weathering_strength * (0.86 + 0.22 * cut - 0.55 * replaced
			+ 0.14 * runoff), 0.0, 1.0);
		ALBEDO = mix(roof_clean_sheet_tint.rgb, photo, weather) * roof_top_tint.rgb;
		ROUGHNESS = clamp(mix(roof_clean_roughness, arm.g, weather) + 0.07 * runoff - 0.055 * replaced, 0.0, 1.0);
		// Water rides the low side of each standing seam. Mineral deposits dull
		// older sheets and collect at their discharge edge above the gutter.
		float valley = 1.0 - smoothstep(0.035, 0.13, fract(course));
		float deposits = (0.30 * valley + 0.58 * runoff * runoff) * smoothstep(0.36, 0.64, arm.g)
			* (1.0 - replaced) * smoothstep(-2.8, 2.2, local_m.z);
		ALBEDO = mix(ALBEDO, vec3(dot(photo, vec3(0.2126, 0.7152, 0.0722))) *
			vertex_color_to_linear(vec3(0.85, 0.815, 0.75)), deposits * 0.50);
		ROUGHNESS = mix(ROUGHNESS, 0.87, deposits);
		METALLIC = mix(roof_clean_metallic, arm.b, weather);
		// A factory brown finish on the steel faces. Zinc shows at the raised
		// folds and in weathered spots. Intact pigment has a dielectric response.
		float fold = min(fract(course), 1.0 - fract(course));
		float coating = (0.72 + 0.17 * cut) * mix(0.38, 1.0, smoothstep(0.014, 0.043, fold))
			* (1.0 - 0.30 * deposits);
		float zinc_tone = dot(photo, vec3(0.2126, 0.7152, 0.0722));
		ALBEDO = mix(ALBEDO, roof_coating * (0.76 + 0.50 * zinc_tone + 0.10 * cut), coating);
		METALLIC *= 1.0 - coating;
		ROUGHNESS = mix(ROUGHNESS, 0.49 + 0.25 * arm.g, coating);
		AO = mix(1.0, arm.r, weather);
		NORMAL_MAP = textureGrad(roof_normal, uv, uv_dx, uv_dy).rgb;
		NORMAL_MAP_DEPTH = roof_normal_strength;
	} else if (roof_surface_tag > 0.5) {
		// Narrow V-jointed boards. Stagger their butt joints over alternate purlins.
		float course = (local_m.x + 14.3) / 0.145;
		float board = floor(course);
		float joint_z = 1.55 * (mod(board, 3.0) - 1.0);
		float cut = fract(board * 0.618034 + shelter_seed + step(joint_z, local_m.z) * 0.37);
		vec2 uv = UV + vec2(cut * 2.73, cut);
		vec3 photo = textureGrad(wood_albedo, uv, uv_dx, uv_dy).rgb;
		float across = (0.5 - abs(fract(course) - 0.5)) * 0.145;
		float edge = min(across, abs(local_m.z - joint_z));
		float px = max(fwidth(local_m.x), fwidth(local_m.z));
		float groove = (1.0 - smoothstep(0.0007, 0.0032 + px * 0.5, edge))
			* clamp(0.004 / max(px, 0.001), 0.0, 1.0);
		float grey = dot(photo, vec3(0.2126, 0.7152, 0.0722));
		ALBEDO = mix(photo, vec3(grey), 0.19) * vertex_color_to_linear(vec3(0.83, 0.82, 0.80))
			* (0.89 + 0.16 * cut) * (1.0 - 0.42 * groove);
		ROUGHNESS = 0.50 + 0.38 * textureGrad(wood_roughness, uv, uv_dx, uv_dy).r;
		NORMAL_MAP = textureGrad(wood_normal, uv, uv_dx, uv_dy).rgb;
		NORMAL_MAP_DEPTH = 0.21;
		AO = 1.0 - 0.30 * groove;
	} else if (wood_surface_tag > 0.5 || fitting == 2.0) {
		vec3 photo = texture(wood_albedo, UV).rgb;
		float rough = texture(wood_roughness, UV).r;
		NORMAL_MAP = texture(wood_normal, UV).rgb;
		NORMAL_MAP_DEPTH = wood_normal_strength;
		float grey = dot(photo, vec3(0.2126, 0.7152, 0.0722));
		if (fitting == 2.0) {
			// Alternating veneers on the cut edge resolve to their mean at a distance.
			float layer_phase = local_m.y / 0.006;
			float veneer = cos(layer_phase * 6.283185) * (1.0 - smoothstep(0.12, 0.50, fwidth(layer_phase)));
			float edge = 1.0 - face_up;
			vec3 worktop = photo * vertex_color_to_linear(vec3(0.79, 0.76, 0.73));
			ALBEDO = mix(worktop, vertex_color_to_linear(vec3(0.55, 0.42, 0.31)), 0.22 + 0.38 * edge);
			ALBEDO *= 1.0 + edge * veneer * 0.18;
			ROUGHNESS = clamp(0.36 + rough * 0.45 + edge * 0.14, 0.0, 1.0);
			// Faded oil rings on the two fuel benches, broken by the plywood grain.
			float radius = length(local_m.xz - vec2(7.35, 1.28));
			float rim = abs(radius - 0.066 - (rough - 0.5) * 0.008);
			float stain = (1.0 - smoothstep(0.001, 0.006 + fwidth(radius), rim))
				* smoothstep(0.28, 0.66, rough) * face_up * clamp(0.006 / max(fwidth(radius), 0.001), 0.0, 1.0);
			ALBEDO *= 1.0 - 0.20 * stain;
			ROUGHNESS -= 0.13 * stain;
			NORMAL_MAP_DEPTH *= 0.45;
		} else {
			float exposure = clamp(wood_weathering_strength + 0.22 * timber_cut, 0.0, 1.0);
			float splash = 1.0 - smoothstep(0.17, 0.42, local_m.y + (rough - 0.5) * 0.45);
			ALBEDO = mix(photo, vec3(grey) * wood_weathering_tint * 1.14, exposure);
			ALBEDO *= vertex_color_to_linear(vec3(0.86, 0.82, 0.78)) *
				mix(vec3(0.91 + 0.16 * timber_cut), vec3(0.56, 0.53, 0.48), splash);
			if (end_grain > 0.5) {
				// Saw-cut faces expose growth rings instead of lengthwise ridges.
				float ring = length(fract(UV + 0.5) - vec2(0.38, 0.43)) * 103.0;
				float rings = cos(ring * 6.28318) * (1.0 - smoothstep(0.15, 0.5, fwidth(ring)));
				ALBEDO *= 0.86 + 0.12 * rings;
				NORMAL_MAP_DEPTH *= 0.2;
			}
			ROUGHNESS = clamp(mix(rough, max(rough, wood_weathered_roughness), exposure) - 0.09 * splash, 0.0, 1.0);
		}
	} else if (slab_surface_tag > 0.5) {
		float grain = texture(slab_roughness, UV).r;
		float mottling = smoothstep(0.48, 0.555, texture(slab_roughness, UV * 0.19 + shelter_seed).r);
		vec2 inset = vec2(14.3, 2.8) - abs(local_m.xz);
		float perimeter = 1.0 - smoothstep(0.025, 0.32, min(inset.x, inset.y) + 0.14 * (mottling - 0.5));
		vec2 foot = vec2(abs(fract(local_m.x / 3.5 + 0.5) - 0.5) * 3.5, abs(abs(local_m.z) - 2.4));
		float dirt = max(perimeter * 0.57, 1.0 - smoothstep(0.10, 0.37, length(foot) + 0.07 * mottling));
		// Shoes polish the front of each workbench. Floor outside this service strip keeps its tooth.
		float tread = 1.0 - smoothstep(0.20, 0.76, abs(local_m.z - 0.55) + 0.25 * (mottling - 0.5));
		ALBEDO = texture(slab_albedo, UV).rgb * slab_tint * mix(vec3(0.91 + 0.055 * mottling),
			vec3(0.55, 0.49, 0.41), dirt * (0.62 + 0.38 * mottling));
		ROUGHNESS = clamp(0.38 + grain * 0.76 - 0.13 * tread + 0.10 * dirt, 0.0, 1.0);
		NORMAL_MAP = texture(slab_normal, UV).rgb;
		NORMAL_MAP_DEPTH = slab_normal_strength * (1.0 - 0.42 * tread);
		// The slab receives less sky light beneath the bench and at each foot.
		float table_x = -11.6 + 4.6 * clamp(round((local_m.x + 11.6) / 4.6), 0.0, 5.0);
		vec2 under_table = abs(local_m.xz - vec2(table_x, 1.4));
		float bench_cover = 1.0 - smoothstep(0.0, 0.65, length(max(under_table - vec2(0.95, 0.20), vec2(0.0))));
		float contact = 1.0 - smoothstep(0.025, 0.15, length(under_table - vec2(1.1, 0.32)));
		AO = 1.0 - 0.25 * bench_cover - 0.30 * contact;
		AO_LIGHT_AFFECT = 0.22;
	} else if (fitting == 1.0) {
		float patina = texture(zinc_roughness, UV).r;
		float soil = (1.0 - smoothstep(0.12, 0.35, local_m.y)) * smoothstep(0.46, 0.73, patina);
		ALBEDO = mix(vertex_color_to_linear(vec3(0.67, 0.69, 0.70)) * (0.85 + 0.18 * patina),
			vertex_color_to_linear(vec3(0.40, 0.34, 0.27)), soil * 0.64);
		ROUGHNESS = 0.25 + 0.43 * patina + 0.13 * soil;
		METALLIC = 0.85 - 0.54 * soil;
	} else if (fitting == 3.0) {
		float grain = texture(slab_roughness, UV).r;
		ALBEDO = vertex_color_to_linear(vec3(0.23, 0.235, 0.228)) * (0.8 + 0.4 * grain);
		ROUGHNESS = 0.79 + 0.17 * grain;
	} else if (fitting == 4.0) {
		float pores = smoothstep(0.42, 0.56, texture(slab_roughness, UV).r);
		ALBEDO = vertex_color_to_linear(mix(vec3(0.42, 0.43, 0.39), vec3(0.51, 0.52, 0.47), pores));
		ROUGHNESS = 0.93;
	}
}
