// The donor's aerobatic sunburst, drawn instead of sampled so its edges stay sharp at any distance.
// `field` is the ground colour, `burst` the rays and sweep, `trim` the pinstripes, checks and lettering.
#include "res://assets/vehicle-paints/big-gasser-123/film.gdshaderinc"

uniform vec4 field : source_color = vec4(0.95, 0.95, 0.92, 1.0);
uniform vec4 burst : source_color = vec4(0.80, 0.07, 0.13, 1.0);
uniform vec4 trim : source_color = vec4(0.055, 0.055, 0.065, 1.0);
uniform vec4 star_ink : source_color = vec4(0.95, 0.95, 0.92, 1.0);

// Rays of equal angle around a centre behind the wing. Signed distance in millimetres, positive inside a ray.
float rays(vec2 d, float first, float step_deg, float count) {
	float b = (degrees(atan(d.y, d.x)) - first)/step_deg;
	float t = fract(b*0.5)*2.0;
	float sd = max(0.5-abs(t-0.5), 0.5-abs(t-2.5));
	sd = min(sd, min(b, count-b));
	return sd*radians(step_deg)*length(d);
}

float star(vec2 p, float r) {
	const vec2 k1 = vec2(0.809016994375, -0.587785252292);
	const vec2 k2 = vec2(-k1.x, k1.y);
	p.x = abs(p.x);
	p -= 2.0*max(dot(k1, p), 0.0)*k1;
	p -= 2.0*max(dot(k2, p), 0.0)*k2;
	p.x = abs(p.x);
	p.y -= r;
	const float rf = 0.45;
	vec2 ba = rf*vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
	float h = clamp(dot(p, ba)/dot(ba, ba), 0.0, r);
	return -length(p-ba*h)*sign(p.y*ba.x-p.x*ba.y);
}

void lay(inout vec4 paint, vec4 film, float cover) {
	paint = mix(paint, film, cover);
}

// The finished film for one point; `wood` marks structure that shows through an opaque light covering.
vec4 sunburst(vec3 q, float side, float top, out float wood) {
	vec4 paint = field;
	wood = 0.0;
	if (part == 0 || part == 4) {
		// One sweep from the tail to the lower lip of the cowl.
		float t = (q.x-500.0)/365.0;
		float sweep = q.z - (((16.081*t + 8.6337)*t - 68.3994)*t - 0.6958);
		lay(paint, burst, above(sweep));
		lay(paint, trim, line(sweep+2.6, 1.5));
		lay(paint, burst, line(sweep+7.0, 0.9));
		vec2 uv = vec2(side*(q.x-318.0), -13.0-q.z)/vec2(140.0, 26.25) + 0.5;
		vec2 dx = dFdx(uv);
		vec2 dy = dFdy(uv);
		if (max(abs(uv.x-0.5), abs(uv.y-0.5)) < 0.5) {
			lay(paint, trim, textureGrad(decals, uv, dx, dy).r);
		}
	} else if (part == 1) {
		if (top > 0.5) {
			float ray = rays(vec2(q.x-452.0, q.y), 8.0, 8.444, 9.0);
			lay(paint, burst, above(ray));
			lay(paint, trim, line(ray, 0.7));
			float tip = q.y - 469.5;
			lay(paint, burst, above(tip));
			lay(paint, field, line(tip+3.6, 3.0));
			lay(paint, trim, line(tip+1.5, 1.7));
		} else {
			// A swept band with stars and checked tips tells the pilot which side is down.
			float sweep = q.y - 190.0 - 0.56*(q.x-497.0);
			lay(paint, burst, above(42.0-abs(sweep)));
			lay(paint, trim, line(abs(sweep)-43.7, 1.7));
			float centre = 544.0 + 65.0*clamp(floor((q.x-511.5)/65.0), 0.0, 2.0);
			lay(paint, star_ink, above(star(vec2(q.y-190.0-0.56*(centre-497.0), q.x-centre), 17.0)));
			lay(paint, mix(trim, field, checks(vec2(q.y-406.5, q.x-502.0)/36.0)), above(q.y-406.5));
			lay(paint, trim, line(q.y-404.6, 1.9));
		}
		wood = wood_wing(q);
	} else if (part == 2) {
		if (top > 0.5) {
			float ray = rays(vec2(q.x-25.0, q.y), 0.0, 8.9, 9.0);
			ray = max(ray, 0.1548*(q.x-25.0) - q.y); // one ray across the centreline, not two halves
			lay(paint, burst, above(ray));
			lay(paint, trim, line(ray, 0.6));
			lay(paint, burst, above(q.y-186.0));
			lay(paint, field, line(q.y-181.6, 2.6));
			lay(paint, trim, line(q.y-184.2, 1.7));
		} else {
			paint = mix(burst, mix(trim, field, checks(vec2(q.y-162.0, q.x-68.0)/25.0)), above(q.y-162.0));
			lay(paint, field, line(q.y-156.6, 1.4));
			lay(paint, trim, line(q.y-160.2, 1.8));
		}
	} else if (part == 3) {
		float ray = rays(vec2(275.0-q.x, q.z-10.0), 0.0, 8.0, 9.0);
		lay(paint, burst, above(ray));
		lay(paint, trim, line(ray, 0.6));
		lay(paint, mix(trim, field, checks(vec2(q.x-40.0, q.z-150.0)/12.0)), above(q.z-150.0));
		lay(paint, field, line(q.z-144.2, 2.4));
		lay(paint, trim, line(q.z-148.2, 1.8));
	} else {
		float sweep = q.z + 136.0 - 0.06*(q.x-700.0);
		lay(paint, burst, above(sweep));
		lay(paint, trim, line(sweep+1.6, 0.9));
		lay(paint, burst, line(sweep+4.2, 0.5));
	}
	return paint;
}
