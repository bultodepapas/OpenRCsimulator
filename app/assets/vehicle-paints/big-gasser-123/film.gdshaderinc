// Shared by Base, Transparent and Hot Rod. The donor's paint was authored in plan millimetres: X runs forward, s is the
// half span and Z is height. Work in those units so the design keeps its drawing.
#include "res://assets/vehicle-paints/big-gasser-123/surface.gdshaderinc"

const float MM = 0.0025671526; // model metres in one plan millimetre

vec3 plan_mm(vec3 p) {
	return vec3(668.0 + (0.15357-p.z)/MM, abs(p.x)/MM, (p.y-0.087668)/MM - 1.75);
}

float above(float d) {
	float aa = max(fwidth(d)*0.6, 0.0001);
	return smoothstep(-aa, aa, d);
}

float line(float d, float half_width) {
	float aa = max(fwidth(d)*0.6, 0.0001);
	return (1.0 - smoothstep(half_width-aa, half_width+aa, abs(d))) * min(1.0, 1.6*half_width/aa);
}

float checks(vec2 uv) {
	vec2 w = max(fwidth(uv), vec2(0.0001));
	vec2 grid = clamp((abs(fract(uv*0.5)*2.0-1.0)-0.5)/w, vec2(-0.5), vec2(0.5));
	return 0.5 + 2.0*grid.x*grid.y;
}

// Cells of the decal atlas: xy origin, zw size in texels. `delta` and `width` are in plan millimetres.
void stencil(inout vec3 colour, vec4 cell, vec2 delta, float width) {
	vec2 uv = delta*vec2(1.0, cell.z/cell.w)/width + 0.5;
	vec2 atlas = (cell.xy + uv*cell.zw)/vec2(textureSize(decals, 0));
	vec2 dx = dFdx(atlas);
	vec2 dy = dFdy(atlas);
	if (max(abs(uv.x-0.5), abs(uv.y-0.5)) < 0.5) {
		vec4 ink = textureGrad(decals, atlas, dx, dy);
		colour = mix(colour, ink.rgb, ink.a);
	}
}

// Structure under the heat-shrunk film: ribs, both spars and the leading-edge sheet. 1 where the film touches wood.
float wood_wing(vec3 q) {
	float chord = 726.6 - 0.0216*(q.y-56.7) - q.x;
	float rib = max(max(line(q.y-113.5, 1.3), line(q.y-215.9, 1.3)), max(line(q.y-309.9, 1.3), max(line(q.y-407.9, 1.3), line(q.y-511.2, 1.6))));
	float spar = line(q.x - 670.1 - 0.0397*(q.y-146.7) + 1.5, 1.9);
	return max(max(rib, spar), above(7.0-chord));
}
