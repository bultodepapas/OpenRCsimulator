extends SceneTree
## VQ-07d. Feed synthetic draw intervals through the stock cadence controller.
## Reports observations for comparison across revisions, without timing hardware.

const Cadence := preload("res://render/flight_compatibility_resolution.gd")
const Reconstruction := preload("res://render/reconstruction.gd")
const Auto := preload("res://render/auto_graphics_policy.gd")

var view := SubViewport.new()
var clock := 0
var draws := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	view.size = Vector2i(1920, 1080)
	root.add_child(view)
	for adapter: String in ["Intel Iris Graphics 540", "Intel Iris Xe Graphics", "Intel HD Graphics",
			"Mesa Intel(R) UHD Graphics 630 (CFL GT2)", "llvmpipe", "Unknown"]:
		var gpu := Auto.GpuCapability.lookup(adapter)
		var policy := Auto.first_run(adapter, "Linux", 1.0, 60.0,
			{screen = view.size, compatibility_adaptation_supported = Auto.compatibility_adaptation(gpu)})
		print(adapter, " row=", gpu.id, " eligible=", Auto.compatibility_adaptation(gpu),
			" target=", policy.get("dynamic_resolution_fps", 0), " ceiling=", policy.get("render_scale", 100))
	for fps: int in [0, 30, 60, 90, 120]:
		_trace("steady 20 ms", fps, 75, [[600, [20_000]]])
	_trace("recurring tail", 60, 75, [[600, [16_000, 16_000, 16_000, 16_000, 25_000]]])
	_trace("isolated stall", 60, 75, [[200, [16_000]], [1, [200_000]], [400, [16_000]]])
	_trace("sustained 5 FPS", 30, 75, [[300, [200_000]]])
	_trace("paced CPU relief", 30, 75, [[105, [46_850]], [100, [25_250]]])
	_trace("target on 120 Hz grid", 90, 75, [[1200, [8333, 8333, 16667]]])
	_trace("slow then slower", 60, 75, [[600, [20_000]], [1000, [40_000]]])
	_trace("interrupted reduction", 30, 75, [[115, [40_000]], [1, [6_000_000]]])
	_trace("suspend and resume", 30, 100, [[450, [40_000]], [1, [20_000], false], [1, [20_000]]])
	# At 16 ms, the current policy requests 100% on draw 378. Compare
	# immediate and one-draw-delayed stalls against the actual event times.
	for count: int in [378, 379]:
		_trace("recovery after %d draws" % count, 30, 100,
			[[count, [16_000]], [1, [300_000]], [400, [16_000]]])
	view.queue_free()
	print("Cadence tail traces complete")
	quit()


func _trace(label: String, fps: int, ceiling: int, blocks: Array) -> void:
	var controller := Cadence.new()
	clock = 0
	draws = 0
	controller.clock_usec = func() -> int: return clock
	controller.draw_count = func() -> int: return draws
	var scale := ceiling * 0.01
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = scale
	view.set_meta(Reconstruction.POLICY_META, {provider = "native", scale = scale})
	var config := {dynamic_resolution_fps = fps, render_scale = ceiling}
	var events: Array = []
	var previous := ""
	var status: Dictionary
	for block: Array in blocks:
		var pattern: Array = block[1]
		for i in block[0]:
			clock += int(pattern[i % pattern.size()])
			draws += 1
			controller.tick(view, 1, block.size() < 3 or block[2], config)
			status = view.get_meta(Cadence.STATUS_META, {})
			var reason := str(status.get("reason", "inactive"))
			if reason != previous:
				events.append([clock, reason, roundi(100 * view.scaling_3d_scale)])
				previous = reason
	print(JSON.stringify({trace = label, fps = fps, ceiling = ceiling, events = events,
		window = status.get("window", {}), retry_native_after_usec = status.get("retry_native_after_usec"),
		last_transition = controller.last_transition_receipt()}))
	controller.stop(view)
