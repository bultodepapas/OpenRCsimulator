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
// The phase table is peak-normalized. Scale its scene-linear source before haze
// and coverage, using the same response for distant rain and coarse spray.
const float SPECTRAL_RESPONSE = 3.0;

varying vec3 world_p;

void vertex() { world_p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 dir = normalize(world_p-eye);
	// Evaluate angular gradients before any nonuniform clip/branch.
	float theta = acos(clamp(dot(dir,-sun_direction),-1.0,1.0));
	vec2 lut_uv = vec2(theta*(2.0/PI),0.5);
	vec2 dx = dFdx(lut_uv);
	vec2 dy = dFdy(lut_uv);
	vec3 p = (eye-center)/radii, d = dir/radii;
#ifdef DISTANT_RAIN
	vec3 ray_dx = dFdx(d);
	vec3 ray_dy = dFdy(d);
#endif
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
	float coarse_fraction = 1.0;
#ifdef DISTANT_RAIN
	// Anchor the slabs to the storm. On a partial last slab, both the density
	// sample and its footprint cover only water in front of the opaque hit.
	float unclipped_exit = (-b + root) / a;
	vec4 uv = vec4(shaft_coords(p + d * enter), shaft_coords(p + d * unclipped_exit));
	vec4 uv_dx = shaft_ray_uv(p, d + ray_dx) - uv;
	vec4 uv_dy = shaft_ray_uv(p, d + ray_dy) - uv;
	float step_m = (unclipped_exit - enter) / 3.0;
	for (int i = 0; i < 3; i++) {
		float start = enter + float(i) * step_m;
		float span = clamp(exit_at - start, 0.0, step_m);
		if (span <= 0.0) { break; }
		float fraction = (start - enter + 0.5 * span) / (unclipped_exit - enter);
		float shaft = wet_shaft(mix(uv.xy, uv.zw, fraction),
				mix(uv_dx.xy, uv_dx.zw, fraction), mix(uv_dy.xy, uv_dy.zw, fraction), shaft_coords(d * span));
		vec3 mid = p + d * (start + 0.5 * span);
		float envelope = max(0.0, 1.0 - dot(mid, mid) - a * span * span / 12.0);
		amount += shaft * span * envelope;
	}
#else
	vec2 columns = spray_columns(eye-nozzle,dir,enter,exit_at);
	amount = columns.x;
	coarse_fraction = clamp(columns.y / max(amount, 0.000001), 0.0, 1.0);
#endif
	float coverage=1.0-exp(-amount*water_density);
	vec3 spectrum=vec3(0.0);
	if(incident>0.0 && theta<radians(78.0)){
		spectrum = textureGrad(bow_lut, lut_uv, dx, dy).rgb * direct_rgb
				* (SPECTRAL_RESPONSE * incident * coarse_fraction);
	}
	float transmission=exp(-haze_density*max(0.0,enter));
	// The storm curtains supply neutral water. Spray carries its own neutral scatter.
	ALBEDO=encode_for_engine((vec3(0.20,0.23,0.24)*float(spray)+spectrum)*transmission);
	ALPHA=coverage;
}
