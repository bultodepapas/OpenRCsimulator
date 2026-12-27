// SC-26: the hay meadow around the ground that the club mows, matt and flat, with two texture reads. The middle is solid
// (meadow_ground.gdshader), so the turf below it is never shaded; only the edge blends (meadow_edge.gdshader).
// UV2.x is the distance in metres from the nearest edge of the meadow, positive inside it (place.py club_meadow).

uniform sampler2D soil_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;

varying vec3 world_pos;
varying float dry;

#include "res://render/property/ground_common.gdshaderinc"
#include "res://render/gusts.gdshaderinc"

// -1 to 1 over [north, east] in metres; meadow.gd ripeness() repeats it.
float ripeness(vec2 at) {
	return sin(at.x * 0.061 + 2.0 * sin(at.y * 0.043)) * 0.65 + sin(at.y * 0.107 + 1.7 * sin(at.x * 0.083)) * 0.35;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dry = 0.5 + 0.55 * ripeness(vec2(-world_pos.z, world_pos.x));
	POSITION = PROJECTION_MATRIX * lifted(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), 1.0);
}

// Both photographs fade out before their repeats show from the air. `fray` is about -1 to 1.
vec3 meadow_colour(float pixel, out float fray) {
	fray = patches(soil_tex, world_pos.zx / 6.1, 4.5) * (1.0 - smoothstep(0.03, 0.22, pixel));
	float blade = mix(shade_of(texture(grass_tex, world_pos.xz / 2.9).rgb, 0.311), 1.0, smoothstep(0.08, 0.4, pixel));
	// Brown seed heads stand over the drier soil; the rest stays greener. meadow.gd picks its plants the same way.
	vec3 grass = authored(mix(vec3(0.38, 0.46, 0.19), vec3(0.52, 0.51, 0.29), clamp(dry + 0.18 * fray, 0.0, 1.0)));
	return grass * clamp(0.25 + 0.75 * blade, 0.5, 1.6) * (1.0 + 0.12 * gust_wave(world_pos.xz, pixel));
}
