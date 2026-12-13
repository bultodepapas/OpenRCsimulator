#version 450
#extension GL_GOOGLE_include_directive : require
#include "frame.glsl"

#ifndef LIGHT_PASS
layout(location = 0) out vec3 world;
#endif

void main() {
    vec3 p = draw.vertices[gl_VertexIndex].xyz;
#ifdef LIGHT_PASS
    vec3 uvz = lightPosition(p);
#ifdef ACTOR
    uvz.xy = actorUV(p);
#endif
    gl_Position = vec4(2.0 * uvz.xy - 1.0, uvz.z, 1.0);
#else
    world = p;
    gl_Position = vec4(2.0 * (p.xz - draw.eye.xy) * draw.eye.zw,
                       (16.0 - p.y - 0.1) / 39.9, 1.0);
#endif
}
