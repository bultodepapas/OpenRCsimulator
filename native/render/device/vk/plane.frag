#version 450

// Match Metal planeDepth. Hardware coverage can snap the projected triangle
// before interpolation. Recover its original depth at the covered sample.
layout(location = 0) in vec3 point;

void main() {
    vec3 n = cross(dFdx(point), dFdy(point));
    float adjustment = dot(gl_FragCoord.xy - point.xy, n.xy);
    // Fall back for a poorly conditioned plane or a shift over 1 mm in 4 m.
    if (abs(n.z) < 0.25 || abs(adjustment) > 0.00025 * abs(n.z))
        gl_FragDepth = gl_FragCoord.z;
    else
        gl_FragDepth = point.z - adjustment / n.z;
}
