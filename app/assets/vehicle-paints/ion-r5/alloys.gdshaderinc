// ION R5. Local millimetres keep machining marks on the rotating bells and blades.
uniform int part;
uniform bool fine_detail = true;
#ifdef CHROME_ROTOR
uniform float rotor_opacity = 1.0;
uniform bool swept_disc = false;
#else
uniform sampler2D brushing : filter_linear_mipmap_anisotropic, repeat_enable;
#endif

varying vec3 mm;
varying vec3 local_normal;

void vertex() {
	mm = VERTEX * 1000.0;
	local_normal = NORMAL;
}

// Linear reflectance and perceptual roughness. Copper trim, bronze housings,
// aluminum facing bonded to the carbon plates, turned steel and foil wrap.
const vec4 COPPER = vec4(0.94, 0.36, 0.19, 0.19);
const vec4 BRONZE = vec4(0.50, 0.295, 0.118, 0.31);
const vec4 ALUMINUM = vec4(0.83, 0.87, 0.91, 0.34);
const vec4 STEEL = vec4(0.54, 0.58, 0.63, 0.23);
const vec4 CHROME = vec4(0.58, 0.62, 0.68, 0.085);

float band(float distance_mm, float width_mm) {
	float feather = max(0.5 * fwidth(distance_mm), 0.005);
	return 1.0 - smoothstep(width_mm - feather, width_mm + feather, abs(distance_mm));
}

// Compatibility scenes can have no reflection probe. Approximate the sky,
// dark horizon and ground bounce through lit colour, so night stays dark.
vec3 sky_fill(vec3 ray, float rough) {
	float w = rough * rough + 0.012;
	float sky = smoothstep(-w, w, ray.y - 0.025);
	vec3 ground = mix(vec3(0.68, 0.57, 0.46), vec3(0.095), smoothstep(-0.7, 0.0, ray.y));
	vec3 dome = mix(vec3(1.35, 1.39, 1.43), vec3(0.37, 0.41, 0.47), smoothstep(0.02, 0.87, ray.y));
	float rim = 1.0 - smoothstep(0.0, w + 0.09, abs(dot(ray, normalize(vec3(0.48, 0.29, -0.83)))));
	return mix(mix(ground, dome, sky) + rim * (0.65 - rough), vec3(0.65), rough);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec4 finish = CHROME;
	float metal = 1.0;
#ifdef CHROME_ROTOR
	if (swept_disc) {
		finish.a = 0.34;
	} else if (fine_detail) {
		// Concentric polishing traces on the metalized skin, filtered at distance.
		float radius = length(mm.xz);
		float resolved = 1.0 - smoothstep(0.035, 0.17, fwidth(radius));
		finish.a += resolved * (0.016 * sin(radius * 19.0) + 0.009 * sin(radius * 37.1));
	}
	ALPHA = rotor_opacity * (swept_disc ? COLOR.a : 1.0);
#else
	finish = part == 1 ? COPPER : (part == 2 ? BRONZE : (part == 3 ? ALUMINUM : STEEL));
	vec2 grain = vec2(mm.z + mm.x, mm.y);
	if (part == 3) {
		// The four arms run diagonally in the XZ plane.
		vec2 arm = abs(mm.xz);
		grain = vec2(arm.x + arm.y, arm.x - arm.y) * 0.707107;
		float station = grain.x;
		float inlay = max(band(station - 81.0, 1.25), band(station - 77.8, 0.36));
		finish = mix(finish, vec4(0.026, 0.056, 0.057, 0.4), band(grain.y, 1.05));
		finish = mix(finish, COPPER, max(inlay, band(abs(grain.y) - 1.35, 0.21)));
	} else if (part == 5) {
		// Heat-shrink over foil. Twin copper chevrons wrap the pack from top to sides.
		float across = abs(mm.x) + max(46.0 - mm.y, 0.0);
		float line = mm.z + 29.0 - across * 0.48;
		float foil = max(band(line, 1.8), band(line - 3.6, 0.42));
		foil = max(foil, band(mm.z - 34.8, 0.75));
		finish = mix(vec4(0.009, 0.078, 0.081, 0.26), COPPER, foil);
		metal = mix(0.21, 0.94, foil);
		CLEARCOAT = 0.55;
		CLEARCOAT_ROUGHNESS = 0.17;
		grain = vec2(mm.z, across);
	} else if (part == 6) {
		// Copper hot stamp on the pack end cap. The other molded parts share
		// its plastic, so restrict the winged hexagon to the front panel.
		vec2 q = abs(vec2(mm.x, mm.y - 34.4));
		float hex = max(q.x, dot(q, vec2(0.5, 0.8660254)));
		float wings = band(q.y, 0.55) * band(q.x - 10.2, 3.8);
		wings = max(wings, band(q.y - 2.25, 0.42) * band(q.x - 9.0, 2.6));
		float mark = max(wings, max(band(hex - 4.8, 0.48), band(hex, 1.75)));
		metal = mark * step(mm.z, -34.5) * step(q.x, 15.0) * step(q.y, 9.0);
		finish = mix(vec4(0.011, 0.016, 0.021, 0.45), COPPER, metal);
		grain = mm.xy;
	} else if (abs(local_normal.y) > 0.7) {
		grain = vec2(mm.x, length(mm.xz));
	}
	if (fine_detail && part != 6) {
		// Metal009 has horizontal striations. A second, skewed pass picks out
		// sparse cross-grain scuffs. Mips suppress the grooves at flight scale.
		float lines = texture(brushing, grain / vec2(69.0, 37.0)).r - 0.469;
		float scuff = texture(brushing, (grain + vec2(0.0, grain.x * 0.21)) / 53.0).r;
		float scratch = smoothstep(0.516, 0.605, scuff);
		float strength = part == 3 ? 1.0 : (part == 5 ? 0.18 : 0.52);
		float relief = (lines + 0.045 * scratch) * strength;
		finish.a += relief * 1.5;
		finish.rgb *= 1.0 + relief * 0.84;
		// Perturb along the projected cross-grain direction without UV tangents.
		vec3 axis = dFdx(VERTEX) * dFdx(grain.y) + dFdy(VERTEX) * dFdy(grain.y);
		n = normalize(n + axis * inversesqrt(max(dot(axis, axis), 1e-18)) * relief * 0.43);
	}
#endif
	NORMAL = n;
	ROUGHNESS = clamp(finish.a, 0.06, 0.65);
	METALLIC = metal;
	ALBEDO = finish.rgb;
	if (OUTPUT_IS_SRGB) {
		vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n);
		ALBEDO = sqrt(finish.rgb) * mix(vec3(1.0), sky_fill(ray, ROUGHNESS), metal);
		METALLIC *= 0.65;
#ifndef CHROME_ROTOR
		if (part == 6) {
			// Foil on matte plastic retains a broad return under the pack overhang.
			ALBEDO = mix(ALBEDO, sqrt(COPPER.rgb), metal * 0.8);
			METALLIC *= 0.48;
		} else {
			ALBEDO *= part == 3 ? 0.72 : 0.95;
		}
#endif
	}
}
