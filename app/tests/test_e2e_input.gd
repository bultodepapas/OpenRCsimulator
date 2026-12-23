# End-to-end input check: key event -> Input -> raw -> limiter -> panel, on the real main scene.
# Run: godot --headless --path . --script res://tests/test_e2e_input.gd
extends SceneTree

const TIMBER := "turbo-lumber-evolution"

var _failures := 0
var _main: Node


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func _release_audio_players(node: Node) -> void:
	if node is AudioStreamPlayer3D:
		var player_3d: AudioStreamPlayer3D = node as AudioStreamPlayer3D
		player_3d.stop()
		player_3d.stream = null
	elif node is AudioStreamPlayer2D:
		var player_2d: AudioStreamPlayer2D = node as AudioStreamPlayer2D
		player_2d.stop()
		player_2d.stream = null
	elif node is AudioStreamPlayer:
		var player: AudioStreamPlayer = node as AudioStreamPlayer
		player.stop()
		player.stream = null
	for child: Node in node.get_children():
		_release_audio_players(child)


func _release_main() -> void:
	if _main == null:
		return
	_main.set_process(false)
	_main.set_physics_process(false)
	var audio: Node = _main.get("_soundscape_audio")
	if audio != null:
		audio.set_process(false)
		audio.set_physics_process(false)
	_release_audio_players(_main)
	# A real audio mix interval releases stopped WAV/MP3 playback even in headless runs.
	await create_timer(0.05).timeout
	if _main.get_parent() == root:
		root.remove_child(_main)
	_main.free()
	_main = null
	await process_frame
	await process_frame


func _row(prefix: String) -> String:
	for line in (_main._panel as Label).text.split("\n"):
		if line.begins_with(prefix):
			return line
	return ""


func _alt() -> float:
	# Read the simulation state directly: the panel's altitude is rounded to 0.1 m.
	return -_main.session.sim.state[2]


func _pct() -> int:
	return int(_row("throttle").get_slice("%", 0).split(" ", false)[-1])


func _initialize() -> void:
	_run()


