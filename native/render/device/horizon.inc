// Shared GLSL / Metal fragment functions. Evaluate direct light on the
// visible opaque side. Ambient, emission and occlusion have separate owners.
float reflectedCosine(float geometry, float shading) {
    return geometry > 0.0f ? max(0.0f, shading) : 0.0f;
}

// Both hard maps share the depth range, but each tap and receiver-plane
// correction belong to that map's own snapped light-plane grid.
H2 apronTexel(H2 point, H4 tile, float size) {
    return ((point-tile.xy)/tile.z+0.5f)*size;
}
bool apronInside(H2 t, float size) {
    return t.x>=0.0f && t.y>=0.0f && t.x<size && t.y<size;
}
float apronRunway(float column, H4 tile, H4 light, float size) {
    float u = tile.x+((floor(column)+0.5f)/size-0.5f)*tile.z;
    return 0.5f-u*light.x/(light.y*light.w);
}

// Keep the aircraft term at full strength through the entire field fade.
float fieldVisibility(float field, float actor, float fade, bool jointFault) {
    if (jointFault) return mix(field*actor,1.0f,fade);
    return actor*mix(field,1.0f,fade);
}

// XY beam at ±45 degrees. x is position on the disc along its upward tangent.
// y and z are the axial and tangent components of the incident direction.
H2 sampleBeam(float x, float y, float z, float ng, float tangent,
              H2 ns, H4 mask, bool shadingOnly, bool centreOnly) {
    float incident = y*ng + z*tangent;
    float cosine = y*ns.x + z*ns.y;
    float horizon = shadingOnly ? cosine : (centreOnly ? ng : incident);
    float world = mask.z == 0.0f || mask.z*x > 0.0f ? 1.0f : 0.0f;
    float g = 1.0f-mask.x + mask.x*mask.w*((1.0f-mask.y)*world+mask.y);
    float projected = g*reflectedCosine(horizon,cosine);
    // Unit diffuse response and a separate 16th-power half-vector lobe.
    float q = 0.7071067811865475f;
    float halfCos = max(0.0f, (cosine+q*(ns.x+ns.y))/sqrt(2.0f+2.0f*q*(y+z)));
    float spec = halfCos*halfCos;
    spec *= spec;
    spec *= spec;
    spec *= spec;
    return H2(projected, projected*spec);
}

// Equal-area rings in cos(theta). Keep the deficit separate to preserve
// angular resolution on a small source. L = 1/(pi sin²(alpha)).
H2 integrateDisc(float ng, float tangent, H2 ns, H4 mask, bool shadingOnly, bool centreOnly) {
    H2 sum = H2(0.0f);
    float s = sin(0.265f*0.00872664625997f);
    for (int i=0; i<16; ++i) {
        float d = 2.0f*s*s*(float(i)+0.5f)/16.0f;
        float radius = sqrt(d*(2.0f-d));
        for (int j=0; j<128; ++j) {
            float z = radius*cos((float(j)+0.5f)*0.04908738521234f);
            sum += sampleBeam(z,1.0f-d,z,ng,tangent,ns,mask,shadingOnly,centreOnly);
        }
    }
    return sum/(2048.0f*(1.0f-s*s));
}

// Flight and light share Z. Reconstruct from the pixel centre because
// interpolated triangle Z can fall on either side of an exact row boundary.
float flightRow(float y, H2 extent, float width, float span, float size) {
    float address=0.5f*size+(y-0.5f*extent.y)*width*size/(extent.x*span);
    float nearest=round(address);
    return abs(address-nearest)<1.0f/4096.0f ? nearest : address;
}

// n is the geometric unit normal facing the camera. Only receivers with
// positive incident light reach this test. Depth increases away from L.
// Multiply by the positive cosine instead of dividing near the horizon.
float biasedDepth(float receiver, float stored, float incident, float du, float dv, float nu, float nv, float slopeError) {
    if (stored >= 1.0f) return 1.0f;
    float bias = 0.000008f*incident + slopeError*(abs(nu)+abs(nv));
#ifdef STIK_D16
    // Half a D16 step over the four-metre light depth interval.
    bias+=(2.0f/65535.0f)*incident;
#endif
    float separation = 4.0f*(receiver-stored)*incident + du*nu + dv*nv;
    return separation > bias ? 0.0f : 1.0f;
}

float actorDepth(float receiver, float stored, float incident, float du, float dv, float nu, float nv) {
    // At 2 m / 1024, half of a 1/256 subpixel is 3.815 micrometres.
    return biasedDepth(receiver,stored,incident,du,dv,nu,nv,0.000004f);
}

// Horizon fixture. The host intersects an isolated plane at an offset tap.
// Repeat with a blocker 10 mm closer on the same ray.
bool planeControl(float incident, float stored, float signU, bool omitShift) {
    float nu = sqrt(1.0f-incident*incident);
    float du = omitShift ? 0.0f : signU*0.0009f;
    return actorDepth(0.5f,stored,incident,du,0.0f,nu,0.0f)==1.0f &&
           actorDepth(0.5f,stored-0.0025f,incident,du,0.0f,nu,0.0f)==0.0f;
}
