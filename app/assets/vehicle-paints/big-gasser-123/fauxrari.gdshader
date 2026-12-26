shader_type spatial;
render_mode cull_disabled;
#include "res://assets/vehicle-paints/big-gasser-123/surface.gdshaderinc"

// Fauxrari 27, Big Gasser 123. Project onto each part in its unarticulated model frame.
uniform vec4 carbon : source_color = vec4(0.150, 0.153, 0.160, 1.0);
uniform vec4 red : source_color = vec4(0.86, 0.075, 0.060, 1.0);

float line(float d, float half_width) {
	float aa = max(0.0001, fwidth(d) * 0.55);
	return (1.0 - smoothstep(half_width - aa, half_width + aa, abs(d))) * min(1.0, 2.0 * half_width / aa);
}

// Clip the padded, aspect-correct cells authored by build_big_gasser_fauxrari.py.
// `ink` tints the artwork: white keeps its own colours.
void print(inout vec3 colour, vec4 cell, vec2 delta, float width, vec3 ink) {
	vec2 uv = delta * vec2(1.0, cell.z / cell.w) / width + 0.5;
	// Compute derivatives before rejecting fragments outside this decal.
	vec2 atlas = (cell.xy + uv * cell.zw) / vec2(2048.0, 1024.0);
	vec2 dx = dFdx(atlas);
	vec2 dy = dFdy(atlas);
	if (max(abs(uv.x - 0.5), abs(uv.y - 0.5)) < 0.5) {
		vec4 art = textureGrad(decals, atlas, dx, dy);
		colour = mix(colour, art.rgb * ink, art.a);
	}
}

void stencil(inout vec3 colour, vec4 cell, vec2 delta, float width) {
	print(colour, cell, delta, width, vec3(1.0));
}

// All distances on the airframe are in metres.
uniform vec3 IVORY : source_color = vec3(0.905, 0.895, 0.870);
uniform vec3 GOLD : source_color = vec3(0.960, 0.780, 0.050);
uniform vec3 GREEN : source_color = vec3(0.0, 0.440, 0.220);
const vec4 MARLBROKE = vec4(0.0, 0.0, 1024.0, 320.0);
const vec4 TEAM = vec4(1024.0, 0.0, 1024.0, 256.0);
const vec4 BADGE = vec4(0.0, 320.0, 416.0, 448.0);
const vec4 NUMBER = vec4(416.0, 320.0, 512.0, 384.0);
const vec4 TYRES = vec4(928.0, 320.0, 544.0, 160.0);
const vec4 DNF = vec4(1472.0, 320.0, 576.0, 160.0);
const vec4 WATCH = vec4(928.0, 480.0, 544.0, 160.0);
const vec4 CARD = vec4(1472.0, 480.0, 576.0, 160.0);
const vec4 PITS = vec4(0.0, 768.0, 768.0, 160.0);
const vec4 DRIVER = vec4(768.0, 768.0, 640.0, 144.0);
const vec4 RADIO = vec4(1408.0, 768.0, 640.0, 144.0);

float above(float d) {
	float aa = max(fwidth(d) * 0.55, 0.0001);
	return smoothstep(-aa, aa, d);
}

void tricolour(inout vec3 paint, float d, float w) {
	paint = mix(paint, IVORY, line(d, 1.5*w));
	paint = mix(paint, GREEN, line(d+w, 0.5*w));
	paint = mix(paint, red.rgb, line(d-w, 0.5*w));
}

float checks(vec2 uv) {
	vec2 filter_width = max(fwidth(uv), vec2(0.0001));
	vec2 grid = clamp((abs(fract(uv*0.5)*2.0-1.0)-0.5) / filter_width, vec2(-0.5), vec2(0.5));
	return 0.5 + 2.0*grid.x*grid.y;
}

