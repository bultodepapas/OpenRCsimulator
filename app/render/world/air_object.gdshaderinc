// LGT-32: the haze of ground.gdshader for a surface without haze code of its own: trees, buildings, people, vehicles. The
// engine's fog has one grey amount and does not know the glow of dawn and dusk, so a tree stood out against the field
// behind it. cloud_shade_shaders.gd adds this to the compiled copy of the shader, cloud_shade.gd sends the values.
#include "res://render/world/air.gdshaderinc"

global uniform vec4 openrc_air_haze;     // colour of the horizon; extinction of green light (1/m)
global uniform vec4 openrc_air_sun;      // toward the light; narrowness of the glow
global uniform vec4 openrc_air_beam;     // light scattered around the sun; height of the glow (radians)
global uniform vec4 openrc_air_glow1;    // the glow of dawn and dusk, or of the moon
global uniform vec4 openrc_air_glow1_at; // toward it

#define OPENRC_AIR_OBJECT { vec3 oa_ray = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD; float oa_path = length(oa_ray); oa_ray /= max(oa_path, 1e-3); vec3 oa_light = openrc_air_toward(oa_ray, openrc_air_haze.rgb, openrc_air_sun.xyz, openrc_air_beam.rgb, openrc_air_glow1.rgb, openrc_air_glow1_at.xyz, openrc_air_sun.w, openrc_air_beam.w); vec3 oa_through = openrc_air_through(openrc_air_haze.w, CAMERA_POSITION_WORLD, oa_ray, oa_path); OPENRC_AIR(oa_light, oa_through) }
