// Sprint 460 · Latón Remachado. Original plate layout in millimetres.
// RGB is linear reflectance. The fourth channel is perceptual roughness.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform mat4 paint_to_model;
uniform int part;
uniform bool fine_detail = true;
uniform sampler2D brushing : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 mm;
varying vec3 local_normal;

const vec4 BRASS = vec4(0.91, 0.485, 0.105, 0.275);
const vec4 ALUMINIUM = vec4(0.78, 0.83, 0.88, 0.385);
const vec4 STAINLESS = vec4(0.54, 0.60, 0.66, 0.15);
const vec4 BRONZE = vec4(0.46, 0.17, 0.052, 0.32);
const vec4 BLUED = vec4(0.017, 0.038, 0.051, 0.285);
const vec4 IVORY = vec4(0.99, 0.91, 0.68, 0.32);

void vertex() {
	mm = (paint_to_model * vec4(VERTEX, 1.0)).xyz * 1000.0;
	local_normal = NORMAL;
}

float inside(float distance_mm, float radius, float aa) {
	return 1.0 - smoothstep(radius-aa, radius+aa, distance_mm);
}

// Deck rows run down both edges of each joint. Omit the end fasteners
// on the short edges to leave the corners clear.
vec2 deck_head(vec2 p, vec2 cell) {
	vec2 side = step(vec2(0.0), cell)*2.0-1.0;
	vec2 along = vec2(mod(p.x, 12.0)-6.0, cell.y-side.y*3.2);
	vec2 across = vec2(cell.x-side.x*3.2, mod(p.y-6.0, 12.0)-6.0);
	return abs(cell.y) < 6.0 || dot(along, along) < dot(across, across) ? along : across;
}

// Follow the stainless rub rail and chine in tools/boat/build.py section().
// Only the joints lean. Measure each head in the unsheared side plane.
vec2 flank_head(vec2 p, float joint, float height) {
	float top = 0.40*height + 3.2;
	float bottom = height - 3.2;
	float row = p.y < 0.70*height ? top : bottom;
	float dy = p.y-row;
	vec2 along = vec2(mod(p.x-0.48*dy, 12.0)-6.0, dy);
	float inner = mix(top, bottom, p.y < 0.70*height ? 0.3333 : 0.6667);
	float offset = joint < 0.0 ? -3.2 : 3.2;
	vec2 across = vec2(joint-offset-0.48*(p.y-inner), p.y-inner);
	return bottom-top < 16.0 || dot(along, along) < dot(across, across) ? along : across;
}

void fragment() {
	float s = 147.2-mm.z;
	float x = mm.x;
	float t = s/460.0;
	float drop = 36.0 + 6.0*t - mm.y;
	float height = 48.068 + 6.0*t - 45.068*t*t*t*t;
	bool gold = COLOR.r > 0.65 && COLOR.b < 0.45;
	bool bright = COLOR.r > 0.65 && COLOR.b > 0.65;
	bool trim = COLOR.r < 0.25 && COLOR.g > 0.38;
	bool hatch = part == 2;
	bool flank = part == 1 && abs(local_normal.y) < 0.6 && drop > 4.0 && s > -0.04;
	// Exclude the raised number plates and the separate transom hardware.
	bool plating = gold && (hatch || part == 1);
	vec4 metal = bright ? ALUMINIUM : (trim ? BRASS : BLUED);
	float conductor = bright || trim ? 0.85 : 0.44;
	if (gold) {
		metal = BRASS;
		conductor = 0.86;
	}
	if (part == 1 && bright) {
		bool numeral = (s < 60.0 && mm.y < 14.0) || (abs(s-348.2) < 12.0 && abs(x) < 18.0);
		metal = numeral ? IVORY : STAINLESS;
		conductor = numeral ? 0.14 : 0.93;
	}
	if (hatch && bright) {
		metal = STAINLESS;
	}
	// Scarf joints lean forward on the flanks. Mirror the deck about its spine.
	vec2 pitch = vec2(hatch ? 60.0 : 84.0, 48.0);
	vec2 p = flank ? vec2(s+0.48*drop+8.0, drop) : vec2(s+7.0, x+24.0);
	vec2 cell = mod(p+pitch*0.5, pitch)-pitch*0.5;
	vec2 scale = max(fwidth(p), vec2(0.01));
	float aa = 0.5*max(scale.x, scale.y);
	float close_up = 1.0-smoothstep(0.55, 2.0, aa);
	vec3 n = normalize(NORMAL);
	if (plating) {
		float sheet = floor(p.x/pitch.x);
		// Silver engine bay cheeks and a contrasting nose cap. The lid keeps
		// a central polished spine with two hairline bronze inlays.
		if (flank) {
			if (sheet == 2.0 || sheet >= 5.0) {
				metal = ALUMINIUM;
			} else if (drop < 0.28*height) {
				metal = BRONZE;
			}
		} else {
			metal = mix(metal, ALUMINIUM, inside(abs(x), 13.5, aa));
			metal = mix(metal, BLUED, inside(abs(x), 7.0, aa));
			metal = mix(metal, BRASS, inside(abs(x), 4.5, aa));
			if (hatch) {
				metal = mix(metal, BRONZE, inside(abs(abs(x)-15.0), 0.8, aa));
			}
		}
		// Small changes in rolled sheet tone and softness across butt joints.
		float alternate = mod(sheet + (flank ? 0.0 : floor(p.y/pitch.y)), 2.0);
		metal.rgb *= 0.915 + 0.085*alternate;
		metal.a += 0.035*alternate;
		float gap = flank ? abs(cell.x) : min(abs(cell.x), abs(cell.y));
		metal.rgb *= 1.0-close_up*(0.62*inside(gap, 0.25, aa)+0.12*inside(gap, 1.2, aa));
		if (fine_detail) {
			float grain = texture(brushing, p/vec2(74.0, 32.0)).r-0.469;
			metal.a += 1.3*grain;
			metal.rgb *= 1.0 + grain*1.15;
		}
		// Dark compression ring and a domed steel head. Project the analytic
		// slope onto the actual surface, including the curved bow and hatch.
		vec2 delta = flank ? flank_head(p, cell.x, height) : deck_head(p, cell);
		float visibility = flank ? smoothstep(15.0, 21.0, height) : 1.0;
		float r = length(delta);
		float head = inside(r, 1.24, aa)*close_up*visibility;
		metal.rgb *= 1.0-0.74*inside(r, 1.62, aa)*close_up*visibility;
		metal = mix(metal, STAINLESS, head);
		if (fine_detail) {
			vec3 u = vec3(0.0, 0.0, -1.0);
			vec3 v = flank ? vec3(0.0, -1.0, 0.0) : vec3(1.0, 0.0, 0.0);
			vec3 slope = mat3(VIEW_MATRIX * MODEL_MATRIX) * (delta.x*u + delta.y*v);
			n = normalize(n + 0.78*head*(slope-n*dot(n, slope)));
		}
	}
	NORMAL = n;
	ALBEDO = metal.rgb;
	METALLIC = OUTPUT_IS_SRGB ? conductor*0.65 : conductor;
	ROUGHNESS = clamp(metal.a, 0.105, 0.6);
}
