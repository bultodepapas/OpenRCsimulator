## Opt-in local observations. All timestamps are monotonic Godot callback times in microseconds.
extends RefCounted

const CAPACITY := 512
var active := false
var stop_reason := ""
var segment := 0
var segment_reason := ""
var accepted_ticks := 0
var coverage_counts := {}
var matched_ticks := 0
var unpaired_publications := 0
var draw_rows := 0
var draw_notifications := 0
var skipped_by_boundaries := 0
var accepted_without_draw := 0
var latest_tick := {}
var _vehicle: Node
var _session: Node
var _sim: Node
var _radio: RefCounted
var _connections: Array[Dictionary] = []
var _poll_tick := -1
var _poll_frame := -1
var _polls := 0
var _poll_after_attempt := false
var _poll_usec := 0
var _generation := -1
var _attempt := -1
var _last_tick := -1
var _last_draw_usec := 0
var _waiting := {}
var _drawing := {}
var _rows: Array[Dictionary] = []
var _drawable := false
var _backend := "unmeasured"
var _refresh_backend := true
var _draw_coverage := ""


func start(vehicle: Node, session: Node) -> bool:
	_vehicle = vehicle
	_session = session
	_sim = session.sim
	_radio = _current_radio()
	if _radio != null:
		if not "poll_observer" in _radio or not _radio.poll_observer.is_null(): return false
		_radio.poll_observer = _on_poll
	active = true
	_draw_coverage = "headless" if DisplayServer.get_name().to_lower() == "headless" else "available"
	if _draw_coverage == "available" and not RenderingServer.is_on_render_thread():
		_draw_coverage = "separate render thread"
	_drawable = _draw_coverage == "available"
	_rows.resize(CAPACITY)
	_connect(_sim.before_step, _on_attempt)
	if session.has_signal("tick_advanced"):
		_connect_first_arg(session, &"tick_advanced", _on_tick)
	else:
		_connect(_sim.stepped, _on_tick.unbind(5))
	if session.has_signal("pause_changed"):
		_connect_first_arg(session, &"pause_changed", _on_pause)
	else:
		_connect(_sim.paused_changed, _on_pause)
	_connect(_sim.faulted, boundary.bind("fault").unbind(1))
	if session.has_signal("crashed"):
		_connect(session.crashed, boundary.bind("terminal crash").unbind(1))
	if session.has_signal("depleted"):
		_connect(session.depleted, boundary.bind("battery depleted"))
	if session.has_signal("resetting"):
		_connect(session.resetting, boundary.bind("reset"))
	elif vehicle.has_signal("activity_reset"):
		_connect(vehicle.activity_reset, boundary.bind("reset"))
	_connect(_sim.tree_exiting, stop.bind("solver left tree"))
	_connect(session.tree_exiting, stop.bind("session left tree"))
	if _drawable:
		_connect(RenderingServer.frame_pre_draw, _before_draw)
		_connect(RenderingServer.frame_post_draw, _after_draw)
	boundary("start")
	return true


func _current_radio() -> RefCounted:
	if "radio" in _session: return _session.radio
	if "input" in _vehicle and _vehicle.input != null and "radio" in _vehicle.input: return _vehicle.input.radio
	return null


# Ground, airship and multirotor share the leading tick and pause arguments.
func _connect_first_arg(source: Node, signal_name: StringName, callback: Callable) -> void:
	for item: Dictionary in source.get_signal_list():
		if item.name == signal_name:
			if item.args.size() > 1:
				callback = callback.unbind(item.args.size() - 1)
			_connect(Signal(source, signal_name), callback)
			return


func _connect(emitter: Signal, callback: Callable) -> void:
	emitter.connect(callback)
	_connections.append({emitter = emitter, callback = callback})


func stop(reason: String) -> void:
	if not active: return
	boundary(reason)
	active = false
	stop_reason = reason
	for binding: Dictionary in _connections:
		var emitter: Signal = binding.emitter
		if not emitter.is_null() and emitter.is_connected(binding.callback):
			emitter.disconnect(binding.callback)
	_connections.clear()
	if _radio != null and _radio.poll_observer == _on_poll: _radio.poll_observer = Callable()
	_vehicle = null
	_session = null
	_sim = null
	_radio = null


func boundary(reason: String) -> void:
	if not active: return
	segment += 1
	segment_reason = reason
	skipped_by_boundaries += accepted_without_draw + int(_drawing.get("ticks_before_draw", 0))
	accepted_without_draw = 0
	_waiting = {}
	_drawing = {}
	_attempt = -1
	_polls = 0
	_poll_after_attempt = false
	_last_draw_usec = 0
	_last_tick = int(_sim.tick)
	_refresh_backend = true
	_generation = int(_radio.connection_generation) if _radio != null else -1


func _on_pause(paused: bool) -> void:
	if paused and "crash" in _session and not _session.crash.is_empty():
		boundary("terminal stop")
	else:
		boundary("pause" if paused else "resume")


