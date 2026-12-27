## MP-PUB-01a. Opt in by attaching to a staged, held stock flight. The main
## thread calls take() after signal dispatch. Nothing here drives the session.
extends RefCounted

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Club := preload("res://landscapes/club_field/landscape.gd")
const Fields := preload("res://data/field_loader.gd")
const Lake := preload("res://data/lake_loader.gd")
const PERIOD_USEC := 50_000
const MAX_TRANSITIONS := 16

var generation := 0
var failure := ""
var _flight: Flight
var _sim: Node
var _clock: Callable
var _aircraft_sha := ""
var _lake_sha := ""
var _stock_field: Dictionary
var _world_sha := ""
var _transition := 0
var _epoch := 0
var _tick := -1
var _observed := 0
var _next_send := 0
var _last_tick := -1
var _last_status := ""
var _transitions: Array[Dictionary] = []


func _init(clock: Callable = Time.get_ticks_usec) -> void:
	_clock = clock


## A late attachment cannot recover a moving aircraft's observation time.
## A held tick zero is an explicit initial observation, even with no next tick.
func attach(flight: Flight) -> bool:
	detach()
	failure = ""
	if not is_instance_valid(flight) or not is_instance_valid(flight.sim) \
			or not flight.physics_enabled or not flight.is_flyable() or flight.sim.tick != 0 \
			or not flight.sim.paused or flight.holds.is_empty() or not flight.crash.is_empty() \
			or flight.ground_field_id != Club.RUNWAY_FIELD_ID or not flight.weather_is_calm() \
			or not flight.rc_track_identity().is_empty() \
			or flight.aircraft.model.id not in [Catalog.DEFAULT_ID, "extra-300-electric"]:
		return false
	if not _matches_club(flight):
		return false
	var receipt := flight.last_transition()
	if receipt.get("kind") != Flight.TRANSITION_START:
		return false
	_aircraft_sha = flight.aircraft.get("input_identity", {}).get("sha256", "")
	if _aircraft_sha.is_empty() or flight.aircraft_path != Catalog.entry(flight.aircraft.model.id).data \
			or _aircraft_sha != FileAccess.get_sha256(flight.aircraft_path):
		return false
	_flight = flight
	_sim = flight.sim
	_transition = receipt.generation
	_epoch = 1
	_tick = 0
	_observed = _clock.call()
	_queue_boundary("held")
	_sim.stepped.connect(_stepped)
	_sim.paused_changed.connect(_paused)
	_sim.faulted.connect(_faulted)
	_flight.resetting.connect(_resetting)
	_flight.tree_exiting.connect(detach)
	return true


## Check the installed geometry, including optional scenery. A matching
## runway name alone is insufficient. Build the expected inventory only
## on first attach, outside the simulation and presentation callbacks.
func _matches_club(flight: Flight) -> bool:
	if _world_sha.is_empty():
		var field := Fields.load_from(Club.FIELD_PATH)
		var lake := Lake.load_from()
		if not field.ok or not lake.ok:
			return false
		var built := Club.collision_world(field.field)
		if not built.ok or built.world.get("identity", "").is_empty():
			return false
		_stock_field = field.field
		_world_sha = built.world.identity
		_lake_sha = lake.lake.identity
	return flight._runway_field == _stock_field and flight._lake_identity() == _lake_sha \
		and flight._collision_world.get("identity") == _world_sha


func detach() -> void:
	generation += 1
	if is_instance_valid(_sim):
		_sim.stepped.disconnect(_stepped)
		_sim.paused_changed.disconnect(_paused)
		_sim.faulted.disconnect(_faulted)
	if is_instance_valid(_flight):
		_flight.resetting.disconnect(_resetting)
		_flight.tree_exiting.disconnect(detach)
	_sim = null
	_flight = null
	_transitions.clear()
	_tick = -1


func _resetting() -> void:
	var receipt := _flight.last_transition()
	if receipt.kind != Flight.TRANSITION_START:
		failure = "Configuration changed or checkpoint restored"
		return
	_transition = receipt.generation
	_tick = -1 # Wait for tick zero and post-publication fault checks.
	_epoch += 1


func _faulted(_reason: String) -> void:
	failure = "Flight faulted"


func _paused(paused: bool) -> void:
	# Crash handling can pause inside stepped. Read that final pose only
	# after dispatch. On a quick pause/resume it is still frozen here.
	if paused or not failure.is_empty():
		return
	if _sim.tick != _tick or not _flight.crash.is_empty() or _flight._reset_transaction_active:
		failure = "Cannot establish an accepted resume boundary"
		return
	if _last_status == "active":
		_queue_boundary("held")
	_epoch += 1
	_observed = _clock.call()
	_queue_boundary("active")


func _stepped(tick: int, _time: float, _state: PackedFloat64Array, _loads: PackedFloat64Array,
		_inputs: PackedFloat64Array, _aux: PackedFloat64Array) -> void:
	if tick != _tick + 1:
		failure = "Missing accepted tick or unannounced reset"
	_tick = tick
	_observed = _clock.call()
	if tick == 0 and failure.is_empty():
		# Retain the committed start even if the next frame runs several
		# ticks. take() still checks publication faults before exposing it.
		_queue_boundary("held")


func _sample(status: String) -> Dictionary:
	var state: PackedFloat64Array = _sim.state
	return {generation = generation, epoch = _epoch, status = status, tick = _tick,
		capture_usec = _observed, position = state.slice(0, 3), attitude = state.slice(6, 10),
		rpm = float(_sim.aux[Flight.AUX_RPM]), surfaces = _flight.surface_angles_deg()}


func _queue_boundary(status: String) -> void:
	if _transitions.size() >= MAX_TRANSITIONS:
		failure = "Flight transition backlog requires readmission"
		return
	_transitions.append(_sample(status))
	_last_status = status
	_last_tick = _tick
	_next_send = _observed + PERIOD_USEC


## Drain until empty after dispatch. Reliable transitions retain their exact
## observations. Motion coalesces to the newest tick. Only the relay assigns
## wire epochs. A nonempty failure requires readmission.
func take() -> Dictionary:
	if not failure.is_empty() or _tick < 0:
		return {}
	if not is_instance_valid(_flight) or not is_instance_valid(_sim) or _flight.sim != _sim \
			or not _sim.fault_reason.is_empty() or _flight.last_transition().get("generation") != _transition \
			or not _flight.is_flyable() or _flight.aircraft.get("input_identity", {}).get("sha256") != _aircraft_sha \
			or not _flight.rc_track_identity().is_empty() or not _matches_club(_flight):
		failure = "Flight binding is no longer valid"
		return {}
	if _sim.tick != _tick or _flight._reset_transaction_active:
		return {} # Still dispatching an accepted tick.
	var status := "crashed" if not _flight.crash.is_empty() else ("held" if _sim.paused else "active")
	if status != _last_status:
		if status == "active":
			failure = "Missing held restart or explicit resume"
			return {}
		_queue_boundary(status)
		if not failure.is_empty():
			return {}
	if not _transitions.is_empty():
		return _transitions.pop_front()
	var now: int = _clock.call()
	if status != "active" or _last_tick == _tick or now < _next_send:
		return {}
	_last_tick = _tick
	# Keep the 20 Hz phase when polling lands just after a deadline.
	# A late frame coalesces the backlog and starts a new period.
	if (now - _next_send) * 2 < PERIOD_USEC:
		_next_send += PERIOD_USEC
	else:
		_next_send = now + PERIOD_USEC
	return _sample(status)
