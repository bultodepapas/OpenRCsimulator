// SC-JET. Each cap intersection is evaluated in physical space by the native
// sampler. Divide the homogeneous age pair after perspective interpolation.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://render/world/steady_glow.gdshaderinc"
uniform vec4 corners[18];
uniform vec2 parcels[18];
uniform float local_time;
uniform float life;
uniform float gap;
uniform float sunlight;
uniform float moonlight;
uniform float night;
varying vec3 parcel;

void vertex() {
    int i = int(UV.x);
    VERTEX = corners[i].xyz;
    parcel = vec3(parcels[i],corners[i].w);
}
void fragment() {
    vec2 physical = parcel.xy/max(parcel.z,0.000001);
    float a = physical.x;
    float width = 7.+.58*a;
    float footprint = max(fwidth(physical.y),.00001);
    float coverage = clamp((.5*(width+footprint)-abs(physical.y))/footprint,0.,min(1.,width/footprint));
    float s = local_time-a;
    float onset = smoothstep(34.1/231.5,0.85,a);
    float source = (1.0-smoothstep(150.,180.,abs(s)))*smoothstep(6.,10.,abs(s-gap));
    float density = sqrt(7./(7.+0.58*a))*(1.0-smoothstep(.55*life,life,a))*source*onset;
    vec3 sun_tint = mix(vec3(.88,.91,.96),vec3(.85,.48,.28),night);
    // LGT-17: the moonlit and the sunlit trail are levels on the screen, authored at Day.
    ALBEDO = encode_for_engine(mix(vec3(.09,.11,.15),sun_tint,sunlight)*glow_gain());
    ALPHA = .50*coverage*density*mix(.09*moonlight,1.0,sunlight);
}
