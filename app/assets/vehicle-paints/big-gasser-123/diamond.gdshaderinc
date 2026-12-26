// Colourless brilliant cut. Air/diamond at n=2.417 reflects 17.2% head-on.
// Open film meshes have no reliable second intersection. A virtual pavilion
// supplies the far face, returning light from the sky or the opaque backdrop.
uniform mat4 paint_to_model;
uniform int part = 0; // fittings, film, transparent cover, GP123, propeller, engine window
uniform bool fine_detail = true;
uniform float rotor_opacity = 1.0;
uniform bool swept_disc = false;
#include "res://render/world/engine_srgb.gdshaderinc"
global uniform float world_exposure;
#ifdef DIAMOND_DISPERSION
uniform sampler2D backdrop : hint_screen_texture, repeat_disable, filter_linear;
#endif

// The cut is composed in screen brightness, 0 to 1, the same on every renderer and at every hour. Compatibility hands
// over a finished picture and High hands over light, so both are brought here, and back to light at the end.
// y / (y + 0.23) is ACES with the sRGB curve (render/world/sun_blend.gdshaderinc).
vec3 shown(vec3 light) { vec3 y = max(light, vec3(0.0)) * world_exposure; return y / (y + 0.23); }
vec3 light_of(vec3 d) { d = clamp(d, vec3(0.0), vec3(0.94)); return 0.23 * d / (1.0 - d) / world_exposure; }
varying vec3 rest;
varying vec3 rest_normal;
varying vec3 cut_axis;
varying flat float mirrored; // a mirrored copy: the engine swaps its culling but not FRONT_FACING

void vertex() {
	mirrored = dot(cross(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz)), MODEL_MATRIX[2].xyz) < 0.0 ? 1.0 : 0.0;
	rest = (paint_to_model * vec4(VERTEX, 1.0)).xyz;
	rest_normal = normalize(mat3(paint_to_model) * NORMAL);
	cut_axis = normalize(mat3(MODELVIEW_MATRIX) * inverse(mat3(paint_to_model)) * vec3(0.39, 0.82, 0.41));
	if (swept_disc) {
		rest = VERTEX;
	}
}

// Two oblique families of triangles. Both are attached to the articulated
// surface in its rest pose. Their gradients vanish below pixel resolution.
// pick: this cut's own number, 0 to 1. It does not fade with distance.
vec3 facet(vec2 p, out float ridge, out float pick) {
	vec2 uv = vec2(p.x + 0.42*p.y, p.y - 0.19*p.x);
	// Alternate the diagonal and vary the spacing without bending the edges.
	vec2 cell = floor(uv);
	vec2 f = fract(uv);
	vec2 split = 0.32 + 0.36*fract(cell*vec2(0.75488,0.56984));
	vec2 half_cell = step(split,f);
	f = (f-split*half_cell)/mix(split,1.0-split,half_cell);
	cell = 2.0*cell+half_cell;
	if (fract(dot(cell,vec2(0.75488,0.56984))) > 0.5) { f.x = 1.0-f.x; }
	float upper = step(1.0, f.x+f.y);
	vec3 b = vec3(f, 1.0-f.x-f.y);
	if (upper > 0.5) { b = vec3(1.0-f, -b.z); }
	float edge = min(min(b.x,b.y), b.z);
	float px = max(2.0*length(fwidth(uv)), 0.0001);
	ridge = (1.0-smoothstep(0.0, px*0.69, edge)) * min(1.0, 0.014/px);
	vec3 h = fract(vec3(cell,upper+1.0)*vec3(0.1031,0.1030,0.0973));
	h += dot(h, h.yzx+33.33);
	vec3 cut = fract((h.xxy+h.yzz)*h.zyx);
	pick = cut.x;
	return (cut-0.5)*(1.0-smoothstep(0.06,0.36,px));
}

// Analytic bright sky, dark horizon, and narrow softbox reflections for
// Compatibility scenes without a radiance map. The scene still lights the cut.
// `below` is what lies behind the stone: facets that look down stay clear instead of turning grey.
vec3 reflection_field(vec3 d, vec3 below) {
	float h = d.y;
	vec3 c = mix(below*0.22, vec3(0.78,0.89,1.0), smoothstep(0.02,0.30,h));
	c += below*0.85*smoothstep(0.05,0.45,-h);
	float band = abs(dot(d, vec3(0.709,0.426,-0.562)));
	c += vec3(1.5,1.49,1.44) * (1.0-smoothstep(0.030,0.085,abs(band-0.57)));
	c += vec3(1.28,1.39,1.5) * (1.0-smoothstep(0.010,0.042,abs(h+0.24)));
	return c;
}

