// Primary-view proxy, back faces only. The same eye ray and opaque depth bound
// the finite optical path when the observer is outside or inside the volume.
shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
const bool spray = true;
uniform vec3 nozzle;
uniform vec3 path[8];

// Integral of max(0, peak - curvature * t²) through the visible interval.
float clipped_column(float peak, float curvature, float near_m, float far_m) {
	if (peak <= 0.0) { return 0.0; }
	float radius = sqrt(peak / curvature);
	float left = max(near_m, -radius);
	float right = min(far_m, radius);
	if (right <= left) { return 0.0; }
	return (right - left) * (peak - curvature * (left * left + left * right + right * right) / 3.0);
}

// Integrate a compact quadratic density along the clipped camera ray. A broad
// proxy with four evenly spaced samples can miss the thin, near-nozzle stream.
vec2 spray_columns(vec3 origin, vec3 ray, float near_m, float far_m) {
	vec2 columns = vec2(0.0);
	for (int i = 1; i < 8; i++) {
		vec3 start = path[i-1];
		vec3 segment = path[i]-start;
		float span = length(segment);
		if (span <= 0.0001) { continue; }
		vec3 tangent = segment/span;
		vec3 side = normalize(cross(tangent, abs(tangent.y)>0.99 ? vec3(1,0,0) : vec3(0,1,0)));
		vec3 up = cross(side,tangent);
		float age = (float(i)-0.5)/7.0;
		// Neighbouring lobes overlap. The 95 cm lateral cap remains within
		// CPU bounds and the broader downstream fan retains a tapered tail.
		vec3 axes = vec3(0.075+0.87*age,0.07+0.34*age,0.84*span);
		vec3 delta = origin-(start+0.5*segment);
		vec3 q = vec3(dot(delta,side),dot(delta,up),dot(delta,tangent))/axes;
		vec3 v = vec3(dot(ray,side),dot(ray,up),dot(ray,tangent))/axes;
		float k = dot(v,v);
		float mid = -dot(q,v)/k;
		vec3 nearest = q+mid*v;
		float peak = 1.0-dot(nearest,nearest);
		// The widening stream keeps a coarse-drop core. Its outer mist
		// still contributes neutral water, including when fully shaded.
		float mist_fraction = mix(0.12, 0.52, age);
		columns.x += clipped_column(peak, k, near_m - mid, far_m - mid);
		columns.y += clipped_column(peak - mist_fraction, k, near_m - mid, far_m - mid)
				/ (1.0 - mist_fraction);
	}
	return columns;
}

#include "res://scenery/ambient/habitat_droplets.gdshaderinc"
