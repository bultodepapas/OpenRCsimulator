// SC-JET. A camera-plane silhouette projected in internal pixels. The wing,
// fuselage, engines and lights share one filtered draw at physical scale.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://render/world/engine_srgb.gdshaderinc"

uniform vec2 quad_px = vec2(64.0);
uniform vec2 along = vec2(1.0, 0.0);
uniform vec2 starboard = vec2(0.0, 0.4);
uniform vec2 vertical = vec2(0.0, 1.0);
uniform float px_per_m = 0.1;
uniform float opacity = 1.0;
uniform float night = 0.0;
uniform vec3 sectors = vec3(0.0); // port, starboard, aft
uniform vec2 duty = vec2(0.0); // white double, red beacon
uniform float exposure_gain = 1.0;

// A box-filtered stroke. Preserve integrated transverse energy below a pixel.
float stroke(vec2 p, vec2 a, vec2 b, float width) {
    vec2 ab = b-a;
    float u = clamp(dot(p-a,ab)/max(dot(ab,ab),0.00001),0.0,1.0);
    float d = length(p-a-u*ab);
    return clamp(0.5*(width+1.0)-d,0.0,min(width,1.0));
}
float light_point(vec2 p, vec2 anchor) {
    vec2 weight = max(vec2(0.0),vec2(1.0)-abs(p-anchor));
    return weight.x*weight.y;
}
void fragment() {
    vec2 p = (UV-vec2(0.5))*vec2(1.0,-1.0)*quad_px;
    vec2 a = along*px_per_m, b = starboard*px_per_m, v = vertical*px_per_m;
    float hull = stroke(p,-17.0*a,17.0*a,3.5*px_per_m);
    float wings = 0.0;
    for (int i=0;i<2;i++) {
        float side = i==0 ? -1.0 : 1.0;
        vec2 halfspan = side*b;
        wings = max(wings,stroke(p,2.0*a,halfspan*9.0-a,3.8*px_per_m));
        wings = max(wings,stroke(p,halfspan*9.0-a,halfspan*16.7-5.5*a,1.7*px_per_m));
        wings = max(wings,stroke(p,-13.4*a,halfspan*6.0-16.5*a,1.7*px_per_m));
        wings = max(wings,stroke(p,halfspan*6.7+3.0*a-v,halfspan*6.7-v,2.2*px_per_m));
    }
    float fin = stroke(p,-13.0*a,-17.0*a+5.8*v,1.8*px_per_m);
    float coverage = max(fin,max(hull,wings));
    vec3 paint = mix(vec3(0.53,0.57,0.60),vec3(0.09,0.20,0.28),fin);
    paint *= mix(1.0,0.012,night);
    float near_port = light_point(p,-17.05*b-5.0*a);
    float near_starboard = light_point(p,17.05*b-5.0*a);
    float lamp_area = min(0.55,px_per_m*px_per_m*4.);
    vec3 light = near_port*sectors.x*vec3(0.98,0.035,0.008);
    light += near_starboard*sectors.y*vec3(0.012,0.85,0.07);
    light += vec3(light_point(p,-18.0*a)*sectors.z);
    light += vec3((near_port+near_starboard)*duty.x);
    light += light_point(p,-v)*duty.y*vec3(0.45,0.015,0.002);
    light *= lamp_area*night;
    float alpha = max(coverage,max(light.r,max(light.g,light.b)));
    ALBEDO = encode_for_engine((paint*coverage+light/exposure_gain)/max(0.0001,alpha));
    ALPHA = opacity*alpha;
}
