## NK-15b: one production session flown with the RC car circuit off or on, in the regimes a Club flight meets.
## Extends research/performance/session_probe.gd: the same session, input tape, health checks, stopwatch and
## fingerprint. The base probe prepares an ordinary circuit-free session; this one then installs the circuit with its
## collision dressing before the first tick, as a menu flight does, and records the backend that really flies.
## Run it through circuit_rows.py.
## Options added to session_probe's (which needs --physics-backend=native here):
##   --circuit=on|off          install the stock circuit, or none
##   --regime=cruise|low-pass|parked
##     cruise     30 m up, over the circuit's west edge
##     low-pass   4 m up, west to east over the middle of the circuit
##     parked     standing on the flat dirt of the access road, engine at idle command
extends "../../performance/session_probe.gd"

const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const M := preload("res://physics/math3d.gd")

const REGIMES := {"cruise": 30.0, "low-pass": 4.0, "parked": 0.0}

var _circuit := ""
var _regime := ""
var _track: Dictionary = {}
var _reason := ""
var _start_ned: Array = []
var _over_ticks := 0
var _min_clearance := INF


func _parse_extra(option: String, value: String) -> bool:
	if option == "circuit" and value in ["on", "off"]: _circuit = value
	elif option == "regime" and REGIMES.has(value): _regime = value
	else: return false
	return true


func _parse() -> bool:
	if not super(): return false
	if _circuit.is_empty() or _regime.is_empty(): return _fail("--circuit and --regime are required")
	if _backend_requested != "native" or _kernel_timing: return _fail("request the native backend without kernel timing")
	if _case != ("runway" if _regime == "parked" else "trim"): return _fail("regime and case disagree")
	return true


func _prepare() -> bool:
	if not super(): return false
	var loaded: Dictionary = Track.load_default()
	if not loaded.ok: return _fail("circuit load failed")
	_track = loaded.track
	if _circuit == "on":
		var field: Dictionary = FieldLoader.load_from().field
		var built: Dictionary = CollisionSetup.build(field, _track)
		if not built.get("ok", false): return _fail("circuit collision world build failed")
		_world = built.world
		if not _session.set_collision_world(_world): return _fail("circuit collision installation failed")
		if not _session.set_rc_track(_track): return _fail("circuit installation failed")
	if _regime != "parked": _session.start.state = _over_circuit(_session.start.state)
	_session.reset()
	# The runway start solves its own pose at reset, so the parked regime moves that pose onto the dirt.
	if _regime == "parked" and not _session.sim.reset(_on_access_road(_session.sim.state)):
		return _fail("parked start refused")
	_start_ned = Array(_session.sim.state.slice(RB.POS, RB.POS + 3))
	# Record what flies; never the backend that was asked for.
	var status: Dictionary = _session.stage_backend_status()
	_reason = str(status.reason)
	_backend_identity = status.identity
	_backend_stage = _session.sim.model.stage
	_native = null
	_native_stats = {}
	if _backend_identity.get("backend") == "native":
		_native = _session._native_stage._native
		_native.reset_stage_stats(false)
		_native_stats = _native.stage_stats()
	return _healthy() and _backend_healthy()


## The trimmed flight, moved to the circuit's west edge and turned east. Both arms start from the same state.
func _over_circuit(solved: PackedFloat64Array) -> PackedFloat64Array:
	var state := solved.duplicate()
	state[RB.POS] = float(_track.center_north_m)
	state[RB.POS + 1] = Track.bounds_ne(_track)[2] + 2.0
	state[RB.POS + 2] = -float(REGIMES[_regime])
	# Velocity and rates are body-frame, so turning the attitude turns the whole flight.
	var q := RB._att(state)
	var turn := 0.5 * PI - float(M.q_to_euler(q)[0])
	q = M.q_mul(M.q_from_axis_angle(PackedFloat64Array([0.0, 0.0, 1.0]), turn), q)
	for axis in 4: state[RB.ATT + axis] = q[axis]
	return state


func _on_access_road(standing: PackedFloat64Array) -> PackedFloat64Array:
	var state := standing.duplicate()
	state[RB.POS] = 0.5 * (float(_track.access.north_min_m) + float(_track.access.north_max_m))
	state[RB.POS + 1] = float(_track.access.east_m)
	state[RB.POS + 2] -= float(Track.sample(_track, state[RB.POS], state[RB.POS + 1]).height_m)
	return state


func _requires_domain_guard() -> bool:
	return _native != null and OS.get_name() == "macOS"


func _advance(measure: bool) -> bool:
	if not super(measure): return false
	if measure: # Outside the stopwatch: prove that the regime was flown.
		var state: PackedFloat64Array = _session.sim.state
		var bounds: PackedFloat64Array = Track.bounds_ne(_track)
		if state[RB.POS] >= bounds[0] and state[RB.POS] <= bounds[1] and state[RB.POS + 1] >= bounds[2] and state[RB.POS + 1] <= bounds[3]:
			_over_ticks += 1
		_min_clearance = minf(_min_clearance, -state[RB.POS + 2] - float(Track.sample(_track, state[RB.POS], state[RB.POS + 1]).height_m))
	return true


func _extend_report(report: Dictionary) -> void:
	var on_dirt := not _track.is_empty() and _session != null \
		and float(Track.sample(_track, _session.sim.state[RB.POS], _session.sim.state[RB.POS + 1]).coverage) > 0.9
	report["circuit"] = {format = "openrc-circuit-row v1", arm = _circuit, regime = _regime,
		installed = _session.rc_track_identity() if _session != null else "", backend_reason = _reason,
		start_ned_m = _start_ned, ticks_over_circuit = _over_ticks,
		min_clearance_m = _min_clearance if is_finite(_min_clearance) else null, ends_on_dirt = on_dirt}
