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
