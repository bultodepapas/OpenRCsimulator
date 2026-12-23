shader_type spatial;
render_mode cull_back, depth_draw_never;
#include "res://render/world/steady_glow.gdshaderinc"
#include "pond.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform mat4 paint_to_model;
varying vec3 pos;

void vertex() {
	pos = (paint_to_model * vec4(VERTEX,1.0)).xyz;
}

void fragment() {
	vec3 p = pos * pond_basis;
	float depth = wave(p.xz) - p.y;
	float rim = pow(1.0 - clamp(dot(NORMAL,VIEW),0.0,1.0), 3.5);
	float wet = smoothstep(-0.006,0.006,depth);
	float foam = 1.0-smoothstep(0.002,0.014,abs(depth));
	float deep = smoothstep(0.0,0.41,depth);
	vec3 water = mix(vec3(0.015,0.82,0.76), vec3(0.002,0.078,0.32), deep);
	if (fine_detail && depth > 0.0) {
		water += caustic(vec2(p.z + 0.4*p.x,p.y)) * (0.075 + 0.23*deep);
		vec2 grid = vec2(p.z*7.0, p.y*6.0 - motion.w*3.0);
		vec2 id = floor(grid);
		float seed = fract(dot(id,vec2(0.618,0.381)));
		float ring = length(fract(grid)-0.5);
		water += vec3(0.55,0.99,1.0) * smoothstep(0.62,0.86,seed)
			* (1.0-smoothstep(0.01,0.036,abs(ring-0.097*seed)));
	}
	// A nearly colourless centre, polished edges and two reflected light strips.
	float band = abs(NORMAL.y + 0.095*NORMAL.x);
	float strip = smoothstep(0.93,0.985,band) * 0.43
		+ (1.0-smoothstep(0.001,0.012,abs(band-0.897))) * 0.21;
	float glass_alpha = 0.014 + 0.69*rim + strip;
	vec3 glass = mix(vec3(0.73,0.9,1.0),vec3(1.0),strip);
	vec3 color = mix(glass,water,wet) + foam*vec3(0.62,1.0,0.91);
	ALBEDO = color * tint.rgb;
	EMISSION = daylight_lift(ALBEDO * (0.2 + rim*0.43 + foam*0.3 + strip));
	ROUGHNESS = 0.095;
	ALPHA = clamp(glass_alpha + wet*(0.24+0.24*deep) + foam*0.52,0.0,0.97);
}
