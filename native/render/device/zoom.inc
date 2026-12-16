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
