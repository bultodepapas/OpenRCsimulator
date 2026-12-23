// DR-32 neon halo of a gate's LED edges: the four edge quads of one gate merged into one mesh in the gate plane. Each
// quad fades from its LED line into the aperture (light, not a solid: it never collides), with an optional chase along
// the edge. Per quad the mesh carries in COLOR: rg = the LED edge direction in UV space, mapped from -1..1 to 0..1
// ((0,-1) top, (0,1) bottom, (-1,0) left, (1,0) right), b = chase segments / 64.
shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://render/race_venue/light.gdshaderinc"

uniform vec4 glow_color : source_color = vec4(0.3, 1.0, 0.2, 1.0);
uniform float energy = 0.5;
uniform float chase = 0.0;
uniform float chase_speed = 1.6;
uniform float flash = 0.0;
uniform float halo_night = 0.4; // on-screen level at night
global uniform float race_exposure_comp;
// Match the gate strip and ShaderClock's 1024-second wrap.
const float CLOCK_PERIOD = 1024.0;

varying vec3 edge;

void vertex() {
	edge = vec3(COLOR.rg * 2.0 - 1.0, COLOR.b * 64.0);
}

void fragment() {
	vec2 edge_dir = vec2(round(edge.x), round(edge.y));
	float d = dot(UV - vec2(0.5), edge_dir) * 2.0;
	float falloff = pow(clamp(0.5 * (d + 1.0), 0.0, 1.0), 3.0);
	float along = abs(edge_dir.x) > 0.5 ? UV.y : UV.x;
	float rate = round(chase_speed * CLOCK_PERIOD) / CLOCK_PERIOD;
	float run = 0.8 + 0.2 * smoothstep(0.2, 0.8, fract(along * edge.z - sim_clock * rate));
	float modulation = mix(1.0, run, chase);
	vec3 colour = mix(glow_color.rgb, vec3(1.0), clamp(flash, 0.0, 1.0));
	vec3 by_day = decode_from_engine(colour * falloff * (energy * modulation + flash * 1.5) * race_exposure_comp);
	vec3 at_night = venue_light(decode_from_engine(colour) * falloff * (halo_night * modulation + flash * 1.5));
	ALBEDO = encode_for_engine(mix(by_day, at_night, venue_night()));
}
