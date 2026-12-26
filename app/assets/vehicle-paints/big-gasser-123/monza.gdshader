shader_type spatial;
render_mode cull_disabled;
#include "res://assets/vehicle-paints/big-gasser-123/surface.gdshaderinc"

// Scuderia OpenRC, Monza 27, Big Gasser 123. Project onto each part in its unarticulated model frame.
uniform vec4 carbon : source_color = vec4(0.150, 0.153, 0.160, 1.0);
uniform vec4 red : source_color = vec4(0.68, 0.035, 0.062, 1.0);

float line(float d, float half_width) {
	float aa = max(0.0001, fwidth(d) * 0.55);
	return (1.0 - smoothstep(half_width - aa, half_width + aa, abs(d))) * min(1.0, 2.0 * half_width / aa);
}

// Clip the padded, aspect-correct cells authored by build_big_gasser_monza.py.
// `ink` tints the artwork: white keeps its own colours.
void print(inout vec3 colour, vec4 cell, vec2 delta, float width, vec3 ink) {
	vec2 uv = delta * vec2(1.0, cell.z / cell.w) / width + 0.5;
	// Compute derivatives before rejecting fragments outside this decal.
	vec2 atlas = (cell.xy + uv * cell.zw) / vec2(2048.0, 2048.0);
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
const vec4 REVOC = vec4(0.0, 0.0, 1024.0, 320.0);
const vec4 TEAM = vec4(1024.0, 0.0, 1024.0, 256.0);
const vec4 POWERBOX = vec4(1088.0, 256.0, 182.0, 64.0);
const vec4 HQPROP = vec4(1332.0, 256.0, 128.0, 64.0);
const vec4 BADGE = vec4(0.0, 320.0, 416.0, 448.0);
const vec4 NUMBER = vec4(416.0, 320.0, 512.0, 384.0);
const vec4 JUMPER = vec4(928.0, 320.0, 544.0, 160.0);
const vec4 RADIOLINK = vec4(1472.0, 320.0, 576.0, 160.0);
const vec4 SAVOX = vec4(928.0, 480.0, 544.0, 160.0);
const vec4 HITEC = vec4(1472.0, 480.0, 576.0, 160.0);
const vec4 SONIC = vec4(0.0, 1856.0, 664.0, 192.0);
const vec4 FLYWING = vec4(664.0, 1856.0, 676.0, 192.0);
const vec4 ALOFT = vec4(1340.0, 1856.0, 708.0, 192.0);
const vec4 GEMFAN = vec4(928.0, 640.0, 464.0, 128.0);
const vec4 KST = vec4(1392.0, 640.0, 280.0, 128.0);
const vec4 FEETECH = vec4(1672.0, 640.0, 376.0, 128.0);
const vec4 KONTRONIK = vec4(0.0, 924.0, 484.0, 100.0);
const vec4 ENGINE = vec4(520.0, 924.0, 560.0, 100.0);
const vec4 MASTER = vec4(1112.0, 924.0, 328.0, 100.0);
const vec4 SERIAL = vec4(1480.0, 924.0, 560.0, 100.0);
const vec4 MONZA = vec4(0.0, 768.0, 768.0, 160.0);
const vec4 PILOT = vec4(768.0, 768.0, 640.0, 144.0);
const vec4 DEVELOPMENT = vec4(1408.0, 768.0, 640.0, 144.0);

float above(float d) {
	float aa = max(fwidth(d) * 0.55, 0.0001);
	return smoothstep(-aa, aa, d);
}

void tricolour(inout vec3 paint, float d, float w) {
	paint = mix(paint, IVORY, line(d, 1.5*w));
	paint = mix(paint, GREEN, line(d+w, 0.5*w));
	paint = mix(paint, red.rgb, line(d-w, 0.5*w));
}

// Monza yellow with dark strakes that taper away at distance.
vec3 modena(float across, float repeat_m) {
	float fade = 1.0 - smoothstep(0.2, 0.48, fwidth(across)/repeat_m);
	float d = abs(fract(across/repeat_m+0.5)-0.5);
	return mix(GOLD, carbon.rgb, 0.88*fade*(1.0-smoothstep(0.035, 0.095, d)));
}

// Flip only the horse on starboard. Keep the tricolour and RC readable.
void crest(inout vec3 paint, vec2 local, float side, float width) {
	float v = local.y / width;
	float horse = step(-0.364, v) * step(v, 0.27);
	local.x *= mix(1.0, -side, horse);
	stencil(paint, BADGE, local, width);
}

// SF-23 lightning on the Modena panel. Both blades cross the hinge in rest space.
float flash(float across, float along) {
	float upper = across + 0.42*along;
	float lower = across + 0.33*along;
	float a = max(abs(upper+0.009)-0.019, along+0.24*across-0.016);
	float b = max(abs(lower-0.015)-0.012, -along-0.24*across-0.004);
	return above(-min(a,b));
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
		paint *= 1.0 - 0.38*above(0.020-belt);
		paint = mix(paint, carbon.rgb, weave);
		paint = mix(paint, GOLD, line(belt-0.013, 0.002));
		paint = mix(paint, IVORY, line(belt-0.005, 0.003));
		// Offset decals outside their cells on the opposite face.
		float crown = step(0.15, p.y) * step(0.0, face.y);
		// White wrap with a double keyline, clear of the canopy and hinges.
		float shoulder = p.z-0.904 + 0.033*clamp((p.y-0.13)/0.115, 0.0, 1.0);
		float wrap = max(abs(shoulder)-0.202, 0.038-belt);
		paint = mix(paint, IVORY, max(above(-wrap), line(wrap-0.012, 0.0035)));
		float rail = x - 0.092 + 0.062*max(0.0, p.z-0.21);
		paint = mix(paint, GOLD, crown*line(rail, 0.0022)*step(0.0, wrap));
		paint = mix(paint, IVORY, crown*line(rail+0.007, 0.002));
		seam = p.z + 0.163;
		if (part == 0) {
			crest(paint, flank + vec2(-side*0.058, 0.079), side, 0.124);
			stencil(paint, TEAM, flank + vec2(side*0.229, 0.079), 0.365);
			stencil(paint, JUMPER, flank + vec2(side*0.548, 0.075), 0.232);
			stencil(paint, REVOC, flank + vec2(side*0.904, 0.139), 0.413);
			stencil(paint, HITEC, flank + vec2(side*1.212, 0.133), 0.149);
			stencil(paint, NUMBER, vec2(p.x, p.z-0.016 + (1.0-crown)), 0.165);
			if (fine_detail) {
				stencil(paint, PILOT, flank + vec2(side*0.523, 0.132), 0.16);
				stencil(paint, DEVELOPMENT, vec2(p.z-0.38, p.x + step(0.0, p.y)), 0.513);
				stencil(paint, ENGINE, vec2(p.z-0.855, p.x + step(0.0, p.y)), 0.361);
				stencil(paint, MASTER, flank + vec2(side*0.392, 0.137), 0.080);
				stencil(paint, SERIAL, flank + vec2(side*0.18, 0.134), 0.154);
				// Paired tapering louvre graphics between the cowl and nose number.
				float vent = p.z+0.108 + 0.28*(x-0.05);
				float slot = vent - 0.021*clamp(round(vent/0.021), -1.0, 1.0);
				float mask = crown*above(0.024-abs(x-0.051));
				paint = mix(paint, carbon.rgb, mask*line(slot, 0.006-0.06*x));
				paint = mix(paint, IVORY, 0.62*mask*line(slot+0.007-0.06*x, 0.001));
				// Quarter-turn fasteners along the cowl joint.
				vec2 stud = vec2(p.z+0.134, p.y-0.101);
				stud.y -= 0.053*clamp(round(stud.y/0.053), -1.0, 1.0);
				float ring = length(stud);
				paint = mix(paint, carbon.rgb, above(0.0053-ring));
				paint = mix(paint, IVORY, line(ring-0.0035, 0.0008));
				vec2 spine = vec2(p.x + (1.0-crown), p.z-0.886);
				float radius = length(spine);
				paint = mix(paint, red.rgb, max(above(0.054-radius), line(radius-0.06, 0.0015)));
				stencil(paint, NUMBER, spine, 0.095);
				stencil(paint, POWERBOX, spine + vec2(0.0, 0.102), 0.118);
				stencil(paint, HQPROP, spine - vec2(0.0, 0.102), 0.086);
			}
		} else {
			paint = mix(paint, carbon.rgb, above(-p.z-0.338));
			tricolour(paint, p.z+0.328, 0.005);
			paint = mix(paint, GOLD, line(p.z+0.342, 0.0035));
			stencil(paint, SAVOX, flank - vec2(side*0.248, -0.107), 0.15);
			stencil(paint, RADIOLINK, flank - vec2(side*0.248, -0.058), 0.15);
			stencil(paint, BADGE, vec2(p.x, p.z+0.247 + (1.0-crown)), 0.125);
		}
	} else if (part == 1) {
		uv = vec2(x, p.z);
		vec2 wing = vec2(p.x*top, p.z);
		// The black trailing strip follows the taper. White root fairing on port.
		float chord = p.z + 0.19*x;
		float tip = x-1.141+0.28*(p.z-0.16);
		float outer_edge = x - 0.785 + 0.20*(p.z-0.14);
		float fairing = max(abs(outer_edge)-0.263, p.z-0.242);
		float port = step(wing.x, 0.0);
		float underside = 0.5 - 0.5*top;
		// Modena yellow below and red above: the pilot reads the attitude from the colour alone.
		paint = mix(paint, GOLD, underside*above(p.z-0.060-0.015*x));
		paint = mix(paint, IVORY, port*max(above(-fairing), line(fairing-0.014, 0.003)));
		paint *= 1.0 - 0.42*above(chord-0.477)*(1.0-underside);
		weave = max(above(chord-0.511), above(tip-0.068));
		paint = mix(paint, carbon.rgb, weave);
		tricolour(paint, chord-0.496, 0.009);
		float panel = line(tip, 0.070);
		paint = mix(paint, GOLD, panel);
		paint = mix(paint, carbon.rgb, panel*flash(tip, p.z-0.184));
		paint = mix(paint, GOLD, line(tip-0.082, 0.003));
		paint = mix(paint, carbon.rgb, line(tip+0.074, 0.005));
		paint = mix(paint, IVORY, line(tip+0.085, 0.002));
		// Two slim stripes run along the leading edge, breaking at the bolt.
		float nose = p.z - 0.032 - 0.015*x;
		paint = mix(paint, GOLD, line(nose, 0.006)*above(-tip-0.09));
		paint = mix(paint, IVORY, line(nose-0.012, 0.003)*above(-tip-0.09));
		seam = chord-0.463;
		// Leave the underside servo apertures and the landing gear clear.
		float inner = mix(0.343, 0.416, underside);
		float outer = mix(0.782, 0.837, underside);
		float width = mix(0.524, 0.435, underside);
		stencil(paint, NUMBER, wing + vec2(mix(0.326, 0.345, underside), -0.205), mix(0.305, 0.380, underside));
		stencil(paint, BADGE, wing - vec2(inner, 0.195), mix(0.262, 0.221, underside));
		stencil(paint, REVOC, wing + vec2(outer, -0.145), width);
		print(paint, TEAM, wing - vec2(outer, 0.155), width, mix(vec3(1.0), carbon.rgb, underside));
		if (fine_detail) {
			// Credits on the moving panels, split across the upper and lower faces.
			float row = (1.0-port)*208.0 + underside*416.0;
			vec2 strip = vec2(wing.x-sign(wing.x)*0.673, chord-0.569);
			stencil(paint, vec4(0.0, 1024.0+row, 2048.0, 208.0), strip, 0.628);
		}
		if (fine_detail && top > 0.0) {
			// Two tiers of decals follow the inboard taper on the upper side.
			stencil(paint, GEMFAN, wing + vec2(0.310, -0.375), 0.212);
			stencil(paint, KST, wing + vec2(0.475, -0.350), 0.105);
			stencil(paint, KONTRONIK, wing - vec2(0.290, 0.382), 0.202);
			stencil(paint, FEETECH, wing - vec2(0.470, 0.350), 0.146);
			stencil(paint, JUMPER, wing + vec2(0.651, -0.285), 0.206);
			stencil(paint, RADIOLINK, wing + vec2(0.876, -0.274), 0.196);
			stencil(paint, SAVOX, wing - vec2(0.637, 0.276), 0.217);
			stencil(paint, HITEC, wing - vec2(0.884, 0.263), 0.231);
		}
	} else if (part == 2) {
		uv = vec2(x, p.z);
		float edge = x-0.477+0.24*(p.z-1.51);
		float underside = 0.5 - 0.5*top;
		paint = mix(paint, GOLD, underside);
		weave = max(above(edge), above(p.z-1.633));
		paint = mix(paint, carbon.rgb, weave);
		tricolour(paint, edge+0.006, 0.009);
		paint = mix(paint, IVORY, line(p.z-1.626, 0.005));
		stencil(paint, SONIC, vec2(p.x*top+0.271, p.z-1.432), 0.372);
		stencil(paint, FLYWING, vec2(p.x*top-0.271, p.z-1.432), 0.372);
		if (fine_detail) {
			print(paint, MONZA, vec2(p.x*top+0.275, p.z-1.571), 0.291, mix(vec3(1.0), carbon.rgb, underside));
			stencil(paint, ALOFT, vec2(p.x*top-0.275, p.z-1.571), 0.307);
		}
	} else if (part == 3) {
		float rim = p.y-0.487;
		weave = above(rim);
		paint = mix(paint, carbon.rgb, weave);
		float fin = p.z - 1.498 + 0.18*(p.y-0.345);
		float blade = max(-fin, abs(p.y-0.367)-0.093);
		paint = mix(paint, modena(p.y, 0.016), above(-blade));
		paint = mix(paint, carbon.rgb, above(-blade)*flash(fin-0.113, 0.367-p.y));
		paint = mix(paint, GOLD, line(rim-0.038, 0.006));
		tricolour(paint, rim+0.013, 0.007);
		stencil(paint, NUMBER, flank + vec2(side*1.606, 0.369), 0.155);
		crest(paint, flank + vec2(side*1.426, 0.282), side, 0.114);
		stencil(paint, RADIOLINK, flank + vec2(side*1.623, 0.241), 0.169);
	} else {
		float skirt = p.y + 0.259 - 0.07*p.z;
		weave = above(-skirt);
		paint = mix(paint, carbon.rgb, weave);
		paint = mix(paint, GOLD, line(skirt, 0.003));
		// Only the outward face of each wheel pant carries the lettering.
		stencil(paint, JUMPER, flank + vec2(side*0.029, -0.237 + step(side*face.x, 0.0)), 0.126);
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
