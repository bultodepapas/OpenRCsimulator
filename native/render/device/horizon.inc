// Shared GLSL / Metal fragment functions. Evaluate direct light on the
// visible opaque side. Ambient, emission and occlusion have separate owners.
float reflectedCosine(float geometry, float shading) {
    return geometry > 0.0f ? max(0.0f, shading) : 0.0f;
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
