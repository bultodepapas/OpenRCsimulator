#version 450
#extension GL_GOOGLE_include_directive : require
#include "frame.glsl"
#define H2 vec2
#define H3 vec3
#define H4 vec4
#include "../zoom.inc"

#ifndef LIGHT_PASS
layout(location = 0) out vec3 world;
#endif

void main() {
    vec3 p = draw.vertices[gl_VertexIndex].xyz;
#ifdef LIGHT_PASS
    vec3 uvz = lightPosition(p);
#ifdef ACTOR
    uvz.xy = actorUV(p);
    if (draw.flags.w >= 8u) uvz = zoomCaster(uvz,draw.light,draw.inset.z,512.0);
#else
    if (draw.flags.w >= 8u) uvz = zoomCaster(uvz,draw.light,draw.light.z,1024.0);
#endif
    gl_Position = vec4(2.0 * uvz.xy - 1.0, uvz.z, 1.0);
#else
    world = p;
    if (draw.flags.w >= 8u) {
        gl_Position = zoomClip(p,draw.eye,draw.vertices[0].w,draw.vertices[1].w);
        return;
    }
    gl_Position = vec4(2.0 * (p.xz - draw.eye.xy) * draw.eye.zw,
                       (16.0 - p.y - 0.1) / 39.9, 1.0);
#endif
}
