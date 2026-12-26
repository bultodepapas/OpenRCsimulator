// LU-03: one transparent surface for the six clubhouse windows and two opal wall lamps.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

#include "res://render/world/engine_srgb.gdshaderinc"

global uniform float world_exposure;
uniform vec3 warm_tint : source_color = vec3(1.0, 0.62, 0.34);
uniform float night_glow : hint_range(0.0, 1.0) = 0.0;
uniform float display_cap = 0.55;
// LGT-58: real brightness, in units of 31,830 cd/m2 (estimates): a room seen through its window, 300 cd/m2, and the opal
// globe of an 800 lm bulb, 6,000 cd/m2. By day the glass hides a lit room; from late dusk the display cap decides.
uniform float room_radiance = 0.0094;
uniform float lamp_radiance = 0.19;
uniform float pane_roughness : hint_range(0.0, 1.0) = 0.16;
varying float glazing;

void vertex() {
	glazing = INSTANCE_CUSTOM.r;
}

void fragment() {
	float seen = night_glow * min(mix(lamp_radiance, room_radiance, glazing) * world_exposure / display_cap, 1.0);
	float edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float pane = smoothstep(0.0, 0.025, edge);
	float grazing = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 4.0);
	float reflected_height = (mat3(INV_VIEW_MATRIX) * reflect(-normalize(VIEW), normalize(NORMAL))).y;
	float sky = smoothstep(-0.16, 0.20, reflected_height);
	// The ground and sky tint the glass at different angles. Diffuse and specular use the field's lighting.
	vec3 glass = mix(vec3(0.052, 0.066, 0.052), vec3(0.115, 0.172, 0.200), sky);
	float flute = 0.5 + 0.5 * cos(UV.x * 6.2831853 * 8.0);
	flute = mix(flute, 0.5, smoothstep(0.2, 0.65, fwidth(UV.x) * 8.0));
	vec3 opal = vec3(0.50, 0.52, 0.48) * (0.82 + 0.18 * flute);
	ALBEDO = encode_lit_for_engine(mix(opal, glass, glazing) * (1.0 - seen));
	SPECULAR = mix(0.32, 0.5, glazing) * (1.0 - seen);
	ROUGHNESS = mix(0.38, pane_roughness, glazing);
	float night_detail = mix(0.70 + 0.30 * flute, 0.76 + 0.24 * (1.0 - UV.y), glazing);
	float brightest = max(max(warm_tint.r, warm_tint.g), warm_tint.b);
	vec3 capped = warm_tint * seen * display_cap / max(brightest * world_exposure, 0.0001);
	EMISSION = encode_lit_for_engine(capped * night_detail);
	ALPHA = pane * mix(mix(0.25, 0.70, grazing * glazing), mix(0.64, 0.48, glazing), seen);
}
