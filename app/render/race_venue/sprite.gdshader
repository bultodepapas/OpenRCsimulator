// DR-42: the racing line's ground lights and the flood lamps' halos, one additive billboard each. COLOR.rgb = light
// colour; INSTANCE_CUSTOM = phase along the lap (below zero: a steady halo), radius (m), on-screen level.
// A sprite never shrinks below about 1.5 pixels: it dims instead, so distant lights do not flicker.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://render/race_venue/light.gdshaderinc"

const float DAY_LENS = 0.35; // share of a ground light's night level under a dark sky by day (estimate)
varying flat vec3 tint;
varying flat float halo;

void vertex() {
	vec4 centre = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float pixel = -centre.z / (PROJECTION_MATRIX[1][1] * 0.5 * VIEWPORT_SIZE.y);
	float radius = max(INSTANCE_CUSTOM.y, pixel * 1.5);
	float level = INSTANCE_CUSTOM.z * pow(INSTANCE_CUSTOM.y / radius, 2.0);
	if (INSTANCE_CUSTOM.x >= 0.0) {
		// Three pulses run round the lap in the race direction, 1/8 of a lap a second.
		level *= 0.5 + 0.9 * pow(fract(INSTANCE_CUSTOM.x * 3.0 - sim_clock * 0.375), 6.0);
	}
	// The ground lights are small bright lenses; a halo is glare in the eye, which daylight hides.
	float night = venue_night();
	halo = night;
	tint = COLOR.rgb * level * lamps_on * (INSTANCE_CUSTOM.x >= 0.0 ? mix(DAY_LENS, 1.0, night) : night);
	centre.xyz += vec3(VERTEX.xy * 2.0 * radius, 0.0) - normalize(centre.xyz) * min(radius, 0.4);
	POSITION = PROJECTION_MATRIX * centre;
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float shape = halo * pow(clamp(1.0 - d, 0.0, 1.0), 2.0) + 1.2 * smoothstep(0.28, 0.12, d);
	ALBEDO = encode_for_engine(venue_light(tint * shape));
}
