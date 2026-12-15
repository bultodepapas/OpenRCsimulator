#version 450
#extension GL_GOOGLE_include_directive : require
#include "frame.glsl"

layout(location = 0) in vec3 world;
layout(location = 0) out vec4 display;
#ifndef PRESENT_ONLY
layout(location = 1) out vec4 linearSample;
layout(location = 2) out vec2 depthVisibility;
#endif

#ifndef OFF
layout(binding = 0) uniform sampler2D depthMap;

#ifdef SPLIT
layout(binding = 1) uniform sampler2D actorMap;

// Both orthographic layers cover every diagnostic probe. Read each one
// independently, including through the overlap, before mixing visibility.
vec3 layers(vec3 p) {
    vec2 uv = actorUV(world);
    vec2 size = vec2(textureSize(actorMap, 0));
    vec2 texel = uv * size;
    ivec2 tap = ivec2(floor(texel));
    if (any(lessThan(tap, ivec2(0))) || any(greaterThanEqual(tap, ivec2(size))))
        return vec3(-1.0);
    float farZ = texelFetch(actorMap, tap, 0).r;
    if (draw.flags.w == 6u) farZ = depthVisibility.x;
    float dx = (float(tap.x) + 0.5 - texel.x) * draw.inset.z / size.x;
    float ref = p.z - dx * draw.light.x / (draw.light.y * draw.light.w);
    float weight = smoothstep(draw.cascade.z, draw.cascade.w, 16.0 - world.y);
    if (draw.flags.w == 7u) weight = step(0.5, weight);
    return vec3(farZ, weight,
                ref <= farZ + 0.000002 ? 1.0 : 0.0);
}

// Outside the padded bounds the actor cannot block this ray.
float actorVisibility(vec3 p) {
    if (draw.inset.z == 0.0) return 1.0;
    vec2 uv = actorUV(world);
    if (any(lessThan(uv, vec2(0))) || any(greaterThanEqual(uv, vec2(1)))) return 1.0;
    vec2 size = vec2(textureSize(actorMap, 0));
    vec2 texel = uv * size;
    ivec2 tap = ivec2(floor(texel));
    float dx = (float(tap.x) + 0.5 - texel.x) * draw.inset.z / size.x;
    float reference = p.z - dx * draw.light.x / (draw.light.y * draw.light.w);
    return reference <= texelFetch(actorMap, tap, 0).r + 0.000002 ? 1.0 : 0.0;
}
#endif

float visibility(vec3 p) {
    vec2 size = vec2(textureSize(depthMap, 0));
    vec2 texel = p.xy * size;
    ivec2 centre = ivec2(floor(texel));
#ifndef PRESENT_ONLY
    depthVisibility.x = texelFetch(depthMap, centre, 0).r;
#endif
    // All surfaces in this fixture are horizontal. Evaluate their depth
    // at each texel centre before comparing to avoid slope self-shadow.
    float gradient = -draw.light.x / draw.light.y * draw.light.z / draw.light.w;
    int width = draw.flags.z == 0u ? 1 : 2;
    ivec2 base = width == 1 ? centre : ivec2(floor(texel - 0.5));
    float sum = 0.0;
    for (int y = 0; y < width; ++y) {
        for (int x = 0; x < width; ++x) {
            ivec2 tap = base + ivec2(x, y);
            vec2 delta = (vec2(tap) + 0.5) - texel;
            float reference = p.z + gradient * delta.x / size.x;
            float stored = texelFetch(depthMap, tap, 0).r;
            vec2 weight = 1.0 - abs(delta);
            if (reference <= stored + 0.000002)
                sum += width == 1 ? 1.0 : weight.x * weight.y;
        }
    }
    return sum;
}
#endif

void main() {
    float v = 1.0;
#ifndef PRESENT_ONLY
    depthVisibility.x = 1.0;
#endif
#ifndef OFF
    vec3 receiver = world;
    if (draw.flags.w == 3u) receiver.y = 0.0;
    if (draw.flags.w == 4u) receiver.y = min(receiver.y, 4.0);
    vec3 p = lightPosition(receiver);
    if (draw.flags.w == 1u) p.y = 1.0 - p.y;
    v = visibility(p);
#ifdef SPLIT
    vec3 layer = vec3(0.0);
    if (draw.flags.w >= 5u) {
        layer = layers(p);
        v = mix(v, layer.z, layer.y);
    } else v *= actorVisibility(p);
#endif
#endif
    float direct = mix(1.0, v, draw.inset.w);
#ifdef NO_BEAM
    direct = 0.0;
#endif
    vec3 linear = draw.flags.x == 4u ? vec3(1, 0, 0) : vec3(0.125 + direct);
#ifndef PRESENT_ONLY
    depthVisibility.y = v;
    linearSample = vec4(linear, float(16u * draw.flags.y + draw.flags.x));
#ifndef OFF
    if (draw.flags.w >= 2u) linearSample.g = receiver.y;
#ifdef SPLIT
    if (draw.flags.w >= 5u) linearSample.gb = layer.xy;
#endif
#endif
#endif
    display = vec4(linear, 1.0);
}
