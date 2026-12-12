// UI-FS-07. Pure highp GLSL ES 3.0 functions, tested outside the game.
// All times below are small relative ages passed by the presentation owner.

float fx_cubic(float x, vec3 a, vec3 b) {
    float width = b.x - a.x;
    float u = clamp((x - a.x) / width, 0.0, 1.0);
    float v = 1.0 - u;
    return v*v*((1.0 + 2.0*u)*a.y + u*width*a.z)
         + u*u*((1.0 + 2.0*v)*b.y - v*width*b.z);
}

// E1. Radius is measured on the physical annulus. Core and sky use distinct passes.
float fx_radius(float r) {
    if (r < 1.15) return fx_cubic(r, vec3(1.0,-14.4,28.0), vec3(1.15,-10.4,7.0));
    if (r < 1.45) return fx_cubic(r, vec3(1.15,-10.4,7.0), vec3(1.45,-8.0,7.0));
    if (r < 2.0) return fx_cubic(r, vec3(1.45,-8.0,7.0), vec3(2.0,0.0,9.6));
    if (r >= 2.5) return r;
    float t = 2.0 * (r - 2.0);
    return t*(4.8 + t*(-2.6 + 0.3*t));
}

// h maps (lip x, lip y, 1) to (U*w,V*w,w). W is positive view depth in metres.
// Reject before any texture fetch. pad must include the planned filter support.
bool fx_source(mat3 h, vec2 q, vec2 pad, float near_m, out vec3 source) {
    source = vec3(0.0);
    float r = length(q);
    if (r < 1.0 || r >= 2.5) return false;
    vec3 p = h * vec3(q * (fx_radius(r) / r), 1.0);
    if (p.z <= near_m) return false;
    vec2 uv = p.xy / p.z;
    if (any(lessThan(uv, pad)) || any(greaterThan(uv, vec2(1.0) - pad))) return false;
    source = vec3(uv, p.z);
    return true;
}

// E2. Unit eye direction and unit cut normal in chamber space. span in metres.
// Each plane keeps dot(normal,x) <= offset. Parallel outside rays miss.
bool fx_clip(float distance_in, float slope, inout vec2 span) {
    if (abs(slope) < 1.0e-7) return distance_in >= 0.0;
    float t = distance_in / slope;
    if (slope > 0.0) span.y = min(span.y, t);
    else span.x = max(span.x, t);
    return span.y > span.x;
}

float fx_wet_length(vec3 eye, vec3 ray, vec3 half_size, vec4 cut, float far_m) {
    vec2 span = vec2(0.0, far_m);
    for (int k = 0; k < 3; k++) {
        if (!fx_clip(half_size[k] - eye[k], ray[k], span)) return 0.0;
        if (!fx_clip(half_size[k] + eye[k], -ray[k], span)) return 0.0;
    }
    if (!fx_clip(cut.w - dot(cut.xyz, eye), dot(cut.xyz, ray), span)) return 0.0;
    return max(0.0, span.y - span.x);
}

// E3. One scalar along a row's path. A negative turn age means still departing.
float fx_row(float age, float turn_age, float row) {
    float delay = 8.0 * row;
    if (turn_age < 0.0) return smoothstep(delay, delay + 40.0, age);
    if (turn_age <= delay) return 0.0;
    float u = clamp((turn_age - delay) / 40.0, 0.0, 1.0);
    vec3 start = vec3(0.0, u*u*(3.0 - 2.0*u), 6.0*u*(1.0-u)/40.0);
    float duration = min(turn_age, 96.0) - delay;
    return fx_cubic(age - turn_age, start, vec3(duration, 0.0, 0.0));
}

// E4. Camera ray in a fixed frame on one flank. Positive z points into the model.
// Input origin is the actual surface relative to the reference plane, in metres.
// Cards are centered on the frame. The caller tests cutouts near to far.
bool fx_card(vec3 origin, vec3 ray, float depth, vec2 half_size, out vec2 uv) {
    uv = vec2(0.0);
    if (ray.z <= 1.0e-5 || depth <= origin.z) return false;
    vec2 hit = origin.xy + (depth - origin.z) * ray.xy / ray.z;
    if (any(greaterThan(abs(hit), half_size))) return false;
    uv = 0.5 + 0.5 * hit / half_size;
    return true;
}

// E5. RGB holds accumulated linear radiance and A holds remaining transmission.
// Initialize with (0,0,0,1). Composite the backing as result.rgb + result.a * backing.
vec4 fx_step(vec4 previous, vec3 source, float optical_depth) {
    float d = max(0.0, optical_depth);
    float alpha = d < 0.001 ? d*(1.0 - 0.5*d) : 1.0 - exp(-d);
    return vec4(previous.rgb + previous.a * alpha * source, previous.a * (1.0-alpha));
}
