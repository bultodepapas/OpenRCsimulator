shader_type spatial;
render_mode cull_back, depth_draw_never;
#include "res://render/world/steady_glow.gdshaderinc"
#include "pond.gdshaderinc"

uniform vec4 tint : source_color = vec4(1.0);
uniform mat4 paint_to_model;
varying vec3 hull;

void vertex() {
	hull = (paint_to_model * vec4(VERTEX,1.0)).xyz;
}

// Each column advances an integer number of cells over the paint cycle.
float bubbles(vec2 p, float scale, float t, float footprint) {
	float aa = max(0.022,footprint*scale);
	// Same cutoff as the fade below. At pilot distance the whole
	// layer can disappear without evaluating the cell pattern.
	if (aa >= 0.32) { return 0.0; }
	vec2 grid = p*scale;
	float seed = fract(floor(grid.x)*0.618034);
	float steps = 4.0+floor(seed*6.0);
	// Buoyancy uses uniform time, independent of the eased paint cycle.
	float clock = t/TAU;
	grid.y -= clock*steps;
	grid.y += seed*11.0;
	vec2 cell = floor(grid);
	float size = fract(cell.x*0.38197+mod(cell.y,steps)*0.724);
	vec2 q = fract(grid)-0.5;
	q.x += 0.21*sin(seed*TAU+t+p.y*8.0);
	float r = length(q);
	float ring = abs(r-(0.031+0.12*size*size));
	float light = 1.0-smoothstep(0.0,0.035+aa,ring);
	return light*(0.3+0.8*smoothstep(-0.06,0.06,q.y))*(1.0-smoothstep(0.11,0.32,aa));
}

