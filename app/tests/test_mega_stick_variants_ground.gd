# MGS-16: every Mega Stick airframe (the high wing and its five shape variants) on the default runway, calm air,
# reference backend. The R168 variants' main legs are raked forward for these two cases (research/mega-stick/
# derive_low.py, the wheel-to-CG angle):
# - takeoff roll: full throttle, light back pressure (elevator +0.25), the rudder holding the runway heading (k = 4 per
#   radian), as a pilot flies a tail-dragger off; it lifts off within 12 s without a ground loop (heading within 10°),
#   prop strike or crash;
# - nose-over: roll to 12 m/s (the biplane to 7 m/s: it leaves the ground at about 11 m/s in the three-point attitude
#   while the engine winds down), chop the throttle and hold neutral elevator: the roll-out ends without a prop strike,
#   ground loop or crash. Full down elevator, the worst stick a pilot can give, noses the high wing over too; it is
#   reported, not gated, so a variant that differs from the high wing shows up in the log.
# Software checks of the model's behaviour only; no physical ground test stands behind them.
# Run: godot --headless --path . --script res://tests/test_mega_stick_variants_ground.gd
extends SceneTree

const Session := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Field := preload("res://data/field_loader.gd")
const Weather := preload("res://physics/wind_config.gd")
const RB := preload("res://physics/rigid_body.gd")
const M := preload("res://physics/math3d.gd")

const IDS := ["mega-stick", "mega-stick-low-wing", "mega-stick-forward-sweep", "mega-stick-aft-sweep",
	"mega-stick-glider", "mega-stick-biplane"]
const HEADING_GAIN := 4.0 # rudder per radian of heading error
const TAKEOFF_ELEVATOR := 0.25
const CHOP_SPEED := {"mega-stick-biplane": 7.0} # m/s; 12 m/s otherwise
const HZ := 240

var _checks := 0
var _failures := 0
var _field: Dictionary


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	print(("ok   " if ok else "FAIL ") + label + ("" if detail.is_empty() else "  " + detail))
	if not ok:
		_failures += 1


func _initialize() -> void:
	_field = Field.load_from().field
	for id: String in IDS:
		_takeoff(id)
		for elevator: float in [0.0, -1.0]:
			_nose_over(id, elevator)
	print("Mega Stick variants ground: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _session(id: String) -> Node:
	var session := Session.new()
	session.input_enabled = false
	session.crash_auto_restart = false
	session.setup_stage_backend("gdscript_reference")
	session.setup(Catalog.entry(id).data, id)
	session.set_field(_field)
	session.setup_weather(Weather.defaults())
	session.start_choice = Session.START_RUNWAY
	session.reset()
	_check(id + " runway start", session.is_flyable() and session.start_error.is_empty(), session.start_error)
	if not session.is_flyable() or not session.start_error.is_empty():
		session.free()
		return null
	return session


func _euler(session: Node) -> PackedFloat64Array:
	return M.q_to_euler(session.sim.state.slice(RB.ATT, RB.ATT + 4))


func _grounded(session: Node) -> bool:
	for compression: float in session.gear_compressions(session.sim.state):
		if compression > 0.0:
			return true
	return false


func _speed(session: Node) -> float:
	var s: PackedFloat64Array = session.sim.state
	return sqrt(s[RB.VEL] ** 2 + s[RB.VEL + 1] ** 2 + s[RB.VEL + 2] ** 2)


func _step(session: Node, throttle: float, elevator: float, heading: float) -> bool:
	var inputs: PackedFloat64Array = session.sim.inputs.duplicate()
	inputs[0] = 0.0
	inputs[1] = elevator
	inputs[2] = clampf(-HEADING_GAIN * wrapf(_euler(session)[0] - heading, -PI, PI), -1.0, 1.0)
	inputs[3] = throttle
	session.sim.inputs = inputs
	session._physics_process(session.sim.dt())
	session.sim.step()
	return session.sim.fault_reason.is_empty() and session.crash.is_empty() and session.prop_strike.is_empty() \
		and not session.sim.paused


func _takeoff(id: String) -> void:
	var session := _session(id)
	if session == null:
		return
	var heading: float = _euler(session)[0]
	var worst := 0.0
	var airborne_ticks := 0
	var lift_off := -1
	var clean := true
	for tick in 12 * HZ:
		clean = _step(session, 1.0, TAKEOFF_ELEVATOR, heading)
		if not clean:
			break
		worst = maxf(worst, absf(wrapf(_euler(session)[0] - heading, -PI, PI)))
		airborne_ticks = 0 if _grounded(session) else airborne_ticks + 1
		if airborne_ticks == HZ / 2:
			lift_off = tick - HZ / 2
			break
	_check(id + " takeoff roll lifts off within 12 s without a ground loop, prop strike or crash",
		clean and lift_off > 0 and rad_to_deg(worst) < 10.0,
		"lift-off %.2f s at %.1f m/s, heading deviation %.2f°, %s" % [lift_off / float(HZ), _speed(session),
			rad_to_deg(worst), str(session.prop_strike.get("why", "") if not session.prop_strike.is_empty() else session.crash.get("why", ""))])
	session.free()


func _nose_over(id: String, elevator: float) -> void:
	var session := _session(id)
	if session == null:
		return
	var heading: float = _euler(session)[0]
	var clean := true
	var rolled := false
	for tick in 12 * HZ:
		clean = _step(session, 1.0, 0.0, heading)
		if not clean or _speed(session) >= float(CHOP_SPEED.get(id, 12.0)):
			rolled = _grounded(session)
			break
	var min_pitch := INF
	var max_pitch := -INF
	if clean and rolled:
		for tick in 10 * HZ:
			clean = _step(session, 0.0, elevator, heading)
			if not clean or _speed(session) < 1.0:
				break
			var pitch: float = _euler(session)[1]
			min_pitch = minf(min_pitch, pitch)
			max_pitch = maxf(max_pitch, pitch)
	var label := "%s throttle chop at %.0f m/s, elevator %+.0f: the roll-out ends without a prop strike or crash" % [id,
		float(CHOP_SPEED.get(id, 12.0)), elevator]
	var detail := "pitch %.1f° to %.1f°, %s" % [rad_to_deg(min_pitch), rad_to_deg(max_pitch),
		str(session.prop_strike.get("why", "") if not session.prop_strike.is_empty() else session.crash.get("why", ""))]
	if elevator == 0.0:
		_check(label, rolled and clean, detail)
	else:
		print("info %s: %s  %s" % [label, "clean" if rolled and clean else "struck", detail])
	session.free()
