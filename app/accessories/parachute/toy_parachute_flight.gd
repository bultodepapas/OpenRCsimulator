## TPD-03. One-way fixed-wing attachment. All distances in m, body FRD to world NED.
## The session owns this binding. No stages, RNG draws or aircraft control channels.
extends RefCounted

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const Field := preload("res://accessories/parachute/toy_parachute_field.gd")
const M := preload("res://physics/math3d.gd")
const Mount := preload("res://accessories/parachute/toy_parachute_mount.gd")
const Ground := preload("res://physics/ground_contact.gd")
const STIK := Mount.STIK

class Boundary:
	var current: RefCounted
	var previous: RefCounted
	var denied := -1

var _session: Node
var _mount: Dictionary
var _diameters := PackedFloat64Array()
var _batch := false
var _lights := "auto"
var _fabric_key := ""
var _field := Field.new()
var _edge := -1
var _cancel := -1

var accepted: Boundary
var model: RefCounted:
	get: return accepted.current


func install(session: Node, sizes: PackedFloat64Array, batch: bool, lights: String,
		aircraft_scale: float = 1.0, fabric_key := "") -> bool:
	var identity: Dictionary = session.workshop_identity
	var base_id: String = session.expected_aircraft_id
	if not identity.is_empty():
		if identity.get("trial_id") != base_id or identity.get("format") != "openrc-aircraft-trial v1":
			return false
		base_id = identity.base_id
	elif aircraft_scale != 1.0:
		return false
	var fit := Mount.resolve(base_id, aircraft_scale)
	if fit.is_empty() or session.sim.tick != 0 or session.sim.dt() != Law.H \
			or session.sim.attachment != null \
			or lights not in ["auto", "off", "on"] or not _field.configure(session.environment):
		return false
	_mount = fit
	_session = session
	_diameters = sizes.duplicate()
	_batch = batch
	_lights = lights
	_fabric_key = fabric_key
	var fresh := fresh_boundary()
	if fresh == null:
		return false
	session.toy_drop = self
	adopt(fresh)
	return true


func installed_mount() -> Dictionary:
	return _mount.duplicate()


func needs_clearance(endpoint: int) -> bool:
	return _cancel != endpoint and (_edge == endpoint or model.next_due >= 0)


func fresh_boundary() -> Boundary:
	var fresh := Boundary.new()
	fresh.current = Law.new()
	if not fresh.current.configure(_diameters, _batch, 0):
		return null
	fresh.previous = fresh.current
	return fresh


func adopt(boundary: Boundary, cancelled := false) -> void:
	_edge = -1
	_cancel = boundary.current.tick + 1 if cancelled else -1
	_session.sim.attachment = self
	accepted = boundary


func request() -> void:
	if not _session.sim.paused and _session.holds.is_empty() and _session.crash.is_empty() \
			and not model.busy and model.remaining > 0:
		_edge = model.tick + 1


func discard_press() -> void:
	_edge = -1


func cancel() -> void:
	discard_press()
	if model.next_due >= 0:
		_cancel = model.tick + 1


static func outlet(s: PackedFloat64Array, cg: PackedFloat64Array, fit: Dictionary,
		index: int, count: int) -> Dictionary:
	# Aft is negative forward. The velocity includes the carrier's rotation at this exact roll.
	var aft: float = fit.mount_aft + Mount.station(index, count) * fit.pod_scale
	var arm := M.v3(fit.le + cg[0] - aft, -cg[1], fit.thrust + cg[2] - fit.exit_up)
	var q := s.slice(6, 10)
	return {position = M.add(s.slice(0, 3), M.q_rotate(q, arm)),
		velocity = M.q_rotate(q, M.add(s.slice(3, 6), M.cross(s.slice(10, 13), arm)))}


func _clear(s: PackedFloat64Array, position: PackedFloat64Array, tick: int, aux: PackedFloat64Array) -> int:
	# Sample each end with its own gear extension, including mid-retraction.
	# Use only this flight's validated surfaces. Exact tangency counts as contact.
	# A banked wingtip can touch first, with the wheels and belly still clear.
	if _session.touches_ground(s):
		return 0
	var gear: Dictionary = _session.current_landing_gear(aux)
	var wheels := Ground.compressions(s, gear, _session.ground_surfaces, _session.environment.lake)
	if wheels.is_empty():
		return -1
	for compression: float in wheels:
		if not is_finite(compression):
			return -1
		if compression >= 0.0:
			return 0
	var probe := position.duplicate()
	probe[2] += Law.PROBE_M
	var hit := _field.support(probe, probe, tick * Law.H, tick * Law.H)
	return -1 if not hit.ok else int(not hit.hit)


func prepare(endpoint: int, body: PackedFloat64Array, next_aux: PackedFloat64Array) -> Boundary:
	var old := accepted
	if old.current.tick + 1 != endpoint:
		return null
	var intent := "cancel" if _cancel == endpoint else "release" if _edge == endpoint else "none"
	var airborne := false
	var position := PackedFloat64Array()
	var velocity := PackedFloat64Array()
	if needs_clearance(endpoint):
		var marker: int = _session._native_clear_marker
		if marker >= 0 and (marker >> 2) != endpoint:
			return null
		var crash_pending: bool = marker < 0 and _session._pending_contact_tick == endpoint \
			and _session._pending_crash != null
		if _session.crash.is_empty() and not crash_pending:
			var cg: PackedFloat64Array = _session.aircraft.model.cg_le
			var before: PackedFloat64Array = _session.sim.state
			var count := _diameters.size()
			var index: int = count - old.current.remaining
			var exit := outlet(body, cg, _mount, index, count)
			position = exit.position
			velocity = exit.velocity
			var initial := outlet(before, cg, _mount, index, count)
			var a := _clear(before, initial.position, endpoint - 1, _session.sim.aux)
			var b := _clear(body, position, endpoint, next_aux)
			if mini(a, b) < 0:
				return null
			airborne = a == 1 and b == 1
	if _session._weather.has_turbulence() and not old.current.settled:
		var index: int = _session._turbulence_aux_index
		var aux: PackedFloat64Array = _session.sim.aux
		if index < 0 or aux.size() != index + 7 or aux[index + 6] != (endpoint - 1) * Law.H:
			return null
	var next := Boundary.new()
	next.previous = old.current
	next.current = old.current.fork()
	next.denied = endpoint if intent == "release" and not airborne else old.denied
	if not next.current.advance(endpoint, intent, airborne, position, velocity, _field.air, _field.support):
		return null
	return next


func checkpoint() -> Dictionary:
	if model.tick != _session.sim.tick:
		return {}
	# Unconsumed live presses never survive a seek. Accepted batch interruption does.
	return {recipe = _mount.recipe + _fabric_key, lights = _lights, model = model.checkpoint(), cancelled = _cancel == model.tick + 1}


func stage_restore(record: Variant, tick: Variant) -> Boundary:
	if not record is Dictionary or record.size() != 4 or not record.get("recipe") is String \
			or record.recipe != _mount.recipe + _fabric_key or not record.get("lights") is String or record.lights != _lights \
			or not record.get("model") is Dictionary or not record.get("cancelled") is bool or not tick is int:
		return null
	var next := fresh_boundary()
	if not next.current.restore(record.model) or next.current.tick != tick \
			or (record.cancelled and next.current.next_due < 0):
		return null
	return next
