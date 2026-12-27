## MP-PUB-02. Private, disposable release-template launch with Club assets.
extends Node

const Launcher := preload("res://networking/club_launcher.gd")
const UiInput := preload("res://ui/ui_input.gd")
const Log := preload("res://sim/flight_log.gd")
const Replay := preload("res://field_replay.gd")

var launcher := Launcher.new()
var pilot := 0
var exact := true


func _ready() -> void:
	UiInput.isolate_joypads()
	_start.call_deferred()


func _start() -> void:
	var work := OS.get_executable_path().get_base_dir()
	var invitation := OS.get_environment("OPENRC_MP_INVITATION")
	if OS.is_debug_build() or not Launcher.ClubFlight.load_client(work):
		_fail("Missing release client")
		return
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(launcher.request_end)
	launcher.finished.connect(_finish)
	add_child(launcher)
	launcher.launch(work, invitation)
	if DisplayServer.get_name() != "headless":
		return
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] not in ["--pilot=1", "--pilot=2"] or args[1] != "--check":
		_fail("Expected two-pilot check")
		return
	pilot = int(args[0].right(1))
	await get_tree().process_frame
	var lobby := launcher.lobby
	if not lobby.visible or lobby.join_button.disabled:
		_fail("Invitation unavailable")
		return
	lobby.join_button.pressed.emit()
	var flight := launcher.flight
	while is_instance_valid(flight) and flight._started_at < 0:
		await get_tree().process_frame
	if not is_instance_valid(flight):
		_fail("Join refused " + lobby.message_label.text)
		return
	flight._pilot_input.focus_probe = func() -> bool: return true
	var sim := flight._flight.sim
	while flight._client and not flight._peer:
		await get_tree().process_frame
	if not flight._client or not sim.paused or sim.tick != 0:
		_fail("Missing peer or unsafe start")
		return
	# Only the embedded Linux trial carries a packaged replay identity.
	var recorder: Log
	if OS.get_name() == "Linux":
		recorder = Log.new(flight._flight)
		if recorder.start(work.path_join("pilot-%d.orfl" % pilot)) != OK:
			_fail("Cannot start recording " + recorder.failure)
			return
		if recorder.header.stage_backend.backend != "native" or recorder.header.get("solver_identity_kind") != "packaged-executable-v1":
			_fail("Expected packaged native flight")
			return
	# Stagger the two air starts so the overlap guard can release the models.
	if pilot == 2:
		await get_tree().create_timer(0.65).timeout
	_key(KEY_P)
	var origin := Vector3.INF
	var travel := 0.0
	while flight._client and flight._peer and not sim.paused and sim.tick < 720:
		await get_tree().process_frame
		if flight._peer_active and flight._plane and not flight._plane.stale:
			var mesh: Node3D = flight._plane.view.root
			if mesh.is_visible_in_tree():
				if origin == Vector3.INF:
					origin = mesh.global_position
				travel = maxf(travel, origin.distance_to(mesh.global_position))
	if not flight._client or travel < 5.0 or sim.tick < 720:
		_fail("Incomplete pass at tick %d, peer travel %.2f m" % [sim.tick, travel])
		return
	_key(KEY_ESCAPE)
	if not sim.paused or not flight._overlay.restart_button.is_visible_in_tree():
		_fail("Could not pause")
		return
	var last_tick: int = sim.tick
	if recorder and (recorder.stop() != OK or recorder.rows_written != last_tick + 1):
		_fail("Incomplete packaged recording " + recorder.failure)
		return
	flight._overlay.restart_button.pressed.emit()
	if not sim.paused or sim.tick != 0:
		_fail("Restart did not hold")
		return
	# Wait for the second pilot to finish before removing the first airplane.
	if pilot == 1:
		while flight._client and flight._peer:
			await get_tree().process_frame
		if not flight._client or flight._plane:
			_fail("Peer removal failed")
			return
	_key(KEY_ESCAPE)
	flight._overlay.leave_button.pressed.emit()
	if flight._client or flight._observer or flight._plane or not sim.paused:
		_fail("Leave did not preserve the hold")
		return
	_key(KEY_P)
	await get_tree().create_timer(0.25).timeout
	if sim.paused or sim.tick < 1:
		_fail("Explicit offline continuation failed")
		return
	print("MP-PUB field pilot=", pilot, " peer_travel_m=", travel, " offline_tick=", sim.tick)
	_key(KEY_ESCAPE)
	flight._overlay.end_button.pressed.emit()
	while launcher.flight:
		await get_tree().process_frame
	if not lobby.visible or not lobby.message_label.text.is_empty():
		_fail("No clean return to lobby")
		return
	if recorder:
		var digest := Replay.verify_tape(recorder.path, "native", last_tick, _replay_check)
		if not exact or digest.is_empty() or recorder.header.solver_sha256 != FileAccess.get_sha256(OS.get_executable_path()):
			_fail("Packaged replay or executable identity mismatch")
			return
		print("MP-PUB packaged replay pilot=", pilot, " rows=", recorder.rows_written,
			" sha256=", digest, " executable=", recorder.header.solver_sha256)
	lobby.exit_button.pressed.emit()


func _replay_check(label: String, ok: bool) -> bool:
	if not ok:
		exact = false
		printerr("MP-PUB packaged replay failed ", label)
	return ok


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	get_window().push_input(event)
	event.pressed = false
	get_window().push_input(event)


func _finish(reason: String) -> void:
	if not reason.is_empty():
		_fail(reason)
		return
	print("MP-PUB field return ok=true pilot=", pilot)
	get_tree().quit()


func _fail(reason: String) -> void:
	printerr("MP-PUB field trial failed ", reason)
	get_tree().quit(1)
