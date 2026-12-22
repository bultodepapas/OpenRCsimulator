// LGT-03: flame, sparks and fireball of a crash. Burning gas is brighter than any screen can show, so it keeps its
// daylight level on screen at every exposure. The billboard follows StandardMaterial3D's particle mode.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled;

#include "res://render/world/engine_srgb.gdshaderinc"

const float DAY_EXPOSURE = 0.6; // render/world/exposure.gd

global uniform float world_exposure;
uniform sampler2D flame : source_color, hint_default_white, filter_linear_mipmap, repeat_disable;

void vertex() {
	mat4 billboard = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]),
		MODEL_MATRIX[3]);
	float turn = INSTANCE_CUSTOM.x;
	billboard = billboard * mat4(vec4(cos(turn), -sin(turn), 0.0, 0.0), vec4(sin(turn), cos(turn), 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * billboard * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
		vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec4 gas = texture(flame, UV);
	vec3 daylight = decode_from_engine(gas.rgb * COLOR.rgb);
	ALBEDO = encode_for_engine(daylight * DAY_EXPOSURE / max(world_exposure, DAY_EXPOSURE));
	ALPHA = gas.a * COLOR.a;
}
