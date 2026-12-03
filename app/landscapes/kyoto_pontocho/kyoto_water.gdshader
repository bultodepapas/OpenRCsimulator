shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float sim_clock;
uniform sampler2D gravel : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool fine_ripples = true;
varying vec2 river_xz;

void vertex() {
	river_xz = VERTEX.xz;
}

float lattice(vec2 cell) {
	vec3 h = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

// Gradient of a smoothly interpolated height field. Advection of several scales
// breaks up the specular pattern into short crests instead of parallel stripes.
vec2 eddies(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = lattice(i);
	float b = lattice(i + vec2(1.0, 0.0));
	float c = lattice(i + vec2(0.0, 1.0));
	float d = lattice(i + vec2(1.0));
	return 6.0 * f * (1.0 - f) * vec2(mix(b - a, d - c, u.y), mix(c - a, d - b, u.x));
}

void fragment() {
	vec2 p = river_xz;
	float t = sim_clock;
	float fade = smoothstep(0.0, 3.0, UV.x);
	vec2 bend = eddies(p * 0.11);
	vec2 slope = 0.022 * eddies(p * vec2(0.62, 0.24) + 0.71 * bend + vec2(t * 0.28, 0.0));
	if (fine_ripples) {
		slope += 0.016 * eddies(p * vec2(1.52, 0.92) - 0.33 * bend + vec2(t * 0.61, t * 0.08));
		// Coarse folds carry into the distance. Skip unresolved short ripples at grazing angles.
		float footprint = max(length(dFdx(p)), length(dFdy(p)));
		float detail = 1.0 - smoothstep(0.12, 0.62, footprint);
		if (detail > 0.0) {
			slope += detail * 0.022 * eddies(p * vec2(4.0, 2.1) + bend + vec2(t * 1.2, 0.0));
		}
	}
	vec3 surface_normal = normalize(vec3(slope.x, 1.0, slope.y));
	NORMAL = normalize(mat3(VIEW_MATRIX) * surface_normal);
	float current = clamp(0.50 + 0.33 * eddies(p * vec2(0.019, 0.064)).x, 0.0, 1.0);
	ALBEDO = mix(vec3(0.094, 0.17, 0.145), vec3(0.155, 0.235, 0.19), current);
	vec2 bed_uv = p * 0.39 + surface_normal.xz * 0.35;
	vec2 bed_dx = dFdx(bed_uv);
	vec2 bed_dy = dFdy(bed_uv);
	if (UV.x < 8.0) {
		vec3 bed = textureGrad(gravel, bed_uv, bed_dx, bed_dy).rgb;
		float shoal = (1.0 - smoothstep(0.3, 8.0, UV.x)) * (0.78 + 0.14 * bend.x);
		ALBEDO = mix(ALBEDO, bed * vec3(0.59, 0.69, 0.52), shoal);
	}
	// Short bands of broken surface water follow the three visible transverse riffles.
	float riffle_axis = min(abs(p.x - 89.0 + 0.10 * (p.y + 40.0)),
			min(abs(p.x + 195.0 + 0.20 * (p.y + 70.0)), abs(p.x - 379.0)));
	float riffle = (1.0 - smoothstep(0.35, 2.25, riffle_axis + 0.25 * bend.x)) * fade;
	if (riffle > 0.0) {
		float flecks = clamp(0.30 + slope.y * 8.0, 0.05, 0.85);
		if (fine_ripples) {
			flecks = clamp(0.30 + 0.40 * eddies(p * vec2(3.2, 1.8) + vec2(t * 0.54, 0.0)).y, 0.05, 0.85);
		}
		ALBEDO = mix(ALBEDO, vec3(0.48, 0.53, 0.46), riffle * flecks);
	}
	ROUGHNESS = mix(0.36, 0.22, fade) + 0.03 * current + riffle * 0.22;
	SPECULAR = 0.53;
}
