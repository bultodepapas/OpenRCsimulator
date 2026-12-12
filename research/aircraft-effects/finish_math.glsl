// F2-F6 comparison functions. Standalone GLES controls, pure linear outputs.
// Approximate Fresnel for an art card only. Never multiply a renderer's own Fresnel twice.
vec3 finish_gold(vec3 linear_f0, float ndotv) {
    float v = 1.0 - clamp(ndotv,0.0,1.0);
    return mix(linear_f0,vec3(1.0),v*v*v*v*v);
}

// F3. Ribbon of dispersed light inside a bright facet. Indices at 640,550,460 nm.
vec3 finish_indices() { return vec3(2.4114732,2.4229513,2.4423915); }

vec3 finish_backing(float sine_in, float depth_m) {
    vec3 n = finish_indices();
    float s = clamp(sine_in,-1.0,1.0);
    return depth_m*s / sqrt(n*n - vec3(s*s));
}

// Symmetric minimum-deviation prism approximation. Angles in radians.
// Restrict the apex to the validated range. Use only for tiny inner reflections.
vec3 finish_prism(float apex) {
    float a = clamp(apex,0.0,0.35);
    return 2.0*asin(finish_indices()*sin(0.5*a))-vec3(a);
}

// F4. Same sampler evaluated at the two displacements. X/Y are signed
// offsets and Z is the first weight. Advance one visible loop per period.
vec3 finish_flow(float visible_loops, float phase_bias) {
    float p = fract(0.5*visible_loops + phase_bias);
    float q = fract(p + 0.5);
    float weight = smoothstep(0.0, 1.0, 1.0 - abs(2.0*p - 1.0));
    return vec3(p-0.5, q-0.5, weight);
}

// F6. Signed bank distance in metres, negative inside. Keep rock fixed.
// Keep independent coverage and radiance for debug and bloom-off checks.
vec2 finish_lava(float bank_distance, float footprint, float heat) {
    float w = max(0.0001, footprint);
    float coverage = 1.0 - smoothstep(-w,w,bank_distance);
    return vec2(coverage,coverage*clamp(heat,0.0,1.0));
}
