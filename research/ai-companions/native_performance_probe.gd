## Native rendered cost fixture. Production AppRoot/Main/session callbacks remain
## enabled; only this process's player input adapter is replaced with neutral
## keyboard targets at the accepted trim throttle. This is not device validation.
extends SceneTree

const AppRoot := preload("res://app_root.gd")
const Commands := preload("res://input/commands.gd")

var _app: Node
var _output := ""
var _receipt: Dictionary = {}
var _planning_arm := ""
var _frames_path := ""
var _image_path := ""
var _batch: RefCounted
var _phase_samples := PackedInt64Array()
var _overflow := false
var _previous_batches := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for argument: String in args:
		if argument.begins_with("--fixture-out="):
			_output = argument.trim_prefix("--fixture-out=")
		elif argument.begins_with("--planning-arm="):
			_planning_arm = argument.trim_prefix("--planning-arm=")
		elif argument.begins_with("--frametimes="):
			_frames_path = argument.trim_prefix("--frametimes=")
		elif argument.begins_with("--fixture-image="):
			_image_path = argument.trim_prefix("--fixture-image=")
	if not _image_path.is_empty() and FileAccess.file_exists(_image_path):
		printerr("Fixture image path is occupied.")
		quit(2)
		return
	if _output.is_empty() or FileAccess.file_exists(_output) or not args.has("--quick-flight") or not args.has("--start=airborne"):
		printerr("Native fixture requires --quick-flight --start=airborne --fixture-out=<new JSON>.")
		quit(2)
		return
	# Request focus once before launch; subsequent focus losses retain the normal
	# pause policy and make the measurement invalid instead of silently resuming.
	root.grab_focus()
	await process_frame
	var focus_deadline := Time.get_ticks_msec() + 3000
	while not root.has_focus() and Time.get_ticks_msec() < focus_deadline:
		await process_frame
	if not root.has_focus():
		printerr("Native fixture could not acquire focus before launch.")
		quit(1)
		return
	_app = AppRoot.new()
	_app.user_args = args
	root.add_child(_app)
	if _app.flight != null and not _app.flight.startup_complete:
		await _app.flight.startup_finished
	if _app.flight == null or not _app.flight.startup_error.is_empty():
		printerr("Native fixture flight failed to start.")
		quit(1)
		return
	var session: Node = _app.flight.session
	if session.sim.tick != 0 or not session.input_enabled or not session.physics_enabled or session.start.is_empty():
		printerr("Native fixture must bind before the first physical tick.")
		quit(1)
		return
	# Disconnect only the fixture's adapter; no OS/device/profile/preference change.
	# Explicit selection prevents a later device connection from replacing it.
	session.radio.disconnect_device()
	session.external_controller_selection = true
	session.read_raw = Commands.neutral_raw
	session.commands = {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = float(session.start.throttle)}
	session.raw = Commands.neutral_raw()
	session.sim.inputs = session._inputs()
	_receipt = {format = "openrc-afc-native-input-fixture v2",
		input_adapter = "neutral keyboard targets; accepted initial trim throttle held",
		scope = "production rendered flight; synthetic input; no radio/device qualification",
		fixture_sha256 = FileAccess.get_sha256(get_script().resource_path),
		arguments = Array(args), initial = _endpoint(),
		focus_policy = "unchanged production AppRoot focus/pause handling"}
	if not _planning_arm.is_empty():
		var fleet: Node = _app.flight.companions
		if fleet == null or fleet.agents.is_empty() or _frames_path.is_empty():
			printerr("Planning trial requires companions and frame capture.")
			quit(2)
			return
		if _planning_arm != "serial":
			var batch_path: String = get_script().resource_path.get_base_dir().path_join("planning_batch.gd")
			var batch_script: Script = load(batch_path)
			_batch = batch_script.new()
			if not _batch.install(fleet.agents, fleet.config.seed, session._runway_field, _planning_arm):
				printerr("Cannot install planning trial.")
				quit(2)
				return
			_receipt.batch_sha256 = FileAccess.get_sha256(batch_path)
		fleet.set_detailed_timing(true)
		session.sim.stepped.connect(_collect_tick)
	_app.flight.frame_time_report_written.connect(_finish, CONNECT_ONE_SHOT)
	print("AFC native fixture bound at tick 0; held trim throttle=", session.commands.throttle)

