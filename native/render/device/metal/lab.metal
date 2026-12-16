#include <metal_stdlib>
using namespace metal;
#define H2 float2
#define H3 float3
#define H4 float4
#include "../horizon.inc"
#include "../club.inc"
#define PILOT_DEPTH depth2d<float,access::read>
#define PILOT_READ(map, at) map.read(uint2(at))
#define STATION_COLOR texture2d<float,access::read>
#define STATION_FETCH(map,at) map.read(uint2(at))
struct RayMask { uint4 first, last; };
#define STATION_MASK_ARGS , thread RayMask* bits
#define STATION_MASK_HIT(bit) if (bits) { if ((bit)<128) bits->first[(bit)/32]|=1u<<((bit)%32); else bits->last[((bit)-128)/32]|=1u<<((bit)%32); }
#include "../zoom.inc"

// Same byte layout and metre convention as trial.hpp and the Vulkan push block.
struct Draw {
    float4 vertices[3], light, eye;
    uint4 flags;
    float4 inset, cascade;
};
struct Varying {
    float4 clip [[position]];
    float3 world;
    uint role [[flat]];
};
struct Pixel {
    float4 display [[color(0)]];
    float4 linear [[color(1)]];
    float2 diagnostic [[color(2)]];
};

float2 plane(float3 p, constant Draw& d) {
    return float2(dot(p.xy, float2(d.light.y, -d.light.x)), p.z);
}
float3 projection(float3 p, constant Draw& d) {
    return 0.5 + float3((plane(p,d)-d.cascade.xy)/d.light.z, -dot(p.xy,d.light.xy)/d.light.w);
}
// Metal viewport Y is inverted relative to the positive-height Vulkan viewport.
float4 clipSpace(float2 xy, float z) { return float4(xy.x,-xy.y,z,1); }

vertex float4 shelterDepth(uint i [[vertex_id]], constant Draw& d [[buffer(0)]],
                           constant uint& inset [[buffer(2)]]) {
    float3 p = d.vertices[i].xyz;
    float3 q = projection(p,d);
    if (inset) q.xy = 0.5 + (plane(p,d)-d.inset.xy)/d.inset.z;
    if (d.flags.w >= 8) q = zoomCaster(q,d.light,inset ? d.inset.z : d.light.z,inset ? 512.0f : 1024.0f);
    return clipSpace(2*q.xy-1,q.z);
}

vertex Varying shelterEye(uint i [[vertex_id]], constant Draw& d [[buffer(0)]]) {
    float3 p = d.vertices[i].xyz;
    if (d.flags.w >= 8) {
        float4 clip = zoomClip(p,d.eye,d.vertices[0].w,d.vertices[1].w);
        clip.y = -clip.y;
        return {clip,p,d.flags.x};
    }
    return {clipSpace(2*(p.xz-d.eye.xy)*d.eye.zw,(15.9-p.y)/39.9),p,d.flags.x};
}

