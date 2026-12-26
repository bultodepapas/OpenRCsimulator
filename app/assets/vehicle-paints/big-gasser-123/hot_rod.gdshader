shader_type spatial;
render_mode cull_disabled;

// Hot Rod: true-fire flames over black lacquer, Big Gasser 123. The atlas stores light on black, so
// every cell is screened over the lacquer. Cells and ranges mirror build_big_gasser_hot_rod.py.
#include "res://assets/vehicle-paints/big-gasser-123/film.gdshaderinc"

uniform vec4 lacquer : source_color = vec4(0.030, 0.030, 0.036, 1.0);
// The same fire over candy red below: black is up and red is down.
uniform vec4 candy : source_color = vec4(0.560, 0.030, 0.020, 1.0);
uniform vec4 pin : source_color = vec4(0.740, 0.040, 0.030, 1.0);
const vec4 BODY = vec4(0.0, 0.0, 2048.0, 800.0);
const vec4 WING_TOP = vec4(0.0, 808.0, 1440.0, 560.0);
const vec4 WING_UNDER = vec4(0.0, 1376.0, 1440.0, 400.0);
const vec4 TAIL_TOP = vec4(1448.0, 808.0, 600.0, 230.0);
const vec4 TAIL_UNDER = vec4(1448.0, 1046.0, 600.0, 200.0);
const vec4 FIN = vec4(1448.0, 1254.0, 400.0, 400.0);
const vec4 PANT = vec4(1448.0, 1662.0, 600.0, 220.0);
const vec4 REGISTRATION = vec4(0.0, 1784.0, 900.0, 160.0);
const vec4 NUMBER = vec4(908.0, 1784.0, 256.0, 256.0);

// Light of one atlas cell at uv, black outside it.
vec3 cell(vec4 c, vec2 uv) {
	vec2 atlas = (c.xy + clamp(uv*c.zw, vec2(0.5), c.zw-0.5))/2048.0;
	vec2 dx = dFdx(uv)*c.zw/2048.0;
	vec2 dy = dFdy(uv)*c.zw/2048.0;
	vec3 light = textureGrad(decals, atlas, dx, dy).rgb;
	return light*step(-0.004, uv.x)*step(uv.x, 1.0)*step(-0.02, uv.y)*step(uv.y, 1.0);
}

void screen(inout vec3 paint, vec3 light) {
	paint = paint + light*(1.0-paint);
}

void number(inout vec3 paint, vec2 d, float radius) {
	vec3 ink = cell(NUMBER, d/(2.07*radius) + 0.5);
	paint = mix(paint, ink, above(radius-length(d)));
}

void fragment() {
	vec3 q = plan_mm(rest);
	float side = rest.x < 0.0 ? -1.0 : 1.0;
	float top = upper_side();
	vec3 paint = (part == 1 || part == 2) && top < 0.5 ? candy.rgb : lacquer.rgb;
	float wood = 0.0;
	if (part == 0 || part == 4) {
		float middle = 0.000325*(q.x-650.0)*(q.x-650.0) - 21.5;
		float turn = atan(q.y, q.z-middle)/PI;
		if (part == 0) {
			// Hand-pulled twin stripe with a spear point towards the tail.
			float run = q.x < 640.0 ? 1.0 : 0.0;
			paint = mix(paint, pin.rgb, run*line(q.z-7.0, 0.75*clamp((q.x-176.0)/38.0, 0.0, 1.0)));
			paint = mix(paint, pin.rgb, run*line(q.z-3.4, 0.40*clamp((q.x-196.0)/30.0, 0.0, 1.0)));
			screen(paint, cell(REGISTRATION, vec2(side*(q.x-318.0)/140.0, -(q.z+13.0)/24.9) + 0.5));
		}
		screen(paint, cell(BODY, vec2((866.7-q.x)/400.0, turn)));
	} else if (part == 1) {
		float chord = 726.6 - 0.0216*(q.y-56.7) - q.x;
		vec2 at = vec2((q.y-42.0)/470.0, chord);
		if (top > 0.5) {
			screen(paint, cell(WING_TOP, vec2(at.x, at.y/183.0)));
			// Twin stripes ahead of the aileron, drawn out to a point at both ends.
			float hinge = q.x - 552.2 - 0.2003*(q.y-146.7);
			float taper = clamp((q.y-118.0)/60.0, 0.0, 1.0)*clamp((455.0-q.y)/60.0, 0.0, 1.0);
			paint = mix(paint, pin.rgb, step(0.001, taper)*max(line(hinge-9.0, 0.8*taper), line(hinge-12.4, 0.4*taper)));
		} else {
			screen(paint, cell(WING_UNDER, vec2(at.x, at.y/130.0)));
		}
		paint = mix(paint, top > 0.5 ? pin.rgb : lacquer.rgb, step(4.0, chord)*max(line(q.y-466.2, 0.6), line(q.y-463.0, 0.35)));
		float lr = top > 0.5 ? -side : side;
		if (lr > 0.0) {
			number(paint, vec2((top > 0.5 ? 1.0 : -1.0)*rest.x/MM + 410.0*side*(top > 0.5 ? -1.0 : 1.0), 625.0-q.x), 40.0);
		}
		wood = wood_wing(q);
	} else if (part == 2) {
		vec2 at = vec2((q.y-2.0)/210.0, 211.0 - 0.13*q.y - q.x);
		if (top > 0.5) {
			screen(paint, cell(TAIL_TOP, vec2(at.x, at.y/80.0)));
		} else {
			screen(paint, cell(TAIL_UNDER, vec2(at.x, at.y/70.0)));
		}
		paint = mix(paint, top > 0.5 ? pin.rgb : lacquer.rgb, step(3.0, at.y)*line(q.y-183.6, 0.5));
	} else if (part == 3) {
		float leading = 232.0 - 0.55*(q.z-28.0);
		screen(paint, cell(FIN, vec2((q.z-24.0)/118.0, (leading-q.x)/118.0)));
		number(paint, vec2(side*(q.x-95.0), 100.0-q.z), 24.0);
		paint = mix(paint, pin.rgb, line(q.z-171.5, 0.6)*step(q.x, 178.0));
	} else {
		float turn = atan(abs(q.y-98.8), q.z+138.2)/PI;
		screen(paint, cell(PANT, vec2((776.0-q.x)/120.0, turn)));
	}
	if (fine_detail) {
		paint *= 0.95 + 0.08*wood;
		if (part == 0) paint *= 1.0 - 0.6*line(q.z-13.2, 0.3)*step(479.0, q.x)*step(q.x, 785.5);
	}
	bool outer = outer_face(FRONT_FACING, NORMAL);
	if (part == 2 || part == 3) { NORMAL = plate(NORMAL, VERTEX); }
	ALBEDO = outer ? paint : inside();
	ROUGHNESS = outer ? 0.12 : 0.8;
	METALLIC = 0.0;
	SPECULAR = 0.55;
	CLEARCOAT = outer ? 0.7 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.05;
}
