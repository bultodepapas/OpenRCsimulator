## MP-PUB-02 diagnostics. Exercise the same Club flight as a human pilot.
extends "res://networking/club_flight.gd"

const Replay := preload("res://tests/test_mp_flight_independence.gd")
const Log := preload("res://sim/flight_log.gd")

var _address := "127.0.0.1"
var _work := ""
var _port := 0
var _invited := false
var _check := false
var _duration_usec := 3_000_000
var _offline_start := 0
var _turn_start := 0
var _turn_length := 48
var _peer_roll_sign := 0.0
var _start_down := 0.0
var _remote_down := 0.0
var _peer_airborne := false
enum Runway { DEPARTURE, TAXI, LANDING }
var _runway_check := Runway.DEPARTURE
var _peak_climb := 0.0
var _log: Log
var _exact := true
var _peer_turn := false
var _peer_held_at := -1
var _second_start_delay := 1_100_000
var _peer_finished := false
var _motions := 0
var _initial_origin := Vector3.INF
var _moved := false
var _held_at := -1
var _recorded_ticks := 0
var _recordings: Array[Dictionary] = []
var _first_active_epoch := 2
var _remote_ticks := 0
var _resumed := false
var _reset_sent := false
var _reset_seen := false
var _offline_test := false
var _capture := false
var _frame: Image


func _arguments() -> bool:
	_invited = OS.get_environment("OPENRC_MP_CHECK") in ["pilot", "lan-check"]
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--port=") and _port == 0:
			var digits := argument.trim_prefix("--port=")
			if digits.length() > 5 or not digits.is_valid_int() or digits != str(digits.to_int()):
				return false
			_port = digits.to_int()
			if _port < 1 or _port > 65535:
				return false
		elif argument in ["--pilot=1", "--pilot=2"] and _pilot == 0:
			_pilot = argument.get_slice("=", 1).to_int()
		elif argument.begins_with("--address=") and not _invited and _address == "127.0.0.1":
			_address = argument.trim_prefix("--address=")
			if not _address.is_valid_ip_address() or _address.contains(":"):
				return false
		elif argument.begins_with("--device=") and _device == -1:
			var handle := argument.trim_prefix("--device=")
			if not handle.is_valid_int() or handle.length() > 9 or handle.to_int() < 0:
				return false
			_device = handle.to_int()
		elif argument == "--runway" and not _runway:
			_runway = true
			_turn_start = 1020
			_duration_usec = 5_500_000
		elif argument == "--check" and not _check:
			_check = true
		elif argument == "--capture" and not _capture and DisplayServer.get_name() != "headless":
			_capture = true
		else:
			return false
	_peer_roll_sign = -1.0 if _pilot == 1 else 1.0
	if _invited:
		return _port == 0 and _check and _pilot > 0 and _device == -1
	return _port > 0 and ((_check and _pilot > 0 and _device == -1) \
		or (not _check and DisplayServer.get_name() != "headless"))


func launch(directory: String) -> void:
	if not directory.is_absolute_path() or not _arguments():
		_fail("Expected a Club launch configuration.")
		return
	# An inner test class has no script path. Always use the runner's private
	# directory, including for pilots that share a process working directory.
	_work = directory
	var client: RefCounted = ClassDB.instantiate("OpenRCClubClient")
	if not client:
		_fail("Missing Club client")
		return
	if _invited:
		var error: String = client.join(OS.get_environment("OPENRC_MP_INVITATION"), directory, MANIFEST)
		if not error.is_empty():
			_fail(error)
			return
	elif not client.start(_port, directory, MANIFEST, _address):
		_fail("Could not start Club transport")
		return
	start(client, _runway, _device)


func _configure_input() -> void:
	if _check:
		_flight.read_raw = _test_sticks.bind(_flight)
		_pilot_input.focus_probe = func() -> bool: return true


func _admitted(subject: int) -> void:
	if not _check:
		super._admitted(subject)
		return
	_deadline = Time.get_ticks_usec() + (180_000_000 if _invited else 60_000_000)
	print("MP-PUB waiting held pilot=", _pilot)


func _process(delta: float) -> void:
	if _offline_test:
		if _flight.sim.tick >= _offline_start + 24:
			print("MP-PUB explicit offline continuation tick=", _flight.sim.tick)
			_finish_check()
		elif Time.get_ticks_usec() >= _deadline:
			_fail("Offline flight did not advance")
		return
	# Open the scripted recorder after staging but before publishing READY.
	# Building its checkpoint during admission would stall the first peer frame.
	if _check and _client and not _preparing and not _log:
		_log = Log.new(_flight)
		var path := "pilot-%d.orfl" % _pilot
		if _log.start(_work.path_join(path)) != OK:
			_fail("Could not record physical rows")
			return
	super._process(delta)


