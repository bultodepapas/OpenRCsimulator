# TT-14: the Turbo Lumber's flaps end to end. Manual travel and elevator mix, lift and drag, the session actuator, a
# hands-off deployment, replay, and the drawn flaps. Software and plausibility checks; not flight validation.
extends SceneTree

const AircraftData := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")

const ID := "turbo-lumber-evolution"
const RHO := 1.225
const FULL := 36.636
const HALF := 20.692

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _initialize() -> void:
	call_deferred("_run")


## Whole-airplane lift and drag coefficients, elevator neutral.
func _coefficients(model: Dictionary, alpha: float, flap_deg: float) -> Vector2:
	var speed := 11.0
	var s := RB.make_state(M.v3(0, 0, -100), M.v3(speed * cos(alpha), 0, speed * sin(alpha)), M.q_identity(), M.v3(0, 0, 0))
	var d := {elevator = 0.0, aileron_right = 0.0, aileron_left = 0.0, rudder = 0.0, flap = deg_to_rad(flap_deg)}
	var l := Aero.loads(s, Air.compute(s, M.v3(0, 0, 0), RHO), d, model, RHO)
	var qs := 0.5 * RHO * speed * speed * float(model.reference.S)
	return Vector2(-l[2] * cos(alpha) + l[0] * sin(alpha), -l[0] * cos(alpha) - l[2] * sin(alpha)) / qs


func _max_lift(model: Dictionary, flap_deg: float) -> float:
	var best := -INF
	for step: int in 60:
		best = maxf(best, _coefficients(model, deg_to_rad(0.5 * step), flap_deg).x)
	return best


func _session(mode := "ideal") -> Node:
	var session := FlightSession.new()
	session.setup(Catalog.data_for(ID, mode), ID)
	root.add_child(session)
	session.reset()
	return session


func _fly(session: Node, seconds: float) -> bool:
	for _tick: int in roundi(seconds / session.sim.dt()):
		session.sim.inputs = session._inputs() # no pilot: only the flap request changes
		session.sim.step()
		if not session.sim.fault_reason.is_empty() or not session.crash.is_empty():
			return false
	return true


func _pitch_deg(session: Node) -> float:
	var s: PackedFloat64Array = session.sim.state
	return rad_to_deg(M.q_to_euler(M.quat(s[RB.ATT], s[RB.ATT + 1], s[RB.ATT + 2], s[RB.ATT + 3]))[1])


func _speed(session: Node) -> float:
	var s: PackedFloat64Array = session.sim.state
	return M.norm(M.v3(s[RB.VEL], s[RB.VEL + 1], s[RB.VEL + 2]))


## Hands off from trimmed level flight: flaps to `amount`, then the changes after they settle.
func _deploy(amount: float, seconds := 12.0) -> Dictionary:
	var session := _session()
	var out := {ok = session.is_flyable(), speed0 = _speed(session), peak = 0.0}
	session.set_flaps(amount)
	var pitch0 := _pitch_deg(session)
	for _step: int in roundi(seconds * 10.0):
		out.ok = out.ok and _fly(session, 0.1)
		out.peak = maxf(out.peak, absf(_pitch_deg(session) - pitch0))
	out.speed = _speed(session)
	out.angle = session.flap_angle_deg()
	out.climb = -session.sim.state[RB.POS + 2]
	session.free()
	return out


func _run() -> void:
	for mode: String in ["ideal", "pack"]:
		var loaded: Dictionary = AircraftData.load_file(Catalog.data_for(ID, mode))
		_check("%s data loads with simulated flaps" % mode, loaded.ok and loaded.model.has("flaps"), str(loaded.get("errors", "")))
	var model: Dictionary = AircraftData.load_file(Catalog.data_for(ID, "ideal")).model
	var flaps: Dictionary = model.flaps
	_check("manual 35 mm full and 20 mm half flap", absf(flaps.max_angle_deg - FULL) < 0.001 and absf(flaps.takeoff_angle_deg - HALF) < 0.001)
	_check("manual 16/30 % down-elevator mix", is_equal_approx(flaps.elevator_mix_per_flap_fraction, 0.30)
		and absf(flaps.elevator_mix_per_flap_fraction * flaps.takeoff_fraction - 0.16) < 0.015)

	var clean := _max_lift(model, 0.0)
	var half := _max_lift(model, HALF)
	var full := _max_lift(model, FULL)
	_check("flaps raise maximum lift step by step", half > clean + 0.05 and full > half + 0.02, "%.3f / %.3f / %.3f" % [clean, half, full])
	_check("the gains follow the wing-level estimate (+0.22 / +0.31)", absf(half - clean - 0.22) < 0.03 and absf(full - clean - 0.31) < 0.03)
	print("     stall speed 1 g: clean %.2f, half %.2f, full %.2f m/s" % [
		sqrt(2.0 * 2.19 * 9.80665 / (RHO * model.reference.S * clean)), sqrt(2.0 * 2.19 * 9.80665 / (RHO * model.reference.S * half)),
		sqrt(2.0 * 2.19 * 9.80665 / (RHO * model.reference.S * full))])
	var drag := [_coefficients(model, 0.05, 0.0).y, _coefficients(model, 0.05, HALF).y, _coefficients(model, 0.05, FULL).y]
	_check("flaps add drag step by step", drag[1] > drag[0] and drag[2] > drag[1], str(drag))

	for mode: String in ["ideal", "pack"]:
		var session := _session(mode)
		_check("%s flight offers flaps and starts with them up" % mode, session.is_flyable() and session.flaps_available() and session.flap_angle_deg() == 0.0)
		_check("the flap command is accepted", session.set_flaps(1.0))
		_check("flaps take 2 s", _fly(session, 1.0) and absf(session.flap_angle_deg() - FULL / 2.0) < 0.5 and _fly(session, 1.1)
			and absf(session.flap_angle_deg() - FULL) < 0.001, str(session.flap_angle_deg()))
		session.reset()
		_check("a restart raises them", session.flap_angle_deg() == 0.0)
		session.free()

	for amount: float in [flaps.takeoff_fraction, 1.0]:
		var result := _deploy(amount)
		print("     hands off, flaps %.0f deg: %.1f -> %.1f m/s, largest pitch change %.1f deg" % [result.angle, result.speed0, result.speed, result.peak])
		_check("hands-off flaps slow the airplane without a loss of control", result.ok and result.speed < result.speed0 - 0.5 and result.peak < 30.0)

	var airplane: Dictionary = AirplaneBuilder.build(ID)
	root.add_child(airplane.root)
	for side: String in ["flap_left", "flap_right"]:
		var mesh: MeshInstance3D = airplane.root.find_child(side, true, false)
		var rest: AABB = mesh.global_transform * mesh.get_aabb()
		AirplaneBuilder.apply_flaps(airplane, FULL)
		var down: AABB = mesh.global_transform * mesh.get_aabb()
		AirplaneBuilder.apply_flaps(airplane, 0.0)
		_check("%s is drawn down and back up" % side, down.position.y < rest.position.y - 0.02
			and (mesh.global_transform * mesh.get_aabb()).is_equal_approx(rest), "%.3f m" % (rest.position.y - down.position.y))
	airplane.root.free()
	print("TT-14 Turbo Lumber flaps: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)
