#include "res://render/world/engine_srgb.gdshaderinc"
uniform sampler2D opaque_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D bow_lut : repeat_disable, filter_linear_mipmap;
uniform vec3 center;
uniform vec3 radii;
uniform vec3 sun_direction;
uniform vec3 direct_rgb;
uniform float incident;
uniform float water_density;
uniform float haze_density;

uniform vec3 nozzle;
uniform vec3 path[8];
varying vec3 world_p;

void vertex() { world_p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }

// Integrate a compact quadratic density along the clipped camera ray. A broad
// proxy with four evenly spaced samples can miss the thin, near-nozzle stream.
float spray_column(vec3 origin, vec3 ray, float near_m, float far_m) {
	float column = 0.0;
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
		if (peak<=0.0) { continue; }
		float half_path = sqrt(peak/k);
		float left = max(near_m-mid,-half_path);
		float right = min(far_m-mid,half_path);
		if (left<right) {
			column += (right-left)*(peak-k*(right*right+right*left+left*left)/3.0);
		}
	}
	return max(column,0.0);
}
void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 dir = normalize(world_p-eye);
	// Evaluate angular gradients before any nonuniform clip/branch.
	float theta = acos(clamp(dot(dir,-sun_direction),-1.0,1.0));
	vec2 lut_uv = vec2(theta*(2.0/PI),0.5);
	vec2 dx = dFdx(lut_uv);
	vec2 dy = dFdy(lut_uv);
	vec3 p = (eye-center)/radii, d = dir/radii;
	float a=dot(d,d), b=dot(p,d), c=dot(p,p)-1.0;
	float discriminant = b*b-a*c;
	if(discriminant<=0.0) { discard; }
	float root=sqrt(discriminant);
	float enter=max(0.0,(-b-root)/a);
	float exit_at=(-b+root)/a;
	float raw_depth=textureLod(opaque_depth,SCREEN_UV,0.0).r;
	if (!(raw_depth>=0.0 && raw_depth<=1.0)) { discard; }
	if (raw_depth>0.0) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, raw_depth)*2.0-1.0;
#else
		vec3 ndc = vec3(SCREEN_UV*2.0-1.0,raw_depth);
#endif
		vec4 view = INV_PROJECTION_MATRIX * vec4(ndc,1.0);
		if (abs(view.w)<0.0000001) { discard; }
		exit_at=min(exit_at,length(view.xyz/view.w));
	}
	if (exit_at<=enter) { discard; }
	float amount = 0.0;
	if (spray) {
		amount = spray_column(eye-nozzle,dir,enter,exit_at);
	} else {
		float step_m = (exit_at-enter)*0.25;
		for (int i=0; i<4; i++) {
			vec3 at = eye+dir*(enter+(float(i)+0.5)*step_m);
			vec3 local = (at-center)/radii;
			float shaft = 0.65+0.35*cos(8.0*local.x+2.4*sin(3.0*local.z));
			amount += max(0.0,1.0-dot(local,local))*shaft*step_m;
		}
	}
	float coverage=1.0-exp(-amount*water_density);
	vec3 spectrum=vec3(0.0);
	if(incident>0.0 && theta<radians(78.0)){
		spectrum=textureGrad(bow_lut,lut_uv,dx,dy).rgb*direct_rgb*incident;
	}
	float transmission=exp(-haze_density*max(0.0,enter));
	// The original storm already supplies the neutral water. Additive atmospheric
	// light is composited by its separate material; spray includes neutral scatter.
	ALBEDO=encode_for_engine((vec3(0.20,0.23,0.24)*float(spray)+spectrum)*transmission);
	ALPHA=coverage;
}
