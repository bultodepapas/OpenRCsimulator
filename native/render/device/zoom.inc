// Perspective section fixture. The two hosts share a positive-height pixel
// raster here. Metal flips clip Y at the vertex output only.
H4 zoomClip(H3 p, H4 eye, float n, float f) {
    float depth = 16.0f + dot(p.yz,H2(-0.96f,0.28f));
    H2 plane = H2(p.x-eye.x,dot(p.yz,H2(0.28f,0.96f)));
    return H4(plane*eye.zw,(depth-n)*f/(f-n),depth);
}

// The section tape has constant-height triangles. Intersect the pixel ray
// with the visible plane to avoid subpixel vertex rounding moving a hard tap.
H3 zoomReceiver(H2 pixel, H4 eye, float rows, float height) {
    H2 slope = (2.0f*pixel/H2(eye.y,rows)-1.0f)/eye.zw;
    float depth = (15.36f-height)/(0.96f-0.28f*slope.y);
    return H3(eye.x+depth*slope.x,height,depth*(0.28f+0.96f*slope.y)-4.48f);
}

float layerWeight(H3 p, H4 eye, H2 band, uint mode) {
    float depth = 16.0f-p.y;
    if (mode>=8u) depth = 16.0f+dot(p.yz,H2(-0.96f,0.28f));
    if (mode==9u) depth = length(p-H3(eye.x,15.36f,-4.48f));
    float weight = smoothstep(band.x,band.y,depth);
    return mode==7u || mode==10u ? step(0.5f,weight) : weight;
}

// The horizontal caster still owns its plane after raster subpixel snapping.
// Move depth along that plane to the quantized U, before interpolation.
// The diagnostic maps have 1024 (near) and 512 (far) columns.
H3 zoomCaster(H3 uvz, H4 light, float span, float columns) {
    float grid = columns*256.0f;
    float u = floor(uvz.x*grid+0.5f)/grid;
    float dx = (u-uvz.x)*span;
    uvz.z -= dx*light.x/(light.y*light.w);
    uvz.x = u;
    return uvz;
}

// The camera distance occupies the fourth extent component only in
// apron perspective. Flight uses it for the Club origin at positive altitude.
float apronDistance(H4 extent) {
    return extent.z==0.0f ? extent.w : 0.0f;
}

// Positive-height raster before the Metal Y flip. Near and far are
// 2/3 and 2 times the eye distance, respectively.
// A nonzero pitch pair selects the near-horizontal pilot lens. The
// runway uses a full-screen quad. Its ray only meets y=0 below the horizon.
H4 apronClip(H3 p, H4 eye, float distanceM, H2 pitch, bool runway) {
    if (pitch.x>0.0f) {
        if (runway) return H4(sign(p.x),sign(p.z),0.99f,1.0f);
        float z = distanceM-dot(pitch,p.yz);
        H2 plane = H2(p.x-eye.x,pitch.x*p.z-pitch.y*p.y);
        return H4(2.0f*distanceM*plane*eye.zw,1.5f*z-distanceM,z);
    }
    H2 plane = H2(p.x-eye.x,0.6f*p.z-0.8f*p.y);
    float w = distanceM-0.6f*p.y-0.8f*p.z;
    return H4(2.0f*distanceM*plane*eye.zw,1.5f*w-distanceM,w);
}

bool pilotSky(float row, H2 extent, float widthM, H2 pitch, float distanceM) {
    return distanceM>0.0f && pitch.x>0.0f &&
        (row-extent.y*0.5f)*widthM*pitch.y <= -extent.x*distanceM*pitch.x;
}

// Intersect the pixel ray with y=0, independently of the runway triangulation.
H2 apronGround(H2 delta, float centre, float distanceM, H2 pitch) {
    if (pitch.x>0.0f) {
        float den = pitch.x*distanceM+pitch.y*delta.y;
        // All casters are inside two metres. Avoid huge coordinates at the horizon.
        if (den<=0.0f || abs(distanceM*delta.y)>2.0f*den) return H2(3.0f,3.0f);
        return H2(centre+delta.x*pitch.x*distanceM/den,delta.y*distanceM/den);
    }
    float ratio = distanceM/(distanceM+(4.0f/3.0f)*delta.y);
    return H2(centre+delta.x*ratio,delta.y*ratio/0.6f);
}

// Orthographic ties are intentional. With a perspective lens the same
// tolerance can round a whole row onto the wrong side of a map boundary.
// Compare the unprojected ray against that boundary before the division.
// For this 16 m camera, Z = 20*deltaY / (12*columns + deltaY). The lens
// steps, pixel centres and snapped tile boundaries are exactly binary.
float apronRow(float row, float distanceM, float deltaY, float columns,
               float origin, float span, float size) {
    float edge = round(row);
    if (abs(row-edge)>=1.0f/4096.0f) return row;
    if (distanceM==0.0f) return edge;
    float boundary = origin+(edge/size-0.5f)*span;
    float side = fma(-boundary,3.0f*distanceM*columns+4.0f*deltaY,5.0f*distanceM*deltaY);
    return side<0.0f ? edge-1.0f : edge;
}