func _on_poll() -> void:
	var sampled_usec := Time.get_ticks_usec()
	# A menu/calibration sample and a script overriding the sampled radio never supply this measurement.
	if not Engine.is_in_physics_frame() or _sim.paused or not _radio.armed or not _radio.input_error.is_empty() \
			or not _radio.profile_error.is_empty(): return
	if "calibration" in _session and _session.calibration != null: return
	if _generation != int(_radio.connection_generation): boundary("device changed")
	var frame := Engine.get_physics_frames()
	var next_tick := int(_sim.tick) + 1
	if frame != _poll_frame or _poll_tick != next_tick:
		_polls = 0
		_poll_after_attempt = false
	_polls += 1
	_poll_after_attempt = _poll_after_attempt or _attempt >= 0
	_poll_frame = frame
	_poll_tick = next_tick
	_poll_usec = sampled_usec


func _on_attempt(tick: int) -> void:
	if _radio != null and _generation != int(_radio.connection_generation):
		boundary("device changed")
	if tick != _last_tick:
		boundary("tick discontinuity")
	_attempt = tick + 1


func _on_tick(tick: int) -> void:
	if _attempt < 0:
		# Restore/reset publications and aborted attempts have no accepted input sample.
		unpaired_publications += 1
		_last_tick = tick
		return
	if tick != _attempt or tick != _last_tick + 1:
		unpaired_publications += 1
		boundary("tick discontinuity")
		return
	_attempt = -1
	_last_tick = tick
	var accepted_usec := Time.get_ticks_usec()
	var coverage := "matched"
	if _radio == null:
		coverage = "input sampler unavailable"
	elif ("external_driver_enabled" in _session and _session.external_driver_enabled) \
			or ("scripted_sticks" in _vehicle and _vehicle.scripted_sticks.is_valid()) \
			or ("scripted_pilot" in _vehicle and _vehicle.scripted_pilot.is_valid()):
		coverage = "external input"
	elif "input_enabled" in _session and not _session.input_enabled:
		coverage = "controller input disabled"
	elif _radio != _current_radio():
		coverage = "input sampler changed"
	elif not _radio.connected:
		coverage = "keyboard or disconnected controller"
	elif not _radio.armed or not _radio.input_error.is_empty() or not _radio.profile_error.is_empty():
		coverage = "controller not ready"
	elif _poll_tick != tick or _poll_frame != Engine.get_physics_frames() or _polls == 0 \
			or _generation != int(_radio.connection_generation):
		coverage = "no active controller poll for tick"
	elif _poll_after_attempt or _polls != 1:
		coverage = "ambiguous controller polls"
	var matched := coverage == "matched"
	coverage_counts[coverage] = int(coverage_counts.get(coverage, 0)) + 1
	if _refresh_backend:
		_refresh_backend = false
		if _session.has_method("stage_backend_identity"):
			_backend = str(_session.stage_backend_identity().get("backend", "unmeasured"))
	accepted_ticks += 1
	if matched: matched_ticks += 1
	accepted_without_draw += 1
	latest_tick = {segment = segment, boundary = segment_reason, tick = tick, backend = _backend,
		physics_frame = Engine.get_physics_frames(), input_coverage = coverage,
		poll_usec = _poll_usec if matched else null, accepted_usec = accepted_usec,
		poll_to_accept_usec = accepted_usec - _poll_usec if matched else null}
	_waiting = latest_tick
	_polls = 0


func _before_draw() -> void:
	if _waiting.is_empty(): return
	_drawing = _waiting.duplicate()
	_drawing.process_frame = Engine.get_process_frames()
	_drawing.pre_draw_usec = Time.get_ticks_usec()
	_drawing.ticks_before_draw = accepted_without_draw
	accepted_without_draw = 0
	_waiting = {}


func _after_draw() -> void:
	var now := Time.get_ticks_usec()
	draw_notifications += 1
	if not _drawing.is_empty():
		_drawing.post_draw_usec = now
		_drawing.draw_interval_usec = now - _last_draw_usec if _last_draw_usec > 0 else null
		_drawing.poll_to_draw_usec = now - int(_drawing.poll_usec) if _drawing.poll_usec != null else null
		_rows[draw_rows % CAPACITY] = _drawing
		draw_rows += 1
		_drawing = {}
	_last_draw_usec = now


func report(window: int) -> Dictionary:
	var rows: Array[Dictionary] = []
	for i in range(maxi(0, draw_rows - mini(window, CAPACITY)), draw_rows):
		rows.append(_rows[i % CAPACITY].duplicate())
	return {format = "openrc-input-timing v1", active = active, stop_reason = stop_reason, segment = segment,
		segment_reason = segment_reason, accepted_ticks = accepted_ticks, matched_ticks = matched_ticks,
		unpaired_publications = unpaired_publications, coverage_counts = coverage_counts.duplicate(),
		missing_poll_ticks = accepted_ticks - matched_ticks, draw_notifications = draw_notifications,
		draw_callback_supported = _drawable, draw_coverage = _draw_coverage,
		ticks_waiting_for_draw = accepted_without_draw + int(_drawing.get("ticks_before_draw", 0)),
		draw_rows = draw_rows, evicted_rows = maxi(0, draw_rows - CAPACITY),
		ticks_dropped_at_boundaries = skipped_by_boundaries, latest_accepted = latest_tick.duplicate(), rows = rows,
		clock = "Godot monotonic usec; controller poll completion, accepted tick publication, renderer callbacks",
		draw_scope = "latest accepted tick before a render notification; pixel presentation and hardware input times unmeasured"}