Pixel lit(uint role, constant Draw& d, float depth, float visibility, float direct) {
    float3 rgb = role == 4 ? float3(1,0,0) : float3(0.125 + direct);
    return {float4(rgb,1),float4(rgb,float(16*d.flags.y+role)),float2(depth,visibility)};
}
fragment Pixel noShadow(Varying in [[stage_in]], constant Draw& d [[buffer(0)]]) {
    return lit(in.role,d,1,1,d.flags.z ? 0.0 : 1.0);
}
fragment float4 noShadowPresent(Varying in [[stage_in]], constant Draw& d [[buffer(0)]]) {
    return lit(in.role,d,1,1,d.flags.z ? 0.0 : 1.0).display;
}
fragment Pixel horizonLight(Varying in [[stage_in]], constant Draw& d [[buffer(0)]]) {
    float3 e = d.vertices[1].xyz-d.vertices[0].xyz;
    float3 f = d.vertices[2].xyz-d.vertices[0].xyz;
    float3 n = cross(e,f)*d.light.z;
    if (dot(n,n)<=0 || (n.y<=0 && d.flags.z==0)) discard_fragment();
    n = normalize(n.y < 0 ? -n : n);
    float2 basis = float2(n.y+d.light.z*n.x,n.y-d.light.z*n.x)*0.7071067811865475f;
    float2 ns = basis*d.cascade.x + float2(basis.y,-basis.x)*d.cascade.y;
    bool shade = d.flags.w == 1;
    float2 hard = sampleBeam(0,1,0,basis.x,basis.y,ns,d.inset,shade,false);
    float2 disc = integrateDisc(basis.x,basis.y,ns,d.inset,shade,d.flags.w==2);
    bool planeOK = planeControl(d.cascade.z,d.cascade.w,d.light.z,d.flags.w==3);
    return {float4(float3(0.125f+disc.x+disc.y),1),float4(hard.x,disc,float(16*d.flags.y+in.role)),
            float2(planeOK ? basis.x : -2.0f,hard.y)};
}
Pixel shelter(Varying in, constant Draw& d, depth2d<float,access::read> map,
              depth2d<float,access::read> actor) {
    float3 receiver = in.world;
    if (d.flags.w >= 8) receiver = zoomReceiver(in.clip.xy,d.eye,d.vertices[2].w,d.vertices[0].y);
    if (d.flags.w == 3) receiver.y = 0;
    if (d.flags.w == 4) receiver.y = min(receiver.y,4.0f);
    float3 p = projection(receiver,d);
    if (d.flags.w == 1) p.y = 1-p.y;
    float size = float(map.get_width());
    float2 texel = p.xy*size;
    if (d.flags.w >= 5 && (any(texel < 0) || any(texel >= size)))
        return lit(in.role,d,-1,-1,-1);
    int width = d.flags.z ? 2 : 1;
    int2 base = int2(floor(texel-(width == 2 ? 0.5 : 0.0)));
    float slope = -d.light.x/d.light.y/d.light.w;
    float v = 0;
    for (int y=0; y<width; ++y) for (int x=0; x<width; ++x) {
        int2 tap = base+int2(x,y);
        float2 delta = float2(tap)+0.5-texel;
        float ref = p.z+slope*d.light.z*delta.x/size;
        float2 w = 1-abs(delta);
        if (ref <= map.read(uint2(tap))+0.000002) v += width == 1 ? 1.0 : w.x*w.y;
    }
    float2 layers = float2(-1);
    if (d.inset.z > 0) {
        float2 uv = (plane(receiver,d)-d.inset.xy)/d.inset.z+0.5;
        if (all(uv >= 0) && all(uv < 1)) {
            float n = float(actor.get_width());
            float2 t = uv*n;
            float ref = p.z+slope*d.inset.z*(floor(t.x)+0.5-t.x)/n;
            float farZ = actor.read(uint2(t));
            if (d.flags.w == 6) farZ = map.read(uint2(texel));
            float other = ref <= farZ+0.000002 ? 1.0f : 0.0f;
            if (d.flags.w >= 5) {
                layers = float2(farZ,layerWeight(receiver,d.eye,d.cascade.zw,d.flags.w));
                if (d.flags.w != 11) v = mix(v,other,layers.y);
            } else v *= other;
        }
    }
    Pixel result = lit(in.role,d,map.read(uint2(texel)),v,mix(1.0f,v,d.inset.w));
    if (d.flags.w >= 2) result.linear.g = receiver.y;
    if (d.flags.w >= 5) result.linear.gb = layers;
    return result;
}

fragment Pixel shelterLight(Varying in [[stage_in]], constant Draw& d [[buffer(0)]],
                            depth2d<float,access::read> map [[texture(0)]],
                            depth2d<float,access::read> actor [[texture(1)]]) {
    return shelter(in,d,map,actor);
}
fragment float4 shelterPresent(Varying in [[stage_in]], constant Draw& d [[buffer(0)]],
                               depth2d<float,access::read> map [[texture(0)]]) {
    return shelter(in,d,map,map).display;
}

