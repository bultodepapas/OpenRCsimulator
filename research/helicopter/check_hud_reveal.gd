## F18. Compare the printed crop and label digests between revisions at 1920x1080.
## Run on a rendered display with --fixed-fps 60. The crop contains canvas UI only.
extends SceneTree

const Profile := preload("res://input/controller_profile.gd")
const CROP := Rect2i(0, 0, 1200, 600)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or DisplayServer.window_get_size() != Vector2i(1920, 1080):
		push_error("Expected a rendered 1920x1080 window")
		quit(1)
		return
	var app := preload("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray(["--aircraft=xcell-60-research", "--soundscape=off",
		"--physics-backend=gdscript_reference", "--start=ground"])
	root.add_child(app)
	await process_frame
	var flight: Node = app.flight
	if flight == null or not flight.startup_error.is_empty() or not flight.session.reset():
		push_error("Helicopter activity did not start")
		quit(1)
		return
	var session: Node = flight.session
	session.sim.set_physics_process(false)
	session.set_physics_process(false)
	root.disable_3d = true
	session.sim.set_paused(true)
	await process_frame
	var ok := await _first_draw(flight, "initial", flight._collective_hud_line())

	flight._night_kit.set_mode("off")
	app.open_pause()
	flight.recorder.note = "F18 hidden note"
	session.trainer_enabled = not session.trainer_enabled
	await process_frame
	await RenderingServer.frame_post_draw
	ok = not flight._hud_layer.visible and ok
	app.continue_flight()
	ok = await _first_draw(flight, "first_resume", flight.recorder.note) and ok

	app.open_pause()
	await process_frame
	await RenderingServer.frame_post_draw
	app.restart_flight()
	ok = await _first_draw(flight, "first_restart", tr("Night lights: auto")) and ok

	app.open_pause()
	await process_frame
	await RenderingServer.frame_post_draw
	app.continue_flight()
	session.radio.connect_device(42, {"known": true, "name": "Synthetic radio"}, Profile.defaults("radio", "radio_custom"))
	if session.start_calibration():
		ok = await _first_draw(flight, "first_calibration", session.calibration.prompt()) and ok
	else:
		ok = false
	app.free()
	print("F18 HUD draw checks ", "passed" if ok else "failed")
	quit(0 if ok else 1)


func _first_draw(flight: Node, label: String, expected: String) -> bool:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.get_size() != Vector2i(1920, 1080) or not flight._hud_layer.visible or not flight._hud.text.contains(expected):
		printerr("Unexpected HUD on ", label)
		return false
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(image.get_region(CROP).get_data())
	print("F18 pixels ", label, " ", digest.finish().hex_encode(), " text ", flight._hud.text.sha256_text())
	return true
