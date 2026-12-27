## The launcher stages this script, the native extension and diagnostic
## scripts in a private build directory.
extends SceneTree

const Room := preload("room_trial.gd")
const Recovery := preload("recovery_trial.gd")
const Impaired := preload("impaired_trial.gd")
const Circuit := preload("circuit_trial.gd")
const UiInput := preload("res://ui/ui_input.gd")


## Separate along the runway using two different taxi speeds. Keep the
## existing aileron check so both pilots still have to see the other's input.
class TaxiFlight extends Impaired:
	func _arguments() -> bool:
		if not super._arguments() or not _runway:
			return false
		_runway_check = Runway.TAXI
		_observe_wheels = true
		return true

	func _test_sticks(local: Flight) -> Dictionary:
		var sticks := super._test_sticks(local)
		var target := 4.5 if _pilot == 1 else 2.5
		var throttle := clampf(0.12 + 0.15 * (target - local.sim.state[3]), 0.0, 0.5)
		sticks.throttle = clampf(6.0 * (throttle - local.commands.throttle), -1.0, 1.0)
		return sticks


## Fly a short hop from the stock threshold. Hand over to the Stik test
## pilot above the runway, keeping the normal keyboard slew and sport rates.
class LandingFlight extends Impaired:
	const Landing := preload("res://sim/landing_maneuver.gd")
	var _landing: Landing

	func _arguments() -> bool:
		if not super._arguments() or not _runway:
			return false
		_turn_start = 240
		_duration_usec = 8_800_000
		_runway_check = Runway.LANDING
		_observe_wheels = true
		return true

	func _test_sticks(local: Flight) -> Dictionary:
		var tick: int = local.sim.tick
		if tick == 0:
			_landing = Landing.new(15.0, true, local.start.throttle, local.start.pitch_command)
		var clearance := INF
		for depth: float in local.gear_compressions(local.sim.state):
			clearance = minf(clearance, -depth)
		var cut := 515 if _pilot == 1 else 490
		if tick < cut or (clearance < 0.35 and _landing.phase == "approach" and tick < 900):
			var departure := super._test_sticks(local)
			departure.pitch = 0.45 if tick > 520 else 0.0
			departure.throttle = 1.0 if tick < cut else -1.0
			return departure
		var sticks := _landing.commands(local.sim.state, clearance)
		sticks.pitch = clampf(sticks.pitch * 0.65, -0.35, 0.35)
		sticks.throttle = clampf(6.0 * (sticks.throttle - local.commands.throttle), -1.0, 1.0)
		return sticks


## Fly mirrored turns on separate vertical tracks. No pilot reads a
## remote position to time its turn or to change its own trajectory.
class CrossingFlight extends Impaired:
	func _arguments() -> bool:
		if not super._arguments() or _runway:
			return false
		_second_start_delay = 240_000
		_duration_usec = 6_000_000
		return true

	func _test_sticks(local: Flight) -> Dictionary:
		var tick: int = local.sim.tick
		var direction := 1.0 if _pilot == 1 else -1.0
		var bank := 0.0
		if tick >= 240 and tick < 480:
			bank = 32.0
		elif tick >= 480 and tick < 984:
			bank = -45.0
		var height := 30.0 + direction * 1.8
		var climb := clampf(0.6 * (height + local.sim.state[2]), -2.0, 2.0)
		return Circuit.bank_sticks(local, deg_to_rad(bank * direction), climb)


