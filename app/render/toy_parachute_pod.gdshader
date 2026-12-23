// TPD-12b/d: the pod and its packed toys. The shutters slide round their rails here, so opening them moves no node.
// COLOR.a = 1 right shutter, 0.5 left shutter, 0 body (COLOR.r = distance along the rail). Rolls: COLOR.r = slot / 3.
shader_type spatial;
render_mode cull_disabled;

#include "res://render/world/engine_srgb.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool rolls = false;
uniform float door : hint_range(0.0, 1.0) = 0.0;
uniform vec2 filler = vec2(0.0); // how far the roof rises to meet a tapering belly, front and rear, in pod metres
uniform vec4 loaded = vec4(0.0);
uniform vec4 stations = vec4(0.0);
uniform vec4 primary[4] : source_color;
uniform vec4 secondary[4] : source_color;
uniform vec3 lamp = vec3(0.0); // linear light inside the bay at night

// tools/toy_parachute/toy_models.py: rail(), SHUTTER and TRAVEL.
const float FLOOR_Y = -0.0337;
const float RAIL_X = 0.0395;
const float RAIL_R = 0.0085;
const float SHUTTER = 0.0425;
const float TRAVEL = 0.0385;
const float HALF_LENGTH = 0.1075;
const float WINDOW_TOP = 0.0215; // the filler stretches the body from here up to its roof
const float ROOF_Y = 0.0345;

varying flat int slot;

void vertex() {
	slot = -1;
	if (rolls) {
		slot = int(COLOR.r * 3.0 + 0.5);
		VERTEX = loaded[slot] > 0.5 ? VERTEX + vec3(0.0, -0.002, stations[slot]) : vec3(0.0);
	} else if (COLOR.a > 0.25) {
		float side = COLOR.a > 0.75 ? 1.0 : -1.0;
		float s = COLOR.r * SHUTTER + door * TRAVEL;
		float bend = clamp((s - RAIL_X) / RAIL_R, 0.0, 1.5707963);
		VERTEX.x = side * (min(s, RAIL_X) + RAIL_R * sin(bend));
		VERTEX.y = FLOOR_Y + RAIL_R * (1.0 - cos(bend)) + max(0.0, s - RAIL_X - RAIL_R * 1.5707963);
		NORMAL = vec3(side * sin(bend), -cos(bend), 0.0);
	} else if (VERTEX.y > WINDOW_TOP) {
		float share = smoothstep(WINDOW_TOP, ROOF_Y, VERTEX.y);
		VERTEX.y += share * mix(filler.x, filler.y, clamp(0.5 + 0.5 * VERTEX.z / HALF_LENGTH, 0.0, 1.0));
		NORMAL = normalize(NORMAL - vec3(0.0, 0.0, share * NORMAL.y * (filler.y - filler.x) / (2.0 * HALF_LENGTH)));
	}
}

void fragment() {
	ROUGHNESS = 0.5;
	SPECULAR = 0.45;
	if (slot >= 0) {
		// Folded cloth held by two straps in the other colour, with its layers showing at the ends.
		float x = abs(UV.x - 0.5) * 2.0;
		float soft = max(fwidth(x), 0.004);
		float strap = smoothstep(0.42 - soft, 0.42, x) * (1.0 - smoothstep(0.60, 0.60 + soft, x));
		float fold = 0.5 + 0.5 * cos(UV.y * 6.2831853 * 11.0);
		vec3 cloth = mix(primary[slot].rgb, secondary[slot].rgb, strap);
		ALBEDO = cloth * mix(0.80, 1.0, max(fold, strap)) * mix(1.0, 0.72, smoothstep(0.90, 0.97, x));
		ROUGHNESS = 0.8;
		EMISSION = encode_lit_for_engine(lamp * ALBEDO);
	} else {
		vec3 paint = texture(atlas, UV).rgb;
		ALBEDO = paint * (FRONT_FACING ? 1.0 : 0.35);
		EMISSION = encode_lit_for_engine(FRONT_FACING ? vec3(0.0) : lamp * paint);
	}
}
