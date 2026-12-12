## F18. Run with the checked runner on each revision. Times the complete _present()
## callback at a fixed pad pose, with the stock keyboard and a synthetic gamepad.
## On a real GPU, --render-pause times engine frame intervals behind the Pause menu.
## Pass --reference to measure presentation on the GDScript reference backend.
extends SceneTree

const Profile := preload("res://input/controller_profile.gd")
const FrameStatistics := preload("res://debug/frame_statistics.gd")
const WARMUP := 300
const SAMPLES := 3000


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var app := preload("res://app_root.tscn").instantiate()
	var backend := "gdscript_reference" if "--reference" in OS.get_cmdline_user_args() else "native"
	app.user_args = PackedStringArray(["--aircraft=xcell-60-research", "--soundscape=off",
		"--physics-backend=" + backend, "--start=ground"])
	root.add_child(app)
	await process_frame
	var flight: Node = app.flight
	if flight == null or not flight.startup_error.is_empty() or not flight.session.is_flyable():
		push_error("Helicopter activity did not start")
		quit(1)
		return
	var session: Node = flight.session
	if not session.reset():
		push_error("Could not reset the measured pad pose")
		quit(1)
		return
	var status: Dictionary = session.stage_backend_status()
	print("F18 inputs ", JSON.stringify({"engine": Engine.get_version_info().string,
		"activity_sha256": FileAccess.get_sha256("res://helicopter_main.gd"),
		"backend": status, "samples": SAMPLES, "warmup": WARMUP}))
	if status.identity.backend != backend:
		push_error("Requested %s, observed %s: %s" % [backend, status.identity.backend, status.reason])
		quit(1)
		return
	if "--render-pause" in OS.get_cmdline_user_args():
		var ok := await _render_pause(app, flight)
		app.free()
		quit(0 if ok else 1)
		return
	# No engine iteration between samples. The pose, clock and input stay fixed.
	for device: String in ["keyboard", "gamepad"]:
		if device == "gamepad":
			session.radio.connect_device(42, {"known": true, "name": "Synthetic gamepad"}, Profile.defaults())
		flight._present(0.0, 1.0)
		if not flight._hud_layer.visible or flight._hud.text.is_empty():
			push_error("Expected visible flight HUD")
			quit(1)
			return
		_measure(flight, device, "visible")
		app.open_pause()
		if not app.screens.is_top("pause") or not session.sim.paused or flight._hud_layer.visible:
			push_error("Pause did not hide the flight HUD")
			quit(1)
			return
		_measure(flight, device, "hidden")
		if device == "gamepad":
			session.radio.disconnect_device()
		app.continue_flight()
		if app.screens.is_top("pause") or not flight._hud_layer.visible or session.sim.paused:
			push_error("Helicopter did not resume")
			quit(1)
			return
	app.free()
	print("F18 presentation comparison complete")
	quit()


func _render_pause(app: Node, flight: Node) -> bool:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	flight.session.radio.connect_device(42, {"known": true, "name": "Synthetic gamepad"}, Profile.defaults())
	app.open_pause()
	var tick: int = flight.session.sim.tick
	var end := Time.get_ticks_usec() + 10_000_000
	while Time.get_ticks_usec() < end:
		await process_frame
	var elapsed_ms := PackedFloat64Array()
	var last := Time.get_ticks_usec()
	end = last + 60_000_000
	while last < end:
		await process_frame
		var now := Time.get_ticks_usec()
		elapsed_ms.append(float(now - last) / 1000.0)
		last = now
	var valid: bool = app.screens.is_top("pause") and flight.session.radio.connected and flight.session.sim.paused \
		and flight.session.sim.tick == tick and not flight._hud_layer.visible and DisplayServer.get_name() != "headless"
	print("F18 render ", JSON.stringify({"valid": valid, "gpu": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(), "window": str(DisplayServer.window_get_size()),
		"viewport_texture": str(root.get_texture().get_size()), "scale": root.scaling_3d_scale,
		"vsync": DisplayServer.window_get_vsync_mode(), "fps_cap": Engine.max_fps,
		"frames": FrameStatistics.summarize(elapsed_ms, 1000.0 / 60.0, 0.0)}))
	return valid


func _measure(flight: Node, device: String, visibility: String) -> void:
	for i in WARMUP:
		flight._present(1.0 / 60.0, 1.0)
	var elapsed := PackedInt64Array()
	elapsed.resize(SAMPLES)
	for i in SAMPLES:
		var started := Time.get_ticks_usec()
		flight._present(1.0 / 60.0, 1.0)
		elapsed[i] = Time.get_ticks_usec() - started
	elapsed.sort()
	print("F18 sample ", JSON.stringify({"device": device, "hud": visibility,
		"p50_us": elapsed[ceili(0.50 * SAMPLES) - 1], "p95_us": elapsed[ceili(0.95 * SAMPLES) - 1],
		"p99_us": elapsed[ceili(0.99 * SAMPLES) - 1], "max_us": elapsed[-1],
		"visible_text_sha256": flight._hud.text.sha256_text() if visibility == "visible" else ""}))
