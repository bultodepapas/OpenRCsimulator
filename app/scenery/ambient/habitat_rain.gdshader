// Primary-view proxy, back faces only. The same eye ray and opaque depth bound
// the finite optical path when the observer is outside or inside the volume.
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
const bool spray = false;
#include "res://scenery/ambient/habitat_droplets.gdshaderinc"
