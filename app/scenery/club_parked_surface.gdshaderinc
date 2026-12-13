#include "res://scenery/vertex_color_linear.gdshaderinc"

#include "res://scenery/club_film.gdshaderinc"

#ifdef STIK_WING_PRINT
uniform sampler2D wing_print : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 wing_bounds; // leading edge UV, chord UV, lower and upper height in metres
varying float model_height;
#endif

#ifdef CLUB_PRINT
uniform sampler2D artwork : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float tile_scale;
uniform bool blue_film;
#endif
varying flat float finish_id;
varying flat float scheme;

void vertex() {
	scheme = INSTANCE_CUSTOM.x;
	finish_id = floor(COLOR.a * 8.0 + 0.5);
#ifdef STIK_WING_PRINT
	model_height = VERTEX.y;
#endif
}

void fragment() {
	vec3 paint = COLOR.rgb;
#ifdef STIK_WING_PRINT
	// Restrict the cropped print to the posed wing, clear of the gear and fuselage.
	// Use the source artwork on both faces; the inner panel blends into the red covering.
	float chord = (UV.y - wing_bounds.x) / wing_bounds.y;
	float station = abs(UV.x - 0.5);
	if (model_height >= wing_bounds.z && model_height <= wing_bounds.w &&
			station > 0.045 && chord >= -0.01 && chord <= 1.01) {
		paint = mix(paint, texture(wing_print, vec2(UV.x, chord)).rgb, smoothstep(0.045, 0.072, station));
	}
#endif
	paint = vertex_color_to_linear(paint);
#ifdef CLUB_PRINT
	// Wrap each source tile independently. Derivatives before fract keep a
	// repeat seam from selecting the coarsest mip on the fin and flaps.
	vec2 dx = dFdx(UV2) * tile_scale;
	vec2 dy = dFdy(UV2) * tile_scale;
	if (finish_id <= 4.0) {
		float slot = finish_id - 1.0;
		vec2 tile = vec2(mod(slot, 2.0), floor(slot * 0.5));
		// Leave room for the actual mip footprint at the seam of a 2x2 atlas.
		vec2 texel = vec2(1.0) / vec2(textureSize(artwork, 0));
		vec2 border = min(vec2(0.49), max(texel, abs(dx) + abs(dy)) / tile_scale);
		vec2 uv = (tile + clamp(fract(UV2), border, vec2(1.0) - border)) * tile_scale;
		paint *= textureGrad(artwork, uv, dx, dy).rgb;
	}
#endif
	ROUGHNESS = 0.55;
	if (finish_id == 5.0) {
		float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		paint = mix(paint, vertex_color_to_linear(vec3(0.54, 0.71, 0.78)), rim * rim);
		ROUGHNESS = 0.23;
	} else if (finish_id == 6.0) {
		// Brushed aluminium. Only the outboard panels receive race stripes,
		// clear of the main wheel doors and the underbelly scoop.
		METALLIC = 0.72;
		ROUGHNESS = 0.36;
		if (scheme > 0.25) {
			float d = abs(abs(2.0 * UV.x - 1.0) - 0.65);
			float width = max(0.002, fwidth(d));
			float band = 1.0 - smoothstep(0.056 - width, 0.056 + width, d);
			float line = 1.0 - smoothstep(0.014 - width, 0.014 + width, abs(d - 0.09));
			vec3 dye = scheme < 0.75 ? vec3(0.88, 0.18, 0.10) : vec3(0.02, 0.45, 0.55);
			paint = mix(paint, vertex_color_to_linear(dye), max(band, line));
		}
	} else if (scheme > 0.25 && finish_id != 7.0) {
		float station = abs(2.0 * UV.x - 1.0) + 0.21 * (UV.y - 0.5);
#ifdef CLUB_PRINT
		if (finish_id <= 4.0 || !blue_film) {
			paint = club_film(paint, scheme, station, blue_film);
		}
#else
		paint = club_film(paint, scheme, station, false);
#endif
	}
	ALBEDO = paint;
}
