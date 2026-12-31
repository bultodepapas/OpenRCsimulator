shader_type spatial;
render_mode cull_disabled;

#include "res://assets/vehicle-paints/mega-stick/satin.gdshaderinc"
#include "res://assets/vehicle-paints/mega-stick/armadura_colors.gdshaderinc"
#include "res://assets/vehicle-paints/mega-stick/ojo_colors.gdshaderinc"

// The rotating axes are the local X axes of the prop and wheel pivots.
uniform mat4 paint_to_pivot;
uniform float diameter;
uniform float mesh_y_min;
uniform int part;
uniform vec3 base_color : source_color;
uniform bool fine_detail;
uniform bool high_detail;
varying vec3 pivot;

bool gear_part() {
	return (part >= 50 && part < 60) || part == 9 || part == 13 || part == 17 || part == 21;
}

void vertex() {
	pivot = (paint_to_pivot * vec4(VERTEX, 1.0)).xyz;
	if (gear_part()) {
		// Detailed batches use linear XPL_plain (0.6 grey) on the strap
		// and fairings. Uncolored compact meshes supply white. Keep the
		// other factory swatches on the pins, seals and brass fittings.
		vec3 delta = abs(COLOR.rgb - vec3(0.6));
		bool plain = max(max(delta.r, delta.g), delta.b) < 0.005;
		COLOR.a = (plain || all(greaterThan(COLOR.rgb, vec3(0.99)))) ? 1.0 : 0.0;
		// Fixed gear. High- and low-wing rigs have different origins and heights.
		pivot.y = (VERTEX.y - mesh_y_min) / max(diameter, 0.0001);
	}
}

