## Optimization review row 4 (R5/F29/DT-MAC-06b) attribution: how long the cloud-shadow tile's synchronous GPU
## readback blocks the main thread on a real GPU. It mirrors CloudShadowMap's bake viewport (2048², HDR 2D, no 3D,
## UPDATE_ONCE, three frames) and times only `get_texture().get_image()`, the call at cloud_shadow_map.gd `_bake()`.
## It is an attribution of one call, not a frame-time or FPS measurement. Headless has no readback and reports SKIP.
##
## PRIMIS (submit from the pool authority):
##   sim_test_run {"jobs":[{"script":"res://../research/performance/cloud_shadow_readback_probe.gd","platform":"linux",
##     "host":"primis","rendering_driver":"vulkan","require":["READBACK DONE"],"timeout":600}]}
## Repeat with "rendering_driver":"opengl3" for the Compatibility renderer.
extends SceneTree

const SIZE := 2048
const BAKE_FRAMES := 3
const SAMPLES := 7


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("renderer: %s · adapter: %s · driver: %s" % [ProjectSettings.get_setting("rendering/renderer/rendering_method"),
		RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name()])
	if DisplayServer.get_name() == "headless":
		print("SKIP headless display has no GPU readback")
		print("READBACK DONE")
		quit(0)
		return
	var timings: Array[float] = []
	var bytes := 0
	for sample in SAMPLES:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(SIZE, SIZE)
		viewport.disable_3d = true
		viewport.transparent_bg = false
		viewport.use_hdr_2d = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		var rect := ColorRect.new()
		rect.color = Color(0.3 + 0.05 * sample, 0.6, 0.9)
		rect.size = Vector2(SIZE, SIZE)
		viewport.add_child(rect)
		root.add_child(viewport)
		for frame in BAKE_FRAMES:
			await process_frame
		var started := Time.get_ticks_usec()
		var image := viewport.get_texture().get_image()
		var elapsed := float(Time.get_ticks_usec() - started) / 1000.0
		if image == null or image.is_empty():
			print("FAIL invalid readback on sample %d" % sample)
		else:
			bytes = image.get_data().size()
			timings.append(elapsed)
			print("sample %d: get_image %.2f ms, %dx%d format %d, %d bytes" % [sample, elapsed, image.get_width(),
				image.get_height(), image.get_format(), bytes])
		viewport.queue_free()
		await process_frame
	if timings.size() > 1:
		var warm := timings.slice(1)
		warm.sort()
		print("first %.2f ms; warm median %.2f ms, max %.2f ms over %d samples; %d bytes per readback" % [timings[0],
			warm[warm.size() / 2], warm.max(), warm.size(), bytes])
	print("READBACK DONE")
	quit(0)