// Evaluate the smaller tail of the cubic. Close to full visibility the
// direct polynomial can lose an ulp across an entire runway scanline.
float apronWeight(H2 band, float axial) {
    float widthM = band.y-band.x;
    float left = axial-band.x;
    float right = band.y-axial;
    float t = clamp(min(left,right)/widthM,0.0f,0.5f);
    float tail = t*t*(3.0f-2.0f*t);
    return left<right ? tail : 1.0f-tail;
}

// Fade in axial metres. A zero interval selects the fixed-fraction control.
float apronFade(float depth, H2 band, float fixedFade, float distanceM) {
    float axial = distanceM>0.0f ? distanceM/(1.5f-depth) : 32.0f*depth;
    return band.y>band.x ? apronWeight(band,axial) : fixedFade;
}

// Use the receiving triangle plane at the pixel centre. Raster depth may
// instead follow snapped vertices, especially on a sloped wing in close-up.
float apronMeshFade(float depth, H2 band, float fixedFade, float distanceM, H2 pixel,
                    H2 extent, float widthM, float centre, H3 world, H3 normal, H2 pitch) {
    if (distanceM<=0.0f || band.y<=band.x) return apronFade(depth,band,fixedFade,distanceM);
    H2 delta = (pixel-0.5f*extent)*(widthM/extent.x);
    H2 axes = pitch.x>0.0f ? pitch : H2(0.6f,0.8f);
    H3 offset = H3(delta.x,-axes.y*delta.y,axes.x*delta.y);
    H3 target = H3(centre,0,0)+offset;
    H3 ray = offset/distanceM-H3(0,axes);
    float cosine = dot(normal,ray);
    if (abs(cosine)<0.01f) return apronFade(depth,band,fixedFade,distanceM);
    float axial = distanceM+dot(normal,world-target)/cosine;
    return apronWeight(band,axial);
}

#ifdef PILOT_DEPTH
H2 pilotOffset(int i,int j,float pitch) {
    // Stratify both axes to keep the whole row from sharing the
    // same grazing ray. Every 1/256 strip gets one sample.
    H2 phase = H2(float((j*7+i*3)%16),float((i*7+j*5)%16));
    return (H2(float(i),float(j))+(phase+0.5f)/16.0f-8.0f)*(pitch/16.0f);
}

float pilotBlocked(PILOT_DEPTH depths, H2 uv, H4 tile, H4 light, float size) {
    H2 tap = apronTexel(uv,tile,size);
    if (!apronInside(tap,size)) return 0.0f;
    float depth = PILOT_READ(depths,tap);
    return depth<1.0f && depth<apronRunway(tap.x,tile,light,size) ? 1.0f : 0.0f;
}

// Integrate hard visibility over one output pixel, including the fade
// at each ray. Only the distant, flat pilot fixture uses this path.
float pilotVisibility(PILOT_DEPTH field, PILOT_DEPTH actor, float size, H2 delta, float pitch,
                      float centre, float distanceM, H4 axes, H4 cascade, H4 inset, H4 light) {
    // Bound both maps on the runway. Project their outermost possible
    // edge at the nearest depth and expand by half an output pixel.
    H4 worldTile = H4(cascade.xy,light.z,0.0f);
    H2 reach = max(abs(cascade.xy)+0.5f*light.z,abs(inset.xy)+0.5f*inset.z);
    H2 box = H2(reach.x/light.y+abs(centre),reach.y*axes.x)
             * (distanceM/(distanceM-reach.y*axes.y)) + 0.5f*pitch;
    if (abs(delta.x)>box.x || abs(delta.y)>box.y) return 1.0f;
    float sum = 0.0f;
    for (int j=0; j<16; ++j) for (int i=0; i<16; ++i) {
        H2 sub=pilotOffset(i,j,pitch);
        H2 p = apronGround(delta+sub,centre,distanceM,axes.xy);
        H2 uv = H2(p.x*light.y,p.y);
        float w = pilotBlocked(field,uv,worldTile,light,size);
        float a = cascade.w>0.0f ? pilotBlocked(actor,uv,inset,light,size) : 0.0f;
        float fade = apronWeight(axes.zw,distanceM-axes.y*p.y);
        sum += fieldVisibility(1.0f-w,1.0f-a,fade,false);
    }
    return sum/256.0f;
}
#endif