func _present(state: Dictionary, delta: float) -> void:
	super._present(state, delta)
	if _peer_active and _plane.view.root.is_visible_in_tree() and not _plane.stale:
		if not _initial_origin.is_finite():
			_initial_origin = _plane.view.root.position
		elif _plane.view.root.position.distance_to(_initial_origin) > 1.0:
			_moved = true
			if _capture and not _flight.sim.paused and _plane_in_view():
				_capture = false
				_capture_frame()


func _plane_in_view() -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and camera.is_position_in_frustum(_plane.view.root.global_position)


func _capture_frame() -> void:
	await RenderingServer.frame_post_draw
	_frame = get_viewport().get_texture().get_image()


func _test_sticks(local: Flight) -> Dictionary:
	var roll := 0.0
	var tick: int = local.sim.tick - _turn_start
	if tick >= 0 and tick < 2 * _turn_length:
		roll = (0.22 if _pilot == 1 else -0.22) * (1.0 if tick < _turn_length else -1.0)
	return {roll = roll, pitch = 0.0, yaw = 0.0, throttle = 1.0 if _runway else 0.0}


func _replay_check(label: String, ok: bool) -> bool:
	if not ok:
		_exact = false
		printerr("MP-PUB replay failure ", label)
	return ok


func _receive(row: Dictionary, now: int, room_usec: int) -> bool:
	var was_active := _peer_active
	if _peer == 0:
		if _check and (row.status != "held" or row.tick != 0):
			return false
		var age: int = room_usec - row.capture_usec
		print("MP-PUB peer baseline pilot=", _pilot, " status=", row.status, " age_usec=", age)
		if _check and _pilot == 2 and age < 1_500_000:
			return false
		_remote_down = row.position[2]
		_peer_held_at = now
	if not super._receive(row, now, room_usec):
		return false
	if row.status == "removed":
		return _peer_removed()
	if row.baseline:
		if row.status == "held" and was_active:
			if not _peer_finished:
				_remote_ticks = row.tick
				_peer_finished = true
			elif row.tick == 0 and row.epoch == _first_active_epoch + 2:
				_reset_seen = true
		if _peer_active:
			print("MP-PUB remote playback pilot=", _pilot, " baseline_age_us=", room_usec - row.capture_usec,
				" delay_us=", _plane.delay_usec())
			_initial_origin = Vector3.INF
	else:
		_motions += 1
		if _runway and _remote_down - row.position[2] > 1.0:
			_peer_airborne = true
		var turn_tick: int = row.tick - _turn_start
		if turn_tick >= 12 and turn_tick <= _turn_length:
			var differential: float = row.surfaces.aileron_right - row.surfaces.aileron_left
			if differential * _peer_roll_sign >= 1.0:
				_peer_turn = true
	return true


func _peer_removed() -> bool:
	return not _check or (_peer_finished and _pilot == 1 and _reset_sent)


func _advance(now: int, confirmed_hold_tick: int) -> void:
	if not _check:
		super._advance(now, confirmed_hold_tick)
		return
	if _peer_held_at < 0:
		return
	if _started_at < 0:
		if (_pilot == 1 and now - _admitted_at < 1_500_000) \
				or (_pilot == 2 and now - _peer_held_at < _second_start_delay):
			return
		_finish_loading()
		_started_at = now
		_resume_local()
		_start_down = _flight.sim.state[2]
		_deadline = now + _duration_usec + 15_000_000
	if _held_at < 0:
		var climb: float = _start_down - _flight.sim.state[2]
		_peak_climb = maxf(_peak_climb, climb)
		if _flight.sim.paused or not _flight.crash.is_empty():
			_fail("Unexpected local pause during flight")
		elif now - _started_at >= _duration_usec:
			if _runway:
				print("MP-PUB runway pilot=", _pilot, " climb_m=", climb, " peer_airborne=", _peer_airborne, " peak_m=", _peak_climb)
				if (_runway_check == Runway.DEPARTURE and climb <= 1.0) \
						or (_runway_check == Runway.TAXI and _peak_climb > 0.12) \
						or (_runway_check == Runway.LANDING and (_peak_climb <= 1.0 or absf(climb) > 0.12)):
					_fail("Wrong local altitude for runway maneuver")
					return
			if _log.stop() != OK:
				_fail("Could not finish flight log")
				return
			_recorded_ticks = _flight.sim.tick
			_flight.hold("trial")
			_held_at = now
		return
	if not _peer_finished or now - _held_at < 500_000:
		return
	if _resumed:
		if not _reset_sent and _flight.sim.tick >= _recorded_ticks + 60:
			_restart() # Restart from motion, leaving the new epoch held.
			_reset_sent = true
		if _reset_sent and confirmed_hold_tick == 0 and not _plane:
			if not _flight.sim.paused or _flight.sim.tick != 0:
				_fail("Reset did not remain held")
				return
			_go_offline()
			_offline_test = true
			_resume_local() # Simulated local P, never a transport callback.
		return
	if confirmed_hold_tick != _recorded_ticks:
		return
	if _runway and _peer_airborne == (_runway_check == Runway.TAXI):
		_fail("Unexpected liftoff while taxiing" if _peer_airborne else "Missing remote departure")
		return
	if not _flight.sim.paused or _recorded_ticks < 10 or _remote_ticks < 10 or _motions < 10 or not _moved or not _peer_turn:
		_fail("Incomplete peer check at ticks %d / %d, moved=%s turn=%s" % [_recorded_ticks, _remote_ticks, _moved, _peer_turn])
		return
	_restart_sequence()