float3 positionOf(float4 vertexData, constant Draw& d) {
    float3 p = vertexData.xyz;
    if (vertexData.w < 7) {
        p.xz *= d.vertices[0].x;
        p.yz += d.vertices[0].yz;
    }
    return p;
}

vertex float4 stikDepth(uint i [[vertex_id]], constant Draw& d [[buffer(0)]],
                        const device float4* vertices [[buffer(1)]]) {
    if (d.flags.w == 5 && vertices[i].w == 8) return float4(2,2,2,1);
    if (d.flags.w == 2 && vertices[i].w == 5) return float4(2,2,2,1);
    float3 p = positionOf(vertices[i],d);
    if (d.flags.w==10) {
        float h=p.y+d.vertices[1].z;
        float2 xy=float2(p.x-h*d.light.x/d.light.y,.6*p.z);
        if (d.vertices[1].z>0) {
            xy.x=xy.x*d.vertices[2].x+d.vertices[1].z*d.vertices[2].y;
            xy.y=p.z;
        }
        return clipSpace(2*(xy-d.eye.xy)*d.eye.zw,1-h/128);
    }
    float3 q = projection(p,d);
    return clipSpace(2*q.xy-1,q.z);
}

// Even at high sun one snapped caster can affect many receiver pixels.
// Keep hardware coverage. Evaluate the original triangle plane at the sample.
struct LightPlane {
    float4 clip [[position]];
    float3 point;
};
struct PlaneDepth { float z [[depth(any)]]; };
vertex LightPlane lightPlane(uint i [[vertex_id]], constant Draw& d [[buffer(0)]],
                             const device float4* vertices [[buffer(1)]]) {
    float3 q=projection(positionOf(vertices[i],d),d);
    return {clipSpace(2*q.xy-1,q.z),float3(q.xy*d.vertices[1].w,q.z)};
}
fragment PlaneDepth planeDepth(LightPlane in [[stage_in]]) {
    float3 n=cross(dfdx(in.point),dfdy(in.point));
    float2 delta=in.clip.xy-in.point.xy;
    float adjustment=dot(delta,n.xy);
    // Preserve hardware depth for ill-conditioned planes or shifts over 1 mm.
    if (abs(n.z)<0.25f || abs(adjustment)>0.00025f*abs(n.z)) return {in.clip.z};
    return {in.point.z-adjustment/n.z};
}

vertex Varying stikEye(uint i [[vertex_id]], constant Draw& d [[buffer(0)]],
                       const device float4* vertices [[buffer(1)]]) {
    float3 p = positionOf(vertices[i],d);
    if (d.flags.w == 6 && vertices[i].w == 9) p.y = 0;
    float2 xy = float2(p.x,0.6*p.z-0.8*p.y);
    float4 clip = clipSpace(2*(xy-d.eye.xy)*d.eye.zw,0.5-(0.6*p.y+0.8*p.z)/32);
    float distanceM = apronDistance(d.vertices[1]);
    if (distanceM>0) {
        clip = apronClip(p,d.eye,distanceM,d.vertices[2].xy,vertices[i].w==7);
        clip.y = -clip.y;
    }
    if (d.inset.w<0) {
        clip=stationClip(p,d.eye,d.vertices[2],vertices[i].w==7);
        clip.y=-clip.y;
    } else if (d.vertices[1].z > 0) {
        float2 cs = d.vertices[2].xy;
        float2 screen = float2(p.x*cs.x-p.y*cs.y,p.z);
        if (vertices[i].w==7 && cs.x<.5) screen.x=p.x;
        clip = clipSpace(2*(screen-d.eye.xy)*d.eye.zw,vertices[i].w == 7 ? 0.99 : 0.5-dot(p.xy,cs.yx)/4);
    }
    if (d.flags.w == 1 && vertices[i].w == 1) clip = float4(2,2,2,1);
    return {clip,p,uint(vertices[i].w)};
}

