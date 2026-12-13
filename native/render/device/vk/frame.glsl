// A single push block suffices for the tiny procedural tape. World metres.
// Light lies in XY. U = (Ly, -Lx, 0), V = +Z and depth grows along -L.
layout(push_constant) uniform Draw {
    vec4 vertices[3];
    vec4 light;    // Lx, Ly, full UV span (m), full depth span (m)
    vec4 eye;      // centre XZ, signed inverse width and height
    uvec4 flags;   // surface ID, submission stamp, use PCF, fault injection
    vec4 inset;    // actor centre in light plane, span (0 disables), shadow strength
    vec4 cascade;  // first centre and positive depth overlap interval
} draw;

vec2 planeCoordinates(vec3 p) {
    return vec2(dot(p.xy, vec2(draw.light.y, -draw.light.x)), p.z);
}

vec3 lightPosition(vec3 p) {
    return vec3((planeCoordinates(p) - draw.cascade.xy) / draw.light.z, -dot(p.xy, draw.light.xy) / draw.light.w) + 0.5;
}

vec2 actorUV(vec3 p) {
    return (planeCoordinates(p) - draw.inset.xy) / draw.inset.z + 0.5;
}
