#version 450
#extension GL_GOOGLE_include_directive : require
#include "frame.glsl"

layout(binding = 0) uniform sampler2D depthMap;
layout(location = 0) in vec3 world;
layout(location = 1) flat in uint role;
layout(location = 0) out vec4 display;
layout(location = 1) out vec4 linearSample;
layout(location = 2) out vec2 diagnostics;

void main() {
    float v = 1.0;
    vec3 color;
    if (role == 7u) {
        // Reconstruct the horizontal receiver at the pixel centre. Interpolating
        // across the two huge runway triangles can round an exact texel boundary
        // to opposite sides on adjacent pixels, especially at grazing incidence.
        vec2 extent = draw.vertices[1].xy;
        vec2 delta = (gl_FragCoord.xy - 0.5 * extent) * draw.vertices[0].w;
        float height = draw.vertices[1].z;
        vec2 ground = delta / vec2(extent.x, (height > 0.0 ? 1.0 : 0.6) * extent.x) + draw.eye.xy;
        vec3 p = lightPosition(vec3(ground.x, 0.0, ground.y));
        if (height > 0.0)
            p.x = 0.5 + (ground.x * draw.vertices[2].z + draw.vertices[2].w) / draw.light.z;
        vec2 size = vec2(textureSize(depthMap, 0));
        vec2 texel = p.xy * size;
        // At 3.6 m width the row pitch is exactly 1.6 texels. Treat the
        // binary32 uncertainty around a whole row as an exact boundary.
        if (abs(texel.y - round(texel.y)) < 1.0 / 4096.0) texel.y = round(texel.y);
        if (all(greaterThanEqual(texel, vec2(0))) && all(lessThan(texel, size))) {
            ivec2 tap = ivec2(texel);
            // Compare at the texel centre on the runway. A tyre can cross the plane.
            float u = ((float(tap.x) + 0.5) / size.x - 0.5) * draw.light.z;
            float receiver = 0.5 - u * draw.light.x / (draw.light.y * draw.light.w);
            if (height > 0.0) receiver = 1.0; // Entire receiver is behind the tight caster volume.
            float depth = texelFetch(depthMap, tap, 0).r;
            v = depth < 1.0 && depth < receiver ? 0.0 : 1.0;
        }
        color = vec3(0.42, 0.46, 0.49) * (0.22 + 0.78 * v);
        if (draw.flags.z != 0u) color = vec3(0.42, 0.46, 0.49);
    } else {
        // Diagnostic opaque material. The aircraft is a caster, not a scored receiver.
        vec3 n = normalize(cross(dFdx(world), dFdy(world)));
        vec3 base = role == 0u ? vec3(0.86, 0.15, 0.035) :
                    role <= 3u ? vec3(0.055) : vec3(0.85, 0.72, 0.34);
        color = base * (0.25 + 0.75 * abs(dot(n, vec3(draw.light.xy, 0))));
    }
    linearSample = vec4(color, float(16u * draw.flags.y + role));
    diagnostics = vec2(float(16u * draw.flags.y + role), role == 7u ? v : gl_FragCoord.z);
    display = vec4(color, 1.0);
}
