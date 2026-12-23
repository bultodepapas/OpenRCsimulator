// TPD-12d: canopy, lines and figure of one toy. Every vertex reads its place from a texture that Blender's cloth
// simulation filled (tools/toy_parachute/), and blends the two nearest rows. One material per toy serves all its meshes.
// UV2.x = texture column. UV2.y = 0 cloth, -1 or +1 the two sides of a line, 2 figure.
// COLOR (figure) = primary tint, secondary tint, lens, lamp number / 4.
shader_type spatial;
render_mode cull_disabled;

#include "res://render/world/engine_srgb.gdshaderinc"

uniform sampler2D shapes : filter_nearest, repeat_disable; // place; alpha = open sky on the outer side
uniform sampler2D normals : filter_nearest, repeat_disable; // direction; alpha = open sky on the inner side
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 primary : source_color = vec4(1.0);
uniform vec4 secondary : source_color = vec4(1.0);
uniform vec3 cloth_rows = vec3(11.0, 11.0, 0.0); // first row, second row, share of the second
uniform vec3 figure_rows = vec3(32.0, 32.0, 0.0);
uniform float size = 0.55; // canopy diameter; the figure keeps its own size
uniform float cloth_y = 0.0225; // height of the cloth's origin: the hands in the air, the surface after landing
uniform float line_floor = -10.0; // slack lines rest here
uniform vec3 tow = vec3(0.0); // how far the figure's swing carries the lower line ends
uniform int riser_column = 0;
uniform vec3 lamps = vec3(0.0); // right, left and top lamp fitted
uniform vec3 lamp_light = vec3(0.0); // linear, already divided by exposure
uniform float lamp_min_px = 0.0;
uniform vec3 lantern = vec3(0.0); // linear light that the lantern throws into the cloth
uniform vec3 hem_lights = vec3(0.0); // linear light of the small lamps sewn round the hem

uniform vec4 beacon = vec4(0.0); // linear light of the blinking beacon on cloth and figure; alpha = strength of the flash

const float LINE_WIDTH = 0.0011;
const float LINE_SHOWS_PX = 30.0; // canopy size where thin lines have faded out, and where they are complete
const float LINE_FULL_PX = 90.0;
const float LENS_R = 0.0036;
const float HEM_LAMPS = 3.0; // in each of the eight panels
const float HEM_LAMP_R = 0.009;
const float HEM_HALO_R = 0.038; // the cloth that each one lights round itself
const vec2 PANEL_M = vec2(0.39, 0.60); // one panel's width at the hem and its length, for a canopy of 1 m
const float GLOW_R = 0.013; // a lens spread wider than this gets dimmer, like the aircraft's lamps

varying flat int kind; // 0 cloth, 1 line, 2 figure
varying vec2 sky;
varying float lens;

vec3 place(int column, vec3 rows) {
	return mix(texelFetch(shapes, ivec2(column, int(rows.x)), 0).xyz, texelFetch(shapes, ivec2(column, int(rows.y)), 0).xyz, rows.z);
}

vec3 line_point(int column, float along, int side) {
	vec3 p = (place(riser_column + side, figure_rows) + tow) * (1.0 - along) + vec3(0.0, cloth_y * along, 0.0)
		+ place(column, cloth_rows) * size;
	return vec3(p.x, max(p.y, line_floor), p.z);
}

float metres_per_pixel(mat4 model_view, mat4 projection, vec3 p, float height) {
	float depth = projection[3][3] == 0.0 ? max(-(model_view * vec4(p, 1.0)).z, 0.001) : 1.0;
	return 2.0 * depth / (height * abs(projection[1][1]));
}

void vertex() {
	int column = int(UV2.x + 0.5);
	lens = 0.0;
	sky = vec2(1.0);
	if (UV2.y > 1.5) {
		kind = 2;
		VERTEX = place(column, figure_rows);
		NORMAL = normalize(mix(texelFetch(normals, ivec2(column, int(figure_rows.x)), 0).xyz,
			texelFetch(normals, ivec2(column, int(figure_rows.y)), 0).xyz, figure_rows.z) - 0.5);
		int lamp = int(COLOR.a * 4.0 + 0.5) - 1;
		if (lamp >= 0) {
			if (lamps[lamp] < 0.5) {
				VERTEX = vec3(0.0); // not fitted: folded away inside the body
			} else if (COLOR.b > 0.5) {
				float radius = LENS_R;
				if (!IN_SHADOW_PASS) {
					radius = max(LENS_R, 0.5 * lamp_min_px * metres_per_pixel(MODELVIEW_MATRIX, PROJECTION_MATRIX, VERTEX, VIEWPORT_SIZE.y));
				}
				VERTEX += NORMAL * (radius - LENS_R);
				lens = min(1.0, (GLOW_R * GLOW_R) / (radius * radius));
			}
		}
	} else if (abs(UV2.y) > 0.5) {
		kind = 1;
		// Lines never cast a shadow. All their corners meet in one point there.
		VERTEX = vec3(0.0);
		if (!IN_SHADOW_PASS) {
			int side = (int(UV.x + 0.5) + 1) % 8 < 4 ? 0 : 1;
			float step_along = UV.y < 0.9 ? 0.25 : -0.25;
			vec3 p = line_point(column, UV.y, side);
			vec3 along = (line_point(column + (step_along > 0.0 ? 1 : -1), UV.y + step_along, side) - p) * sign(step_along);
			mat3 turn = mat3(MODELVIEW_MATRIX);
			vec3 to_eye = PROJECTION_MATRIX[3][3] == 0.0 ? -(MODELVIEW_MATRIX * vec4(p, 1.0)).xyz : vec3(0.0, 0.0, 1.0);
			to_eye = normalize(to_eye * turn); // the toy is never scaled, so the transpose is the inverse
			vec3 across = cross(along, to_eye);
			across /= max(length(across), 1.0e-6);
			float pixel = metres_per_pixel(MODELVIEW_MATRIX, PROJECTION_MATRIX, p, VIEWPORT_SIZE.y);
			float width = max(LINE_WIDTH, pixel * smoothstep(LINE_SHOWS_PX, LINE_FULL_PX, size / pixel));
			VERTEX = p + across * (0.5 * width * UV2.y);
			NORMAL = normalize(to_eye + vec3(0.0, 0.6, 0.0));
		}
	} else {
		kind = 0;
		ivec2 a = ivec2(column, int(cloth_rows.x));
		ivec2 b = ivec2(column, int(cloth_rows.y));
		vec4 pa = texelFetch(shapes, a, 0);
		vec4 pb = texelFetch(shapes, b, 0);
		vec4 na = texelFetch(normals, a, 0);
		vec4 nb = texelFetch(normals, b, 0);
		VERTEX = mix(pa.xyz, pb.xyz, cloth_rows.z) * size + vec3(0.0, cloth_y, 0.0);
		NORMAL = normalize(mix(na.xyz, nb.xyz, cloth_rows.z) - 0.5 + vec3(0.0, 1.0e-4, 0.0));
		sky = mix(vec2(pa.w, na.w), vec2(pb.w, nb.w), cloth_rows.z);
	}
}

