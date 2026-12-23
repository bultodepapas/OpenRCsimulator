// Local metres. Z runs through the west bend. The face colour tags the
// material, so the complete structure can share one opaque surface.
shader_type spatial;
#include "res://render/world/steady_glow.gdshaderinc"
uniform sampler2D aggregate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 bounds;
uniform vec3 patina : source_color = vec3(0.27, 0.40, 0.395);
uniform vec3 oxide : source_color = vec3(0.72, 0.29, 0.095);
uniform vec3 iron : source_color = vec3(0.19, 0.205, 0.21);
uniform vec3 safety : source_color = vec3(1.0, 0.65, 0.085);
varying vec3 local;
varying flat vec3 face;
varying flat vec3 part;

void vertex() {
	local = VERTEX;
	face = NORMAL;
	part = COLOR.rgb;
}

void fragment() {
	vec3 p = local;
	vec3 span = max(fwidth(p), vec3(0.0005));
	vec2 uv = abs(face.y) > 0.5 ? p.xz : (abs(face.x) > 0.5 ? p.zy : p.xy);
	vec3 grain = texture(aggregate, uv * 0.74).rgb;
	float lightness = dot(grain, vec3(0.21, 0.72, 0.07));
	float wear = OUTPUT_IS_SRGB ? lightness : sqrt(lightness);
	float portal = smoothstep(bounds.z - 1.55, bounds.z, abs(p.z));
	float inside = abs(p.x) < bounds.x - 0.36 && p.y < bounds.y ? 1.0 : 0.0;
	float shade = mix(1.0, 0.30 + 0.65 * portal, max(inside, step(0.5, -face.y)));
	vec3 paint;
	ROUGHNESS = 0.87;
	if (part.r + part.g + part.b > 2.5) {
		paint = vec3(0.86, 0.81, 0.70);
		EMISSION = steady_glow(vec3(1.0, 0.78, 0.46) * 2.0);
	} else if (part.r + part.g > 1.5) {
		// Rubber corner guards, with a battered foot and a steel top plate.
		float band = fract((p.y + (abs(p.x) - bounds.x) * 0.70) * 2.6);
		float stripe = smoothstep(0.23, 0.27, abs(band - 0.5));
		stripe = mix(stripe, 0.5, smoothstep(0.04, 0.2, span.y));
		paint = mix(iron * 0.58, safety, stripe) * (0.66 + 0.55 * wear);
		paint = mix(iron, paint, smoothstep(0.025, 0.04, min(p.y, bounds.y - p.y)));
		shade = 0.9;
	} else if (part.g + part.b > 1.5) {
		paint = safety * (0.69 + 0.45 * wear);
		shade = max(shade, 0.75);
		METALLIC = 0.28;
	} else if (part.r + part.b > 1.5) {
		paint = mix(vec3(0.63, 0.68, 0.64), oxide, smoothstep(0.58, 0.76, 1.0 - wear));
		METALLIC = 0.35;
		ROUGHNESS = 0.51;
	} else if (part.b > 0.5) {
		paint = iron * (0.48 + wear);
		if (face.y < -0.5 && p.y > bounds.y + 0.0005) {
			// Rust collects along each joint of the continuous steel liner.
			float pitch = (bounds.z - 0.08) * 0.25;
			float joint = abs(mod(p.z + pitch * 0.5, pitch) - pitch * 0.5);
			float beam = 1.0 - smoothstep(0.041, 0.052 + span.z, joint);
			float rib = cos(48.0 * p.x) * (1.0 - smoothstep(0.022, 0.072, span.x));
			paint = mix(patina, oxide, beam) * (0.44 + wear);
			shade = 0.70 + 0.16 * portal + 0.11 * rib;
			float pool = 1.0 - smoothstep(0.15, 0.50, length(vec2(max(abs(abs(p.x) - 1.35) - 0.45, 0.0),
				abs(mod(p.z, 1.46) - 0.73))));
			paint += pool * vec3(0.25, 0.15, 0.07);
			EMISSION = steady_glow(paint * (0.055 + 0.16 * beam));
		}
		METALLIC = 0.32;
	} else if (part.g > 0.5) {
		// Corrugation runs across the span. Fade the ribs before they alias.
		float groove = cos(p.z * 56.55) * (1.0 - smoothstep(0.016, 0.066, span.z));
		float seam = abs(fract(3.5 * p.x / bounds.x + 0.5) - 0.5);
		float run = 1.0 - smoothstep(0.025, 0.14, seam);
		float rust = smoothstep(0.31, 0.66, 1.0 - wear + 0.15 * portal + 0.15 * run);
		float crimp = 1.0 - smoothstep(0.008, 0.022 + span.x, seam);
		float sheet = fract(0.618 * floor(3.5 * p.x / bounds.x + 0.5));
		paint = mix(patina, oxide, rust) * (0.16 + wear + 0.21 * sheet + 0.18 * groove);
		paint *= 1.0 - 0.52 * crimp * (1.0 - smoothstep(0.025, 0.085, span.x));
		ROUGHNESS = 0.61 + 0.21 * rust;
		METALLIC = 0.34;
	} else if (part.r > 0.5) {
		// Vertical pilasters carry inset reflective bands.
		paint = mix(patina, oxide, smoothstep(0.42, 0.74, 1.0 - wear));
		if (p.y < bounds.y) {
			float stud = abs(mod(p.y + 0.18, 0.36) - 0.18);
			paint *= 0.85 + 0.17 * abs(face.x);
			paint = mix(paint, safety, 1.0 - smoothstep(0.014, 0.022 + span.y, stud));
			shade = max(shade, 0.62);
		} else {
			paint *= 0.50;
		}
		METALLIC = 0.31;
	} else {
		// Precast block courses with staggered joints and a sunlit bevel.
		vec2 uv_m = vec2(p.z + bounds.z, p.y + 0.03);
		vec2 size = vec2(bounds.z / 3.5, (bounds.y + 0.03) / 6.0);
		uv_m.x += mod(floor(uv_m.y / size.y), 2.0) * 0.5 * size.x;
		vec2 cell = floor(uv_m / size);
		vec2 edge = mod(uv_m + size * 0.5, size) - size * 0.5;
		float tint = fract(cell.y * 0.677 + cell.x * 0.413);
		paint = grain * vec3(1.06, 0.98, 0.89) * (0.75 + 0.32 * tint);
		float mortar = 1.0 - smoothstep(0.002, 0.01 + span.y, min(abs(edge.y), abs(edge.x)));
		float lip = 1.0 - smoothstep(0.002, 0.009 + span.y, abs(edge.y + 0.011));
		paint *= 1.0 + (lip * 0.35 - mortar * 0.73) * (1.0 - smoothstep(0.008, 0.05, max(span.z, span.y)));
		float drip = smoothstep(0.2, 0.7, 1.0 - wear);
		paint *= 1.0 - 0.36 * drip * smoothstep(0.68, 1.8, p.y);
		paint *= mix(vec3(0.39, 0.24, 0.15), vec3(1.0), smoothstep(0.15, 0.9, p.y + 0.28 * wear));
		if (inside > 0.5) {
			float reflector = 1.0 - smoothstep(0.018, 0.025 + span.y, abs(p.y - 1.075));
			paint = mix(paint, safety, reflector * 0.8);
			shade += 0.45 * smoothstep(0.42, bounds.y, p.y) * (0.56 - 0.44 * cos(p.z * 4.304));
			EMISSION = steady_glow(paint * (0.04 + 0.25 * reflector));
		}
	}
	ALBEDO = paint * shade;
}
