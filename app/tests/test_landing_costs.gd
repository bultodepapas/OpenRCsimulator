extends SceneTree
## What ordinary and hard contacts cost, flown through the real session and the real profiles.
## Belly landers must land free, a hard landing must cost, and the limits must follow the size of the airplane.
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const FlightSession := preload("res://sim/flight_session.gd")
const Incident := preload("res://economy/incident.gd")
const Catalog := preload("res://economy/catalog.gd")
const Routes := preload("res://economy/routes.gd")
const Contract := preload("res://physics/aircraft_contact_contract.gd")
const Aircraft := preload("res://physics/aircraft_data.gd")
const Events := preload("res://sim/aircraft_contact_events.gd")

const LANDING_S := 2.5
## Peak depth of the soft hull per metre per second of vertical speed (60 rad/s, damping ratio 0.7).
const DEPTH_PER_MPS := 0.00765

var checks := 0
var failures := 0


func _initialize() -> void:
	_belly_landings()
	_zones_bill_their_own_part()
	_limits_ignore_size()
	print("landing costs: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func check(label: String, passed: bool, detail: Variant = "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label, ": ", str(detail))


func _belly_landings() -> void:
	# Pitch in degrees, sink in m/s, motor off before the touch.
	for flown: Array in [[0.0, 0.3], [2.0, 0.5], [4.0, 0.3], [4.0, 0.5]]:
		var soft := _land("moonrunner-x99", flown[0], flown[1])
		check("MoonRunner normal belly landing is free at %s deg, %s m/s" % flown,
			not soft.crashed and soft.touched and soft.cents == 0, soft)
	var firm := _land("moonrunner-x99", 0.0, 2.2)
	check("a hard MoonRunner landing costs money", firm.cents > 0, firm)
	var nose := _land("moonrunner-x99", -25.0, 6.0)
	check("a MoonRunner dive into the ground costs more", nose.cents > firm.cents, nose)
	# A turning propeller with power on is broken by the ground, folding or not.
	var loaded := Catalog.load_for("moonrunner-x99")
	var physical := Aircraft.load_file(Routes.entry("moonrunner-x99").data)
	var bindings := Contract.describe(physical.model, true)
	for sample: Array in [[5500.0, 14.0, false], [5500.0, 24.0, true], [9000.0, 14.0, true]]:
		var strike := Events.strike_event({"tick": 1, "rpm": sample[0], "point_ned": PackedFloat64Array([0, 0, 0]),
			"velocity_ned": PackedFloat64Array([sample[1], 0, 0])}, 1, preload("res://physics/hull_contact.gd").law(), bindings)
		var owner := _observe("moonrunner-x99", loaded, bindings, strike)
		check("folding propeller at %s rpm and %s m/s, broken: %s" % sample,
			(owner._assessment.components.get("propeller_main", {}).get("disposition") == "replace") == sample[2], owner.report.get("lines"))


func _zones_bill_their_own_part() -> void:
	# A point is named after the part a pilot sees there. The bill must name the same part.
	for id: String in _routes():
		var loaded := Catalog.load_for(id)
		var prices := {}
		for part: Dictionary in loaded.dossier.components:
			prices[part.id] = int(part.unit_minor) * int(part.quantity)
		for zone: Dictionary in loaded.damage_profile.zones:
			var tail := false
			var wing := false
			var own := false
			for word: String in ["stab", "fin_", "rudder", "elevator"]:
				tail = tail or word in zone.probe_id
			for word: String in ["wing_tip", "wingtip"]:
				wing = wing or word in zone.probe_id
			for part: String in zone.component_ids:
				own = own or not _is_body(part)
				if wing:
					check("%s %s bills the wing alone" % [id, zone.probe_id], not _is_body(part), zone.component_ids)
				var rule: Dictionary = zone.component_responses.get(part, zone.response)
				check("%s %s service stays under a new %s" % [id, zone.probe_id, part],
					int(rule.service_minor_by_component.get(part, 0)) <= prices[part], rule)
			if tail:
				check("%s %s bills the tail" % [id, zone.probe_id], own, zone.component_ids)
		for row: Dictionary in loaded.damage_profile.propeller_followups:
			check("%s propeller follow-up stays under a new %s" % [id, row.component_id], int(row.service_minor) <= prices[row.component_id], row)


func _is_body(part: String) -> bool:
	return part.contains("fuselage") or part in ["body", "cabane"]


