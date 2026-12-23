shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;

#include "res://landscapes/phoenix_faces.gdshaderinc"

uniform float panorama_yaw;
// LGT-17: the photograph was taken by day. Its light follows the horizon of the selected hour and sky, which
// World sends to every shader with `haze_lin` (atmosphere.gd), relative to the horizon of the fixed Day.
uniform vec3 haze_lin = vec3(0.584, 0.768, 0.846);
const vec3 DAY_HORIZON = vec3(0.584, 0.768, 0.846);
varying vec3 direction;

void vertex() {
	direction = VERTEX;
}

#include "res://render/world/engine_srgb.gdshaderinc"

void fragment() {
	vec3 ray = direction;
	ray.xz = vec2(cos(panorama_yaw) * ray.x - sin(panorama_yaw) * ray.z,
		sin(panorama_yaw) * ray.x + cos(panorama_yaw) * ray.z);
	vec3 photo = panel(ray).rgb;
	// Never brighter than imported: under a full day sky the photograph stays exactly as it was taken.
	vec3 daylight = min(haze_lin / DAY_HORIZON, vec3(1.0));
	if (min(daylight.r, min(daylight.g, daylight.b)) < 0.999) {
		photo = encode_lit_for_engine(decode_from_engine(photo) * daylight);
	}
	ALBEDO = photo / EXPOSURE; // render/world/stored_light.gd
}