float3 stikNormal(Varying in, constant Draw& d) {
    float3 edges = cross(dfdx(in.world),dfdy(in.world));
    float3 eye = d.vertices[1].z > 0 ? float3(d.vertices[2].yx,0) : float3(0,0.6,0.8);
    float distanceM = apronDistance(d.vertices[1]);
    if (distanceM>0 && d.vertices[2].x>0) eye = float3(0,d.vertices[2].xy);
    if (distanceM>0) eye = float3(d.eye.x,0,0)+distanceM*eye-in.world;
    if (d.inset.w<0) eye=stationEye(d.eye.xy,d.vertices[2])-in.world;
    float3 n = dot(edges,edges)>0 ? normalize(edges) : float3(0);
    return dot(n,eye)<0 ? -n : n;
}

Pixel stikColor(Varying in, constant Draw& d, float incident, float v) {
    float3 color;
    if (in.role == 7) {
        float2 delta=(in.clip.xy-0.5f*d.vertices[1].xy)*(d.vertices[0].w/d.vertices[1].x);
        float3 hit=d.inset.w<0 ? stationGround(delta,d.eye.xy,d.vertices[2],d.vertices[1].z) : float3(0);
        if (d.inset.w<0 && hit.z==0) {
            color=float3(0.42,0.65,0.90);
            v=1;
        } else color = clubGround(in.clip.xy,d.eye,d.vertices[1],d.vertices[2].xy,
                           d.inset.xy,d.cascade.zw,hit)*(d.flags.z == 1 ? 1.0 : 0.22+0.78*v);
        if (pilotSky(in.clip.y,d.vertices[1].xy,d.vertices[0].w,d.vertices[2].xy,apronDistance(d.vertices[1])))
            color = float3(0.42,0.65,0.90);
    } else {
        if (d.vertices[1].z > 0 && in.world.y < -d.vertices[1].z) discard_fragment();
        float3 base = in.role > 7 ? float3(0.25,0.46,0.54) :
                      in.role == 0 ? float3(0.86,0.15,0.035) :
                      in.role <= 3 ? float3(0.055) : float3(0.85,0.72,0.34);
        color = base*(0.25+0.75*v*reflectedCosine(incident,incident));
    }
    float code = float(16*d.flags.y+in.role);
    return {float4(color,1),float4(color,code),float2(in.role!=7 && v<1 ? -code-v : code,in.role == 7 ? v : in.clip.z)};
}

