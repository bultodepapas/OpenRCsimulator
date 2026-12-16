extends SceneTree
## VQ-07d. Isolated 75% to 1080p spatial reconstruction on Compatibility.
## Use run_checked.py with --resolution 1920x1080 and a private OPENRC_CAS_OUT
## directory for optional lossless crops. All inputs are synthetic linear SDR.
## Timing covers whole drawn frames including presentation and excludes readback.

const OUTPUT := Vector2i(1920, 1080)
const INPUT := Vector2i(1440, 810)
const CROP := Rect2i(768, 416, 384, 224)
const SKY := Color("68a0d4")
const FIELD := Color("36441f")

# Fragment adaptation of AMD CasSetup and CasFilter 1.20190610, scaling path,
# default sharpness, green weights, exact reciprocal/sqrt, no optional diagonals.
# https://github.com/GPUOpen-Effects/FidelityFX-CAS/blob/master/ffx-cas/ffx_cas.h
# Git blob 34b99bf85937f366ca287394a8a02e74174d0bbe
# Copyright (c) 2017-2019 Advanced Micro Devices, Inc. All rights reserved.
# -------
# Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation
# files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy,
# modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the
# Software is furnished to do so, subject to the following conditions:
# -------
# The above copyright notice and this permission notice shall be included in all copies or substantial portions of the
# Software.
# -------
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE
# WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE AUTHORS OR
# COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
# ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
const PASS := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D source_image : filter_linear, repeat_disable;

// One of the four overlapping crosses. Defer normalization until after mixing.
vec4 cross_sum(vec3 center, vec3 top, vec3 bottom, vec3 left, vec3 right) {
	float lo = min(center.g, min(min(top.g, bottom.g), min(left.g, right.g)));
	float hi = max(center.g, max(max(top.g, bottom.g), max(left.g, right.g)));
	float amp = clamp(min(lo, 1.0 - hi) / max(hi, 1e-6), 0.0, 1.0);
	float w = -sqrt(amp) / 8.0;
	return vec4(center + w * (top + bottom + left + right), 1.0 + 4.0 * w)
			/ (1.0 / 32.0 + hi - lo);
}

vec3 fetch_rgb(ivec2 pixel, ivec2 last) {
	return texelFetch(source_image, clamp(pixel, ivec2(0), last), 0).rgb;
}

vec3 cas(vec2 uv) {
	ivec2 extent = textureSize(source_image, 0);
	vec2 pos = uv * vec2(extent) - 0.5;
	ivec2 p = ivec2(floor(pos));
	ivec2 last = extent - ivec2(1);
	vec2 t = fract(pos);
	//     b c
	//   e f g h
	//   i j k l
	//     n o
	vec3 f = fetch_rgb(p, last);
	vec3 g = fetch_rgb(p + ivec2(1, 0), last);
	vec3 j = fetch_rgb(p + ivec2(0, 1), last);
	vec3 k = fetch_rgb(p + ivec2(1, 1), last);
	vec4 a = cross_sum(f, fetch_rgb(p + ivec2(0, -1), last), j, fetch_rgb(p + ivec2(-1, 0), last), g);
	vec4 b = cross_sum(g, fetch_rgb(p + ivec2(1, -1), last), k, f, fetch_rgb(p + ivec2(2, 0), last));
	vec4 c = cross_sum(j, f, fetch_rgb(p + ivec2(0, 2), last), fetch_rgb(p + ivec2(-1, 1), last), k);
	vec4 d = cross_sum(k, g, fetch_rgb(p + ivec2(1, 2), last), j, fetch_rgb(p + ivec2(2, 1), last));
	vec4 sum = mix(mix(a, b, t.x), mix(c, d, t.x), t.y);
	return clamp(sum.rgb / sum.a, vec3(0.0), vec3(1.0));
}

