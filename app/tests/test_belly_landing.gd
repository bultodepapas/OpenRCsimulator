# A gear-up landing on each retractable airplane: a gentle one slides to a stop with the flight still alive and a
# small bill, a hard one ends the flight. Stowed wheels are airframe (physics/retractable_gear.gd), so only the crash
# hull may decide. Run: godot --headless --path . --script res://tests/test_belly_landing.gd
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Costs := preload("res://economy/catalog.gd")
const Gear := preload("res://physics/retractable_gear.gd")
const Incident := preload("res://economy/incident.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Session := preload("res://sim/flight_session.gd")

const A10 := "a10-thunderbolt"
## Sink rates in m/s. The hull law ends a flight at 2.5 J/kg, about 2.24 m/s for one point that carries all the mass.
const GENTLE := 1.0
const HARD := 4.0
const STOPPED_MPS := 0.05
const LIMIT_S := 25.0
## A gentle belly landing may cost repairs, never a large part of the airplane.
const GENTLE_BILL_FRACTION := 0.05

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var covered := PackedStringArray()
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		var session := Session.new()
		session.input_enabled = false
		session.crash_auto_restart = false
		session.soft_hull_contacts = true
		session.setup(entry.data, entry.id)
		if session.gear_is_retractable():
			covered.append(entry.id)
			_stowed_contacts(entry.id, session)
			_gentle(entry.id, session, GENTLE)
			_hard(entry.id, session)
		session.free()
	_check("the four retractable airplanes were flown %s" % covered,
		A10 in covered and "f4u-corsair-250" in covered and "p51d-mustang-120" in covered
		and "sebart-avanti-s-a200-p100rx" in covered)
	print("Belly landings: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
	print(("ok   " if passed else "FAIL ") + label)


## Lowest stowed point of the crash hull, and of the wheels, in body-down metres.
func _lowest(session: Session) -> PackedFloat64Array:
	var hull := -INF
	var points: PackedFloat64Array = session.aircraft.model.crash_hull
	for i in range(2, points.size(), 3):
		hull = maxf(hull, points[i])
	var wheel := -INF
	for contact: Dictionary in Gear.pose(session.aircraft.model.landing_gear, 0.0).contacts:
		wheel = maxf(wheel, contact.position[2])
	return PackedFloat64Array([hull, wheel])


func _stowed_contacts(id: String, session: Session) -> void:
	var low := _lowest(session)
	_check("%s: no stowed wheel hangs below the crash hull (hull %.4f m, wheel %.4f m)" % [id, low[0], low[1]],
		low[1] <= low[0] + 1.0e-9)
	var gear: Dictionary = session.aircraft.model.landing_gear
	var transit := true
	for contact: Dictionary in Gear.pose(gear, 0.5).contacts:
		transit = transit and contact.max_compression == 0.0 and contact.stiffness == 0.0
	_check("%s: a wheel in transit still carries nothing and is terminal to touch" % id, transit)


## Level, power off, at 95 % of the start speed, the lowest point 1 cm above the runway. The commands stay neutral.
func _land(id: String, session: Session, sink: float) -> Dictionary:
	session.reset()
	var low := _lowest(session)
	var speed: float = 0.95 * float(session.aircraft.model.start_speed)
	session.sim.reset(RB.make_state(M.v3(0, 0, -maxf(low[0], low[1]) - 0.01), M.v3(speed, 0, sink),
		M.q_identity(), M.v3(0, 0, 0)))
	session.sim.inputs[3] = 0.0
	session.sim.set_paused(false)
	var bill := Incident.new()
	var hash_value := str(session.aircraft.input_identity.sha256)
	var costs := Costs.load_for(id, hash_value)
	bill.begin_with_catalog(costs, id, hash_value)
	var bindings: Dictionary = session.contact_contract()
	var observe := func() -> void: bill.observe(session.contact_events(), bindings, not session.crash.is_empty())
	session.contact_events_changed.connect(observe)
	var stopped := false
	for tick in int(LIMIT_S / session.sim.dt()):
		session._physics_process(session.sim.dt())
		session.sim.step()
		if not session.crash.is_empty() or not session.sim.fault_reason.is_empty():
			break
		if M.norm(session.sim.state.slice(RB.VEL, RB.VEL + 3)) < STOPPED_MPS:
			stopped = true
			break
	bill.evaluate_pending()
	session.contact_events_changed.disconnect(observe)
	var whole := 0
	for part: Dictionary in costs.dossier.components:
		whole += int(part.quantity) * int(part.unit_minor)
	var lines := PackedStringArray()
	for line: Dictionary in bill.report.get("lines", []):
		if line.amount_minor:
			lines.append("%s %s" % [line.id, line.amount_minor])
	return {stopped = stopped, crash = session.crash, fault = session.sim.fault_reason, distance = session.sim.state[0],
		time = session.sim.time(), bill = int(bill.report.get("total_minor", 0)), whole = whole, lines = lines}


func _gentle(id: String, session: Session, sink: float) -> void:
	var flight := _land(id, session, sink)
	_check("%s: %.1f m/s belly landing slides to a stop (%.1f m, %.1f s)%s" % [id, sink, flight.distance, flight.time,
		"" if flight.crash.is_empty() else ", ended by " + str(flight.crash.get("reason", flight.crash))],
		flight.stopped and flight.crash.is_empty() and flight.fault.is_empty() and flight.distance > 5.0)
	_check("%s: %.1f m/s belly landing costs $%.2f of $%.2f %s" % [id, sink, flight.bill / 100.0, flight.whole / 100.0,
		flight.lines], flight.bill <= GENTLE_BILL_FRACTION * flight.whole)


func _hard(id: String, session: Session) -> void:
	var flight := _land(id, session, HARD)
	_check("%s: %.1f m/s belly landing breaks the airplane ($%.2f %s)" % [id, HARD, flight.bill / 100.0, flight.lines],
		not flight.crash.is_empty())
