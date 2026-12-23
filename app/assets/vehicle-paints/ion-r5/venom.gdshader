shader_type spatial;
render_mode specular_schlick_ggx;
#include "res://render/world/steady_glow.gdshaderinc"

// Prism Venom. Project in local millimetres so gold stays on the moving bells.
uniform int part; // 0 opal, 1 polished gold, 2 satin gold, 3 pack end cap, 4 lens
uniform bool fine_detail = true;
varying vec3 mm;

void vertex() {
	mm = VERTEX * 1000.0;
}

float line(float d, float half_width) {
	float aa = max(0.5 * fwidth(d), 0.01);
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(d));
}

float facet_id(vec2 id) {
	vec3 p = fract(id.xyx * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normalize(NORMAL));
	float edge = 1.0 - clamp(dot(VIEW, normalize(NORMAL)), 0.0, 1.0);
	vec3 paint;
	if (part == 0) {
		// Four geodes split along the arm axes. A skewed triangular mosaic
		// catches a different spectral flash in every shard as the view changes.
		vec2 arm = vec2(abs(mm.x) + abs(mm.z), abs(mm.x) - abs(mm.z)) * 0.707107;
		vec2 p = vec2(arm.x * 0.16, arm.y * 0.31);
		p.x += 0.43 * p.y;
		float face = step(1.0, fract(p.x) + fract(p.y));
		float seed = facet_id(floor(p) + vec2(face * 0.5, sign(mm.x) * 7.0));
		float flash = 0.5 + 0.5 * cos(6.283185 * (seed + dot(ray, vec3(0.29, 0.42, 0.21))));
		vec3 jewel = mix(vec3(0.22, 0.025, 0.99), vec3(0.005, 0.99, 0.91), flash);
		jewel = mix(jewel, vec3(1.0, 0.045, 0.52), smoothstep(0.62, 0.92, seed));
		float distance_mm = abs(arm.y) - 2.3 - 0.9 * sin(arm.x * 0.32);
		float vein = line(distance_mm, 0.24);
		paint = mix(jewel * (0.28 + 0.68 * flash), vec3(1.0, 0.86, 0.38), vein);
		if (fine_detail) {
			vec3 cut = abs(fract(vec3(p, p.x + p.y)) - 0.5);
			float seam = max(cut.x, max(cut.y, cut.z));
			float footprint = max(fwidth(p.x), fwidth(p.y));
			float glint = smoothstep(0.46, 0.5, seam) * (1.0 - smoothstep(0.06, 0.4, footprint));
			paint += glint * flash * vec3(0.64, 0.9, 1.0);
		}
		float fade = smoothstep(0.6, 1.8, fwidth(p.x) + fwidth(p.y));
		paint = mix(paint, vec3(0.23, 0.42, 0.83), fade);
		EMISSION = daylight_lift(paint * 0.35);
		ROUGHNESS = mix(0.33, 0.1, flash);
		METALLIC = 0.35;
		CLEARCOAT = 0.9;
		CLEARCOAT_ROUGHNESS = 0.08;
	} else if (part == 3) {
		// Slit pupil in a luminous iris, only on the pack's black end panel.
		vec2 eye = vec2(mm.x, mm.y - 34.4);
		float r = length(eye);
		float lid = abs(eye.y) + 0.047 * eye.x * eye.x;
		float panel = step(mm.z, -34.5);
		float mask = panel * (1.0 - smoothstep(7.0, 7.45, lid));
		float pupil = smoothstep(1.5, 2.0, abs(eye.x) + 0.037 * eye.y * eye.y);
		float iris = 1.0 - smoothstep(6.2, 6.65, r);
		vec3 glow = mix(vec3(0.001, 0.68, 0.44), vec3(1.0, 0.45, 0.004), iris) * pupil;
		if (fine_detail) {
			float angle = atan(eye.y, eye.x + 0.0001);
			glow *= 0.84 + 0.42 * cos(angle * 31.0 + r) * (1.0 - smoothstep(0.18, 0.58, fwidth(r)));
		}
		glow += vec3(0.95) * (1.0 - smoothstep(0.6, 1.1, length(eye - vec2(2.1, 3.4))));
		paint = mix(vec3(0.026, 0.008, 0.064), glow, mask);
		float outline = line(lid - 8.35, 0.32) * panel * (1.0 - smoothstep(12.5, 13.5, abs(eye.x)));
		EMISSION = steady_glow(glow * mask * 0.8 + vec3(0.16, 1.0, 0.52) * outline);
		ROUGHNESS = mix(0.46, 0.12, mask);
	} else if (part == 4) {
		// A second, violet iris inside the camera's tilted lens.
		vec2 uv = vec2(mm.x, (mm.y - 17.0) * 0.59 + (mm.z + 46.3) * 0.81);
		float r = length(uv);
		float halo = line(r - 3.2, 0.32);
		vec3 lens = mix(vec3(0.006, 0.002, 0.036), vec3(0.46, 0.014, 1.0), smoothstep(0.7, 3.8, r));
		paint = mix(lens, vec3(0.04, 0.96, 0.99), halo);
		EMISSION = steady_glow(paint * 0.28);
		SPECULAR = 0.62;
		ROUGHNESS = 0.08;
	} else {
		// Compatibility has no sky probe in flight. Use a view-dependent
		// horizon in the lit gold finish, keeping the native specular lobe.
		float satin = part == 2 ? 1.0 : 0.0;
		paint = mix(vec3(1.0, 0.49, 0.025), vec3(1.0, 0.58, 0.052), satin);
		if (OUTPUT_IS_SRGB) {
			float band = 1.0 - smoothstep(0.0, 0.18 + satin * 0.2, abs(ray.y - 0.16));
			paint *= 0.51 + 0.32 * ray.y + 0.8 * band + 0.28 * edge;
		}
		METALLIC = OUTPUT_IS_SRGB ? 0.58 : 0.94;
		ROUGHNESS = mix(0.117, 0.29, satin);
	}
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(max(paint, vec3(0.0))) : paint;
}