Pixel shadeStik(Varying in, constant Draw& d, depth2d<float,access::read> map,
                depth2d<float,access::read> aircraft, thread RayMask* bits=nullptr) {
    float v = 1;
    float distanceM = apronDistance(d.vertices[1]);
    float3 n = stikNormal(in,d);
    float incident = dot(n.xy,d.light.xy);
    if (d.flags.z == 2) incident = abs(incident);
    if (in.role == 7) {
        if (d.inset.w<0) {
            float pitch=d.vertices[0].w/d.vertices[1].x;
            v=stationVisibility(map,float(map.get_width()),(in.clip.xy-0.5f*d.vertices[1].xy)*pitch,
                                pitch,d.eye.xy,d.vertices[2],d.vertices[1].z,d.light,bits);
        } else if (d.flags.w==9) {
            v=aircraft.read(uint2(in.clip.xy))<1 ? 0 : 1;
        } else {
            float2 extent = d.vertices[1].xy;
            float2 delta = (in.clip.xy-0.5*extent)*d.vertices[0].w;
            float altitude = d.vertices[1].z;
            float2 ground = delta/float2(extent.x,(altitude > 0 ? 1.0 : 0.6)*extent.x)+d.eye.xy;
            if (distanceM>0.0) ground = apronGround(delta/extent.x,d.eye.x,distanceM,d.vertices[2].xy);
            float size = float(map.get_width());
            float2 texel = projection(float3(ground.x,0,ground.y),d).xy*size;
            if (altitude > 0) texel.x = (0.5+(ground.x*d.vertices[2].z+d.vertices[2].w)/d.light.z)*size;
            if (distanceM==0.0 || d.vertices[2].x==0.0) texel.y = apronRow(texel.y,distanceM,delta.y,extent.x,d.cascade.y,d.light.z,size);
            if (all(texel >= 0) && all(texel < size)) {
                float u = d.cascade.x + ((floor(texel.x)+0.5)/size-0.5)*d.light.z;
                float receiver = 0.5-(u*d.light.x-altitude)/(d.light.y*d.light.w);
                float z = map.read(uint2(texel));
                v = z < 1 && z < receiver ? 0 : 1;
            }
            // Field and aircraft footprints can end on different pixels.
            if (d.flags.x) {
                float2 at = apronTexel(float2(ground.x*d.light.y,ground.y),d.inset,size);
                if (distanceM==0.0 || d.vertices[2].x==0.0) at.y = apronRow(at.y,distanceM,delta.y,extent.x,d.inset.y,d.inset.z,size);
                if (d.flags.w==14) at=texel;
                float a = 1;
                if (d.flags.w!=16 && apronInside(at,size)) {
                    float stored = aircraft.read(uint2(at));
                    a = stored<1 && stored<apronRunway(at.x,d.inset,d.light,size) ? 0 : 1;
                }
                float fade = d.vertices[2].x>0.0 && distanceM>0.0 ?
                    apronWeight(d.vertices[2].zw,distanceM-d.vertices[2].y*ground.y) :
                    apronFade(in.clip.z,d.vertices[2].zw,d.inset.w,distanceM);
                v = fieldVisibility(v,a,fade,d.flags.w==7);
                if (distanceM>0 && d.cascade.w!=0)
                    v = pilotVisibility(map,aircraft,size,delta/extent.x,d.vertices[0].w/extent.x,
                                        d.eye.x,distanceM,d.vertices[2],d.cascade,d.inset,d.light);
            }
        }
    } else {
        if (d.flags.z>=3 && incident>0) {
            float3 q = projection(in.world,d);
            float size = float(map.get_width());
            float2 address = q.xy*size;
            if (d.vertices[1].z>0 && d.inset.w>=0)
                address.y=flightRow(in.clip.y,d.vertices[1].xy,d.vertices[0].w,d.light.z,size);
            bool covered = all(address>=0) && all(address<size);
            if (!covered && !d.flags.x)
                return {float4(1,0,1,0),float4(1,0,1,0),float2(-1)};
            float nu = n.x*d.light.y-n.y*d.light.x;
            if (covered) {
                // The screen row selects the texel. Offset its centre from the
                // interpolated receiver used for q.z, even on an exact row tie.
                float2 shift = (floor(address)+0.5f-q.xy*size)*d.light.z/size;
                float stored = map.read(uint2(address));
                v = actorDepth(q.z,stored,incident,shift.x,shift.y,nu,n.z);
            }
            if (d.flags.x) {
                float2 at = apronTexel(plane(in.world,d),d.inset,size);
                if (d.flags.w==14) at=address;
                float a = 1;
                if (apronInside(at,size)) {
                    float2 delta = (floor(at)+0.5f-at)*d.inset.z/size;
                    a = actorDepth(q.z,aircraft.read(uint2(at)),incident,delta.x,delta.y,nu,n.z);
                }
                float fade = apronMeshFade(in.clip.z,d.vertices[2].zw,d.inset.w,distanceM,
                    in.clip.xy,d.vertices[1].xy,d.vertices[0].w,d.eye.x,in.world,n,d.vertices[2].xy);
                v = fieldVisibility(v,a,fade,d.flags.w==7);
            }
            if (d.flags.z==4) v=1.0f;
        }
    }
    return stikColor(in,d,incident,v);
}

fragment Pixel stikOff(Varying in [[stage_in]], constant Draw& d [[buffer(0)]]) {
    return stikColor(in,d,dot(stikNormal(in,d).xy,d.light.xy),1);
}

fragment float4 stikOffPresent(Varying in [[stage_in]], constant Draw& d [[buffer(0)]]) {
    return stikColor(in,d,dot(stikNormal(in,d).xy,d.light.xy),1).display;
}

fragment Pixel stikLight(Varying in [[stage_in]], constant Draw& d [[buffer(0)]],
                         depth2d<float,access::read> map [[texture(0)]],
                         depth2d<float,access::read> aircraft [[texture(1)]]) {
    return shadeStik(in,d,map,aircraft);
}

