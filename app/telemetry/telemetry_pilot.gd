## TELEM-27: first observed runway attempt within one grant. The statistics service owns
## flight identity, outcomes and the accepted airborne clock. Only milestones leave this object.
extends RefCounted

const Contract := preload("res://telemetry/telemetry_contract.gd")
enum Stage { WAITING, RUNWAY, FLYING, LANDED, CRASHED, DONE }

var stage := Stage.WAITING
var _emit: Callable
var _admitted_us: int
var _choice := ""
var _vehicle := ""
var _activity_id := 0
var _revision := 0
var _flight := ""
var _airborne_threshold := 0
var _context: Dictionary


func _init(now: int, emit_milestone: Callable) -> void:
	_admitted_us = now
	_emit = emit_milestone


func choose(vehicle: String) -> void:
	if stage == Stage.WAITING:
		_choice = Contract.vehicle_id(vehicle)


func observe(ctx: Dictionary, activity: Dictionary, now: int, restarted: bool) -> void:
	if stage == Stage.DONE:
		return
	if stage == Stage.WAITING:
		# A mid-flight grant, airborne spawn or Workshop trial has no observed runway start.
		if activity.is_empty() or not activity.complete or activity.classification != "accepted_fixed_wing" \
				or ctx.get("mode") != "flight" or not Contract.is_true(ctx.get("runway_start")):
			return
		_vehicle = activity.vehicle
		_activity_id = activity.id
		_revision = int(ctx.get("activity_revision", 0))
		_context = activity.context
		stage = Stage.RUNWAY
		_mark("ready", now)
		if _choice == _vehicle:
			_mark("chosen", now)
		return
	if activity.is_empty() or activity.id != _activity_id or activity.vehicle != _vehicle:
		if stage == Stage.CRASHED and ctx.get("mode") == "home":
			_mark("home_after_crash", now)
		stage = Stage.DONE
		return
	if restarted or _revision != int(ctx.get("activity_revision", 0)):
		if stage == Stage.CRASHED:
			_mark("reset_after_crash", now)
		stage = Stage.DONE
		return
	if stage != Stage.FLYING:
		return
	var seconds := float(ctx.get("airborne_seconds", -1.0))
	if not is_finite(seconds) or seconds < 0.0:
		return
	# The accepted clock sums 1/240 s steps. Allow only floating-point accumulation error.
	if _airborne_threshold < 30 and seconds + 1e-8 >= 30.0:
		_airborne_threshold = 30
		_mark("airborne_30", now)
	if _airborne_threshold < 120 and seconds + 1e-8 >= 120.0:
		_airborne_threshold = 120
		_mark("airborne_120", now)


func accepted(event: Dictionary, now: int) -> void:
	if stage in [Stage.WAITING, Stage.DONE, Stage.CRASHED]:
		return
	if "discontinuous_observation" in event.get("evidence_coverage", []):
		stage = Stage.DONE
		return
	var flight := str(event.get("flight_id", ""))
	match str(event.get("type", "")):
		"TAKEOFF":
			if flight.is_empty() or flight == _flight:
				return
			if stage == Stage.LANDED:
				_mark("again", now)
				stage = Stage.DONE
			elif stage == Stage.RUNWAY:
				stage = Stage.FLYING
				_flight = flight
				var elapsed := now - _admitted_us
				_mark("takeoff_lt60" if elapsed < 60000000 else \
					"takeoff_60_179" if elapsed < 180000000 else "takeoff_ge180", now)
			else:
				stage = Stage.DONE # lost an outcome; never join two flights
		"LANDING_SUCCESS":
			if stage == Stage.FLYING and flight == _flight:
				stage = Stage.LANDED
				_mark("landed", now)
		"CRASH":
			if stage == Stage.LANDED:
				stage = Stage.DONE
			elif flight == _flight:
				_mark("crash_ground" if stage == Stage.RUNWAY else \
					"crash_lt30" if _airborne_threshold < 30 else "crash_later", now)
				stage = Stage.CRASHED


func _mark(milestone: String, now: int) -> void:
	_emit.call({"name": "pilot_progress", "vehicle_id": _vehicle, "milestone": milestone}, now, _context)
