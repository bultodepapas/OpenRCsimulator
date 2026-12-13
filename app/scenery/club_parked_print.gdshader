// One packed print per airframe. UV remains the installed planform for Club stripes.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#define CLUB_PRINT
#include "res://scenery/club_parked_surface.gdshaderinc"
