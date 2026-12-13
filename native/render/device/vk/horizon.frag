#version 450
#extension GL_GOOGLE_include_directive : require
#include "frame.glsl"
#define H2 vec2
#define H4 vec4
#include "../horizon.inc"

layout(location = 0) in vec3 world;
layout(location = 0) out vec4 display;
layout(location = 1) out vec4 lobes;
layout(location = 2) out vec2 angles;

void main() {
    vec3 e = draw.vertices[1].xyz-draw.vertices[0].xyz;
    vec3 f = draw.vertices[2].xyz-draw.vertices[0].xyz;
    vec3 n = cross(e,f)*draw.light.z;
    if (dot(n,n) <= 0.0 || (n.y <= 0.0 && draw.flags.z == 0u)) discard;
    n = normalize(n.y < 0.0 ? -n : n);
    vec2 basis = vec2(n.y+draw.light.z*n.x,n.y-draw.light.z*n.x)*0.7071067811865475;
    vec2 ns = basis*draw.cascade.x + vec2(basis.y,-basis.x)*draw.cascade.y;
    bool shade = draw.flags.w == 1u;
    vec2 hard = sampleBeam(0,1,0,basis.x,basis.y,ns,draw.inset,shade,false);
    vec2 disc = integrateDisc(basis.x,basis.y,ns,draw.inset,shade,draw.flags.w == 2u);
    bool planeOK = planeControl(draw.cascade.z,draw.cascade.w,draw.light.z,draw.flags.w==3u);
    angles = vec2(planeOK ? basis.x : -2.0,hard.y);
    lobes = vec4(hard.x,disc,float(16u*draw.flags.y+draw.flags.x));
    display = vec4(vec3(0.125+disc.x+disc.y),1);
}