void fragment() {
	vec3 p = rest;
	float x = abs(p.x);
	float side = p.x < 0.0 ? -1.0 : 1.0;
	float top = 2.0 * upper_side() - 1.0;
	vec2 flank = vec2(-side*p.z, -p.y);
	vec2 uv = vec2(p.z, p.y);
	vec3 paint = red.rgb;
	float weave = 0.0;
	float seam = 1.0;
	if (part == 0 || part == 4) {
		// The carbon skirt climbs towards the tail. Keep the logos above it.
		float belt = p.y - 0.008 - 0.067*smoothstep(0.48, 1.35, p.z);
		weave = above(-belt);
		paint *= 1.0 - 0.32*above(0.015-belt);
		paint = mix(paint, carbon.rgb, weave);
		paint = mix(paint, GOLD, line(belt-0.013, 0.002));
		paint = mix(paint, IVORY, line(belt-0.005, 0.003));
		// Offset decals outside their cells on the opposite face.
		float crown = step(0.15, p.y) * step(0.0, face.y);
		float rail = x - 0.092 + 0.062*max(0.0, p.z-0.21);
		paint = mix(paint, GOLD, crown*line(rail, 0.0022));
		paint = mix(paint, IVORY, crown*line(rail+0.007, 0.002));
		seam = p.z + 0.163;
		if (part == 0) {
			stencil(paint, BADGE, flank + vec2(-side*0.058, 0.079), 0.124);
			stencil(paint, TEAM, flank + vec2(side*0.229, 0.079), 0.365);
			stencil(paint, TYRES, flank + vec2(side*0.548, 0.075), 0.232);
			stencil(paint, MARLBROKE, flank + vec2(side*0.909, 0.132), 0.422);
			stencil(paint, CARD, flank + vec2(side*1.212, 0.133), 0.149);
			stencil(paint, NUMBER, vec2(p.x, p.z-0.016 + (1.0-crown)), 0.165);
			if (fine_detail) {
				stencil(paint, DRIVER, flank + vec2(side*0.523, 0.132), 0.16);
				stencil(paint, RADIO, vec2(p.z-0.38, p.x + step(0.0, p.y)), 0.513);
				// One line on each shoulder, upright for the person on that side.
				stencil(paint, PITS, vec2(-side*(p.z-0.905), x-0.040 + (1.0-crown)), 0.235);
			}
		} else {
			paint = mix(paint, carbon.rgb, above(-p.z-0.338));
			tricolour(paint, p.z+0.328, 0.005);
			stencil(paint, WATCH, flank - vec2(side*0.248, -0.107), 0.15);
			stencil(paint, DNF, flank - vec2(side*0.248, -0.058), 0.15);
			stencil(paint, BADGE, vec2(p.x, p.z+0.247 + (1.0-crown)), 0.125);
		}
	} else if (part == 1) {
		// Swept sidepod, tricolour blade and flag on the outer endplate.
		uv = vec2(x, p.z);
		vec2 wing = vec2(p.x*top, p.z);
		float sweep = p.z + 0.157*x;
		float tip = x - 1.183 + 0.32*(p.z-0.16);
		float sill = sweep-0.548;
		float underside = 0.5 - 0.5*top;
		// Ivory below and scarlet above: the pilot reads the attitude from the colour alone.
		paint = mix(paint, IVORY, underside*above(p.z-0.052-0.015*x));
		paint *= 1.0 - 0.46*above(sill+0.108)*(1.0-underside);
		paint = mix(paint, IVORY, line(sill+0.058, 0.035));
		tricolour(paint, sill+0.013, 0.007);
		weave = max(above(sill), above(tip-0.067));
		paint = mix(paint, carbon.rgb, weave);
		paint = mix(paint, IVORY, line(tip, 0.057));
		paint = mix(paint, GOLD, line(tip+0.071, 0.003));
		paint = mix(paint, carbon.rgb, line(tip, 0.057)*checks(vec2(tip+0.009, p.z)/0.038));
		seam = sill+0.127;
		// Leave the underside servo apertures and the landing gear clear.
		float inner = mix(0.343, 0.416, underside);
		float outer = mix(0.779, 0.844, underside);
		float width = mix(0.553, 0.439, underside);
		vec3 ink = mix(vec3(1.0), red.rgb, underside);
		print(paint, NUMBER, wing + vec2(mix(0.343, 0.350, underside), -0.205), mix(0.305, 0.380, underside), ink);
		stencil(paint, BADGE, wing - vec2(inner, 0.195), mix(0.262, 0.221, underside));
		print(paint, MARLBROKE, wing + vec2(outer, -0.148), width, mix(vec3(1.0), IVORY, underside));
		print(paint, TEAM, wing - vec2(outer, 0.155), width, ink);
		if (fine_detail && top > 0.0) {
			stencil(paint, TYRES, wing + vec2(0.647, -0.288), 0.206);
			stencil(paint, DNF, wing + vec2(0.859, -0.277), 0.186);
			stencil(paint, WATCH, wing - vec2(0.637, 0.276), 0.217);
			stencil(paint, CARD, wing - vec2(0.884, 0.263), 0.231);
		}
	} else if (part == 2) {
		uv = vec2(x, p.z);
		float edge = x-0.477+0.24*(p.z-1.51);
		float underside = 0.5 - 0.5*top;
		paint = mix(paint, IVORY, underside);
		vec3 ink = mix(vec3(1.0), red.rgb, underside);
		weave = max(above(edge), above(p.z-1.633));
		paint = mix(paint, carbon.rgb, weave);
		tricolour(paint, edge+0.006, 0.009);
		paint = mix(paint, IVORY, line(p.z-1.626, 0.005));
		stencil(paint, TYRES, vec2(p.x*top+0.271, p.z-1.432), 0.372);
		stencil(paint, DNF, vec2(p.x*top-0.271, p.z-1.432), 0.372);
		if (fine_detail) {
			print(paint, PITS, vec2(p.x*top+0.275, p.z-1.571), 0.291, ink);
			print(paint, RADIO, vec2(p.x*top-0.275, p.z-1.571), 0.307, ink);
		}
	} else if (part == 3) {
		float rim = p.y-0.487;
		weave = above(rim);
		paint = mix(paint, carbon.rgb, weave);
		paint = mix(paint, IVORY, weave*checks(vec2(p.z, rim)/0.032));
		tricolour(paint, rim+0.013, 0.007);
		stencil(paint, NUMBER, flank + vec2(side*1.606, 0.369), 0.155);
		stencil(paint, BADGE, flank + vec2(side*1.426, 0.282), 0.114);
		stencil(paint, WATCH, flank + vec2(side*1.623, 0.241), 0.169);
	} else {
		float skirt = p.y + 0.259 - 0.07*p.z;
		weave = above(-skirt);
		paint = mix(paint, carbon.rgb, weave);
		paint = mix(paint, IVORY, line(skirt, 0.003));
		// Only the outward face of each wheel pant carries the lettering.
		stencil(paint, TYRES, flank + vec2(side*0.029, -0.237 + step(side*face.x, 0.0)), 0.126);
	}
	bool outer = outer_face(FRONT_FACING, NORMAL);
	if (part == 2 || part == 3) { NORMAL = plate(NORMAL, VERTEX); }
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	weave *= 1.0 - smoothstep(0.01, 0.06, distance(paint, carbon.rgb)); // lettering and stripes cover the cloth
	// Two-stage paint: seen at a slant, light crosses more of the tinted coat, so the red gets deeper.
	float tinted = (1.0 - weave) * smoothstep(0.15, 0.6, paint.r - 1.6 * paint.g);
	paint *= mix(vec3(1.0), mix(vec3(0.55, 0.3, 0.3), vec3(1.0), smoothstep(0.05, 0.8, facing)), tinted);
	float rough = mix(0.18, 0.26, weave);
	if (fine_detail) {
		// Turn the cloth on the belly, where the side projection would pull it into lines.
		vec2 lay = part != 1 && part != 2 && abs(face.y) > 0.72 ? p.zx : uv;
		vec3 tow = twill(lay, 0.0025) * weave;
		paint *= (1.0 + 0.22 * tow.z) * (1.0 - 0.24 * line(seam, 0.0009));
		rough += 0.05 * tow.z;
		NORMAL = bend(NORMAL, VERTEX, on_screen(0.6 * tow.xy, lay));
	}
	ALBEDO = paint;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 0.62, weave);
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.05;
	if (!outer) {
		ALBEDO = inside();
		ROUGHNESS = 0.9;
		SPECULAR = 0.2;
		CLEARCOAT = 0.0;
	}
}
