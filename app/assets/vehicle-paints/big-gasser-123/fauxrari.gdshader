shader_type spatial;

// Fauxrari 27, Big Gasser 123. Project onto each part in its unarticulated model frame.
uniform mat4 paint_to_model;
uniform int part = 0; // fuselage, wing, stabilizer, fin, cowl, wheel pants
uniform bool fine_detail = true;
uniform sampler2D decals : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 carbon : source_color = vec4(0.072, 0.081, 0.095, 1.0);
uniform vec4 red : source_color = vec4(0.936, 0.023, 0.070, 1.0);

varying vec3 rest;
varying vec3 face;

void vertex() {
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	face = normalize(mat3(paint_to_model) * NORMAL);
}

float line(float d, float half_width) {
	float aa = max(0.0001, fwidth(d) * 0.55);
	return (1.0 - smoothstep(half_width - aa, half_width + aa, abs(d))) * min(1.0, 2.0 * half_width / aa);
}

// Clip the padded, aspect-correct cells authored by build_big_gasser_fauxrari.py.
void stencil(inout vec3 colour, vec4 cell, vec2 delta, float width) {
	vec2 uv = delta * vec2(1.0, cell.z / cell.w) / width + 0.5;
	// Compute derivatives before rejecting fragments outside this decal.
	vec2 atlas = (cell.xy + uv * cell.zw) / vec2(2048.0, 1024.0);
	vec2 dx = dFdx(atlas);
	vec2 dy = dFdy(atlas);
	if (max(abs(uv.x - 0.5), abs(uv.y - 0.5)) < 0.5) {
		vec4 ink = textureGrad(decals, atlas, dx, dy);
		colour = mix(colour, ink.rgb, ink.a);
	}
}

// All distances on the airframe are in metres.
const vec3 IVORY = vec3(0.97, 0.944, 0.905);
const vec3 GOLD = vec3(1.0, 0.637, 0.012);
const vec3 GREEN = vec3(0.001, 0.245, 0.1);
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
	float top = face.y < 0.0 ? -1.0 : 1.0;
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
				stencil(paint, PITS, vec2(p.z-0.888, -p.x*top), 0.323);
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
		paint *= 1.0 - 0.46*above(sill+0.108);
		paint = mix(paint, IVORY, line(sill+0.058, 0.035));
		tricolour(paint, sill+0.013, 0.007);
		weave = max(above(sill), above(tip-0.067));
		paint = mix(paint, carbon.rgb, weave);
		paint = mix(paint, IVORY, line(tip, 0.057));
		paint = mix(paint, GOLD, line(tip+0.071, 0.003));
		paint = mix(paint, carbon.rgb, line(tip, 0.057)*checks(vec2(tip+0.009, p.z)/0.038));
		seam = sill+0.127;
		// Leave the underside servo apertures and the landing gear clear.
		float underside = 0.5 - 0.5*top;
		float inner = mix(0.343, 0.416, underside);
		float outer = mix(0.779, 0.844, underside);
		float width = mix(0.553, 0.439, underside);
		stencil(paint, NUMBER, wing + vec2(inner, -0.195), mix(0.305, 0.246, underside));
		stencil(paint, BADGE, wing - vec2(inner, 0.195), mix(0.262, 0.221, underside));
		stencil(paint, MARLBROKE, wing + vec2(outer, -0.148), width);
		stencil(paint, TEAM, wing - vec2(outer, 0.155), width);
		if (fine_detail) {
			stencil(paint, TYRES, wing + vec2(0.647, -0.288), 0.206);
			stencil(paint, DNF, wing + vec2(0.859, -0.277), 0.186);
			stencil(paint, WATCH, wing - vec2(0.637, 0.276), 0.217);
			stencil(paint, CARD, wing - vec2(0.884, 0.263), 0.231);
		}
	} else if (part == 2) {
		uv = vec2(x, p.z);
		float edge = x-0.477+0.24*(p.z-1.51);
		weave = max(above(edge), above(p.z-1.633));
		paint = mix(paint, carbon.rgb, weave);
		tricolour(paint, edge+0.006, 0.009);
		paint = mix(paint, IVORY, line(p.z-1.626, 0.005));
		stencil(paint, TYRES, vec2(p.x*top+0.271, p.z-1.432), 0.372);
		stencil(paint, DNF, vec2(p.x*top-0.271, p.z-1.432), 0.372);
		if (fine_detail) {
			stencil(paint, PITS, vec2(p.x*top+0.275, p.z-1.571), 0.291);
			stencil(paint, RADIO, vec2(p.x*top-0.275, p.z-1.571), 0.307);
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
		stencil(paint, TYRES, flank + vec2(side*0.029, -0.237), 0.126);
	}
	float rough = mix(0.222, 0.385, weave);
	if (fine_detail) {
		// Resolve the weave only in close views, before its threads alias.
		float visible = 1.0 - smoothstep(0.001, 0.003, max(fwidth(uv.x), fwidth(uv.y)));
		float twill = sin(1500.0*(uv.x+uv.y))*sin(790.0*(uv.x-uv.y))*weave*visible;
		paint *= 1.0 + 0.26*twill - 0.24*line(seam, 0.0009);
		rough += 0.065*twill;
	}
	ALBEDO = paint;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = 0.48;
	CLEARCOAT = 0.64 - 0.37*weave;
	CLEARCOAT_ROUGHNESS = 0.18;
}
