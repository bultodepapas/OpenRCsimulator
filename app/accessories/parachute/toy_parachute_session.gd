## Experimental reference session. The production session and native solver
## receipts remain untouched. Only an explicitly equipped flight enters here.
extends "res://sim/flight_session.gd"

const Drop := preload("res://accessories/parachute/toy_parachute_flight.gd")
const DROP_FORMAT := "openrc-toy-flight v1"
var toy_drop: Drop
var _restore_drop: Drop.Boundary
var _restore_cancelled := false


class PairedSimulation extends "res://sim/simulation.gd":
	var attachment: RefCounted

	# Both parties must accept before the base commit publishes events or stepped.
	func _commit_step(body: PackedFloat64Array, extra: PackedFloat64Array,
			sampled: PackedFloat64Array, discrete: PackedInt64Array, loads: PackedFloat64Array,
			located: Array[Dictionary], started: int) -> void:
		if attachment != null:
			var guard := _capture_endpoint_guard()
			# Only an opening or pending release needs the proposed aircraft and gear state.
			# Keep the detached copies out of normal flying, descent and rest.
			var check_clearance: bool = attachment.needs_clearance(tick + 1)
			var next: Variant = _call_endpoint_read_only(attachment.prepare, [tick + 1,
				body.duplicate() if check_clearance else PackedFloat64Array(),
				sampled.duplicate() if check_clearance else PackedFloat64Array()])
			if not _endpoint_guard_unchanged(guard) or next == null:
				_fail_safe("step rejected: toy parachute preparation failed")
				return
			attachment.accepted = next
		super._commit_step(body, extra, sampled, discrete, loads, located, started)


# FlightSession constructs Sim directly. Mirror only the setup wiring until
# VehicleModel has an admitted attachment interface across reference and native.
func _begin_setup(path: String, expected_id: String, frozen_data: Dictionary) -> void:
	aircraft_path = path
	expected_aircraft_id = expected_id
	_frozen_aircraft = frozen_data.duplicate(true)
	sim = PairedSimulation.new()
	sim.modes = PackedInt64Array([1])
	sim.events_located.connect(_drop_tick_facts.unbind(2))
	sim.paused_changed.connect(_on_sim_paused_changed)
	sim.faulted.connect(_on_sim_faulted)
	sim.stepped.connect(_on_sim_stepped)


func _on_sim_paused_changed(value: bool) -> void:
	super._on_sim_paused_changed(value)
	if value and toy_drop != null and not _reset_transaction_active and sim.fault_reason.is_empty():
		if crash.is_empty():
			toy_drop.cancel()
		else:
			# A pre-step crash publishes no tick. Discard input without changing the accepted queue.
			toy_drop.discard_press()


# This hook runs after a successful physical commit and before resetting.emit().
func _note_transition(kind: String) -> void:
	if toy_drop != null:
		match kind:
			TRANSITION_START:
				toy_drop.adopt(toy_drop.fresh_boundary())
			TRANSITION_RESTORE:
				toy_drop.adopt(_restore_drop, _restore_cancelled)
			_:
				toy_drop.cancel()
	super._note_transition(kind)


func checkpoint() -> Dictionary:
	var boundary := super.checkpoint()
	if boundary.is_empty() or toy_drop == null:
		return boundary
	boundary.toy_drop = toy_drop.checkpoint()
	if boundary.toy_drop.is_empty():
		return {}
	boundary.toy_physics_format = boundary.format
	boundary.format = DROP_FORMAT
	return boundary


func _restore_checkpoint_impl(candidate: Dictionary, transaction: Dictionary) -> bool:
	if toy_drop == null or not candidate.get("format") is String or candidate.format != DROP_FORMAT \
			or not candidate.get("toy_physics_format") is String or candidate.toy_physics_format == DROP_FORMAT \
			or not candidate.get("simulation") is Dictionary:
		return false
	_restore_drop = toy_drop.stage_restore(candidate.get("toy_drop"), candidate.simulation.get("tick"))
	if _restore_drop == null:
		return false
	_restore_cancelled = candidate.toy_drop.cancelled
	var inner := candidate.duplicate(true)
	inner.format = inner.toy_physics_format
	inner.erase("toy_physics_format")
	inner.erase("toy_drop")
	var restored := super._restore_checkpoint_impl(inner, transaction)
	_restore_drop = null
	_restore_cancelled = false
	return restored