## Two opposite full-stick rolls with the standard sport rates.
class RollFlight extends Impaired:
	var _packets: Array[Array] = []

	func _arguments() -> bool:
		if not super._arguments() or _runway:
			return false
		_turn_length = 570
		_duration_usec = 3_650_000
		return true

	func _test_sticks(local: Flight) -> Dictionary:
		var elapsed: int = local.sim.tick - _turn_start
		var stick := 1.0 if _pilot == 1 else -1.0
		return {roll = stick if elapsed >= 0 and elapsed < _turn_length else 0.0,
			pitch = 0.0, yaw = 0.0, throttle = 1.0}

	func _receive(row: Dictionary, now: int, room_usec: int) -> bool:
		# Retain only the decoded poses from the first active segment.
		# Index by poll frame so a late packet cannot affect earlier frames.
		if _terminal.is_empty() and (not _initial.is_empty() or row.status == "active"):
			if _packets.size() >= 8192:
				return false
			_packets.append([_view.size(), row])
		return super._receive(row, now, room_usec)

	func _save_motion() -> bool:
		# Compare the previous interpolation on the exact same frames,
		# outside the measured flight. The local flight never sees this model.
		var previous := Replica.new(_display_delay)
		var ok := not _initial.is_empty() and not _terminal.is_empty() \
			and previous.configure(Catalog.DEFAULT_ID, _flight.aircraft.model.cg_le) and _compare(previous)
		previous.free()
		if not ok:
			_fail("Incomplete comparison replay")
			return false
		_packets.clear()
		return super._save_motion()

	func _compare(previous: Replica) -> bool:
		var index := 0
		for frame in range(_initial[3], _view.size()):
			while index < _packets.size() and _packets[index][0] == frame:
				var row: Dictionary = _packets[index][1]
				if not (previous.baseline(row) if row.baseline else previous.push(row)):
					return false
				index += 1
			var shown: Array = _view[frame]
			previous.present(shown[1], 0.0)
			if previous.latest_usec() != shown[11]:
				return false
			var model: Node3D = previous.view.root
			var p := model.transform * previous._cg_model
			var q := model.basis.get_rotation_quaternion()
			shown.append_array([p.x, p.y, p.z, q.x, q.y, q.z, q.w])
		return index == _packets.size()


## Fly into the ground using only local stick input. Require both terminal
## states, then stagger restarts so neither overwrites the other's crash.
class DiveFlight extends Impaired:
	const M := preload("res://physics/math3d.gd")
	var _impact_received := -1

	func _test_sticks(local: Flight) -> Dictionary:
		var s: PackedFloat64Array = local.sim.state
		var angles := M.q_to_euler(s.slice(6, 10))
		var target := -40.0 if _pilot == 1 else -60.0
		var pitch := 0.0
		if local.sim.tick >= _turn_start:
			pitch = clampf(0.05 * (target - rad_to_deg(angles[1])) - 0.3 * s[11], -0.6, 1.0)
		return {roll = clampf(-angles[2] - 0.4 * s[10], -1.0, 1.0),
			pitch = pitch, yaw = 0.0, throttle = 1.0}

	func _receive(row: Dictionary, now: int, room_usec: int) -> bool:
		if not super._receive(row, now, room_usec):
			return false
		if row.status == "crashed":
			if _impact_received >= 0 or row.epoch != _first_active_epoch or not row.baseline or row.tick < 240:
				return false
			_remote_ticks = row.tick
			_impact_received = now
		elif row.status == "held" and _impact_received >= 0:
			if row.epoch != _first_active_epoch + 1 or row.tick != 0 or now - _impact_received < 500_000:
				return false
			_reset_seen = true
		return true

	func _peer_removed() -> bool:
		return _pilot == 1 and _reset_seen and _reset_sent

	func _solo_terminal(solo: Flight) -> bool:
		# The gear and hull guards can detect impact on the next input
		# poll, before the simulator accepts another tick.
		var tick: int = solo.sim.tick
		if solo.crash.is_empty():
			solo._physics_process(solo.sim.dt())
		return not solo.crash.is_empty() and solo.sim.paused and solo.sim.tick == tick

	func _prepare_pass() -> void:
		super._prepare_pass()
		_impact_received = -1

	func _advance(now: int, confirmed_hold_tick: int) -> void:
		if _reset_epoch or _started_at < 0:
			super._advance(now, confirmed_hold_tick)
			return
		if _held_at < 0:
			if _flight.crash.is_empty():
				if _flight.sim.paused or now - _started_at > 10_000_000:
					_fail("Dive failed to reach a crash")
				return
			if not _flight.sim.paused or _log.stop() != OK or _pilot_input.try_resume():
				_fail("Crash recording or resume guard failed")
				return
			_recorded_ticks = _flight.sim.tick
			_held_at = now
			print("MP-PUB dive pilot=", _pilot, " crash_tick=", _recorded_ticks,
				" speed=", _flight.crash.speed, " sink=", _flight.crash.sink)
		if not _flight.sim.paused or (not _reset_sent and _flight.sim.tick != _recorded_ticks):
			_fail("Crash state advanced before a local restart")
			return
		if _impact_received < 0 or now - _held_at < 1_500_000 or now - _impact_received < 900_000:
			return
		if _pass < _passes:
			_restart_sequence()
			return
		if not _reset_sent:
			if _pilot == 2 and not _reset_seen:
				return
			_restart()
			_reset_sent = true
			return
		if confirmed_hold_tick == 0 and _reset_seen and (_pilot == 2 or not _plane):
			if not _flight.crash.is_empty() or _flight.sim.tick != 0 or _motions < 10 or not _moved:
				_fail("Incomplete dive or held reset")
				return
			_finish_check()


