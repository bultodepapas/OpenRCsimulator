## Observe the stock runway lesson through the fixed-wing statistics classifier.
extends RefCounted

const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")

signal finished(result: Dictionary)

const APPROACH_TICKS := 60
var _down_rates := PackedFloat64Array()
var _count := 0
var _previous_tick := -1
var _contact_seen := false
var _pre_contact := {}

var runway: Dictionary
var eastbound: bool
var touchdown := {}
var result := {}
var stayed_on_runway := true
var main_supported := false
var incident_reason := ""


func _init(surface: Dictionary, east: bool) -> void:
	_down_rates.resize(APPROACH_TICKS)
	runway = surface.duplicate(true)
	eastbound = east


func reset() -> void:
	_count = 0
	_previous_tick = -1
	_contact_seen = false
	_pre_contact = {}
	touchdown = {}
	result = {}
	stayed_on_runway = true
	main_supported = false
	incident_reason = ""


func coordinates(north: float, east: float) -> Dictionary:
	var sign_east := 1.0 if eastbound else -1.0
	return {cross_track_m = -sign_east * (north - float(runway.center_north)),
		threshold_m = 0.5 * float(runway.length_east_west) + sign_east * (east - float(runway.center_east))}


func observe(session: Node, profile: Dictionary, sample: Dictionary, events: Array) -> void:
	if not result.is_empty():
		return
	if not sample.get("valid", false) or session._controller_lost:
		_finish("interrupted", int(sample.tick))
		return
	_observe_approach(sample)
	if incident_reason.is_empty() and (sample.get("incident", false) or sample.get("terminal", false)):
		if not session.prop_strike.is_empty():
			incident_reason = "Propeller strike"
		else:
			incident_reason = str(session.crash.get("why", ""))
	if sample.get("supported", false):
		var wheels := _wheel_support(session, profile)
		for event: Dictionary in events:
			if touchdown.is_empty() and not wheels.is_empty() and event.type == "semantic" and event.event.type == "TOUCHDOWN":
				touchdown = wheels.position.duplicate()
				touchdown.tick = int(sample.tick)
		if not wheels.is_empty():
			stayed_on_runway = stayed_on_runway and wheels.on_runway
			main_supported = main_supported or wheels.main
	if sample.get("terminal", false):
		_finish("crash", int(sample.tick))
		return
	for event: Dictionary in events:
		if event.type != "landing":
			continue
		var outcome := str(event.kind)
		if event.outcome == "unknown":
			outcome = "interrupted"
		elif event.reason == "disqualifying_incident":
			outcome = "incident"
		elif outcome == "full_stop":
			if event.outcome != "success":
				outcome = "uncontrolled_stop"
			elif touchdown.is_empty() or not main_supported:
				outcome = "interrupted"
			elif not stayed_on_runway:
				outcome = "off_runway"
		_finish(outcome, int(event.tick))
		return


## Keep the last quarter second of accepted airborne sink rates. Freeze
## at the first contact so a bounce or the impact impulse cannot rewrite it.
func _observe_approach(sample: Dictionary) -> void:
	if _contact_seen:
		return
	var tick := int(sample.tick)
	if sample.get("supported", false) or sample.get("ground_contact", false) or sample.get("incident", false) or sample.get("terminal", false):
		_contact_seen = true
		if _count == APPROACH_TICKS and tick == _previous_tick + 1:
			var sum := 0.0
			for value in _down_rates:
				sum += value
			_pre_contact = {first_tick = tick - APPROACH_TICKS, last_tick = tick - 1, mean_sink_mps = sum / APPROACH_TICKS}
		return
	if tick == _previous_tick:
		return
	if tick != _previous_tick + 1:
		_count = 0
	_previous_tick = tick
	var velocity: Variant = sample.get("velocity_ned")
	if not velocity is PackedFloat64Array or velocity.size() != 3 or not is_finite(velocity[2]):
		_count = 0
		return
	_down_rates[tick % APPROACH_TICKS] = velocity[2]
	_count = mini(_count + 1, APPROACH_TICKS)


## Wheel positions at this accepted endpoint. Tailwheel-first contact is valid.
func _wheel_support(session: Node, profile: Dictionary) -> Dictionary:
	var state: PackedFloat64Array = session.sim.state
	var compression: PackedFloat64Array = session.gear_compressions(state)
	var gear: Dictionary = session.current_landing_gear()
	var touching := 0
	var on_runway := true
	var main := false
	var north := 0.0
	var east := 0.0
	var attitude := state.slice(RB.ATT, RB.ATT + 4)
	for i: int in compression.size():
		if compression[i] <= 0.00001:
			continue
		var arm := M.q_rotate(attitude, gear.contacts[i].position)
		var point := coordinates(state[0] + arm[0], state[1] + arm[1])
		north += state[0] + arm[0]
		east += state[1] + arm[1]
		touching += 1
		on_runway = on_runway and absf(point.cross_track_m) <= 0.5 * float(runway.width_north_south) \
			and point.threshold_m >= 0.0 and point.threshold_m <= float(runway.length_east_west)
		main = main or i in profile.main_indices
	return {on_runway = on_runway, main = main, position = coordinates(north / touching, east / touching)} if touching else {}


func interrupted_result(tick: int) -> Dictionary:
	return {rules_version = 1, outcome = "interrupted", tick = tick, touchdown = touchdown.duplicate()}


func interrupt(tick: int) -> void:
	if result.is_empty():
		_finish("interrupted", tick)


func _finish(outcome: String, tick: int) -> void:
	result = {rules_version = 1, outcome = outcome, tick = tick, touchdown = touchdown.duplicate()}
	if not _pre_contact.is_empty() and not touchdown.is_empty() and outcome != "interrupted":
		result.pre_contact = _pre_contact.duplicate()
	if not incident_reason.is_empty() and outcome in ["crash", "incident"]:
		result.incident_reason = incident_reason
	finished.emit(result.duplicate(true))


static func feedback(outcome: String) -> String:
	match outcome:
		"full_stop": return "Full stop. You held the runway."
		"touch_and_go": return "Touch-and-go. Try holding the rollout."
		"bounce_departure": return "The model left the runway again."
		"off_runway": return "Full stop outside the runway goal. Aim for the centerline."
		"uncontrolled_stop": return "The aircraft stopped without confirmed controlled support."
		"crash": return "The aircraft crashed. Review the incident before retrying."
		"incident": return "An incident interrupted the landing."
		_: return "Attempt interrupted."