func _endpoint() -> Dictionary:
	var session: Node = _app.flight.session
	var stages := {}
	if _app.flight.companions != null:
		for agent: Node in _app.flight.companions.agents:
			stages["companion-%d" % agent.slot_id] = agent.session.stage_backend_status()
	return {tick = session.sim.tick, time_s = session.sim.time(), state = Array(session.sim.state),
		player_stage = session.stage_backend_status(), companion_stages = stages,
		audio_driver = AudioServer.get_driver_name(), separate_render_thread = not RenderingServer.is_on_render_thread(),
		commands = session.commands.duplicate(), inputs = Array(session.sim.inputs),
		paused = session.sim.paused, pause_reason = session.pause_reason, holds = session.holds.duplicate(true),
		window_focused = root.has_focus(), fault = session.sim.fault_reason,
		crashed = not session.crash.is_empty(), prop_strike = not session.prop_strike.is_empty(),
		input_enabled = session.input_enabled, physics_enabled = session.physics_enabled,
		world_identity = session.collision_world().get("identity", "")}

# The manager's stepped observer runs first. The frame capture and tick stamps
# use the same monotonic clock; discard warm-up and partial trailing ticks.
func _collect_tick(tick: int, _time: float, _state: PackedFloat64Array, _loads: PackedFloat64Array,
		_inputs: PackedFloat64Array, _aux: PackedFloat64Array) -> void:
	var fleet: Node = _app.flight.companions
	if tick <= 0 or _phase_samples.size() >= 120000 * 4:
		_overflow = true
		return
	_phase_samples.append(Time.get_ticks_usec())
	_phase_samples.append(int(fleet.observation_batches != _previous_batches))
	_phase_samples.append(fleet._last_prepare_usec)
	_phase_samples.append(fleet.last_tick_usec)
	_previous_batches = fleet.observation_batches


func _planning_report() -> Dictionary:
	var frame_report: Variant = JSON.parse_string(FileAccess.get_file_as_string(_frames_path))
	if not frame_report is Dictionary:
		return {complete = false}
	var start := int(frame_report.get("actual_sample_start_monotonic_usec", 0))
	var end := int(frame_report.get("actual_sample_end_monotonic_usec", 0))
	var phases := [{prepare = [], fleet = []}, {prepare = [], fleet = []}]
	for i in range(0, _phase_samples.size(), 4):
		if _phase_samples[i] <= start or _phase_samples[i] > end:
			continue
		var phase: Dictionary = phases[_phase_samples[i + 1]]
		phase.prepare.append(_phase_samples[i + 2])
		phase.fleet.append(_phase_samples[i + 3])
	var expected_ticks: int = _app.flight.session.sim.tick
	var complete := not _overflow and _phase_samples.size() == expected_ticks * 4 and start > 0 and end > start
	if _batch != null:
		complete = complete and _batch.batches == _previous_batches
	for phase: Dictionary in phases:
		for channel: String in phase:
			var values: Array = phase[channel]
			if values.is_empty():
				return {complete = false}
			values.sort()
			phase[channel] = {ticks = values.size(), p50_us = values[ceili(values.size() * 0.50) - 1],
				p95_us = values[ceili(values.size() * 0.95) - 1], p99_us = values[ceili(values.size() * 0.99) - 1],
				max_us = values[-1]}
	return {complete = complete, arm = _planning_arm, planning = phases[1], held = phases[0],
		batches_since_launch = _previous_batches}


func _finish(frame_report_error: int) -> void:
	_receipt.final = _endpoint()
	_receipt.active_flight_endpoint = frame_report_error == OK and _receipt.final.tick > 0 and not _receipt.final.paused \
		and not _receipt.final.crashed and not _receipt.final.prop_strike \
		and _receipt.final.fault.is_empty()
	if not _planning_arm.is_empty():
		_receipt.planning = _planning_report()
		if not _receipt.planning.complete:
			push_error("Incomplete planning phase samples.")
	if not _image_path.is_empty():
		var image := root.get_texture().get_image()
		if image == null or image.save_png(_image_path) != OK:
			push_error("Could not save final flight frame.")
	var file := FileAccess.open(_output, FileAccess.WRITE)
	if file == null:
		push_error("Cannot write native input fixture receipt: " + _output)
		return
	file.store_string(JSON.stringify(_receipt, "\t"))
	file.close()
	print("AFC native fixture complete; active endpoint=", _receipt.active_flight_endpoint)