func _limits_ignore_size() -> void:
	# The same vertical speeds on a 0.8 kg, a 9 kg and a 25 kg airplane.
	var table := {}
	for spec: Array in [["extra-300-electric", "wing"], ["mega-stick", "wing"], ["a10-thunderbolt", "wing"]]:
		table[spec[0]] = []
		var loaded := Catalog.load_for(spec[0])
		var physical := Aircraft.load_file(Routes.entry(spec[0]).data)
		var bindings := Contract.describe(physical.model, true)
		var index := -1
		for zone: Dictionary in loaded.damage_profile.zones:
			if zone.source == "hull" and spec[1] in str(zone.component_ids[0]) and index < 0:
				for i: int in bindings.hull_probes.size():
					if bindings.hull_probes[i].id == zone.probe_id:
						index = i
		for speed: float in [0.35, 1.5, 6.5]:
			var made := Events.hull_events([{"index": index, "new": true, "depth_m": speed * DEPTH_PER_MPS, "normal_speed_mps": speed}],
				bindings, PackedStringArray(), 1)
			var owner := _observe(spec[0], loaded, bindings, made.events[0])
			table[spec[0]].append(int(owner.report.get("known_subtotal_minor", 0)))
		var row: Array = table[spec[0]]
		check("%s light, medium and hard hits rise from free" % spec[0], row[0] == 0 and row[1] > 0 and row[2] > row[1], row)
	print("wing hit at 0.35, 1.5 and 6.5 m/s, cents: ", table)
	var small := _wing_limit("extra-300-electric")
	var reference := _wing_limit("jensen-das-ugly-stik-60")
	var large := _wing_limit("a10-thunderbolt")
	# The hull spring is normalized by mass: equal depth is equal vertical speed at any weight.
	check("replacement depth is the same for every size", small == reference and reference == large and large > 0.0, [small, reference, large])
	check("a structure with its own crash depth survives in proportion", is_equal_approx(_wing_limit("moonrunner-x99"), reference * 1.5), _wing_limit("moonrunner-x99"))
	check("no airplane is billed for resting on the ground", _routes().all(func(id: String) -> bool:
		return Catalog.load_for(id).damage_profile.zones.all(func(zone: Dictionary) -> bool:
			return zone.response.channel != "depth_m" or zone.response.clear_below >= 0.003)))


func _wing_limit(id: String) -> float:
	for zone: Dictionary in Catalog.load_for(id).damage_profile.zones:
		if zone.source == "hull" and "wing" in str(zone.component_ids[0]) and zone.response.channel == "depth_m":
			return zone.response.replace_at
	return 0.0


func _routes() -> Array:
	return Array(Routes.ids()).filter(func(id: String) -> bool: return id != "xcell-60-research")


func _observe(id: String, loaded: Dictionary, bindings: Dictionary, event: Dictionary) -> RefCounted:
	var owner := Incident.new()
	owner.begin_with_catalog(loaded, id, loaded.dossier.source_sha256)
	owner.observe({"tick": 1, "events": [event]}, bindings, false)
	owner.evaluate_pending()
	return owner


## Put the airplane a centimetre above the grass, descending, with the throttle closed, and let it slide.
func _land(id: String, pitch_deg: float, sink: float) -> Dictionary:
	var session := FlightSession.new()
	session.setup(Routes.entry(id).data, id)
	root.add_child(session)
	session.input_enabled = false
	session.soft_hull_contacts = true
	session.reset()
	var identity := str(session.aircraft.input_identity.sha256)
	var owner := Incident.new()
	owner.begin_with_catalog(Catalog.load_for(id, identity), id, identity)
	var bindings: Dictionary = session.contact_contract()
	var attitude := M.q_from_euler(0.0, deg_to_rad(pitch_deg), 0.0)
	var hull: PackedFloat64Array = session.aircraft.model.crash_hull
	var low := -INF
	for i: int in range(0, hull.size(), 3):
		low = maxf(low, M.q_rotate(attitude, hull.slice(i, i + 3))[2])
	var speed := float(session.aircraft.model.get("start_speed", 15.0)) * 0.95
	session.sim.reset(RB.make_state(M.v3(0, 0, -(low + 0.01)), M.q_rotate(M.q_conj(attitude), M.v3(speed, 0, sink)), attitude, M.v3(0, 0, 0)))
	session.sim.inputs[3] = 0.0
	session.sim.set_paused(false)
	var seen := {touched = false}
	session.contact_events_changed.connect(func() -> void:
		seen.touched = true
		owner.observe(session.contact_events(), bindings, not session.crash.is_empty()))
	for tick: int in int(LANDING_S / session.sim.dt()):
		session._physics_process(session.sim.dt())
		if not session.crash.is_empty():
			break
		session.sim.step()
	owner.evaluate_pending()
	var lines := []
	for line: Dictionary in owner.report.get("lines", []):
		lines.append("%s:%s" % [line.get("component_id", line.get("id")), line.get("amount_minor")])
	var peaks := {}
	for part: String in owner._summaries:
		peaks[part] = owner._summaries[part].peaks
	var out := {touched = seen.touched, crashed = not session.crash.is_empty(), cents = int(owner.report.get("known_subtotal_minor", 0)), lines = lines, peaks = peaks}
	print("%s pitch %s sink %s: %d cents, crashed %s" % [id, pitch_deg, sink, out.cents, out.crashed])
	session.free()
	return out
