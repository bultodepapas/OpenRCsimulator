#version 450
#extension GL_GOOGLE_include_directive : require
#include "frame.glsl"
#define H2 vec2
#define H3 vec3
#define H4 vec4
#include "../horizon.inc"
#ifndef STIK_OFF
#define PILOT_DEPTH sampler2D
#define PILOT_READ(map, at) texelFetch(map,ivec2(at),0).r
#endif
#ifdef STATION_AA
#define STATION_COLOR sampler2D
#define STATION_FETCH(map,at) texelFetch(map,ivec2(at),0)
layout(binding = 1) uniform sampler2D fineEye;
#endif
#ifdef STATION_RAYS
layout(location = 1) out uvec4 firstHits;
layout(location = 2) out uvec4 lastHits;
layout(location = 3) out uint fineSample;
#define STATION_MASK_HIT(bit) if ((bit)<128) firstHits[(bit)/32]|=1u<<((bit)%32); else lastHits[((bit)-128)/32]|=1u<<((bit)%32);
#else
#define STATION_MASK_HIT(bit)
#endif
#define STATION_MASK_ARGS
#include "../zoom.inc"
#include "../club.inc"

#ifndef STIK_OFF
layout(binding = 0) uniform sampler2D depthMap;
#if (defined(STIK_SPLIT) && !defined(CUE_OFF)) || defined(RUNWAY)
layout(binding = 1) uniform sampler2D aircraftMap;
#endif
#endif
layout(location = 0) in vec3 world;
layout(location = 1) flat in uint role;
layout(location = 0) out vec4 display;
#ifndef PRESENT_ONLY
layout(location = 1) out vec4 linearSample;
layout(location = 2) out vec2 diagnostics;
#endif

