// SC-26: stock netting with a plain top wire, drawn as one upright quad per bay. Wires thinner than a pixel fade to
// their mean cover. The pattern comes from the world position, because a damaged cell keeps no UVs.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, world_vertex_coords;

const float WIRE = 0.0032;
const float STAY_M = 0.15;
const float NET_TOP = 0.86;

varying vec3 world;
varying vec3 axis;

void vertex() {
	world = VERTEX;
	axis = cross(NORMAL, vec3(0.0, 1.0, 0.0));
}

float line(float distance_m, float width) {
	return clamp((0.5 * WIRE - distance_m) / max(width, 1.0e-5) + 0.5, 0.0, 1.0) * min(1.0, WIRE / max(width, WIRE));
}

void fragment() {
	float along = dot(world, axis);
	float span = max(fwidth(along), 1.0e-5);
	float rise = max(fwidth(world.y), 1.0e-5);
	float cover = 0.0;
	if (world.y < NET_TOP + 0.02) {
		// Eight line wires, closer together near the ground, and a stay every 15 cm.
		float t = clamp(world.y / NET_TOP, 0.0, 1.0);
		float row = 7.0 * pow(t, 0.78);
		float gap = NET_TOP * (pow((floor(row) + 1.0) / 7.0, 1.282) - pow(floor(row) / 7.0, 1.282));
		float near_row = min(fract(row), 1.0 - fract(row)) * gap;
		float stay = abs(fract(along / STAY_M) - 0.5) * STAY_M;
		cover = max(line(near_row, rise), line(0.5 * STAY_M - stay, span));
		cover = mix(cover, WIRE / STAY_M + WIRE * 8.0 / NET_TOP, smoothstep(0.03, 0.08, max(span, rise)));
	} else {
		cover = max(line(abs(world.y - 1.10), rise), line(abs(world.y - 0.97), rise));
	}
	ALBEDO = vec3(0.34, 0.35, 0.35);
	METALLIC = 0.3;
	ROUGHNESS = 0.6;
	ALPHA = cover;
}
