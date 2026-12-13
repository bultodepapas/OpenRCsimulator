// Factory colours come from the posed aircraft. Two club liveries add wing and tail bands.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#define STIK_WING_PRINT
#include "res://scenery/club_parked_surface.gdshaderinc"