void fragment() {
	vec3 rgb = cas(UV);
	vec3 high = 1.055 * pow(rgb, vec3(1.0 / 2.4)) - 0.055;
	COLOR = vec4(mix(12.92 * rgb, high, step(vec3(0.0031308), rgb)), 1.0);
}
"""


func _initialize() -> void:
	_run.call_deferred()


func _chart() -> ImageTexture:
	var image := Image.create(INPUT.x, INPUT.y, false, Image.FORMAT_RGB8)
	image.fill(SKY)
	image.fill_rect(Rect2i(0, 405, 1440, 405), FIELD)
	# Silhouettes span 9 to 33 input pixels. The smallest wings are one pixel thick.
	var body := Color("1d272e")
	for i in 3:
		var span := 4 + i * 6
		var x := 620 + i * 75
		var y := 360
		image.fill_rect(Rect2i(x - span, y, span * 2 + 1, i + 1), body)
		image.fill_rect(Rect2i(x - i, y - 3 - i, 1 + 2 * i, 8 + 3 * i), body)
		image.fill_rect(Rect2i(x - 2 - i, y + 4 + 2 * i, 5 + 2 * i, 1), body)
	for i in 54:
		image.fill_rect(Rect2i(734 - i, 416 + i, 3, 1), Color("b9bba0"))
	return ImageTexture.create_from_image(image)


func _material(chart: ImageTexture, use_cas: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = PASS if use_cas else PASS.replace("cas(UV)", "texture(source_image, UV).rgb")
	mat.set_shader_parameter("source_image", chart)
	return mat


func _valid(image: Image, use_cas: bool) -> bool:
	if image == null or image.get_size() != OUTPUT:
		return false
	# Row 539 maps to 404.125. At a horizontal step all four crosses have
	# identical extrema, so the edge-thinning factors cancel exactly.
	var edge := lerpf(SKY.g, FIELD.g, 0.125)
	if use_cas:
		var w := -sqrt(minf(FIELD.g, 1.0 - SKY.g) / SKY.g) / 8.0
		edge = (edge + w * (2.0 * edge + SKY.g + FIELD.g)) / (1.0 + 4.0 * w)
	var expected := Color(0.0, edge, 0.0).linear_to_srgb().g8
	var measured := image.get_pixel(950, 539).g8
	print("CAS check enabled=", use_cas, " edge_green=", measured, " expected=", expected)
	return absi(measured - expected) <= 2 \
		and absi(image.get_pixel(0, 0).g8 - SKY.linear_to_srgb().g8) <= 2 \
		and absi(image.get_pixel(1919, 1079).g8 - FIELD.linear_to_srgb().g8) <= 2 \
		and image.get_pixel(1100, 500).g8 == 255 \
		and image.get_pixel(1099, 500).g8 < 240 and image.get_pixel(1101, 500).g8 < 240


func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		printerr("CAS requires a rendered Compatibility window")
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var chart := _chart()
	var modes := [_material(chart, false), _material(chart, true)]
	var surface := ColorRect.new()
	surface.size = Vector2(OUTPUT)
	root.add_child(surface)
	# Draw the native one-pixel HUD after reconstruction.
	var hud := ColorRect.new()
	hud.position = Vector2(1100, 470)
	hud.size = Vector2(1, 110)
	root.add_child(hud)
	print("CAS adapter=", RenderingServer.get_video_adapter_name(), " input=", INPUT,
		" output=", root.size, " vsync=", DisplayServer.window_get_vsync_mode())
	var out := OS.get_environment("OPENRC_CAS_OUT")
	var captured := {}
	for mode: int in [0, 1, 1, 0]:
		surface.material = modes[mode]
		for i in 8:
			await RenderingServer.frame_post_draw
		var start := Time.get_ticks_usec()
		for i in 32:
			await RenderingServer.frame_post_draw
		var elapsed := Time.get_ticks_usec() - start
		var label := "cas" if mode else "bilinear"
		print("CAS mode=", label, " intervals=32 mean_wall_us=", elapsed / 32.0)
		var frame := root.get_texture().get_image()
		if not _valid(frame, mode == 1):
			printerr("CAS pixel validation failed for ", label)
			quit(1)
			return
		if not captured.has(mode) and not out.is_empty():
			if frame.get_region(CROP).save_png(out.path_join(label + ".png")) != OK:
				quit(1)
				return
			captured[mode] = true
	print("CAS audit complete")
	quit(0)
