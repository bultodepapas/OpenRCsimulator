shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// LGT-43: the light of the sky that a vehicle hides from the ground below it (contact_patch.gd). Up to ten level
// plates stand for the vehicle; the share of sky behind each one has a closed form, so no map or sampling is needed.
// With count = 0 the vertex alpha holds the same share, worked out once for things that do not move.

uniform int count = 0;
uniform vec4 plate[10];                   // centre x, z; half size along and across the heading (m)
uniform vec2 lift[10];                    // height over the ground (m), share of the plate that is solid
uniform vec2 heading = vec2(1.0, 0.0);
uniform float reach = 1.0;               // half size of the drawn square (m)
uniform float strength = 0.0;            // share of the ground's light that comes from the sky
uniform float beta = 0.0;                // haze between the eye and the ground (1/m)
varying vec2 at;

void vertex() {
	at = VERTEX.xz * 2.0 * reach;
	if (count > 0) VERTEX.xz = at;
}

// Share of a level patch's light, weighted by the cosine, that a corner of a level plate one unit above it covers.
float corner(float x, float y) {
	float a = inversesqrt(1.0 + x * x);
	float b = inversesqrt(1.0 + y * y);
	return (x * a * atan(y * a) + y * b * atan(x * b)) * (1.0 / TAU);
}

void fragment() {
	float hidden = COLOR.a;
	if (count > 0) {
		float open = 1.0;
		for (int i = 0; i < count; i++) {
			vec2 from = at - plate[i].xy;
			from = vec2(dot(from, heading), dot(from, vec2(-heading.y, heading.x)));
			vec2 low = (-plate[i].zw - from) / lift[i].x;
			vec2 high = (plate[i].zw - from) / lift[i].x;
			open *= 1.0 - lift[i].y * clamp(corner(high.x, high.y) - corner(low.x, high.y) - corner(high.x, low.y) + corner(low.x, low.y), 0.0, 1.0);
		}
		vec2 edge = abs(at) / reach;
		hidden = (1.0 - open) * (1.0 - smoothstep(0.75, 1.0, max(edge.x, edge.y)));
	}
	float dark = hidden * strength * exp(-beta * length(VERTEX));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	dark = 1.0 - pow(1.0 - dark, 1.0 / 2.2); // blended after encoding to sRGB
#endif
	ALBEDO = vec3(0.0);
	ALPHA = dark;
}
