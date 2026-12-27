// SC-26: the lane and the rough margins of the club property, painted over the field with ragged edges.
// UV is metres (across, along). UV2 is (half width, kind): 0 lane, 1 uncut margin, 2 the grit and grass that creep over
// the edge of an asphalt road. COLOR.r is the grass crown between the wheel tracks (1 = grown over), COLOR.g the loose
// gravel of a yard or junction, COLOR.b how far a worn track has faded out. The field shows through the gaps.
shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;

uniform sampler2D gravel_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

const float WHEEL_M = 0.80; // half the track of a farm vehicle

varying vec3 world_pos;

#include "res://render/property/ground_common.gdshaderinc"

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * lifted(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), UV2.y > 0.5 && UV2.y < 1.5 ? 1.3 : 1.6);
}

void fragment() {
	float across = abs(UV.x);
	float half_width = UV2.x;
	float pixel = fwidth(UV.x);
	float broad = patches(soil_tex, world_pos.xz / 31.0, 5.5);
	float fray = patches(soil_tex, world_pos.zx / 6.1, 4.5);
	if (UV2.y < 0.5) {
		float rag = 0.35 * broad + 0.30 * fray;
		float edge = half_width - across + rag;
		float bed = smoothstep(-0.10 - pixel, 0.30 + pixel, edge);
		float wheel = 1.0 - smoothstep(0.24, 0.56 + pixel, abs(across - WHEEL_M) + 0.25 * rag);
		float loose = COLOR.g;
		float grown = clamp(COLOR.r * (0.88 + 0.3 * broad), 0.0, 1.0) * (1.0 - loose);
		// Bare wheel tracks; elsewhere stones thin out into the grass that has grown over them.
		float bare = max(wheel, 1.0 - grown * smoothstep(0.0, 0.25, 0.78 + 0.6 * fray));
		vec3 stones = texture(gravel_tex, world_pos.xz / 1.7).rgb;
		vec3 far_stones = texture(gravel_tex, world_pos.zx / 7.1).rgb;
		float stone = shade_of(mix(stones, far_stones, 0.35), 0.431);
		vec3 gravel = authored(vec3(0.61, 0.57, 0.48)) * clamp(stone * stone, 0.4, 1.8);
		vec3 mud = authored(vec3(0.49, 0.43, 0.34)) * clamp(1.0 + 0.22 * fray, 0.6, 1.5);
		float muddy = clamp(0.30 + 0.35 * broad + 0.20 * wheel - 0.40 * loose, 0.0, 0.8);
		ALBEDO = mix(gravel, mud, muddy) * mix(1.0, 0.90, wheel * (1.0 - loose));
		ALPHA = bed * bare * mix(1.0, 0.88, grown) * (1.0 - smoothstep(0.25, 0.95, COLOR.b + 0.25 * fray * COLOR.b));
	} else if (UV2.y > 1.5) {
		float lip = smoothstep(-0.02 - pixel, 0.10 + pixel, half_width - across + 0.16 * fray + 0.10 * broad);
		vec3 grass = texture(grass_tex, world_pos.xz / 1.9).rgb;
		float blade = shade_of(grass, 0.311);
		vec3 grit = authored(vec3(0.47, 0.42, 0.33));
		vec3 green = authored(vec3(0.33, 0.39, 0.17));
		ALBEDO = mix(grit, green, clamp(0.55 + 0.5 * fray + 0.3 * broad, 0.0, 1.0)) * clamp(blade, 0.5, 1.6);
		ALPHA = lip * 0.95;
	} else {
		float edge = smoothstep(0.0, 1.1, half_width - across + 0.35 * broad + 0.30 * fray);
		vec3 grass = texture(grass_tex, world_pos.xz / 2.3).rgb;
		float blade = shade_of(grass, 0.311);
		vec3 dry = authored(vec3(0.45, 0.43, 0.27));
		vec3 rank = authored(vec3(0.27, 0.34, 0.15));
		ALBEDO = mix(rank, dry, clamp(0.42 + 0.35 * fray + 0.20 * broad, 0.0, 1.0)) * clamp(blade, 0.5, 1.6);
		// Under the hedge itself the ground is dark litter (COLOR.r 0; a fence or a road verge has none).
		ALBEDO *= mix(mix(0.55, 1.0, COLOR.r), 1.0, smoothstep(0.2, half_width * 0.75, across));
		ALPHA = edge * 0.82;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