void fragment() {
	// V72 uses parts 6–9 and V73 uses 10–13 in the same component order.
	bool vuelo = part >= 10 && part <= 13;
	int component = vuelo ? part - 4 : part;
	vec3 pearl = vuelo ? VUELO_PEARL : PALACIO_IVORY;
	vec3 pink = vuelo ? VUELO_BLUSH : PALACIO_PINK;
	vec3 trim = vuelo ? VUELO_ACCENT : PALACIO_CHAMPAGNE;
	vec3 cyan = vec3(0.02315, 0.3467, 0.41789);
	// Fold the small satin hardware's coat into one highlight on High.
	// Approximate normal-incidence reflectance with sqrt(0.48 * 0.48 + 0.25 * coat).
	SPECULAR = 0.5;
	if (part >= 30) {
		// Collection layers use the same finish index for every pivot.
		int style = part % 10;
		bool bronze = style >= 2 && style <= 4;
		vec3 copper = vec3(0.602, 0.337, 0.164);
		ALBEDO = base_color;
		METALLIC = style >= 1 && style <= 4 ? 0.72 : 0.19;
		ROUGHNESS = high_detail ? 0.21 : 0.31;
		if (part < 40) {
			float t = pivot.x / 0.143;
			float aa = fwidth(t);
			if (style == 3 || style == 4) {
				METALLIC = 0.055;
				if (fine_detail) {
					// Crossed graphite strands fade to their mean before aliasing.
					vec2 weave = pivot.yz * (style == 3 ? 170.0 : 270.0);
					float fade = 1.0 - smoothstep(0.18, 0.6, length(fwidth(weave)));
					float thread = sin(6.28 * (weave.x + weave.y)) * sin(6.28 * (weave.x - weave.y));
					ALBEDO *= 1.0 + 0.47 * thread * fade;
				}
			}
			if (bronze || style >= 5) {
				vec3 ring = bronze ? copper : (style == 5 ? vec3(0.92,0.126,0.068) : vec3(0.88,0.84,0.73));
				ALBEDO = mix(ALBEDO, ring, satin_band(t,0.207,0.027,0.045,aa));
			}
			if (style == 9) {
				vec2 p = pivot.yz / 0.042;
				float star = 0.6 + 0.23 * sin(5.0 * atan(p.y,p.x+1e-6));
				ALBEDO = mix(ALBEDO, vec3(1.0,0.57,0.18), (1.0-smoothstep(star-0.04,star+0.04,length(p)))*step(0.51,t));
			}
		} else if (part >= 70) {
			bool tail = part >= 90;
			float r = length(pivot.yz) / (tail ? 0.02369 : diameter * 0.5);
			float aa = max(fwidth(r), 0.01);
			float tire = smoothstep(0.48-aa, 0.48+aa, r);
			vec3 hub = bronze ? copper : vec3(0.667,0.689,0.711);
			if (fine_detail) { hub *= 1.0-0.46*satin_band(r,0.35,0.014,0.038,aa); }
			if (high_detail) { hub = mix(vec3(0.28),hub,smoothstep(0.09-aa,0.09+aa,r)); }
			ALBEDO = mix(hub,vec3(0.012,0.014,0.018),tire);
			METALLIC *= 1.0-tire;
			ROUGHNESS = mix(ROUGHNESS, 0.756, tire);
			if (tail && r > 1.07) { ALBEDO = hub; METALLIC = 0.43; ROUGHNESS = 0.33; }
		}
	} else if (part == 18) {
		float t = pivot.x / 0.143;
		float aa = fwidth(t);
		vec3 cone = mix(OJO_INDIGO, OJO_WINE, smoothstep(0.29, 0.443, t));
		cone = mix(cone, OJO_GOLD, smoothstep(0.731 - aa, 0.793 + aa, t));
		if (fine_detail) {
			float rings = max(satin_band(t, 0.191, 0.013, 0.029, aa), satin_band(t, 0.239, 0.008, 0.018, aa));
			cone = mix(cone, OJO_BRASS, rings);
			if (high_detail) {
				// Fade the 32 graduations before they alias on a spinning cone.
				float width = length(fwidth(pivot.yz)) / max(length(pivot.yz), 0.001);
				float band = satin_band(t, 0.298, 0.008, 0.016, aa) * (1.0 - smoothstep(0.025, 0.09, width));
				if (band > 0.0) {
					float phase = atan(pivot.z, pivot.y + 1e-7);
					cone = mix(cone, OJO_GOLD, band * smoothstep(0.8, 0.97, cos(32.0 * phase)));
				}
			}
		}
		ALBEDO = cone;
		METALLIC = 0.56;
		SPECULAR = high_detail ? 0.534 : 0.48;
		ROUGHNESS = high_detail ? 0.286 : 0.32;
	} else if (part == 21) {
		ALBEDO = mix(OJO_INDIGO, OJO_WINE, smoothstep(0.39, 0.78, pivot.y));
		if (fine_detail) {
			ALBEDO = mix(ALBEDO, OJO_BRASS, satin_band(pivot.y, 0.405, 0.011, 0.027, fwidth(pivot.y)));
		}
		METALLIC = 0.419;
		SPECULAR = high_detail ? 0.52 : 0.48;
		ROUGHNESS = high_detail ? 0.327 : 0.35;
	} else if (part == 14) {
		float t = pivot.x / 0.143;
		float aa = fwidth(t);
		vec3 cone = mix(base_color, ARM_RED, smoothstep(0.076, 0.55, t));
		if (fine_detail) {
			cone = mix(cone, ARM_GRAPHITE, satin_band(t, 0.148, 0.01, 0.021, aa));
			cone = mix(cone, ARM_BRASS, satin_band(t, 0.179, 0.009, 0.019, aa));
			// Three curved plate edges, anchored to the spinning cone.
			t += 0.057 * cos(3.0 * atan(pivot.z, pivot.y + 1e-7) + 0.34);
		}
		cone = mix(cone, ARM_GRAPHITE, smoothstep(0.519 - aa, 0.548 + aa, t));
		ALBEDO = mix(cone, ARM_GOLD, smoothstep(0.552 - aa, 0.575 + aa, t));
		METALLIC = 0.595;
		ROUGHNESS = high_detail ? 0.254 : 0.29;
	} else if (part == 17) {
		ALBEDO = mix(ARM_STEEL, base_color, smoothstep(0.41, 0.669, pivot.y));
		if (fine_detail) {
			ALBEDO = mix(ALBEDO, ARM_BRASS, satin_band(pivot.y, 0.39, 0.009, 0.022, fwidth(pivot.y)));
		}
		METALLIC = 0.586;
		ROUGHNESS = high_detail ? 0.318 : 0.35;
	} else if (part == 0) {
		float tip = smoothstep(0.085, 0.128, pivot.x);
		float stripe = 1.0 - smoothstep(0.001, 0.004, abs(pivot.x - 0.068));
		ALBEDO = mix(mix(base_color, vec3(0.21953, 0.56471, 0.67244), tip), cyan, stripe);
		METALLIC = 0.18;
		ROUGHNESS = high_detail ? 0.21 : 0.249;
	} else if (component == 6) {
		float t = pivot.x / 0.143;
		float aa = fwidth(t);
		vec3 cone = vuelo ? mix(base_color, pink, smoothstep(0.655, 0.919, t))
			: mix(base_color, pearl, smoothstep(0.697, 0.967, t));
		if (fine_detail) {
			float edge = vuelo ? satin_band(t, 0.64, 0.014, 0.048, aa) : satin_band(t, 0.654, 0.008, 0.032, aa);
			cone = mix(cone, trim, edge);
		}
		float band = vuelo ? satin_band(t, 0.274, 0.058, 0.096, aa) : satin_band(t, 0.25, 0.045, 0.091, aa);
		ALBEDO = mix(cone, vuelo ? VUELO_RIBBON : PALACIO_RIBBON, band);
		SPECULAR = high_detail ? 0.534 : 0.48;
		METALLIC = 0.083;
		ROUGHNESS = high_detail ? 0.272 : 0.32;
	} else if (component == 9) {
		ALBEDO = mix(pearl, base_color, smoothstep(0.12, 0.45, pivot.y));
		if (fine_detail) {
			float stripe = satin_band(pivot.y, 0.376, 0.013, 0.043, fwidth(pivot.y));
			ALBEDO = mix(ALBEDO, trim, 0.78 * stripe);
		}
		METALLIC = 0.32;
		SPECULAR = high_detail ? 0.515 : 0.48;
		ROUGHNESS = high_detail ? 0.34 : 0.38;
	} else {
		// The tail wheel shares this finish with its fork, whose bounds say nothing about the tire.
		// All six rigs have a measured 23.69 mm tailwheel radius.
		bool armor = part == 15 || part == 16;
		bool ojo = part == 19 || part == 20;
		bool tail = part == 20 || part == 16 || part == 4 || part == 5 || component == 8;
		float r = length(pivot.yz) / (tail ? 0.02369 : 0.5 * diameter);
		float aa = max(fwidth(r), 0.012);
		float tire = smoothstep(0.48 - aa, 0.48 + aa, r);
		bool abisal = part == 2 || part == 5;
		bool satin = component == 7 || component == 8;
		// For satin finishes base_color is the area-weighted caster swatch of the
		// combined wheel. Keep the visible rubber distinct from pink metal.
		vec3 rubber = satin ? vec3(0.01764, 0.01521, 0.01938) : base_color;
		vec3 hub = abisal ? vec3(0.03434, 0.06125, 0.08866) : vec3(0.32, 0.34, 0.37);
		vec3 rim = abisal ? cyan : vec3(0.65, 0.68, 0.72);
		if (ojo) {
			rubber = vec3(0.017642, 0.016807, 0.021219);
			hub = mix(OJO_INDIGO, OJO_BRASS, smoothstep(0.096, 0.255, r));
			rim = vec3(0.051269, 0.012286, 0.039546);
			if (fine_detail) {
				float stripe = satin_band(r, 0.862, 0.012, 0.030, aa);
				rubber = mix(rubber, vec3(0.104616, 0.076185, 0.124772), 0.31 * stripe);
			}
		} else if (armor) {
			rubber = vec3(0.01764, 0.01681, 0.02315);
			hub = mix(ARM_GRAPHITE, ARM_BRASS, smoothstep(0.115, 0.254, r));
			rim = ARM_RUBY;
			if (fine_detail) {
				float stripe = satin_band(r, 0.878, 0.012, 0.034, aa);
				rubber = mix(rubber, vec3(0.09531, 0.08022, 0.09531), 0.43 * stripe);
			}
		} else if (satin) {
			hub = mix(pearl, pink, smoothstep(0.115, 0.292, r));
			rim = trim;
			if (fine_detail) {
				float stripe = satin_band(r, 0.876, 0.008, 0.042, aa);
				rubber = mix(rubber, vec3(0.4452, 0.18447, 0.26225), 0.49 * stripe);
			}
		}
		float visibility = 1.0 - smoothstep(0.06, 0.18, aa);
		if ((armor || ojo) && fine_detail) {
			hub = mix(hub, rim, satin_band(r, ojo ? 0.33 : 0.326, 0.011, ojo ? 0.027 : 0.030, aa));
		} else if (fine_detail && visibility > 0.0) {
			hub = mix(hub, rim, visibility * (1.0 - smoothstep(0.02, 0.02 + aa, abs(r - (satin ? 0.322 : 0.39)))));
		}
		float roughness = ojo ? 0.305 : armor ? 0.289 : (satin ? 0.322 : 0.34);
		if (high_detail && visibility > 0.0) {
			float axle = visibility * (1.0 - smoothstep(0.14 - aa, 0.14 + aa, r));
			hub = mix(hub, vec3(0.075, 0.084, 0.099), axle);
			roughness -= 0.12 * axle;
		}
		ALBEDO = mix(hub, rubber, tire);
		METALLIC = (ojo ? 0.59 : armor ? 0.72 : (satin ? 0.116 : (abisal ? 0.13 : 0.57))) * (1.0 - tire);
		if (ojo) {
			SPECULAR = high_detail ? mix(0.516, 0.485, tire) : 0.48;
		} else if (satin) {
			SPECULAR = high_detail ? mix(0.517, 0.486, tire) : 0.48;
		}
		ROUGHNESS = mix(roughness, ojo ? 0.688 : armor ? 0.669 : (satin ? 0.66 : 0.76), tire);
		if (tail && (r > 1.04 || pivot.x < -0.010)) {
			ALBEDO = abisal ? vec3(0.005, 0.021, 0.033) : vec3(0.20, 0.22, 0.25);
			if (ojo) {
				ALBEDO = mix(OJO_INDIGO, OJO_WINE, smoothstep(0.026, 0.07, pivot.y));
				SPECULAR = high_detail ? 0.52 : 0.48;
			} else if (armor) {
				ALBEDO = mix(ARM_STEEL, ARM_RUBY, smoothstep(0.026, 0.07, pivot.y));
			} else if (satin) {
				ALBEDO = mix(pearl, pink, smoothstep(0.026, 0.07, pivot.y));
				SPECULAR = high_detail ? 0.515 : 0.48;
			}
			METALLIC = ojo ? 0.419 : armor ? 0.586 : (satin ? 0.32 : 0.39);
			ROUGHNESS = ojo ? 0.327 : armor ? 0.318 : (satin ? 0.34 : 0.42);
		}
	}
	if (gear_part() && COLOR.a < 0.5) {
		ALBEDO = COLOR.rgb;
		METALLIC = 0.39;
		SPECULAR = 0.5;
		ROUGHNESS = 0.42;
	}
}