void fragment() {
	if (kind == 0) {
		// Fade the stitches before they shimmer, and average the panels where even they are smaller than a pixel.
		float footprint = fwidth(UV.x);
		float panel = mix(mod(floor(UV.x), 2.0), 0.5, smoothstep(0.35, 1.2, footprint));
		float seam = abs(fract(UV.x + 0.5) - 0.5);
		float thread = (1.0 - smoothstep(0.010, 0.026, seam)) * (1.0 - smoothstep(0.012, 0.10, footprint));
		float hem = smoothstep(0.940, 0.952, UV.y) * (1.0 - smoothstep(0.02, 0.10, fwidth(UV.y)));
		float vent = 1.0 - smoothstep(0.055, 0.065, UV.y);
		vec3 cloth = mix(primary.rgb, secondary.rgb, panel);
		cloth = mix(cloth, secondary.rgb, max(hem, vent) * 0.85) * (1.0 - 0.30 * thread);
		float open_sky = FRONT_FACING ? sky.x : sky.y;
		ALBEDO = cloth * mix(0.45, 1.0, open_sky);
		BACKLIGHT = cloth * 0.42; // thin nylon against the sun
		ROUGHNESS = 0.78;
		SPECULAR = 0.35;
		float lit = mix(1.0, 0.45, smoothstep(0.15, 1.0, UV.y)) * (FRONT_FACING ? 0.70 : 1.0);
		vec3 glow = lantern * (cloth + 0.04) * lit;
		// Part of it leaves every fabric in its own colour, or a red flash would vanish on blue cloth. The steady glow
		// steps back, so the colour stays pure.
		glow = glow * (1.0 - 0.75 * beacon.a) + beacon.rgb * (0.4 + 0.6 * cloth) * lit;
		if (hem_lights.r > 0.0) {
			// A lamp smaller than a pixel spreads over it and gets dimmer, so the ring neither flickers nor grows.
			vec2 off = vec2((fract(UV.x * HEM_LAMPS) - 0.5) / HEM_LAMPS, UV.y - 0.965) * PANEL_M * size;
			float pixel = length(fwidth(UV) * PANEL_M) * size;
			float radius = max(HEM_LAMP_R, 0.8 * pixel);
			float away = length(off);
			float lamp = (1.0 - smoothstep(0.6 * radius, radius, away)) * min(1.0, GLOW_R * GLOW_R / (radius * radius));
			float halo = exp(-away * away / (HEM_HALO_R * HEM_HALO_R)) * (1.0 - smoothstep(0.5, 2.0, pixel / HEM_HALO_R));
			glow += hem_lights * (lamp + 0.30 * halo * cloth);
		}
		EMISSION = encode_lit_for_engine(glow);
	} else if (kind == 1) {
		ALBEDO = vec3(0.80, 0.80, 0.76);
		ROUGHNESS = 0.9;
	} else {
		vec4 paint = texture(atlas, UV);
		// Alpha 0 swaps the two player colours: helmet stripe and cuffs.
		vec3 suit = mix(secondary.rgb, primary.rgb, paint.a);
		vec3 hat = mix(primary.rgb, secondary.rgb, paint.a);
		ALBEDO = paint.rgb * (suit * COLOR.r + hat * COLOR.g + vec3(max(0.0, 1.0 - COLOR.r - COLOR.g)));
		ROUGHNESS = 0.42;
		SPECULAR = 0.45;
		EMISSION = encode_lit_for_engine(beacon.rgb * 0.5 * ALBEDO);
		if (lens > 0.0) {
			ALBEDO = vec3(0.55);
			EMISSION = encode_lit_for_engine(lamp_light * lens * (0.65 + 0.35 * max(dot(NORMAL, VIEW), 0.0)));
		}
	}
}