void main() {
    float distanceM = apronDistance(draw.vertices[1]);
    vec3 edges = cross(dFdx(world), dFdy(world));
#ifdef STATION_RAYS
    firstHits=uvec4(0);
    lastHits=uvec4(0);
#endif
    float v = 1.0;
    bool sky=false;
    vec3 color;
    if (role == 7u) {
        bool station=draw.inset.w<0.0;
        vec2 screen=(gl_FragCoord.xy-0.5*draw.vertices[1].xy)*draw.vertices[0].w;
        vec3 hit=station ? stationGround(screen/draw.vertices[1].x,draw.eye.xy,draw.vertices[2],draw.vertices[1].z) : vec3(0);
#ifndef STIK_OFF
        if (station) {
            v=stationVisibility(depthMap,float(textureSize(depthMap,0).x),screen/draw.vertices[1].x,
                    draw.vertices[0].w/draw.vertices[1].x,draw.eye.xy,draw.vertices[2],draw.vertices[1].z,draw.light);
        } else
        // Reconstruct the horizontal receiver at the pixel centre. Interpolating
        // across the two huge runway triangles can round an exact texel boundary
        // to opposite sides on adjacent pixels, especially at grazing incidence.
#ifdef RUNWAY
        if (draw.flags.w==9u) {
            v = texelFetch(aircraftMap,ivec2(gl_FragCoord.xy),0).r<1.0 ? 0.0 : 1.0;
        } else
#endif
        {
            vec2 extent = draw.vertices[1].xy;
            vec2 delta = (gl_FragCoord.xy - 0.5 * extent) * draw.vertices[0].w;
            float height = draw.vertices[1].z;
            vec2 ground = delta / vec2(extent.x, (height > 0.0 ? 1.0 : 0.6) * extent.x) + draw.eye.xy;
            if (distanceM>0.0) ground = apronGround(delta/extent.x,draw.eye.x,distanceM,draw.vertices[2].xy);
            vec3 p = lightPosition(vec3(ground.x, 0.0, ground.y));
            if (height > 0.0)
                p.x = 0.5 + (ground.x * draw.vertices[2].z + draw.vertices[2].w) / draw.light.z;
            vec2 size = vec2(textureSize(depthMap, 0));
            vec2 texel = p.xy * size;
            if (distanceM==0.0 || draw.vertices[2].x==0.0) texel.y = apronRow(texel.y,distanceM,delta.y,extent.x,draw.cascade.y,draw.light.z,size.y);
            if (all(greaterThanEqual(texel, vec2(0))) && all(lessThan(texel, size))) {
                ivec2 tap = ivec2(texel);
                // Compare at the texel centre on the runway. A tyre can cross the plane.
                float u = draw.cascade.x + ((float(tap.x) + 0.5) / size.x - 0.5) * draw.light.z;
                float receiver = 0.5 - (u * draw.light.x - height) / (draw.light.y * draw.light.w);
                float depth = texelFetch(depthMap, tap, 0).r;
                v = depth < 1.0 && depth < receiver ? 0.0 : 1.0;
            }
            // Field and aircraft footprints can end on different pixels.
#ifdef STIK_SPLIT
#ifdef CUE_OFF
            float a = 1.0;
#else
            vec2 actorSize=vec2(textureSize(aircraftMap,0));
            vec2 at = apronTexel(vec2(ground.x*draw.light.y,ground.y),draw.inset,actorSize.x);
            if (distanceM==0.0 || draw.vertices[2].x==0.0) at.y = apronRow(at.y,distanceM,delta.y,extent.x,draw.inset.y,draw.inset.z,actorSize.y);
            if (draw.flags.w==14u) at=texel;
            float a = 1.0;
            if (draw.flags.w!=16u && apronInside(at,actorSize.x)) {
                float stored = texelFetch(aircraftMap,ivec2(at),0).r;
                a = stored<1.0 && stored<apronRunway(at.x,draw.inset,draw.light,actorSize.x) ? 0.0 : 1.0;
            }
#endif
            float fade = draw.vertices[2].x>0.0 && distanceM>0.0 ?
                    apronWeight(draw.vertices[2].zw,distanceM-draw.vertices[2].y*ground.y) :
                    apronFade(gl_FragCoord.z,draw.vertices[2].zw,draw.inset.w,distanceM);
            v = fieldVisibility(v,a,fade,draw.flags.w==7u);
#ifndef CUE_OFF
            if (distanceM>0.0 && draw.cascade.w!=0.0)
                v = pilotVisibility(depthMap,aircraftMap,size.x,delta/extent.x,draw.vertices[0].w/extent.x,
                                    draw.eye.x,distanceM,draw.vertices[2],draw.cascade,draw.inset,draw.light);
#endif
#endif
        }
#endif
        if (station && hit.z==0.0) {
            sky=true;
            color=vec3(0.42,0.65,0.90);
            v=1.0;
        } else color = clubGround(gl_FragCoord.xy,draw.eye,draw.vertices[1],draw.vertices[2].xy,
                           draw.inset.xy,draw.cascade.zw,hit) * (0.22 + 0.78 * v);
        if (pilotSky(gl_FragCoord.y,draw.vertices[1].xy,draw.vertices[0].w,draw.vertices[2].xy,distanceM))
            color = vec3(0.42,0.65,0.90);
        if (draw.flags.z == 1u) color = vec3(0.42, 0.46, 0.49);
    } else {
        vec3 eye = draw.vertices[1].z > 0.0 ? vec3(draw.vertices[2].yx,0) : vec3(0,0.6,0.8);
        if (distanceM>0.0 && draw.vertices[2].x>0.0) eye = vec3(0,draw.vertices[2].xy);
        if (distanceM>0.0) eye = vec3(draw.eye.x,0,0)+distanceM*eye-world;
        if (draw.inset.w<0.0) eye=stationEye(draw.eye.xy,draw.vertices[2])-world;
        vec3 n = dot(edges,edges)>0.0 ? normalize(edges) : vec3(0);
        if (dot(n,eye)<0.0) n = -n;
        if (draw.vertices[1].z > 0.0 && world.y < -draw.vertices[1].z) discard;
        vec3 base = role > 7u ? vec3(0.25, 0.46, 0.54) :
                    role == 0u ? vec3(0.86, 0.15, 0.035) :
                    role <= 3u ? vec3(0.055) : vec3(0.85, 0.72, 0.34);
        float incident = dot(n.xy,draw.light.xy);
        if (draw.flags.z == 2u) incident = abs(incident);
#ifndef STIK_OFF
        if (draw.flags.z>=3u && incident>0.0) {
            vec3 q = lightPosition(world);
            vec2 size = vec2(textureSize(depthMap, 0));
            vec2 address = q.xy*size;
            if (draw.vertices[1].z>0.0 && draw.inset.w>=0.0)
                address.y=flightRow(gl_FragCoord.y,draw.vertices[1].xy,draw.vertices[0].w,draw.light.z,size.y);
            bool covered = all(greaterThanEqual(address,vec2(0))) && all(lessThan(address,size));
#ifndef STIK_SPLIT
            if (!covered) {
                display = vec4(1,0,1,0);
#ifndef PRESENT_ONLY
                linearSample = display;
                diagnostics = vec2(-1);
#endif
                return;
            }
#endif
            float nu = n.x*draw.light.y-n.y*draw.light.x;
            if (covered) {
                ivec2 tap = ivec2(floor(address));
                // The screen row selects the texel. Offset its centre from the
                // interpolated receiver used for q.z, even on an exact row tie.
                vec2 shift = (vec2(tap)+0.5-q.xy*size)*draw.light.z/size;
                float stored = texelFetch(depthMap,tap,0).r;
                v = actorDepth(q.z,stored,incident,shift.x,shift.y,nu,n.z);
            }
#ifdef STIK_SPLIT
#ifdef CUE_OFF
            float a = 1.0;
#else
            vec2 actorSize=vec2(textureSize(aircraftMap,0));
            vec2 at = apronTexel(planeCoordinates(world),draw.inset,actorSize.x);
            if (draw.flags.w==14u) at=address;
            float a = 1.0;
            bool eligible=apronInside(at,actorSize.x);
#ifdef STIK_D16
            // Basic Projected supplies only the runway and field cue.
            eligible=eligible && role>7u;
#endif
            if (eligible) {
                vec2 delta = (floor(at)+0.5-at)*draw.inset.z/actorSize;
                float slopeError=0.000004;
#ifdef STIK_D16
                slopeError=max(slopeError,draw.inset.z/(512.0*actorSize.x));
#endif
                a = biasedDepth(q.z,texelFetch(aircraftMap,ivec2(at),0).r,incident,delta.x,delta.y,nu,n.z,slopeError);
            }
#endif
            float fade = apronMeshFade(gl_FragCoord.z,draw.vertices[2].zw,draw.inset.w,distanceM,
                    gl_FragCoord.xy,draw.vertices[1].xy,draw.vertices[0].w,draw.eye.x,world,n,draw.vertices[2].xy);
            v = fieldVisibility(v,a,fade,draw.flags.w==7u);
#endif
            if (draw.flags.z==4u) v=1.0;
        }
#endif
        color = base * (0.25 + 0.75 * v * reflectedCosine(incident,incident));
    }
#ifndef PRESENT_ONLY
    linearSample = vec4(color, float(16u * draw.flags.y + role));
    diagnostics = vec2(role!=7u && v<1.0 ? -linearSample.a-v : linearSample.a, role == 7u ? v : gl_FragCoord.z);
#endif
#ifdef STATION_AA
    vec4 result=stationResolve(fineEye,gl_FragCoord.xy,draw.vertices[1].xy,draw.inset.w,
                               role!=7u,sky,vec4(color,role==7u ? 1.0-v : 0.0));
    color=result.xyz;
#ifndef PRESENT_ONLY
    if (draw.flags.w==17u) linearSample.a+=0.5*result.w;
#endif
#endif
#ifdef STATION_TILE
    display=vec4(color,role==7u ? 1.0-v : -1.0);
#ifdef STATION_RAYS
    fineSample=((role+1u)<<16)|uint(256.0*(1.0-v));
    if (role!=7u) firstHits=floatBitsToUint(vec4(world,gl_FragCoord.z));
#endif
#else
    display = vec4(color, 1.0);
#endif
}
