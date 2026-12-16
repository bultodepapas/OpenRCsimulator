extends SceneTree
## VQ-07d. Compare resizing a 3D target with keeping one allocation and
## drawing a smaller active rectangle. This models one full-screen surface.
## A production renderer would need matching depth, clears and screen reads.

const OUTPUT := Vector2i(1920, 1080)
const SCALES := [100, 85, 75, 85]
const CYCLES := 8
const SPATIAL := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec2 fraction = vec2(1.0);
uniform vec2 expected;
void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0 * fraction, 0.5, 1.0);
}
void fragment() {
	vec2 grid = round(1.0 / fwidth(UV));
	ALBEDO = grid == expected ? vec3(UV, 1.0) : vec3(0.0);
}
"""
const PRESENT := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D scene : filter_linear, repeat_disable;
uniform vec2 fraction;
void fragment() {
	vec2 texel = 0.5 / vec2(textureSize(scene, 0));
	vec2 half_span = fraction * 0.5 - texel;
	vec2 uv = clamp((UV - 0.5) * fraction, -half_span, half_span) + 0.5;
	COLOR = texture(scene, uv);
}
"""

var target: SubViewport
var surface := ShaderMaterial.new()
var present := ShaderMaterial.new()


func _initialize() -> void:
	_run.call_deferred()


func _scene(view: Viewport) -> void:
	view.add_child(Camera3D.new())
	var quad := MeshInstance3D.new()
	quad.mesh = QuadMesh.new()
	quad.position.z = -1.0
	surface.shader = Shader.new()
	surface.shader.code = SPATIAL
	quad.material_override = surface
	view.add_child(quad)


func _setup() -> void:
	target = SubViewport.new()
	target.size = OUTPUT
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	target.own_world_3d = true
	root.add_child(target)
	_scene(target)
	var screen := ColorRect.new()
	screen.size = Vector2(OUTPUT)
	present.shader = Shader.new()
	present.shader.code = PRESENT
	present.set_shader_parameter("scene", target.get_texture())
	screen.material = present
	root.add_child(screen)


func _apply(scale: int, retain: bool) -> void:
	# The chosen sizes have even dimensions so the active rectangle starts
	# and ends on pixel boundaries on both axes.
	var active := Vector2i(Vector2(OUTPUT) * (scale / 100.0))
	var allocation := OUTPUT if retain else active
	if target.size != allocation:
		target.size = allocation
	var fraction := Vector2(active) / Vector2(allocation)
	surface.set_shader_parameter("expected", Vector2(active))
	surface.set_shader_parameter("fraction", fraction)
	present.set_shader_parameter("fraction", fraction)


func _validate() -> bool:
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != OUTPUT:
		return false
	for point: Vector2i in [Vector2i.ZERO, Vector2i(1919, 0), Vector2i(0, 1079), Vector2i(1919, 1079), OUTPUT / 2]:
		var pixel := image.get_pixelv(point)
		if pixel.b < 0.98 or (point.x == 0 and pixel.r > 0.05) or (point.x == 1919 and pixel.r < 0.95):
			printerr("buffer grid or edge mismatch ", point, " ", pixel)
			return false
	return true


func _run() -> void:
	if DisplayServer.get_name() == "headless" or root.size != OUTPUT \
			or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		printerr("Buffer test requires a rendered 1080p Compatibility window")
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("buffer adapter=", RenderingServer.get_video_adapter_name(), " vsync=", DisplayServer.window_get_vsync_mode())
	if "--stock" in OS.get_cmdline_user_args():
		_scene(root)
		for pair: Array in [[100, 92], [99, 91], [92, 85], [92, 92]]:
			var times: Array[int] = []
			for i in 9:
				var scale := float(pair[i % 2]) / 100.0
				var grid := Vector2i(Vector2(OUTPUT) * scale)
				surface.set_shader_parameter("expected", Vector2(grid))
				var start := Time.get_ticks_usec()
				root.scaling_3d_scale = scale
				await RenderingServer.frame_post_draw
				times.append(Time.get_ticks_usec() - start)
				await RenderingServer.frame_post_draw
				if not _validate():
					quit(1)
					return
				await RenderingServer.frame_post_draw
			print("stock pair=", pair, " setup_then_alternating_us=", times)
		print("Stock audit complete")
		quit(0)
		return
	_setup()
	for retain: bool in [false, true, true, false]:
		for scale: int in SCALES:
			_apply(scale, retain)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			if not _validate():
				quit(1)
				return
		# Keep synchronous image transfers out of both measurement blocks.
		for i in 8:
			await RenderingServer.frame_post_draw
		var intervals: Array[int] = []
		for i in CYCLES * SCALES.size():
			var start := Time.get_ticks_usec()
			_apply(SCALES[i % SCALES.size()], retain)
			await RenderingServer.frame_post_draw
			intervals.append(Time.get_ticks_usec() - start)
		intervals.sort()
		print("buffer retained=", retain, " draws=", intervals.size(), " p50_us=", intervals[15],
			" p95_us=", intervals[30], " max_us=", intervals[-1])
	print("Buffer audit complete")
	quit(0)
