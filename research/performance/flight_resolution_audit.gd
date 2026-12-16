extends SceneTree
## VQ-07d diagnostic. Synthetic intervals test decisions, never hardware speed.
## Rendered runs check the 3D pixel grid independently of the viewport property.

const Dynamic := preload("res://render/flight_dynamic_resolution.gd")
const Cadence := preload("res://render/flight_compatibility_resolution.gd")
const Policy := preload("res://render/flight_resolution_policy.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const Auto := preload("res://render/auto_graphics_policy.gd")
const CONFIG := {dynamic_resolution_fps = 30, render_scale = 75}
var elapsed := 0
var draws := 0
var controller := Cadence.new()
var material := ShaderMaterial.new()
var failed := false


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var eligible := 0
	for row: Dictionary in Auto.GpuCapability.table().rows:
		var gpu := row.duplicate()
		gpu.matched = true
		gpu.rel *= gpu.get("correction", 1.0)
		eligible += int(Auto.compatibility_adaptation(gpu))
	print("eligible rows ", eligible, "/", Auto.GpuCapability.table().rows.size())
	for period: int in [16667, 33333, 50000]:
		var policy := Policy.new([Vector2i(1632, 918), Vector2i(1920, 1080)], 60 if period == 16667 else 30, 0)
		for i in range(1, 501):
			if policy.observe({frame_id = i, generation = 1, recorded_usec = i * period,
					input_size = Vector2i(1920, 1080), gpu_usec = period * 0.96}, i * period) >= 0:
				print("GPU interval_us=", period, " request_us=", i * period, " sample=", i)
				break
		if policy.pending_level < 0:
			print("no GPU request at ", period, " reason=", policy.reason)
	var view := SubViewport.new()
	view.size = Vector2i(1920, 1080)
	root.add_child(view)
	controller.clock_usec = func() -> int: return elapsed
	controller.draw_count = func() -> int: return draws
	for mixed: bool in [false, true]:
		begin(view)
		for i in 115:
			step(view, 40000)
		for i in 44:
			step(view, 32000)
		print("trial ", view.get_meta(Cadence.STATUS_META))
		for i in 1000:
			step(view, (200000 if i % 4 == 3 else 20000) if mixed else 33333)
			if view.get_meta(Cadence.STATUS_META).reason == "testing_higher_scale":
				print("upstep at interval ", i + 1)
				break
		print("mixed=", mixed, " final=", view.get_meta(Cadence.STATUS_META))
		controller.stop(view)
	if DisplayServer.get_name() == "headless":
		begin(view)
		for i in 300:
			step(view, 200000)
		print("sustained 5 FPS ", view.get_meta(Cadence.STATUS_META))
		controller.stop(view)
	view.queue_free()
	if DisplayServer.get_name() != "headless":
		await rendered()
	print("DRS audit complete")
	quit(int(failed))


func begin(view: Viewport) -> void:
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = 0.75
	view.set_meta(Reconstruction.POLICY_META, {provider = "native", scale = 0.75})


func step(view: Viewport, interval: int, config := CONFIG) -> void:
	elapsed += interval
	draws += 1
	controller.tick(view, 1, true, config)


func rendered() -> void:
	var adapter := RenderingServer.get_video_adapter_name()
	var cadence := Dynamic.supports_compatibility(root)
	var completed := Dynamic.supports(root)
	var screen := root.current_screen
	var defaults := Auto.first_run(adapter, OS.get_name(), DisplayServer.screen_get_scale(screen),
		DisplayServer.screen_get_refresh_rate(screen), {screen = DisplayServer.screen_get_size(screen),
		arm64 = OS.has_feature("arm64"), dynamic_resolution_supported = completed,
		compatibility_adaptation_supported = cadence,
		metalfx_spatial_available = Reconstruction.runtime_capabilities().metalfx_spatial})
	var auto := Reconstruction.resolve_for_viewport(root, {reconstruction = "auto", render_scale = defaults.get("render_scale", 100)})
	print("adapter=", adapter, " renderer=", RenderingServer.get_current_rendering_method(),
		" GPU=", completed, " cadence=", cadence, " policy target=", defaults.get("dynamic_resolution_fps", 0),
		" native ceiling=", defaults.get("render_scale", 100), " auto selection=", auto.selected,
		" screen=", DisplayServer.screen_get_size(screen))
	var quad := MeshInstance3D.new()
	quad.mesh = QuadMesh.new()
	quad.position.z = -1.0
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec2 expected;
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 0.5, 1.0); }
void fragment() {
	vec2 grid = round(1.0 / fwidth(UV));
	ALBEDO = vec3(float(grid.x == expected.x), float(grid.y == expected.y), 0.0);
}
"""
	quad.material_override = material
	root.add_child(Camera3D.new())
	root.add_child(quad)
	begin(root)
	await witness(0.75, true)
	await witness(0.75)
	if cadence and not completed:
		controller.draw_count = Callable(Engine, "get_frames_drawn")
		for i in 115:
			await process_frame
			step(root, 40000)
		print("rendered slow ", root.get_meta(Cadence.STATUS_META))
		await witness(0.67)
		for i in 44:
			await process_frame
			step(root, 32000)
		print("rendered trial ", root.get_meta(Cadence.STATUS_META))
		for i in 550:
			await process_frame
			step(root, 20000)
		print("rendered fast ", root.get_meta(Cadence.STATUS_META))
		await witness(0.75)
		controller.stop(root)
		await camera_retry()
		if "--delay-control" in OS.get_cmdline_user_args():
			await delay_control()
		await full_resolution()
	root.scaling_3d_scale = 1.0
	await witness(1.0)


## Inject only elapsed time. Every interval must accompany a real draw.
func camera_retry() -> void:
	begin(root)
	for i in 170:
		await process_frame
		step(root, 40_000)
	var rejected: Dictionary = root.get_meta(Cadence.STATUS_META)
	failed = failed or rejected.reason != "no_measured_gain"
	await witness(0.75)
	Reconstruction.request_history_reset(root, "camera_view_changed")
	var retry_usec := -1
	for i in 750:
		await process_frame
		step(root, 40_000)
		if root.get_meta(Cadence.STATUS_META).reason == "testing_lower_scale":
			retry_usec = elapsed - int(rejected.observed_usec)
			break
	for i in 50:
		await process_frame
		step(root, 32_000)
	var outcome: String = root.get_meta(Cadence.STATUS_META).reason
	print("camera retry_us=", retry_usec, " rejected=", rejected.reason, " outcome=", outcome)
	failed = failed or retry_usec < 25_000_000 or outcome != "trial_kept"
	await witness(0.67)
	controller.stop(root)
	await witness(0.75)


## Check actual upper-rung pixels with controlled intervals and real draw counts.
func full_resolution() -> void:
	var config := {dynamic_resolution_fps = 30, render_scale = 100}
	var vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.scaling_3d_scale = 1.0
	root.set_meta(Reconstruction.POLICY_META, {provider = "native", scale = 1.0})
	await witness(1.0)
	for phase: Array in [[32_000, "holding"], [20_000, "testing_higher_scale"], [20_000, "trial_kept"]]:
		var reached := false
		for i in 350:
			await process_frame
			step(root, phase[0], config)
			if root.get_meta(Cadence.STATUS_META).reason == phase[1]:
				reached = true
				break
		if not reached:
			printerr("Missing upper ladder event ", phase[1], " at ", root.get_meta(Cadence.STATUS_META))
			failed = true
			break
		if phase[1] in ["holding", "trial_kept"]:
			await witness(0.92 if phase[0] == 32_000 else 1.0)
	controller.stop(root)
	DisplayServer.window_set_vsync_mode(vsync)


## Ending a large CPU delay as the trial starts must not earn a lower resolution.
func delay_control() -> void:
	var live := Cadence.new()
	var start := Time.get_ticks_usec()
	var previous := ""
	var delay := true
	while Time.get_ticks_usec() - start < 30000000:
		await process_frame
		live.tick(root, 2, true, CONFIG)
		var reason := str(root.get_meta(Cadence.STATUS_META).reason)
		if reason != previous:
			print("live_ms=", (Time.get_ticks_usec() - start) * 0.001, " ", reason, " ", root.scaling_3d_scale)
			previous = reason
		if reason == "testing_lower_scale":
			delay = false
		if reason in ["testing_higher_scale", "no_measured_gain", "workload_relief"]:
			failed = failed or reason != "workload_relief" or not is_equal_approx(root.scaling_3d_scale, 0.75)
			break
		if delay:
			OS.delay_msec(46)
	failed = failed or delay or previous != "workload_relief"
	live.stop(root)


func witness(scale: float, negative := false) -> void:
	var output := Reconstruction.viewport_output_size(root)
	var expected := Vector2i(Vector2(output) * scale)
	if negative:
		expected += Vector2i.ONE
	material.set_shader_parameter("expected", Vector2(expected))
	for i in 5:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var pixel := image.get_pixelv(image.get_size() / 2)
	var color_ok := pixel.r < 0.1 and pixel.g < 0.1 if negative else pixel.r > 0.9 and pixel.g > 0.9
	var ok := color_ok and pixel.b < 0.1 and image.get_size() == output \
		and is_equal_approx(root.scaling_3d_scale, scale)
	print("grid=", expected, " output=", image.get_size(), " scale=", root.scaling_3d_scale,
		" pixel=", pixel, " negative=", negative, " ok=", ok)
	failed = failed or not ok
