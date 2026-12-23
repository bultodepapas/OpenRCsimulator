shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
#include "res://render/world/steady_glow.gdshaderinc"
uniform float visibility_gain = 1.;
uniform float rim_phase = 0.;
uniform float rim_night = 0.;
uniform bool reduced = false;
void fragment() {
    ALBEDO = COLOR.rgb;
    ROUGHNESS = .73;
    METALLIC = .21;
    // UV.y marks the disc's recessed perimeter. Measure the unwrapped
    // footprint before repetition so a coarse ring has its correct mean.
    if (UV.y>0.0) {
        float sector = UV.x*16.;
        float footprint = max(fwidth(sector),.00001);
        float resolved = smoothstep(1.,3.,1./footprint);
        float aperture = mix(.48,1.-smoothstep(.22,.26,abs(fract(sector)-.5)),resolved);
        float gain = reduced ? .39 : .50+.35*cos(TAU*(floor(sector)+.5-rim_phase)/16.);
        vec3 tint = mix(vec3(.20,.64,.68),vec3(.88,.67,.35),step(.9,fract(floor(sector)*.28125)));
        EMISSION = encode_lit_for_engine(tint*gain*aperture*UV.y*mix(.025,.15,rim_night)*glow_gain());
    }
    ALPHA = visibility_gain;
}