void fragment() {
	vec3 pool = hull*pond_basis;
	float depth = wave(pool.xz)-pool.y;
	float energy = turbulence();
	float wet = smoothstep(-0.005,0.005,depth);
	float meniscus = 1.0-smoothstep(0.002,0.013+0.009*energy,abs(depth));
	float rim = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),2.6);
	float t = atan(motion.y,motion.x);
	vec2 p = vec2(pool.z + 0.28*pool.x,pool.y);
	// Bend the bubble trails with the current; near-surface bubbles
	// move furthest. The moving contact line collects a narrow foam band.
	p.x += (pool.x*coolant_flow.x+coolant_flow.y)*0.24*exp(-3.0*max(0.0,depth));
	float swirl = sin(6.0*p.x+t+1.6*sin(9.0*p.y-t)) + sin(11.0*p.y-2.0*t+sin(5.0*p.x+t));
	float heat = clamp(0.92-1.15*depth+0.135*swirl,0.0,1.0);
	vec3 fluid = mix(vec3(0.001,0.125,0.013),vec3(0.012,0.85,0.002),heat);
	fluid += vec3(0.24,0.24,0.001)*heat*heat*heat;
	// Evaluate derivatives before any pixel-dependent branches. Both
	// bubble sizes use the same projected coordinates up to translation.
	vec2 pixel = fwidth(p);
	float footprint = 0.46*length(pixel);
	float foam_pixel = 0.46*length(vec2(pixel.x,fwidth(depth)));
	float gas = 0.0;
	if (wet > 0.0) {
		gas = bubbles(p,7.0,t,footprint);
		if (depth > 0.0 && depth < 0.06) {
			float froth = smoothstep(0.0,0.012,depth)*(1.0-smoothstep(0.015,0.06,depth));
			gas += froth*(0.25+energy)*bubbles(vec2(p.x,depth),21.0,t,foam_pixel);
		}
		if (fine_detail) {
			gas += bubbles(p+vec2(0.23,0.11),14.0,t,footprint)*0.45;
		}
		gas *= smoothstep(0.12,0.62,abs(pool.x)/max(0.001,length(pool.xy)));
	}
	if (fine_detail) {
		fluid += caustic(p)*vec3(0.39,0.21,0.007);
	}
	float reflection = 1.0-smoothstep(0.002,0.026,abs(NORMAL.y+0.09*NORMAL.x-0.86));
	vec3 glass = vec3(0.04,0.125,0.061)+rim*vec3(0.45,0.86,0.51);
	vec3 light = mix(glass,fluid,wet);
	vec3 glow = fluid*(wet*0.94 + 0.32*exp(-8.0*abs(depth)));
	glow += vec3(0.77,1.0,0.28)*(meniscus*1.6 + gas*wet + 0.46*rim);
	glow += reflection*vec3(0.57,0.87,0.72);
	float opacity = min(0.98,0.14+0.76*wet+rim+meniscus+0.38*reflection);

	// Paired titanium retaining rings, black and amber caution tape, green seals.
	float band = abs(abs(hull.z+0.23)-1.51);
	vec3 trim = vec3(0.0);
	vec3 lamps = vec3(0.0);
	float cover = 0.0;
	float metallic = 0.0;
	if (band < 0.111) {
		cover = 1.0-smoothstep(0.103,0.111,band);
		float stripe = smoothstep(0.0,0.10,sin(47.0*(hull.z+0.71*hull.y)));
		float tape = 1.0-smoothstep(0.047,0.054,band);
		float seal = 1.0-smoothstep(0.003,0.009,abs(band-0.087));
		trim = mix(vec3(0.11,0.14,0.12),vec3(0.014)+stripe*vec3(1.0,0.49,0.006),tape);
		float collar = atan(hull.y,abs(hull.x)+0.0001);
		float tracer = pow(max(0.0,cos(collar*6.0-t*2.0)),4.0);
		lamps = seal*vec3(0.44,1.4,0.02)*(0.45+1.8*tracer) + trim*0.42;
		if (fine_detail) {
			float stud = length(vec2(band-0.068,(fract(collar*4.0)-0.5)*0.085));
			trim = mix(trim,vec3(0.63,0.7,0.62),1.0-smoothstep(0.004,0.008,stud));
		}
		metallic = cover*(1.0-tape)*0.85;
	}

	// Segmented sight gauge on the shell. Each lamp samples the same
	// moving liquid boundary as the glass, including during a bank.
	vec2 gauge = vec2(abs(hull.z-0.935),abs(hull.y));
	float casing = 1.0-smoothstep(0.0,0.006,max(gauge.x-0.049,gauge.y-0.24));
	if (casing > 0.0) {
		float row = abs(fract(hull.y*25.0+0.5)-0.5);
		float bars = (1.0-smoothstep(0.025,0.034,gauge.x))*(1.0-smoothstep(0.24,0.36,row));
		vec3 level = mix(vec3(0.12,0.14,0.10),vec3(0.5,1.0,0.009),wet);
		level = mix(level,vec3(1.0,0.55,0.025),1.0-smoothstep(0.01,0.038,abs(depth)));
		cover = casing;
		trim = vec3(0.016,0.03,0.028);
		lamps = bars*level + vec3(0.21,0.25,0.23)*smoothstep(0.039,0.046,gauge.x);
	}

	// Enamel trefoil on each flank. Keep the badge upright on the tank.
	vec2 badge = vec2(hull.z+1.02,hull.y);
	if (dot(badge,badge) < 0.204*0.204) {
		float r = length(badge);
		float disk = 1.0-smoothstep(0.197,0.204,r);
		float angle = atan(badge.y,badge.x+0.000001);
		float blades = smoothstep(-0.065,0.065,sin(3.0*angle))*smoothstep(0.035,0.042,r)
			*(1.0-smoothstep(0.139,0.145,r));
		float ink = max(blades,1.0-smoothstep(0.023,0.028,r));
		ink = max(ink,smoothstep(0.17,0.178,r));
		vec3 sign_color = mix(vec3(1.0,0.71,0.016),vec3(0.008,0.012,0.005),ink);
		cover = disk;
		trim = sign_color;
		lamps = sign_color*0.69;
	}
	ALBEDO = mix(light*(1.0-0.64*wet)*tint.rgb,trim,cover);
	EMISSION = steady_glow(mix(glow*tint.rgb,lamps,cover));
	METALLIC = metallic;
	ROUGHNESS = mix(0.083,0.29,cover);
	ALPHA = mix(opacity,1.0,cover);
}
