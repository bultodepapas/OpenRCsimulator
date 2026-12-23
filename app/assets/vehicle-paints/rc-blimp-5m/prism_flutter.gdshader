shader_type spatial;
render_mode cull_back, depth_draw_never;
#include "res://render/world/steady_glow.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 motion = vec4(1.0,0.0,0.0,0.0);
uniform mat4 paint_to_model;
uniform bool fine_detail = true;
varying vec3 hull;

void vertex() {
	hull = (paint_to_model * vec4(VERTEX,1.0)).xyz;
}

// Small flecks of light embedded in the glass. Fade before the pattern aliases.
float dust(vec2 plane) {
	vec2 grid = plane * vec2(7.0,6.0);
	vec2 cell = floor(grid);
	float seed = fract(dot(cell,vec2(0.75488,0.56984)));
	float flicker = max(0.0,dot(motion.xy,vec2(cos(seed*TAU),sin(seed*TAU))));
	vec2 offset = vec2(fract(seed*13.0),fract(seed*31.0))*0.64+0.18;
	vec2 d = abs(fract(grid)-offset);
	float size = 0.038 + 0.048*flicker;
	float aa = max(0.012,length(fwidth(grid))*0.37);
	float grain = 1.0-smoothstep(size-aa,size+aa,length(d));
	if (fine_detail) {
		grain += flicker * (1.0-smoothstep(0.0,0.18,max(d.x,d.y)+min(d.x,d.y)*5.0));
	}
	return grain*(0.18+0.82*flicker)*(1.0-smoothstep(0.09,0.24,aa));
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW),0.0,1.0);
	float rim = pow(1.0-facing,2.35);
	float glint = abs(NORMAL.y + 0.08*NORMAL.x);
	float arc = 1.0-smoothstep(0.002,0.021,abs(glint-0.91));
	float shift = 0.5+0.5*dot(motion.xy,vec2(cos(hull.z*2.3),sin(hull.z*2.3)));
	vec3 pearl = mix(vec3(0.65,0.16,1.0),vec3(0.07,0.9,1.0),shift);
	// Two fine filaments follow the crown and keel, anchored in model space.
	float latitude = abs(hull.y)/max(0.001,length(hull.xy));
	float crest = 0.846+0.048*sin(4.1*hull.z+2.0*hull.y);
	float width = clamp(fwidth(latitude),0.004,0.07);
	float thread = 1.0-smoothstep(0.002,0.009+width,abs(latitude-crest));
	thread *= 1.0-smoothstep(0.02,0.07,width);
	float fleck = dust(hull.zy);
	ALBEDO = mix(vec3(0.024,0.008,0.095),pearl,rim) * tint.rgb;
	EMISSION = steady_glow((pearl*(rim*1.2+thread*0.69) + vec3(0.75,0.93,1.0)*arc*0.53
		+ vec3(1.8,1.2,0.56)*fleck) * tint.rgb);
	ROUGHNESS = 0.086;
	ALPHA = min(0.97,0.16+0.81*rim+0.29*arc+0.47*thread+fleck);
}
