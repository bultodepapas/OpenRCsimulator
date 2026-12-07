# Focused adapter tests with mock accepted frames and mock race signals. These do not simulate a physical lap.
# Run with the pinned engine and --path app --script ../research/performance/godtest/test_drone_course_pilot.gd.
extends SceneTree

const Pilot := preload("drone_course_pilot.gd")
const InputAdapter := preload("res://input/multirotor_input.gd")
const FC := preload("res://physics/multirotor/flight_controller.gd")
const Track := preload("res://sim/race/track.gd")
const OVAL := "openrc-practice-oval-1"
const TOWER := "openrc-tower-sprint-1"

var checks := 0
var failures := 0


class FakeSim extends RefCounted:
	var tick := 0
	var state := PackedFloat64Array([0.0, 0.0, -0.1, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
	var aux := PackedFloat64Array()
	var continuous := PackedFloat64Array()
	var timestep := 1.0 / 240.0
	func _init() -> void:
		aux.resize(FC.AUX_VIRTUAL_THROTTLE + 1)
	func dt() -> float:
		return timestep


class FakeEnvironment extends RefCounted:
	func ground(_north: float, _east: float) -> PackedFloat64Array:
		return PackedFloat64Array([0.0, 0.0, 0.0])


class FakePlant extends RefCounted:
	var config := {throttle_rate = 1.0, angle_max_tilt = 0.6, throttle_limit = 0.45,
		actuator = {law = "first-order-lab-v1", idle = 0.05, top = 1.0, k_t = 0.00001, full_speed = 1000.0}}
	func supply_voltage(_frame: PackedFloat64Array) -> float:
		return 16.0


class FakeSession extends Node:
	signal race_event(event: Dictionary)
	signal impact(event: Dictionary)
	signal tick_advanced(tick: int, time_s: float)
	var sim := FakeSim.new()
	var environment := FakeEnvironment.new()
	var plant := FakePlant.new()
	var data := {mass_kg = 0.6}
	var prepared := true
	var paused := true
	var race := RefCounted.new()
	var crash := {}
	var fault_reason := ""
	var options := {start = "pad", throttle_policy = "rate", wind_speed_mps = 0.0}
	var course := {track_id = OVAL, identity = "oval-identity", pad = {north = 0.0, east = 0.0}, gates = [
		{id = "gate-a", c = PackedFloat64Array([10.0, 0.0, -2.0]), n = PackedFloat64Array([1.0, 0.0, 0.0]),
			u = PackedFloat64Array([0.0, 1.0, 0.0]), v = PackedFloat64Array([0.0, 0.0, 1.0]), w = 1.5, h = 1.0},
		{id = "gate-b", c = PackedFloat64Array([20.0, 0.0, -3.0]), n = PackedFloat64Array([1.0, 0.0, 0.0]),
			u = PackedFloat64Array([0.0, 1.0, 0.0]), v = PackedFloat64Array([0.0, 0.0, 1.0]), w = 1.5, h = 1.0}]}
	var race_state := {phase = "IDLE", next_gate = 0, attempt = 0, valid_laps = 0, unresolved = 0, gates_passed = 0}
	var wrong_identity := false
	func identity() -> Dictionary:
		return {race = {course = "wrong" if wrong_identity else course.identity,
			ruleset = Track.RULESET, path_policy = Track.PATH_POLICY}}
	func telemetry() -> Dictionary:
		return {race = race_state.duplicate(true)}


class FakeHud extends RefCounted:
	var menu_visible := true


class FakeActivity extends Node:
	var session: Node
	var input := InputAdapter.new()
	var scripted_pilot := Callable()
	var hud := FakeHud.new()
	var vehicle_id := "openrc-fpv5-x1"
	var cycles := 0
	var race_requests := 0
	func _init(value: Node) -> void:
		session = value
	func cycle_course() -> void:
		cycles += 1
		session.course.track_id = TOWER
		session.course.identity = "tower-identity"
	func request_race() -> void:
		race_requests += 1


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok: failures += 1
	print("%s %s" % ["ok  " if ok else "FAIL", label])


func _options(mode: String = "lap", track: String = OVAL) -> Dictionary:
	return {aircraft = "openrc-fpv5-x1", landscape = "club_field", start = "runway", weather = "calm",
		phase_timeout_s = 180.0, course = {format = "openrc-godtest-course-v1", kind = "drone_race", course_id = track,
			mode = mode, laps = 1 if mode == "lap" else 3, target_speed_mps = 7.0, contact_policy = "reject"}}


func _context(mode: String = "lap") -> Dictionary:
	var s := FakeSession.new()
	var a := FakeActivity.new(s)
	var p := Pilot.new()
	var options := _options(mode)
	var prepared: Dictionary = Pilot.prepare_activity(a, options)
	var configured: Dictionary = p.configure(s, {}, {}, options)
	var bound: Dictionary = p.bind_activity(a)
	a.input.read_keys = p.read_raw
	s.paused = false
	var began: Dictionary = p.begin_phase("drone_course")
	return {session = s, activity = a, pilot = p, prepared = prepared, configured = configured,
		bound = bound, began = began}


func _dispose(ctx: Dictionary) -> void:
	ctx.pilot.unbind_activity()
	ctx.activity.free()
	ctx.session.free()


func _accepted(ctx: Dictionary, event: Dictionary = {}) -> Dictionary:
	var s: FakeSession = ctx.session
	var sample: Dictionary = ctx.activity.input.sample(s.sim.dt(), true)
	s.sim.tick += 1
	if not event.is_empty():
		s.race_event.emit(event)
	s.tick_advanced.emit(s.sim.tick, float(s.sim.tick) * s.sim.dt())
	return sample


func _go(ctx: Dictionary) -> Array:
	var s: FakeSession = ctx.session
	s.race_state.phase = "COUNTDOWN"
	s.race_state.attempt = 1
	var first := _accepted(ctx, {type = "race_countdown", attempt = 1, event_id = "countdown", time_s = 0.0})
	s.race_state.phase = "RACING"
	var second := _accepted(ctx, {type = "race_go", attempt = 1, event_id = "go", time_s = s.sim.dt()})
	return [first, second]


func _gate(ctx: Dictionary, lap: int, index: int, event_id: String = "") -> void:
	var s: FakeSession = ctx.session
	s.race_event.emit({type = "race_gate", attempt = 1,
		event_id = event_id if not event_id.is_empty() else "g-%d-%d" % [lap, index],
		gate = index, gate_id = "gate-a" if index == 0 else "gate-b", lap = lap,
		time_s = float(s.sim.tick) * s.sim.dt()})


func _lap(ctx: Dictionary, lap: int, complete_tick: bool = true) -> void:
	var s: FakeSession = ctx.session
	s.sim.tick += 1
	_gate(ctx, lap, 0)
	_gate(ctx, lap, 1)
	s.race_event.emit({type = "race_lap", attempt = 1, event_id = "lap-%d" % lap, lap = lap,
		time_s = float(s.sim.tick) * s.sim.dt(), duration_s = 1.0})
	s.race_state.valid_laps = lap
	s.race_state.gates_passed = lap * 2
	s.race_state.next_gate = 0
	if complete_tick: s.tick_advanced.emit(s.sim.tick, float(s.sim.tick) * s.sim.dt())


func _run() -> void:
	var s := FakeSession.new()
	var a := FakeActivity.new(s)
	var original: Dictionary = _options()
	var bad: Dictionary = original.duplicate(true)
	bad.course.extra = "unknown"
	_check("extra course fields are rejected before the Ready action", not Pilot.prepare_activity(a, bad).ok and a.cycles == 0)
	bad = original.duplicate(true)
	bad.course.laps = 3
	_check("lap mode cannot claim three laps", not Pilot._course_option(bad).ok)
	bad = original.duplicate(true)
	bad.course.target_speed_mps = NAN
	_check("nonfinite target speed is rejected", not Pilot._course_option(bad).ok)
	bad = _options("race")
	bad.course.contact_policy = "ignore"
	_check("contact policy must be reject", not Pilot._course_option(bad).ok)
	var selected: Dictionary = Pilot.prepare_activity(a, _options("race", TOWER))
	_check("course selection uses the Ready action and verifies the prepared identity", selected.ok and a.cycles == 1
		and selected.course_id == TOWER and selected.course_identity == "tower-identity")
	var p := Pilot.new()
	s.wrong_identity = true
	_check("mismatched prepared race identity is rejected", not p.configure(s, {}, {}, _options("race", TOWER)).ok)
	s.wrong_identity = false
	s.sim.timestep = 0.02
	_check("non-240 Hz session is rejected", not p.configure(s, {}, {}, _options("race", TOWER)).ok)
	s.sim.timestep = NAN
	_check("nonfinite simulation timestep is rejected", not p.configure(s, {}, {}, _options("race", TOWER)).ok)
	s.sim.timestep = 1.0 / 240.0
	var configured: Dictionary = p.configure(s, {}, {}, _options("race", TOWER))
	_check("identity reports ordered actual gates and the pinned rules", configured.ok
		and configured.evidence_identity.gate_ids == ["gate-a", "gate-b"]
		and configured.evidence_identity.ruleset == Track.RULESET and configured.evidence_identity.path_policy == Track.PATH_POLICY
		and configured.evidence_identity.gates[1].c == [20.0, 0.0, -3.0])
	s.course.gates[1].c[0] = 30.0
	_check("evidence geometry is detached from the prepared course", configured.evidence_identity.gates[1].c[0] == 20.0)
	_check("three laps preserve per-gate vertical targets", p.route.size() == 12 and p.route[0][2] == 2.0 and p.route[2][2] == 3.0)
	_check("the pilot cannot be configured twice", not p.configure(s, {}, {}, _options("race", TOWER)).ok)
	a.input._mode = FC.FLIGHT_ACRO
	_check("acro mode is refused before binding", not p.bind_activity(a).ok)
	a.free()
	s.free()

	var ctx := _context()
	_check("valid context begins a single keyboard-seam race request", ctx.prepared.ok and ctx.configured.ok and ctx.bound.ok
		and ctx.began.ok and ctx.activity.race_requests == 1)
	var samples := _go(ctx)
	_check("normal keyboard adapter presents OFF then ON in Angle mode", samples[0].pilot[FC.IN_ARM] == 0.0
		and samples[1].pilot[FC.IN_ARM] == 1.0 and samples[0].pilot[FC.IN_MODE] == FC.FLIGHT_ANGLE)
	var before_state: PackedFloat64Array = ctx.session.sim.state.duplicate()
	var before_aux: PackedFloat64Array = ctx.session.sim.aux.duplicate()
	var command: Dictionary = ctx.activity.input.sample(ctx.session.sim.dt(), true)
	_check("guidance feeds the ordinary adapter without mutating the accepted physics frame", command.ready
		and command.pilot[FC.IN_ARM] == 1.0 and command.pilot[FC.IN_THROTTLE] > 0.0
		and ctx.session.sim.state == before_state and ctx.session.sim.aux == before_aux)
	_lap(ctx, 1, false)
	_check("lap success waits for the complete accepted tick", not ctx.pilot.observe().done and not ctx.pilot.observe().failed)
	ctx.session.tick_advanced.emit(ctx.session.sim.tick, float(ctx.session.sim.tick) * ctx.session.sim.dt())
	var receipt: Dictionary = ctx.pilot.observe()
	_check("one ordered lap succeeds without inventing a race finish", receipt.done and not receipt.failed
		and not receipt.finished_seen and receipt.accepted_gates.size() == 2 and receipt.accepted_laps.size() == 1)
	_dispose(ctx)

	ctx = _context()
	_go(ctx)
	_lap(ctx, 1, false)
	ctx.session.impact.emit({type = "scrape"})
	ctx.session.tick_advanced.emit(ctx.session.sim.tick, float(ctx.session.sim.tick) * ctx.session.sim.dt())
	_check("contact later in the lap tick rejects the result", ctx.pilot.failed and not ctx.pilot.done and ctx.pilot.contact_count == 1)
	_dispose(ctx)
	ctx = _context()
	_go(ctx)
	_lap(ctx, 1, false)
	ctx.session.race_state.gates_passed = 1
	ctx.session.tick_advanced.emit(ctx.session.sim.tick, float(ctx.session.sim.tick) * ctx.session.sim.dt())
	_check("lap signals cannot override contradictory accepted race telemetry", ctx.pilot.failed and not ctx.pilot.done)
	_dispose(ctx)

	ctx = _context("race")
	_go(ctx)
	_lap(ctx, 1)
	_lap(ctx, 2)
	_check("two valid laps do not satisfy a three-lap race", not ctx.pilot.done and not ctx.pilot.failed)
	_lap(ctx, 3, false)
	_check("third lap alone is not a finish", not ctx.pilot.done and not ctx.pilot.finished_seen)
	ctx.session.race_state.phase = "FINISHED"
	ctx.session.race_event.emit({type = "race_finish", attempt = 1, event_id = "finish", laps = 3})
	ctx.session.tick_advanced.emit(ctx.session.sim.tick, float(ctx.session.sim.tick) * ctx.session.sim.dt())
	_check("three laps and the accepted finish complete race mode", ctx.pilot.done and not ctx.pilot.failed
		and ctx.pilot.finished_seen and ctx.pilot.accepted_gates.size() == 6)
	_dispose(ctx)

	ctx = _context()
	_go(ctx)
	_gate(ctx, 1, 1)
	_check("out-of-order gate fails", ctx.pilot.failed and not ctx.pilot.done)
	_dispose(ctx)
	ctx = _context()
	_go(ctx)
	_gate(ctx, 1, 0, "same")
	_gate(ctx, 1, 1, "same")
	_check("duplicate event ID fails", ctx.pilot.failed and not ctx.pilot.done)
	_dispose(ctx)
	ctx = _context()
	_go(ctx)
	ctx.session.race_state.unresolved = 1
	ctx.session.sim.tick += 1
	ctx.session.tick_advanced.emit(ctx.session.sim.tick, float(ctx.session.sim.tick) * ctx.session.sim.dt())
	_check("unresolved crossing fails on the accepted tick", ctx.pilot.failed and not ctx.pilot.done)
	_dispose(ctx)
	ctx = _context()
	_go(ctx)
	ctx.session.sim.state[0] = 14.0
	ctx.session.sim.state[2] = -2.0
	ctx.pilot.airborne = true
	ctx.pilot._guidance()
	_check("progressing beyond an unscored gate fails", ctx.pilot.failed and not ctx.pilot.done)
	_dispose(ctx)
	ctx = _context()
	_go(ctx)
	_gate(ctx, 1, 0)
	ctx.session.sim.state[0] = 14.0
	ctx.session.sim.state[2] = -2.0
	ctx.pilot.airborne = true
	ctx.pilot._guidance()
	_check("the same path may proceed after the actual gate event", not ctx.pilot.failed)
	_dispose(ctx)
	ctx = _context()
	_go(ctx)
	ctx.session.sim.tick += 1
	ctx.pilot.read_raw()
	_check("a skipped keyboard sample is rejected", ctx.pilot.failed and not ctx.pilot.done)
	_dispose(ctx)
	ctx = _context()
	_go(ctx)
	ctx.session.sim.tick = ctx.pilot.phase_start_tick + ctx.pilot.deadline_ticks
	ctx.pilot.last_tick = ctx.session.sim.tick - 1
	ctx.pilot.read_raw()
	_check("the simulation-tick deadline rejects an incomplete course", ctx.pilot.failed and not ctx.pilot.done)
	_dispose(ctx)
	ctx = _context()
	ctx.session.sim.tick += 1
	ctx.session.tick_advanced.emit(ctx.session.sim.tick, ctx.session.sim.dt())
	_check("a silently refused race request fails on the next tick", ctx.pilot.failed and not ctx.pilot.done)
	_dispose(ctx)
	ctx = _context()
	ctx.pilot.unbind_activity()
	ctx.session.impact.emit({type = "impact"})
	_check("teardown disconnects the pilot's observers", not ctx.pilot.failed)
	_dispose(ctx)
	print("%d checks, %d failed (mocked signals; no physical-lap qualification)" % [checks, failures])
	quit(1 if failures > 0 else 0)
