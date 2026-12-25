shader_type spatial;
// P-51D "Radiolink Red Arc": an original air-race sponsor livery ("Signal"). A red nose sends rings back over a charcoal cowl; the
// last one becomes a sweep that climbs over the spine into the red tail. White above, charcoal below. One official logo on each
// flank and on each face of both wings. Colours and logo belong to radiolink_red_arc.tres.
#include "res://aircraft/p51d_skin.gdshaderinc"

uniform vec3 white : source_color;
uniform vec3 charcoal : source_color;
uniform vec3 red : source_color;
uniform sampler2D logo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

// Left, top, width and height of the logo in its atlas (tools/skins/build_p51_radiolink.py checks this line).
const vec4 LOGO_RECT = vec4(12.0, 17.0, 1000.0, 158.0);
// Rings on spheres round the spinner's tip: radius and half width, thick to thin.
const vec3 SOURCE = vec3(0.0, 0.0, -0.6686);
const vec3 WAVES = vec3(0.592, 0.688, 0.774);
const vec3 WAVE_WIDTH = vec3(0.017, 0.012, 0.007);
const float EDGE = 0.010; // second colour beside each red band

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	face = mat3(paint_to_model) * NORMAL;
}

// The logo without changes, d right and up from its centre.
void brand(inout Coat c, vec2 d, float width) {
	float scale = LOGO_RECT.z / width;
	float w = max(pixel_size(0.7 * length(fwidth(d))) * scale, 1.0);
	vec2 q = vec2(d.x, -d.y) * scale;
	if (!markings_on || abs(q.x) > 0.5 * LOGO_RECT.z + 4.0 || abs(q.y) > 0.5 * LOGO_RECT.w + 4.0) return;
	vec4 art = textureLod(logo, (LOGO_RECT.xy + 0.5 * LOGO_RECT.zw + q) / vec2(1024.0, 192.0), log2(w));
	// The largest official file is small. Close by, its soft edge is drawn firm.
	paint(c, art.rgb, 0.35, clamp((art.a - 0.5) * clamp(4.0 / w, 1.0, 3.0) + 0.5, 0.0, 1.0));
}

// A red band with its second colour on both sides.
void signal(inout Coat c, float d, float half_width, vec3 edge) {
	paint(c, edge, 0.32, band(d, half_width + EDGE));
	paint(c, red, 0.32, band(d, half_width));
}

void scheme(vec3 p, vec3 n, inout Coat c) {
	float span = abs(p.x);
	c.gloss = 0.8;
	paint(c, white, 0.32, 1.0);
	if (part == SPINNER) {
		paint(c, red, 0.30, 1.0);
	} else if (part == GLARE) {
		c.gloss = 0.0;
		paint(c, charcoal * 0.6, 0.78, 1.0);
	} else if (vertical_tail(p)) {
		paint(c, red, 0.32, 1.0);
		float d = p.y - 0.42 * (p.z - 1.600) - 0.292;
		paint(c, white, 0.32, band(d, 0.021));
		paint(c, charcoal, 0.32, band(d + 0.036, 0.007));
		if (trim_tab(p)) paint(c, charcoal, 0.32, 1.0);
	} else if (tail_skin(p)) {
		if (n.y < 0.0) paint(c, charcoal, 0.32, 1.0);
		signal(c, span + 0.35 * (p.z - 1.450) - 0.345, 0.018, n.y > 0.0 ? charcoal : white);
		paint(c, red, 0.32, inside(0.440 - span));
		if (trim_tab(p)) paint(c, red, 0.32, 1.0);
	} else if (wing_skin(p)) {
		bool upper = n.y > 0.0;
		if (!upper) paint(c, charcoal, 0.32, 1.0);
		// The last ring crosses both faces behind the logos and ends in the red tips.
		signal(c, p.z - 0.420 + 0.070 * span * span, 0.017, upper ? charcoal : white);
		paint(c, upper ? charcoal : white, 0.32, inside(1.300 - span));
		paint(c, red, 0.32, inside(1.310 - span));
		vec2 q = plan(p, n, vec2(p.x < 0.0 ? -0.870 : 0.870, upper ? 0.205 : 0.222));
		if (!upper) {
			vec2 slab = vec2(q.x - 0.35 * q.y, q.y);
			paint(c, white, 0.32, inside(box(slab, vec2(0.345, 0.056))));
		}
		brand(c, q, upper ? 0.660 : 0.600);
	} else {
		float r = length(p - SOURCE);
		float beyond = r - WAVES.z;
		// The sweep leaves the last ring, climbs past the canopy and widens over the spine; charcoal keeps to the belly.
		float low = mix(-0.050, 0.080, smoothstep(0.10, 0.66, p.z)) + 0.022 * clamp((p.z - 0.66) / 0.64, 0.0, 1.0) + 0.032 * smoothstep(1.36, 1.65, p.z);
		float high = low + mix(0.024, 0.26, smoothstep(0.66, 1.30, p.z));
		float sweep = max(low - p.y, p.y - high);
		float belly = p.y + 0.112 - 0.075 * smoothstep(1.00, 1.60, p.z);
		paint(c, charcoal, 0.32, inside(min(belly, beyond)));
		paint(c, charcoal, 0.32, inside(max(sweep - EDGE, -beyond)));
		signal(c, r - WAVES.x, WAVE_WIDTH.x, charcoal);
		signal(c, r - WAVES.y, WAVE_WIDTH.y, charcoal);
		paint(c, red, 0.32, inside(min(abs(beyond) - WAVE_WIDTH.z, max(sweep, -beyond))));
		// Red nose cap with a white keyline.
		paint(c, white, 0.32, inside(p.z + 0.4380));
		paint(c, red, 0.32, inside(p.z + 0.4412));
		if (part == PLAIN && p.y > 0.03) paint(c, charcoal, 0.32, 1.0);
		if (p.y < -0.10) signal(c, p.z - 0.420 + 0.070 * span * span, 0.017, white);
		// The logo follows the fuselage's rising centreline, on skin that faces sideways.
		vec2 q = flank(p, vec2(0.950, 0.0));
		float tilt = p.x < 0.0 ? 0.0393 : -0.0393;
		if (abs(n.x) > 0.80) brand(c, vec2(q.x + tilt * q.y, q.y - tilt * q.x), 0.700);
	}
}

#include "res://aircraft/p51d_skin_surface.gdshaderinc"