fragment float4 stikPresent(Varying in [[stage_in]], constant Draw& d [[buffer(0)]],
                            depth2d<float,access::read> map [[texture(0)]],
                         depth2d<float,access::read> aircraft [[texture(1)]]) {
    return shadeStik(in,d,map,aircraft).display;
}

// A fine pass stores linear radiance and a separate aircraft mask.
// Diagnostic attachments keep the original, single-sample receiver.
fragment float4 stationFine(Varying in [[stage_in]], constant Draw& d [[buffer(0)]],
                            depth2d<float,access::read> map [[texture(0)]]) {
    Pixel p=shadeStik(in,d,map,map);
    return float4(p.display.xyz,in.role==7 ? 1.0f-p.diagnostic.y : -1.0f);
}
struct FineRays {
    float4 color [[color(0)]];
    uint4 first [[color(1)]];
    uint4 last [[color(2)]];
    uint sampleCode [[color(3)]];
};
fragment FineRays stationFineRays(Varying in [[stage_in]], constant Draw& d [[buffer(0)]],
                                  depth2d<float,access::read> map [[texture(0)]]) {
    RayMask bits={uint4(0),uint4(0)};
    Pixel p=shadeStik(in,d,map,map,&bits);
    float loss=in.role==7 ? 1.0f-p.diagnostic.y : float(p.diagnostic.x<0);
    if (in.role!=7) bits.first=as_type<uint4>(float4(in.world,in.clip.z));
    return {float4(p.display.xyz,in.role==7 ? loss : -1.0f),bits.first,bits.last,
            ((in.role+1u)<<16)|uint(256.0f*loss)};
}
fragment float4 stationFineOff(Varying in [[stage_in]], constant Draw& d [[buffer(0)]]) {
    return float4(stikColor(in,d,dot(stikNormal(in,d).xy,d.light.xy),1).display.xyz, in.role==7 ? 0.0f : -1.0f);
}
Pixel stationPixel(Varying in,constant Draw& d,STATION_COLOR fine,Pixel pixel) {
    float2 delta=(in.clip.xy-0.5f*d.vertices[1].xy)*(d.vertices[0].w/d.vertices[1].x);
    bool sky=in.role==7 && stationGround(delta,d.eye.xy,d.vertices[2],d.vertices[1].z).z==0;
    float4 result=stationResolve(fine,in.clip.xy,d.vertices[1].xy,d.inset.w,in.role!=7,sky,
                                 float4(pixel.display.xyz,in.role==7 ? 1.0f-pixel.diagnostic.y : 0.0f));
    pixel.display.xyz=result.xyz;
    if (d.flags.w==17) pixel.linear.w+=0.5f*result.w;
    return pixel;
}
fragment Pixel stationAA(Varying in [[stage_in]], constant Draw& d [[buffer(0)]],
                         depth2d<float,access::read> map [[texture(0)]],STATION_COLOR fine [[texture(2)]]) {
    return stationPixel(in,d,fine,shadeStik(in,d,map,map));
}
fragment float4 stationAAPresent(Varying in [[stage_in]], constant Draw& d [[buffer(0)]],
                                 depth2d<float,access::read> map [[texture(0)]],STATION_COLOR fine [[texture(2)]]) {
    return stationPixel(in,d,fine,shadeStik(in,d,map,map)).display;
}
fragment Pixel stationAAOff(Varying in [[stage_in]], constant Draw& d [[buffer(0)]],
                            STATION_COLOR fine [[texture(2)]]) {
    return stationPixel(in,d,fine,stikColor(in,d,dot(stikNormal(in,d).xy,d.light.xy),1));
}
fragment float4 stationAAOffPresent(Varying in [[stage_in]], constant Draw& d [[buffer(0)]],
                                    STATION_COLOR fine [[texture(2)]]) {
    return stationPixel(in,d,fine,stikColor(in,d,dot(stikNormal(in,d).xy,d.light.xy),1)).display;
}