func _restart_sequence() -> void:
	if _pilot == 1:
		_flight.release("trial")
		_resume_local()
		_resumed = true
	elif _reset_seen:
		print("MP-PUB observed peer reset while held at ", _flight.sim.tick)
		_finish_check()


## Recreate the stock installation independently of the live log, with no
## worker, observer, checkpoint restore or peer. Include stick conditioning.
func _solo(backend: String) -> Flight:
	var solo := Flight.new()
	solo.external_controller_selection = true
	solo.crash_auto_restart = false
	solo.setup_stage_backend(backend)
	solo.setup(Catalog.entry(Catalog.DEFAULT_ID).data, Catalog.DEFAULT_ID)
	solo.rate_profile = "sport" # Main's stock keyboard rates. A bare session starts at full.
	solo.hold("loading")
	var field := Replay.Fields.load_from(Club.FIELD_PATH)
	var lake := Replay.Lake.load_from()
	if not field.ok or not lake.ok or not solo.set_field(field.field) or not solo.set_lake_context(lake.lake) \
			or not solo.set_collision_world(Club.collision_world(field.field).world):
		solo.free()
		return null
	solo.start_choice = Flight.START_RUNWAY if _runway else Flight.START_AIRBORNE
	solo.reset()
	solo.soft_hull_contacts = true
	solo.read_raw = _test_sticks.bind(solo)
	solo.release("loading")
	solo.resume()
	if solo.sim.paused or solo.stage_backend_status().identity != _flight.stage_backend_status().identity:
		solo.free()
		return null
	return solo


func _solo_terminal(solo: Flight) -> bool:
	return solo.crash.is_empty()


func _finish_check() -> void:
	_offline_test = false
	_stop()
	if _capture or _frame:
		var path := ProjectSettings.globalize_path("res://../tmp/mp-room-%d.png" % OS.get_process_id())
		if not _frame or _frame.is_empty() or _frame.save_png(path) != OK:
			_fail("No frame with the moving peer in view")
			return
		print("MP-PUB room capture ", path, " pixels=", _frame.get_size(),
			" renderer=", RenderingServer.get_current_rendering_method(),
			" device=", RenderingServer.get_video_adapter_name())
	var backend: String = _flight.stage_backend_status().identity.backend
	_recordings.append({path = _log.path, ticks = _recorded_ticks})
	var solo := _solo(backend)
	if not solo:
		_fail("Could not start the independent offline flight")
		return
	for index in _recordings.size():
		var recording := _recordings[index]
		# Reset the same independent pilot. Tick zero contains its previous
		# raw input even though the airplane has returned to the start.
		if index > 0:
			solo.hold("trial_decision")
			solo.reset()
			solo.release("trial_decision")
			solo.resume()
			if solo.sim.paused or solo.sim.tick != 0 or not solo.start_error.is_empty():
				solo.free()
				_fail("Independent offline restart failed")
				return
		var digest := Replay.verify_tape(recording.path, backend, recording.ticks, _replay_check, solo)
		if not _exact or digest.is_empty() or not _solo_terminal(solo):
			solo.free()
			_fail("Local physical rows diverged in replay or independent offline flight")
			return
		print("MP-PUB identical offline sticks and rows pilot=", _pilot, " rows=", recording.ticks + 1)
		print("MP-PUB exact replay pilot=", _pilot, " sha256=", digest, " pass=", index + 1)
		# These private fixtures disappear on runner exit. Reclaim each
		# verified pair now so replay cannot double a long run's disk use.
		if _recordings.size() > 1:
			for path: String in [recording.path, recording.path + ".solo.orfl"]:
				if DirAccess.remove_absolute(path) != OK:
					solo.free()
					_fail("Cannot release verified temporary recording")
					return
	solo.free()
	_report_success()
	_finish()


func _report_success() -> void:
	print("MP-PUB two pilots ok=true pilot=", _pilot, " local_tick=", _recorded_ticks,
		" peer_tick=", _remote_ticks, " motions=", _motions)


func _connection_lost(reason: String) -> void:
	if _check and not _preparing:
		_fail(reason)
	else:
		super._connection_lost(reason)


func _stop() -> void:
	if _log and _log.recording:
		_log.stop()
	super._stop()