## Pilot 2 uses the real lobby twice while pilot 1 flies the stock trim.
## Compare the entire uninterrupted log with a separately flown solo Stik.
class ContinuousFlight extends Room:
	var departed := 0
	var last_visitor := 1
	var departure_tick := -1
	var old_plane: WeakRef
	var motions_before := 0

	func _receive(row: Dictionary, now: int, room_usec: int) -> bool:
		if _peer == 0:
			if row.subject <= last_visitor or (old_plane and old_plane.get_ref()):
				return false
			last_visitor = row.subject
			motions_before = _motions
		elif row.status == "removed":
			old_plane = weakref(_plane)
		return super._receive(row, now, room_usec)

	func _peer_removed() -> bool:
		if _motions == motions_before or _plane or _peer or not old_plane:
			return false
		departed += 1
		departure_tick = _flight.sim.tick
		print("MP-PUB visitor=", last_visitor, " motions=", _motions - motions_before,
			" left_at_tick=", departure_tick)
		return departed <= 2

	func _advance(now: int, _confirmed_hold_tick: int) -> void:
		if _started_at < 0:
			_turn_length = 0
			_finish_loading()
			_started_at = now
			_resume_local()
		if _flight.sim.paused or not _flight.crash.is_empty():
			_fail("Continuing pilot paused during a visit")
		elif departed == 2 and _flight.sim.tick >= departure_tick + 60:
			if old_plane.get_ref() or _plane or _log.stop() != OK:
				_fail("Retained a departed airplane or lost the continuous log")
				return
			_recorded_ticks = _flight.sim.tick
			_flight.hold("trial")
			_finish_check()

	func _report_success() -> void:
		print("MP-PUB continuous flight ok=true visits=", departed, " ticks=", _recorded_ticks)


func _initialize() -> void:
	UiInput.isolate_joypads()
	_launch.call_deferred()


func _launch() -> void:
	var directory: String = ProjectSettings.globalize_path(get_script().resource_path.get_base_dir())
	if not Room.load_client(directory):
		printerr("Could not load the optional Club client.")
		quit(1)
		return
	auto_accept_quit = false
	var pilot: Room
	match OS.get_environment("OPENRC_MP_CHECK"):
		"churn": pilot = ContinuousFlight.new()
		"recovery": pilot = Recovery.new()
		"circuit": pilot = Circuit.new()
		"taxi": pilot = TaxiFlight.new()
		"landing": pilot = LandingFlight.new()
		"crossing": pilot = CrossingFlight.new()
		"roll", "receipt-loss", "request-loss", "baseline-loss", "admission-loss": pilot = RollFlight.new()
		"dive": pilot = DiveFlight.new()
		"impaired", "asymmetric", "duplicates", "burst", "outage": pilot = Impaired.new()
		_: pilot = Room.new()
	pilot.finished.connect(_finish)
	root.close_requested.connect(pilot.request_end)
	root.add_child(pilot)
	pilot.launch(directory)


func _finish(reason: String) -> void:
	if not reason.is_empty():
		printerr("MP-PUB trial failed ", reason)
	quit(0 if reason.is_empty() else 1)