// The Club pilot looks at the accepted flight centre. XZ is north/east,
// with +Y up. The azimuth points from that centre towards the station.
H3 stationEye(H2 az, H4 axes) {
    return axes.z*H3(az.x*axes.y,axes.x,az.y*axes.y);
}
H4 stationClip(H3 p,H4 eye,H4 axes,bool ground) {
    if (ground) return H4(sign(p.x),sign(p.z),0.99f,1.0f);
    float along=dot(p.xz,eye.xy);
    float depth=axes.z-(along*axes.y+p.y*axes.x);
    H2 plane=H2(dot(p.xz,H2(eye.y,-eye.x)),along*axes.x-p.y*axes.y);
    return H4(2.0f*axes.z*plane*eye.zw,1.5f*depth-axes.z,depth);
}

// Return local ground XZ and the slope scale at the intersection.
// A zero scale denotes sky beyond the field's 21 km far plane.
H3 stationGround(H2 delta,H2 az,H4 axes,float altitude) {
    float divisor=axes.z*axes.x+delta.y*axes.y;
    if (divisor<=axes.z*(1.7f/21000.0f)) return H3(0.0f);
    float f=axes.w/divisor;
    // Expand the ray about the tracked point. Subtracting two nearly
    // equal distances to the pilot loses local precision at touchdown.
    float along=(axes.z*(delta.y-altitude*axes.y)+altitude*delta.y*axes.x)/divisor;
    return H3(az*along+H2(az.y,-az.x)*(delta.x*f),f);
}

#ifdef PILOT_DEPTH
// Optional per-ray audit. The normal pass retains just the scalar sum.
float stationVisibility(PILOT_DEPTH depths, float size, H2 delta, float pitch, H2 az, H4 axes,
                        float altitude, H4 light STATION_MASK_ARGS) {
    // Multiply the ground hit by its ray denominator. This makes the
    // tile edges linear in screen coordinates even at the horizon.
    float den=axes.z*axes.x+delta.y*axes.y;
    if (den<=axes.z*(1.7f/21000.0f)) return 1.0f;
    H2 p=az*(axes.z*(delta.y-altitude*axes.y)+altitude*delta.y*axes.x)
         +H2(az.y,-az.x)*delta.x*axes.w;
    // Upper bound on the change in either edge function over half a pixel.
    float radius=0.5f*light.z;
    float pad=0.5f*pitch*(axes.z+2.0f*axes.w+altitude+radius);
    if (max(abs(p.x*light.y+altitude*light.x*den),abs(p.y))>radius*den+pad) return 1.0f;
    float occluded=0.0f;
    for (int j=0; j<16; ++j) for (int i=0; i<16; ++i) {
        H3 hit=stationGround(delta+pilotOffset(i,j,pitch),az,axes,altitude);
        H2 at=(H2(hit.x*light.y+altitude*light.x,hit.y)/light.z+0.5f)*size;
        if (hit.z>0.0f && apronInside(at,size)) {
            float u=((floor(at.x)+0.5f)/size-0.5f)*light.z;
            float receiver=0.5f-(u*light.x-altitude)/(light.y*light.w);
            float stored=PILOT_READ(depths,at);
            if (stored<1.0f && stored<receiver) {
                occluded+=1.0f;
                STATION_MASK_HIT(j*16+i)
            }
        }
    }
    return 1.0f-occluded/256.0f;
}
#endif

#ifdef STATION_COLOR
// Resolve colour in linear space where the centre or at least one fine
// sample sees the aircraft. On pure ground preserve the centre material,
// replacing just its direct visibility with the fine estimate.
// Alpha is the loss of direct light on visible ground. Mesh texels
// carry -1 in the tile so they cannot contribute any ground shadow.
H4 stationResolve(STATION_COLOR fine,H2 pixel,H2 extent,float strength,bool mesh,bool sky,H4 base) {
    if (strength>=-1.0f) return base;
    int rate=int(-strength);
    H2 origin=H2(512.0f,512.0f)+float(rate)*floor(pixel-0.5f*extent);
    if (min(origin.x,origin.y)<0.0f || max(origin.x,origin.y)>=1024.0f) return base;
    H4 color=H4(0.0f,0.0f,0.0f,0.0f);
    for (int y=0;y<rate;++y) for (int x=0;x<rate;++x) {
        H4 sampleColor=STATION_FETCH(fine,origin+H2(float(x),float(y)));
        mesh=mesh || sampleColor.w<0.0f;
        color+=H4(sampleColor.xyz,max(0.0f,sampleColor.w));
    }
    color/=float(rate*rate);
    if (mesh) return color;
    if (sky || color.w==base.w) return base;
    return H4(base.xyz*((1.0f-0.78f*color.w)/(1.0f-0.78f*base.w)),color.w);
}
#endif
