// Flat Club material control. XZ camera basis and the accepted CG are
// separate from the runway geometry. No lighting or time enters albedo.
float turfSeed(int x, int y) {
    uint h = uint(x)*0x8da6b343u ^ uint(y)*0xd8163841u;
    h = (h^(h>>16))*0x7feb352du;
    return float(h>>16)*(1.0f/65536.0f);
}
float turfNoise(H2 p, H2 cells) {
    int x = int(floor(p.x)), y = int(floor(p.y));
    x += int(cells.x);
    y += int(cells.y);
    H2 f = fract(p);
    f = f*f*(3.0f-2.0f*f);
    return mix(mix(turfSeed(x,y),turfSeed(x+1,y),f.x),
               mix(turfSeed(x,y+1),turfSeed(x+1,y+1),f.x),f.y);
}
H3 clubGround(H2 pixel, H4 view, H4 extent, H2 cs, H2 origin, H2 basis, H3 hit) {
    float axis = basis.x;
    if (axis==0.0f) return H3(0.42f,0.46f,0.49f);
    H2 plane = (pixel-0.5f*extent.xy)/view.zw/extent.xy + view.xy;
    float x = hit.z>0.0f ? 0.0f : (plane.x-extent.z*cs.y)/cs.x;
    H2 ne = origin + abs(axis)*(axis>0.0f ? H2(x,plane.y) : H2(-plane.y,x));
    if (hit.z>0.0f) ne=origin+abs(axis)*(axis>0.0f ? hit.xy : H2(-hit.y,hit.x));
    H2 p = H2(ne.y,-ne.x); // Club material uses (east, -north).
    H2 cells = H2(extent.w,basis.y);
    float pitch = abs(axis)/(view.z*extent.x);
    float detail = 1.0f-smoothstep(0.008f,0.035f,hit.z>0.0f ? pitch*hit.z : pitch/cs.x);
    float tone = 0.77f+0.22f*turfNoise(p*0.65f,cells*13.0f)+0.24f*turfNoise(p*5.0f,cells*100.0f);
    tone += detail*0.30f*(turfNoise(p*23.0f,cells*460.0f)-0.5f);
    H3 rough = H3(0.19f,0.32f,0.095f)*tone;
    p += cells*20.0f;
    H2 d = p-H2(0.0f,-15.0f);
    if (abs(d.x)>=50.0f || abs(d.y)>=6.0f) return rough;
    // Default field 100 x 12 m. Ground.surface_colour uses a 20 cm
    // edge filter and a 1.5 m deck, with wear 6 to 34 m from the ends.
    float edge = 0.6f*(0.2f+0.55f*turfNoise(p/3.5f+41.0f,H2(0.0f))+0.25f*turfNoise(p/1.1f+7.0f,H2(0.0f)));
    H2 margin = H2(50.0f,6.0f)-abs(d)-edge;
    float runway = clamp(margin.x*5.0f,0.0f,1.0f)*clamp(margin.y*5.0f,0.0f,1.0f);
    float luma = dot(rough,H3(0.2126f,0.7152f,0.0722f));
    H3 mown = mix(rough,H3(luma),0.075f)*1.155f;
    if (axis<0.0f && hit.z==0.0f) {
        float u = d.y/3.0f, du = pitch/3.0f;
        float stripe = (abs(fract(u-0.5f*du)-0.5f)-abs(fract(u+0.5f*du)-0.5f))/du;
        mown *= 1.0f+0.026f*stripe*sign(cs.y);
    }
    float end = 50.0f-abs(d.x);
    float zone = smoothstep(6.0f,12.0f,end)*(1.0f-smoothstep(26.0f,34.0f,end));
    float wear = 0.45f*zone*(1.0f-smoothstep(0.72f,2.7f,abs(d.y)))*(0.3f+0.7f*turfNoise(p/2.2f+5.0f,H2(0.0f)));
    return mix(rough,mown*mix(H3(1.0f),H3(1.01f,0.985f,0.91f),wear),runway);
}
