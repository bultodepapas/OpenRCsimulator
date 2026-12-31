## A touchdown on one float or one wheel can roll the airframe faster than the friction of a stopped propeller can
## follow. The flight must go on, and the propeller must not turn backwards. It used to stop the simulation.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Heron := preload("res://sim/floatplane_session.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const Glow := preload("res://physics/glow/flight.gd")
const Propulsion := preload("res://physics/propulsion.gd")
const RB := preload("res://physics/rigid_body.gd")
const M := preload("res://physics/math3d.gd")
const HEIGHT := 1.0
const SINK := 2.0
const NEUTRAL := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL: ", label, "  ", detail)


func _run() -> void:
	var hardest := maxf(_heron(-12.0), _heron(12.0))
	_check("Heron E6S rolls faster than the bearing can follow", hardest > 0.0)
	# Two electrics, a gasoline airplane and the glow engines: each shaft family has its own copy of the rest rule.
	for id: String in ["extra_300_electric", "impulso_xl", "big_gasser_123", "stik_glow_61fx_2t", "stik_glow_55ax_2t",
			"stik_glow_fs64v_4t"]:
		hardest = -INF
		for bank: float in [-12.0, 12.0]:
			hardest = maxf(hardest, _airplane(id, bank, NativeStage.BACKEND_REFERENCE))
			if NativeStage.library_status().get("ok", false):
				_airplane(id, bank, NativeStage.BACKEND_NATIVE)
		_check(id + " rolls faster than the bearing can follow", hardest > 0.0)
	print("Stopped propeller touchdown: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _heron(bank: float) -> float:
	var s := Heron.new()
	s.input_enabled = false
	s.external_driver_enabled = true
	root.add_child(s)
	if not s.prepare_floatplane("e6s"):
		_check("Heron E6S prepares", false)
		s.free()
		return -INF
	# Fall from 20 cm above the floating pose, one wing low.
	var pose := s._water_pose.duplicate()
	pose[2] -= 0.2
	_bank(pose, PI * 0.5, bank)
	s._water_pose = pose
	s.reset()
	s.resume()
	var beyond := _settle(s, "Heron E6S, one float, bank %.0f" % bank)
	s.free()
	return beyond


func _airplane(id: String, bank: float, backend: String) -> float:
	var s := Flight.new()
	s.input_enabled = false
	s.external_driver_enabled = true
	root.add_child(s)
	_check("backend is selectable", s.setup_stage_backend(backend))
	s.setup("res://data/aircraft/%s.json" % id)
	if not s.is_flyable():
		_check(id + " flies", false)
		s.free()
		return -INF
	s.engine_running = false
	var body: PackedFloat64Array = s.sim.state.duplicate()
	body[2] = -HEIGHT
	_bank(body, 0.0, bank)
	var sink := M.q_rotate(M.q_conj(body.slice(6, 10)), M.v3(3.0, 0.0, SINK))
	for axis in 3:
		body[3 + axis] = sink[axis]
		body[10 + axis] = 0.0
	var values: PackedFloat64Array = s.sim.continuous.duplicate()
	values[s._rotor_index()] = 0.0
	s.sim.state = body
	s.sim.continuous = values
	s.resume()
	var beyond := _settle(s, "%s, one wheel, bank %.0f, %s" % [id, bank, s.stage_backend_identity().get("backend", backend)])
	s.free()
	return beyond


func _bank(body: PackedFloat64Array, heading: float, bank: float) -> void:
	var q := M.q_from_euler(heading, 0.04, deg_to_rad(bank))
	for k in 4:
		body[6 + k] = q[k]


## Three quarters of a second is enough to touch, roll upright and touch again. Returns by how much the torque that
## keeps the propeller still in the hardest hit exceeds the bearing friction, in N m.
func _settle(s: Flight, label: String) -> float:
	var prop: Dictionary = s.aircraft.model.propulsion
	var limit := 0.0
	if Propulsion.is_electric(prop):
		limit = 60.0 / (TAU * float(prop.motor.kv_rpm_per_volt)) * float(prop.motor.no_load_current_a)
	elif s.glow_is_active():
		var at_rest: Dictionary = Glow.Source.evaluate(prop.glow.profile, 0.001,
			Glow.admission_at(prop.glow, s.sim.continuous[4], 0.001), s.sim.continuous[12], 1.225, false)
		limit = -float(at_rest.shaft_torque_nm)
	else:
		limit = float(prop.shaft.friction[0])
	var still := true
	var stopped := true
	var holding := 0.0
	var airframe := 0.0
	var ran := true
	for i in 180:
		var before: PackedFloat64Array = s.sim.state.slice(RB.RATE, RB.RATE + 3)
		if not s.prepare_external_tick(NEUTRAL).ok or not s.step_external_tick():
			ran = s.sim.fault_reason.is_empty() and not s.crash.is_empty()
			break
		var rpm := s._coupled_rpm(s.sim.continuous)
		var roll: float = (s.sim.state[RB.RATE] - before[0]) * 240.0
		var held := float(prop.rotor_inertia) * roll
		still = still and rpm >= 0.0
		if stopped and held > limit:
			still = still and rpm == 0.0
		stopped = rpm == 0.0
		holding = maxf(holding, held)
		airframe = maxf(airframe, float(s.sim.inertia[0]) * absf(roll))
		if not s.crash.is_empty():
			break
	_check(label + " goes on", ran and s.sim.fault_reason.is_empty(), s.sim.fault_reason)
	_check(label + " never turns the propeller backwards", still)
	print("STOPPED_PROP %s: held %.3f N m, bearing friction %.3f N m, airframe %.1f N m, tick %d, crash %s" % [
		label, holding, limit, airframe, s.sim.tick, not s.crash.is_empty()])
	return holding - limit
