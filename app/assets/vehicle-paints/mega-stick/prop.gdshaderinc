// The blur observer uses a pivot-local XY annulus with coverage in COLOR.a.
// Keep the same radial gradient through the static, faded and swept phases.
#include "res://assets/vehicle-paints/mega-stick/satin.gdshaderinc"
#include "res://assets/vehicle-paints/mega-stick/armadura_colors.gdshaderinc"
#include "res://assets/vehicle-paints/mega-stick/ojo_colors.gdshaderinc"

uniform mat4 paint_to_pivot;
uniform int part;
uniform vec3 base_color : source_color;
uniform bool fine_detail;
uniform bool high_detail;
#ifdef ROTOR_FADE
uniform bool swept_disc = false;
uniform float rotor_opacity = 1.0;
#endif
varying vec2 blade;

void vertex() {
	blade = (paint_to_pivot * vec4(VERTEX, 1.0)).yz;
#ifdef ROTOR_FADE
	if (swept_disc) {
		blade = VERTEX.xy;
	}
#endif
}

void fragment() {
	float radius = length(blade);
	float r = radius / 0.3302; // All six mounts use the 26-inch prop.
	vec3 blade_color;
	bool vuelo = part == 3;
	bool satin = part == 2 || vuelo;
	if (part >= 6) {
		blade_color = base_color;
		if (part == 8) {
			blade_color = mix(base_color, vec3(0.93,0.846,0.721),smoothstep(0.83,0.87,r));
		}
		if (fine_detail && part == 7) {
			blade_color += vec3(0.067) * satin_band(r,0.88,0.017,0.036,fwidth(r));
		}
	} else if (part == 5) {
		float aa = fwidth(r);
		blade_color = mix(OJO_INDIGO, OJO_WINE, smoothstep(0.46, 0.83, r));
		if (fine_detail) {
			blade_color = mix(blade_color, OJO_BRASS, satin_band(r, 0.754, 0.01, 0.022, aa));
		}
		blade_color = mix(blade_color, base_color, smoothstep(0.902 - aa, 0.945 + aa, r));
		blade_color = mix(vec3(0.19, 0.083, 0.038), blade_color, smoothstep(0.055, 0.078, radius));
	} else if (part == 4) {
		float aa = fwidth(r);
		blade_color = mix(ARM_GRAPHITE, ARM_RUBY, smoothstep(0.307, 0.753, r));
		blade_color = mix(blade_color, ARM_RED, smoothstep(0.712, 0.805, r));
		if (fine_detail) {
			blade_color = mix(blade_color, ARM_BRASS, satin_band(r, 0.778, 0.009, 0.018, aa));
			blade_color = mix(blade_color, ARM_GRAPHITE, satin_band(r, 0.871, 0.013, 0.022, aa));
		}
		blade_color = mix(blade_color, base_color, smoothstep(0.885 - aa, 0.905 + aa, r));
		blade_color = mix(vec3(0.19, 0.083, 0.038), blade_color, smoothstep(0.055, 0.078, radius));
	} else if (part == 1) {
		blade_color = mix(base_color, vec3(0.38643, 0.60383, 0.65837),
				smoothstep(0.58, 0.897, r));
		blade_color = mix(vec3(0.19, 0.083, 0.038), blade_color, smoothstep(0.055, 0.078, radius));
	} else if (satin) {
		// Use radial bands so the stopped blade and swept disc agree at any angle.
		float aa = fwidth(r);
		blade_color = vuelo ? mix(base_color, VUELO_BLUSH, smoothstep(0.479, 0.808, r))
			: mix(base_color, PALACIO_PINK, smoothstep(0.39, 0.885, r));
		if (fine_detail) {
			float edge = vuelo ? satin_band(r, 0.753, 0.019, 0.032, aa) : satin_band(r, 0.795, 0.014, 0.027, aa);
			blade_color = mix(blade_color, vuelo ? VUELO_ACCENT : PALACIO_CHAMPAGNE, edge);
		}
		float band = satin_band(r, vuelo ? 0.83 : 0.859, 0.032, 0.048, aa);
		blade_color = mix(blade_color, vuelo ? VUELO_RIBBON : PALACIO_RIBBON, band);
		blade_color = mix(blade_color, base_color, vuelo ? smoothstep(0.91, 0.965, r) : smoothstep(0.922, 0.974, r));
		blade_color = mix(vec3(0.19, 0.083, 0.038), blade_color, smoothstep(0.055, 0.078, radius));
	} else {
		float aa = max(fwidth(r), 0.004);
		float tip = smoothstep(0.91 - aa, 0.91 + aa, r);
		if (fine_detail) {
			tip = max(tip, (1.0 - smoothstep(0.008, 0.008 + aa, abs(r - 0.868))) * (1.0 - smoothstep(0.008, 0.04, aa)));
		}
		blade_color = mix(base_color, vec3(0.84, 0.82, 0.71), tip);
	}
	ALBEDO = blade_color;
	// Match the 0.202 satin coat at normal incidence without a second
	// specular lobe on the translucent disc. See parts.gdshader.
	SPECULAR = satin ? (high_detail ? 0.53 : 0.48) : 0.5;
	METALLIC = satin ? 0.051 : 0.075;
	ROUGHNESS = high_detail ? (satin ? 0.293 : 0.255) : 0.32;
	if (part == 6) {
		METALLIC = 0.74;
		ROUGHNESS = high_detail ? 0.19 : 0.28;
	} else if (part == 5) {
		METALLIC = 0.277 * smoothstep(0.055, 0.078, radius);
		ROUGHNESS = high_detail ? 0.327 : 0.36;
		SPECULAR = high_detail ? 0.536 : 0.48;
	} else if (part == 4) {
		METALLIC = 0.306 * smoothstep(0.055, 0.078, radius);
		ROUGHNESS = high_detail ? 0.289 : 0.32;
	}
#ifdef ROTOR_FADE
	ALPHA = rotor_opacity * (swept_disc ? COLOR.a : 1.0);
#endif
}
