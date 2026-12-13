// Authored film atlas, with the club's colours on the dyed covering only.
shader_type spatial;
#include "res://scenery/vertex_color_linear.gdshaderinc"
#include "res://scenery/club_film.gdshaderinc"

uniform sampler2D covering : source_color, filter_linear_mipmap_anisotropic;
uniform float roughness;
varying vec3 local_position;
varying flat float paint;

void vertex() {
	local_position = VERTEX;
	paint = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec3 color = texture(covering, UV).rgb;
	if (paint > 0.25) {
		float station = abs(local_position.x) + 0.17 * local_position.z;
		color = club_film(color, paint, station, false);
	}
	ALBEDO = color;
	ROUGHNESS = roughness;
}