func _run() -> void:
	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)
	await process_frame

	# Sample by accepted ticks so a slow render frame cannot turn the tap into a hold.
	for key in [KEY_RIGHT, KEY_DOWN, KEY_A]:
		_key(key, true)
	Input.flush_buffered_events()
	for i in 24:
		await _main.session.sim.stepped
	var tap: Dictionary = _main.session.commands
	_check("Stik 100 ms tap moves each virtual stick one fifth", _main.session.raw.roll == 1.0
		and is_equal_approx(tap.roll, 0.2) and is_equal_approx(tap.pitch, 0.2)
		and is_equal_approx(tap.yaw, -0.2), str(tap))
	for key in [KEY_RIGHT, KEY_DOWN, KEY_A]:
		_key(key, false)
	Input.flush_buffered_events()
	for i in 8:
		await _main.session.sim.stepped
	var rest: Dictionary = _main.session.commands
	_check("short tap releases promptly", rest.roll == 0.0 and rest.pitch == 0.0 and rest.yaw == 0.0, str(rest))

	_key(KEY_RIGHT, true)
	await create_timer(0.65).timeout # allow the half-second stick travel and a panel update
	var r := _row("roll")
	var expected_aileron_deg: float = clampf(1.0 + _main.session.trims.roll, -1.0, 1.0) \
		* _main.session.throws_deg().aileron
	var indicated_aileron_deg := float(r.get_slice("R ail ", 1).get_slice("°", 0).strip_edges())
	_check("hold -> roll +1 uses sport full travel and trim", "+1.00" in r and _main.session.effective_rate_profile() == "sport"
		and absf(indicated_aileron_deg - expected_aileron_deg) < 0.1,
		"%s (expected %+.2f° from rate %.4f + trim %.4f)" % [r, expected_aileron_deg,
		1.0, _main.session.trims.roll])
	_key(KEY_RIGHT, false)
	await create_timer(0.5).timeout
	r = _row("roll")
	# The stick re-centers; the aileron returns to its TRIM position (like a trimmed real airplane), not to 0°.
	var trim_deg: float = _main.session.trims.roll * _main.session.throws_deg().aileron
	_check("release -> stick re-centers, aileron back to trim", "+0.00" in r and ("%+.1f°" % trim_deg) in r, "%s (trim %+.1f°)" % [r, trim_deg])

	_key(KEY_W, true)
	await create_timer(0.6).timeout
	_key(KEY_W, false)
	await create_timer(0.1).timeout
	var before := _pct()
	await create_timer(0.3).timeout
	_check("throttle rose and holds after release", before > 50 and _pct() == before, "%d%%" % before)

	_key(KEY_R, true)
	_key(KEY_R, false)
	await create_timer(0.1).timeout
	var trim_pct := roundi(float(_main.session.start.throttle) * 100.0)
	_check("reset -> throttle back to its trimmed setting", _pct() == trim_pct, "%s (trim %d%%)" % [_row("throttle"), trim_pct])
	# D6e-R1: the real key route changes trim, release keeps it, and restart restores equilibrium.
	var pitch_trim: float = _main.session.trims.pitch
	_key(KEY_PAGEUP, true)
	_key(KEY_PAGEUP, false)
	await create_timer(0.1).timeout
	_check("PgUp trims nose down through the servo", absf((_main.session.trims.pitch - pitch_trim)
		* _main.session.throws_deg().elevator + 0.1) < 1e-12
		and absf(_main.session.surfaces().pitch - _main.session.trims.pitch) < 1e-12)
	_key(KEY_PAGEDOWN, true)
	_key(KEY_PAGEDOWN, false)
	await process_frame
	await process_frame
	_check("PgDn trims nose up", absf(_main.session.trims.pitch - pitch_trim) < 1e-12)
	_key(KEY_PAGEUP, true)
	_key(KEY_PAGEUP, false)
	await process_frame
	_key(KEY_R, true)
	_key(KEY_R, false)
	await create_timer(0.1).timeout
	_check("R restores the solved elevator trim", _main.session.trims.pitch == pitch_trim)

	# D5: the live airplane starts trimmed in level flight with the engine running: hands-off it holds altitude;
	# pulling the throttle back makes it descend.
	_key(KEY_R, true)
	_key(KEY_R, false)
	await process_frame
	await process_frame
	var a0 := _alt()
	await create_timer(1.0).timeout
	var a1 := _alt()
	_check("physics: trimmed level flight holds altitude hands-off", a0 > 29.5 and absf(a1 - a0) < 0.2, "%.3f → %.3f m" % [a0, a1])
	var throttle_before: float = _main.session.sim.inputs[3]
	var rpm_before: float = _main.session.sim.aux[0]
	_key(KEY_S, true)
	# Allow the trimmed aircraft to slow down and enter its descent.
	await create_timer(3.0).timeout
	_key(KEY_S, false)
	var a2 := _alt()
	var throttle_after: float = _main.session.sim.inputs[3]
	var rpm_after: float = _main.session.sim.aux[0]
	_check("physics: throttle back → descends", throttle_before > 0.05 and throttle_after < 0.05
		and rpm_after < rpm_before and a2 < a1 - 0.5,
		"%.3f → %.3f m; throttle %.3f → %.3f; rpm %.0f → %.0f" % [a1, a2,
		throttle_before, throttle_after, rpm_before, rpm_after])
	_key(KEY_R, true)
	_key(KEY_R, false)
	await process_frame
	await process_frame
	_check("physics: R restarts at 30 m", _alt() > 29.5, "%.1f m" % _alt())
	# CR-22a: the real app keeps its wreck until the existing R key restarts flight.
	var near: PackedFloat64Array = _main.session.sim.state
	near[2] = 0.1
	_main.session.sim.state = near
	_main.session.sim.previous = near
	await create_timer(0.2).timeout
	_check("physics: ground contact → impact and wreck shown", "Impact" in (_main._panel as Label).text and _main._crash_director.active, (_main._panel as Label).text)
	await create_timer(1.6).timeout
	_check("physics: wreck persists until explicit restart", not _main.session.crash.is_empty() and _main.session.sim.paused)
	_key(KEY_R, true)
	_key(KEY_R, false)
	await process_frame
	await process_frame
	_check("physics: R restores flight after a crash", _alt() > 29.5 and not _main._crash_director.active, "%.1f m" % _alt())

	# L0d: every frame, shaders get the session's simulation time wrapped to [0, 1024) s (checked at three ticks).
	var ShaderClock := load("res://render/shader_clock.gd")
	var clock_ok := true
	for i in 3:
		await process_frame # resumes before main._process of this frame, after its physics ticks
		var t: float = _main.session.sim.time()
		await process_frame # by now main._process of the previous frame has sent t to the shaders
		clock_ok = clock_ok and ShaderClock.last_clock == fposmod(t, 1024.0) and t > 0.0
		await create_timer(0.1).timeout
	_check("L0d: sim_clock = simulation time mod 1024 at three ticks", clock_ok)

	# C7: T records a trace in the live scene and saves it on the second press.
	_key(KEY_R, true)
	_key(KEY_R, false)
	await process_frame
	_key(KEY_T, true)
	_key(KEY_T, false)
	await create_timer(0.5).timeout
	_check("T: recording shows in the panel", "REC" in _row("REC"), _row("REC"))
	_key(KEY_T, true)
	_key(KEY_T, false)
	await process_frame
	while _main.recorder.saving(): await process_frame
	var note: String = _main.recorder.note
	var path := note.get_slice("trace saved: ", 1).get_slice(" (", 0)
	var rows := int(note.get_slice("(", 1).get_slice(" rows", 0))
	_check("T again: trace saved with ~0.5 s of ticks", FileAccess.file_exists(path) and rows > 60, note)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

	# Run the same live input path against the Lumber's own session after the Stik regression checks above.
	await _release_main()
	_main = load("res://main.tscn").instantiate()
	_main.aircraft_id = TIMBER # set before _ready so no other aircraft can supply the physics
	root.add_child(_main)
	await process_frame
	var timber_session: Node = _main.session
	# BAT-13: the Lumber flies its finite pack by default (owner decision 2026-10-19).
	_check("Lumber direct session loads and trims its own electric data", timber_session.aircraft.ok
		and timber_session.aircraft.model.id == TIMBER and timber_session.start.ok
		and timber_session.trace_meta().propulsion_model == "electric-pack-ecm-coupled-events-v1")

	_key(KEY_RIGHT, true)
	await create_timer(0.65).timeout
	_check("Lumber keyboard roll reaches the session", timber_session.raw.roll == 1.0 and timber_session.commands.roll > 0.9, str(timber_session.commands))
	_key(KEY_RIGHT, false)
	_key(KEY_DOWN, true)
	await create_timer(0.65).timeout
	_check("Lumber keyboard pitch reaches the session", timber_session.raw.pitch == 1.0 and timber_session.commands.pitch > 0.9, str(timber_session.commands))
	_key(KEY_DOWN, false)
	_key(KEY_D, true)
	await create_timer(0.65).timeout
	_check("Lumber keyboard rudder reaches the session", timber_session.raw.yaw == 1.0 and timber_session.commands.yaw > 0.9, str(timber_session.commands))
	_key(KEY_D, false)
	var timber_trim: float = timber_session.start.throttle
	_key(KEY_W, true)
	await create_timer(0.8).timeout
	_key(KEY_W, false)
	_check("Lumber keyboard throttle raises motor command above trim", timber_session.commands.throttle > timber_trim + 0.1,
		"trim %.3f, command %.3f" % [timber_trim, timber_session.commands.throttle])
	var finite_state := true
	for value: float in timber_session.sim.state:
		finite_state = finite_state and is_finite(value)
	_check("Lumber input path keeps every simulated rigid-body value finite", finite_state)

	await _release_main()
	print("all e2e checks passed" if _failures == 0 else "%d failed" % _failures)
	quit(1 if _failures > 0 else 0)
