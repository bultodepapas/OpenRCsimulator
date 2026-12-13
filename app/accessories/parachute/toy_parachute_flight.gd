## TPD-03. One-way stock Stik attachment. All distances in m, body FRD to world NED.
## The session owns this binding. No stages, RNG draws or aircraft control channels.
extends RefCounted

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const Field := preload("res://accessories/parachute/toy_parachute_field.gd")
const M := preload("res://physics/math3d.gd")
const STIK := "jensen-das-ugly-stik-60"
# Stock model datum, pod center and outlet. The payload center clears the sill by its radius.
const LE := -0.115
const THRUST := -0.005
const MOUNT_AFT := 0.226
const MOUNT_UP := -0.087752
const EXIT_UP := MOUNT_UP - 0.035 - Law.PROBE_M
const RECIPE := "stik-sliding-pod-1"

class Boundary:
	var current: RefCounted
	var previous: RefCounted
	var denied := -1

var _session: Node
var _diameters := PackedFloat64Array()
var _batch := false
var _lights := "auto"
var _field := Field.new()
var _edge := -1
var _cancel := -1

var accepted: Boundary
var model: RefCounted:
	get: return accepted.current


func install(session: Node, sizes: PackedFloat64Array, batch: bool, lights: String) -> bool:
	if session.expected_aircraft_id != STIK or session.sim.tick != 0 or session.sim.dt() != Law.H \
			or session.gear_is_retractable() or session.sim.attachment != null \
			or lights not in ["auto", "off", "on"] or not _field.configure(session.environment):
		return false
	_session = session
	_diameters = sizes.duplicate()
	_batch = batch
	_lights = lights
	var fresh := fresh_boundary()
	if fresh == null:
		return false
	session.toy_drop = self
	adopt(fresh)
	return true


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


func cancel() -> void:
	_edge = -1
	if model.next_due >= 0:
		_cancel = model.tick + 1


static func outlet(s: PackedFloat64Array, cg: PackedFloat64Array) -> Dictionary:
	var arm := M.v3(LE + cg[0] - MOUNT_AFT, -cg[1], THRUST + cg[2] - EXIT_UP)
	var q := s.slice(6, 10)
	return {position = M.add(s.slice(0, 3), M.q_rotate(q, arm)),
		velocity = M.q_rotate(q, M.add(s.slice(3, 6), M.cross(s.slice(10, 13), arm)))}


func _clear(s: PackedFloat64Array, position: PackedFloat64Array, tick: int) -> int:
	# This installation has fixed wheels. Treat even exact tangency as contact.
	var wheels: PackedFloat64Array = _session.gear_compressions(s)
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


func prepare(endpoint: int, body: PackedFloat64Array) -> Boundary:
	var old := accepted
	if old.current.tick + 1 != endpoint:
		return null
	var intent := "cancel" if _cancel == endpoint else "release" if _edge == endpoint else "none"
	var airborne := false
	var position := PackedFloat64Array()
	var velocity := PackedFloat64Array()
	if (intent == "release" or old.current.next_due >= 0) and intent != "cancel":
		var marker: int = _session._native_clear_marker
		if marker >= 0 and (marker >> 2) != endpoint:
			return null
		var crash_pending: bool = marker < 0 and _session._pending_contact_tick == endpoint \
			and _session._pending_crash != null
		if _session.crash.is_empty() and not crash_pending:
			var cg: PackedFloat64Array = _session.aircraft.model.cg_le
			var before: PackedFloat64Array = _session.sim.state
			var exit := outlet(body, cg)
			position = exit.position
			velocity = exit.velocity
			var a := _clear(before, outlet(before, cg).position, endpoint - 1)
			var b := _clear(body, position, endpoint)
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
	return {recipe = RECIPE, lights = _lights, model = model.checkpoint(), cancelled = _cancel == model.tick + 1}


func stage_restore(record: Variant, tick: Variant) -> Boundary:
	if not record is Dictionary or record.size() != 4 or not record.get("recipe") is String \
			or record.recipe != RECIPE or not record.get("lights") is String or record.lights != _lights \
			or not record.get("model") is Dictionary or not record.get("cancelled") is bool or not tick is int:
		return null
	var next := fresh_boundary()
	if not next.current.restore(record.model) or next.current.tick != tick \
			or (record.cancelled and next.current.next_due < 0):
		return null
	return next
