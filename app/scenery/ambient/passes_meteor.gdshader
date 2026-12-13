shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://render/world/engine_srgb.gdshaderinc"
uniform vec3 origin_dir;
uniform vec3 tangent_dir;
uniform float age_ticks;
uniform float sky_gain;
uniform float pixel_height;
varying float station;
varying float edge;
void vertex() {
    float first = max(0.0,age_ticks-30.0);
    float last = min(144.0,age_ticks);
    station = mix(first,last,UV.x);
    edge = UV.y*2.0-1.0;
    float theta = radians(12.0)*station/144.0;
    vec3 dir = origin_dir*cos(theta)+tangent_dir*sin(theta);
    vec3 cross_arc = normalize(cross(origin_dir,tangent_dir));
    vec3 center = CAMERA_POSITION_WORLD+dir*19000.0;
    float z = -(VIEW_MATRIX*vec4(center,1.0)).z;
    float metre_per_px = max(0.,2.*z/(abs(PROJECTION_MATRIX[1][1])*pixel_height));
    VERTEX = center+cross_arc*edge*1.25*metre_per_px;
}
void fragment() {
    float birth = smoothstep(0.,72.,station)*(1.-smoothstep(96.,144.,station));
    float remain = max(0.,1.-(age_ticks-station)/30.);
    float across = max(0.,1.-abs(edge));
    float core = smoothstep(.80,1.,remain);
    ALBEDO = encode_for_engine(mix(vec3(.42,.60,.88),vec3(1.0),core)*.000045);
    ALPHA = sky_gain*birth*remain*remain*across*mix(.24,1.,core);
}
