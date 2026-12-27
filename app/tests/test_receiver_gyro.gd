# The Turbo Lumber's receiver gyro (input/receiver_gyro.gd): off by default, damping signs, stick priority, less
# fishtailing after a roll, stability at speed, and no part in a replay. Software checks; the gains are estimates.
extends SceneTree

const FlightSession := preload("res://sim/flight_session.gd")
const Gyro := preload("res://input/receiver_gyro.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const RB := preload("res://physics/rigid_body.gd")

const ID := "turbo-lumber-evolution"

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _initialize() -> void:
	call_deferred("_run")


func _session(id: String, speed := 13.0) -> Node:
	var session := FlightSession.new()
	session.setup(Catalog.data_for(id, "ideal"), id)
	root.add_child(session)
	session.trim_at(speed, "level")
	session.set_start_altitude(200.0)
	session.reset()
	session.input_enabled = false
	return session


func _step(session: Node, roll: float) -> void:
	session.commands.roll = roll
	session.sim.inputs = session._inputs()
	session.sim.step()


## One full roll at `speed`, then sticks centred: {rebound: opposite sideslip swing in deg, rate: largest late yaw rate}.
func _roll_and_release(gyro: bool, speed: float) -> Dictionary:
	var session := _session(ID, speed)
	session.gyro_enabled = gyro
	session.commands = {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.3 * float(session.start.throttle)}
	var turned := 0.0
	var ticks := 0
	while turned < 340.0 and ticks < 900:
		_step(session, 1.0)
		turned += absf(rad_to_deg(session.sim.state[RB.RATE])) * session.sim.dt()
		ticks += 1
	var out := {rebound = 0.0, rate = 0.0, roll_time = ticks * session.sim.dt()}
	for k: int in roundi(3.0 / session.sim.dt()):
		_step(session, 0.0)
		var s: PackedFloat64Array = session.sim.state
		if k * session.sim.dt() < 1.2:
			out.rebound = minf(out.rebound, rad_to_deg(atan2(s[RB.VEL + 1], s[RB.VEL])))
		elif k * session.sim.dt() > 2.0:
			out.rate = maxf(out.rate, absf(s[RB.RATE + 2]))
	out.ok = session.sim.fault_reason.is_empty()
	session.free()
	return out


func _run() -> void:
	var gains: Dictionary = Gyro.GAINS[ID]
	var centred := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.4}
	var damped: Dictionary = Gyro.damp(centred, centred, 1.0, 1.0, 1.0, gains)
	_check("each axis opposes its own rate and the throttle is untouched", damped.roll < 0.0 and damped.pitch < 0.0
		and damped.yaw < 0.0 and damped.throttle == 0.4, str(damped))
	var full := {roll = 1.0, pitch = -1.0, yaw = 1.0, throttle = 1.0}
	_check("full stick keeps full throw", Gyro.damp(full, full, 9.0, -9.0, 9.0, gains) == full)
	_check("the correction is limited", Gyro.damp(centred, centred, 0.0, 0.0, 1000.0, gains).yaw == -Gyro.AUTHORITY)
	_check("an invalid rate changes nothing", Gyro.damp(centred, centred, NAN, NAN, NAN, gains) == centred)

	var session := _session(ID)
	_check("a session starts with the gyro off", session.gyro_available() and not session.gyro_enabled and not session.gyro_active())
	var state: PackedFloat64Array = session.sim.state
	state[RB.RATE + 2] = 0.5
	session.sim.state = state
	var off: PackedFloat64Array = session._inputs()
	session.gyro_enabled = true
	var on: PackedFloat64Array = session._inputs()
	_check("on: a nose-right swing gets left rudder", is_equal_approx(on[2], off[2] - 0.5 * float(gains.yaw)), "%.3f -> %.3f" % [off[2], on[2]])
	_check("the throttle and any later input stay the same", on.slice(3) == off.slice(3))
	var steady := Gyro.new()
	var left := 1.0
	for tick: int in 960:
		left = steady.washed(tick, 1.0 / 240.0, 0.0, 0.0, 0.7)[2]
	_check("a steady turn is not fought", absf(left) < 0.02, "%.3f rad/s left of 0.7" % left)
	var fine := Gyro.new()
	fine.washed(0, 1.0 / 240.0, 0.0, 0.0, 0.7)
	_check("the washout history keeps 64 bits", fine.washed(1, 1.0 / 240.0, 0.0, 0.1, 0.7)[2] == 0.7 - 0.7 * (1.0 / 240.0 / Gyro.WASHOUT_S))
	_check("a restart forgets the last turn", steady.washed(0, 1.0 / 240.0, 0.0, 0.0, 0.7)[2] == 0.7)
	# A restart in the air while the last flight is still turning.
	session.reset()
	var trimmed: PackedFloat64Array = session.sim.aux.duplicate()
	state = session.sim.state
	state[RB.RATE] = 3.0
	state[RB.RATE + 2] = 1.0
	session.sim.state = state
	session.reset()
	_check("an airborne restart ignores the last flight's rates", session.start_error.is_empty()
		and session.sim.aux.to_byte_array() == trimmed.to_byte_array(), str(session.sim.aux.slice(0, 4)))
	session.external_driver_enabled = true
	_check("an external driver flies without it", not session.gyro_active())
	session.free()

	var plain := _session("p51d-mustang-120", 25.0)
	plain.gyro_enabled = true
	_check("airplanes without a gyro ignore the switch", not plain.gyro_available() and not plain.gyro_active())
	plain.free()

	for speed: float in [13.0, 20.0, 27.0]:
		var a := _roll_and_release(false, speed)
		var b := _roll_and_release(true, speed)
		_check("%.0f m/s: less tail swing after a roll" % speed, a.ok and b.ok and b.rebound > a.rebound * 0.85,
			"%.1f -> %.1f deg" % [a.rebound, b.rebound])
		_check("%.0f m/s: it settles, and the roll is as fast" % speed, b.rate <= a.rate + 0.05 and absf(b.roll_time - a.roll_time) < 0.05,
			"late yaw rate %.2f -> %.2f rad/s, roll %.2f -> %.2f s" % [a.rate, b.rate, a.roll_time, b.roll_time])

	# Replay: the recorded inputs alone reproduce the flight.
	var flown := _session(ID)
	flown.gyro_enabled = true
	flown.commands = {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.4}
	var tape: Array[PackedFloat64Array] = []
	for k: int in 480:
		_step(flown, 0.8 if k < 160 else 0.0)
		tape.append(flown.sim.inputs.duplicate())
	var again := _session(ID)
	for inputs: PackedFloat64Array in tape:
		again.sim.inputs = inputs
		again.sim.step()
	_check("recorded inputs replay exactly without the gyro", again.sim.state.to_byte_array() == flown.sim.state.to_byte_array())
	flown.free()
	again.free()
	print("Receiver gyro: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)