void fragment() {
	if (IN_SHADOW_PASS) {
		// A clear stone throws a broken shadow: some cuts send the sun on, others turn it back.
		vec3 a = abs(normalize(rest_normal));
		vec2 at = (a.y > max(a.x,a.z) ? rest.xz : (a.x > a.z ? rest.zy : rest.xy)) / 0.184;
		float edge;
		float pick;
		facet(at, edge, pick);
		if (part != 0 && part != 4 && pick > 0.45) { discard; }
	} else if (FRONT_FACING == (mirrored > 0.5) && !swept_disc) { discard; }
	vec3 n = normalize(mirrored > 0.5 ? -NORMAL : NORMAL);
	vec3 axis = normalize(rest_normal);
	vec2 uv = abs(axis.y) > max(abs(axis.x),abs(axis.z)) ? rest.xz : (abs(axis.x)>abs(axis.z) ? rest.zy : rest.xy);
	// A wider, shallow table lets the opaque engine read through the cowl.
	bool window = part == 5;
	float pitch = window ? 0.245 : part == 1 ? 0.184 : (part == 2 ? 0.153 : (part == 3 ? 0.028 : 0.071));
	float ridge;
	float pick;
	vec3 cut = facet(uv/pitch, ridge, pick);
	vec3 t = cross(n, cut_axis);
	t *= inversesqrt(max(dot(t,t), 0.0001));
	vec3 b = cross(n,t);
	vec3 tilt = t*cut.x + b*cut.y;
	vec3 crown = normalize(n + tilt*(window ? 0.10 : part == 2 ? 0.17 : 0.38));
	float incidence = clamp(dot(crown,VIEW),0.0,1.0);
	float fresnel = 0.172 + 0.828*pow(1.0-incidence,5.0);
	vec3 inside = refract(-VIEW,crown,1.0/2.417);
	vec3 pavilion = normalize(n - tilt*1.23 + b*cut.z*0.52);
	vec3 bounce = reflect(inside,pavilion);
	// Approximate total internal reflection at the back cut. Only rays in
	// the critical cone pass the pavilion directly.
	float cosine = clamp(-dot(inside,pavilion),0.0,1.0);
	float tir = 1.0-smoothstep(0.89,0.93,cosine);
	mat3 world = mat3(INV_VIEW_MATRIX);
	vec3 outgoing = world*bounce;
	vec3 view_colour = vec3(0.25,0.34,0.42);
	vec3 interior;
	float radiance = 1.0;
#ifdef DIAMOND_DISPERSION
	if (fine_detail) {
		float thickness = window ? 0.009 : part == 1 ? 0.07 : (part == 2 ? 0.103 : 0.027);
		vec2 offset = (inside.xy + pavilion.xy*0.32)*thickness;
		offset *= vec2(PROJECTION_MATRIX[0][0],PROJECTION_MATRIX[1][1]) / max(0.36,-VERTEX.z);
		vec2 at = SCREEN_UV+offset;
		view_colour = vec3(texture(backdrop,at-offset*0.041).r, texture(backdrop,at).g, texture(backdrop,at+offset*0.041).b);
		if (!OUTPUT_IS_SRGB) { view_colour = shown(view_colour*EXPOSURE); } // stored light (world/stored_light.gd)
		radiance = clamp(dot(view_colour,vec3(0.82,1.73,0.63)),0.0,1.0);
	}
#endif
	interior = reflection_field(outgoing,view_colour);
#ifdef DIAMOND_DISPERSION
	if (fine_detail) {
		// Red and blue bracket the green path. Magnify the angular spread
		// slightly so a small glint survives a desktop pixel footprint.
		vec3 spectrum = world * (t*cut.y-b*cut.x)*0.095;
		interior.r = mix(interior.r,reflection_field(normalize(outgoing-spectrum),view_colour).r,0.8);
		interior.b = mix(interior.b,reflection_field(normalize(outgoing+spectrum),view_colour).b,0.8);
	}
#endif
	float rim = 1.0-smoothstep(0.0,0.42,dot(n,VIEW));
	float returned = mix(0.12,0.76,tir);
	vec3 crystal = mix(view_colour,interior*radiance,returned);
	crystal *= 1.0-fresnel; // the outer face mirrors the real sky: SPECULAR 1.0 below
	crystal += (ridge*0.49+rim*0.32)*vec3(0.89,0.96,1.0)*radiance;
	float opacity = mix(0.37,0.84,max(tir,fresnel));
	if (part == 2) { opacity *= 0.54; }
	if (part == 3) { opacity = 0.86; }
	if (window) { opacity *= mix(0.28, 0.76, rim); }
	if (swept_disc) {
		// Average around the shaft. Never strobe the blade facets at full RPM.
		float ring = length(rest.xy);
		crystal = (vec3(0.72,0.84,0.95) + vec3(0.12)*cos(ring*66.0+vec3(0.0,1.2,2.4)))*radiance;
		opacity = COLOR.a*0.75;
		crown = n;
	}
	NORMAL = crown;
#ifdef DIAMOND_DISPERSION
	ALBEDO = vec3(0.0);
	EMISSION = encode_lit_for_engine(light_of(crystal));
#else
	// Without an opaque colour buffer, use the scene lighting for brightness.
	ALBEDO = OUTPUT_IS_SRGB ? crystal : pow(max(crystal,vec3(0.0)),vec3(2.2));
#endif
	ROUGHNESS = swept_disc ? 0.32 : 0.06;
	SPECULAR = 1.0;
	ALPHA = clamp(opacity+rim*0.12*(swept_disc ? 0.0 : 1.0),0.0,0.98)*rotor_opacity;
}
