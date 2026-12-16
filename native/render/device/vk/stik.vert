#version 450
#extension GL_GOOGLE_include_directive : require
#include "frame.glsl"
#define H2 vec2
#define H3 vec3
#define H4 vec4
#include "../zoom.inc"

layout(location = 0) in vec4 vertex;
#ifdef LIGHT_PLANE
layout(location = 0) out vec3 point;
#elif !defined(LIGHT_PASS)
layout(location = 0) out vec3 world;
layout(location = 1) flat out uint role;
#endif

void main() {
    vec3 p = vertex.xyz;
    if (vertex.w < 7.0) {
        p.xz *= draw.vertices[0].x;
        p.y += draw.vertices[0].y;
        p.z += draw.vertices[0].z;
    }
#ifdef LIGHT_PASS
    vec3 uvz = lightPosition(p);
#ifdef LIGHT_PLANE
    point = vec3(uvz.xy * draw.vertices[1].w, uvz.z);
#endif
    gl_Position = vec4(2.0 * uvz.xy - 1.0, uvz.z, 1.0);
    if (draw.flags.w == 5u && vertex.w == 8.0) gl_Position = vec4(2, 2, 2, 1);
    if (draw.flags.w == 10u) {
        float h = p.y + draw.vertices[1].z;
        vec2 plane = vec2(p.x-h*draw.light.x/draw.light.y, 0.6*p.z);
        if (draw.vertices[1].z>0.0) {
            plane.x = plane.x*draw.vertices[2].x + draw.vertices[1].z*draw.vertices[2].y;
            plane.y = p.z;
        }
        gl_Position = vec4(2.0*(plane-draw.eye.xy)*draw.eye.zw, 1.0-h/128.0, 1.0);
    }
    // Fault at first contact removes only the strut from the shadow pass.
    if (draw.flags.w == 2u && vertex.w == 5.0) gl_Position = vec4(2, 2, 2, 1);
#else
    if (draw.flags.w == 6u && vertex.w == 9.0) p.y = 0.0;
    world = p;
    role = uint(vertex.w);
    vec2 plane = vec2(p.x, 0.6 * p.z - 0.8 * p.y);
    gl_Position = vec4(2.0 * (plane - draw.eye.xy) * draw.eye.zw,
                       0.5 - (0.6 * p.y + 0.8 * p.z) / 32.0, 1.0);
    float distanceM = apronDistance(draw.vertices[1]);
    if (distanceM>0.0) gl_Position = apronClip(p,draw.eye,distanceM,draw.vertices[2].xy,role==7u);
    if (draw.inset.w<0.0) {
        gl_Position = stationClip(p,draw.eye,draw.vertices[2],role==7u);
    } else if (draw.vertices[1].z > 0.0) {
        vec2 cs = draw.vertices[2].xy;
        vec2 screen = vec2(p.x * cs.x - p.y * cs.y, p.z);
        if (role==7u && cs.x<.5) screen.x=p.x; // Full diagnostic runway even at grazing view angles.
        gl_Position = vec4(2.0 * (screen - draw.eye.xy) * draw.eye.zw,
                           role == 7u ? 0.99 : 0.5 - dot(p.xy, cs.yx) / 4.0, 1.0);
    }
    // Negative control removes a main wheel only from the camera.
    if (draw.flags.w == 1u && role == 1u) gl_Position = vec4(2, 2, 2, 1);
#endif
}
