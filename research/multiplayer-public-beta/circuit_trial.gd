## MP-PUB-02c. Two real runway launches and sustained left circuits.
## Supply only local stick targets. Never feed peer poses into the controls.
extends "impaired_trial.gd"

const M := preload("res://physics/math3d.gd")

var _restarted := false
var _peer_restarted := false
var _departed_at_tick := -1


func _arguments() -> bool:
	if not super._arguments():
		return false
	_runway = true
	_duration_usec = 28_000_000
	_turn_start = 1320
	_turn_length = 240
	_peer_roll_sign = -1.0 # Both pilots turn north.
	return true


## Roll and yaw feedback follow the Stik circuit controller's conventions.
## Ramp the bank after liftoff and command throttle rate through read_raw.
func _test_sticks(local: Flight) -> Dictionary:
	var tick: int = local.sim.tick
	if tick < _turn_start:
		return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 1.0}
	var height := (30.0 if _pilot == 1 else 40.0)
	var target := deg_to_rad(-38.0 if _pilot == 1 else -32.0) * clampf((tick - _turn_start) / float(_turn_length), 0.0, 1.0)
	var climb := clampf(0.35 * (height + local.sim.state[2]), -2.0, 3.0)
	return bank_sticks(local, target, climb)


static func bank_sticks(local: Flight, target: float, climb: float) -> Dictionary:
	var state: PackedFloat64Array = local.sim.state
	var attitude := state.slice(6, 10)
	var angles := M.q_to_euler(attitude)
	var velocity := M.q_rotate(attitude, state.slice(3, 6))
	var speed := maxf(3.0, M.norm(velocity))
	var throttle := clampf(0.55 + 0.09 * (17.0 - speed), 0.0, 1.0)
	return {
		roll = clampf(1.8 * (target - angles[2]) - 0.35 * state[10], -1.0, 1.0),
		pitch = clampf(0.25 * (velocity[2] + climb) - 0.25 * state[11], -0.24, 0.24),
		yaw = clampf(3.0 * state[4] / speed + 0.4 * (9.81 * tan(angles[2]) / speed - state[12]), -1.0, 1.0),
		throttle = clampf((throttle - local.commands.throttle) * 6.0, -1.0, 1.0)
	}


func _receive(row: Dictionary, now: int, room_usec: int) -> bool:
	if not super._receive(row, now, room_usec):
		return false
	if row.status == "removed":
		if not _reset_seen or not _restarted or _flight.sim.paused:
			return false
		_departed_at_tick = _flight.sim.tick
	elif not row.baseline and _reset_seen and row.tick >= 24:
		_peer_restarted = true
	return true


func _restart_sequence() -> void:
	if _pass < _passes:
		super._restart_sequence()
		return
	# Pilot 2 waits for pilot 1 to complete its reset and fly again.
	if _pilot == 1 or _peer_restarted:
		_flight.release("trial")
		_resume_local()
		_resumed = true


func _advance(now: int, confirmed_hold_tick: int) -> void:
	if _reset_epoch or not _reset_sent:
		super._advance(now, confirmed_hold_tick)
		return
	if not _restarted:
		if confirmed_hold_tick != 0:
			return
		if not _flight.sim.paused or _flight.sim.tick != 0:
			_fail("Uncommanded flight after circuit reset")
			return
		if _pilot == 2:
			print("MP-PUB second reset confirmed with pilot 1 active=", _peer_active)
			if not _peer_active:
				_fail("Pilot 1 stopped during pilot 2 reset")
				return
			_finish_check()
			return
		_restarted = true
		_resume_local()
	if _flight.sim.paused:
		_fail("Peer restart or departure paused the local flight")
		return
	if _departed_at_tick >= 0 and _flight.sim.tick >= _departed_at_tick + 60:
		print("MP-PUB peer reset followed by departure at ", _departed_at_tick,
			" local tick now ", _flight.sim.tick)
		_go_offline()
		_offline_start = _flight.sim.tick
		_offline_test = true
		_resume_local()
