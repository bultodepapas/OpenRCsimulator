extends SceneTree
## Synthetic accepted-tick fixtures for route and contact logic. These do not
## claim a driven car, an achieved physical speed, or target-hardware results.

const Pilot := preload("car_course_pilot.gd")
const FIELD := {id = "default", runway = "runway", surfaces = [
	{id = "runway", center_north = 15.0, center_east = 0.0, length_east_west = 100.0, width_north_south = 12.0}]}
const SOURCE := {
	format = "openrc-airfield-track v1", id = "bisonte-dirt-circuit",
	center_north_m = 45.0, center_east_m = 0.0, half_straight_m = 12.0,
	radius_m = 6.0, lane_width_m = 3.2, shoulder_m = 1.2,
	pad_height_m = 0.035, bank_height_m = 0.85, mu = 0.82, rolling = 1.0,
	technical_width_m = 3.8, access = {north_min_m = 22.2, north_max_m = 39.0, east_m = -10.0, width_m = 2.6},
	ramps = [
		{id = "tabletop", north_m = 39.0, east_m = -4.0, height_m = 0.48,
			approach_m = 1.0, deck_m = 0.45, descent_m = 1.8, width_m = 3.2},
		{id = "step_up", north_m = 39.0, east_m = 6.0, height_m = 0.28,
			approach_m = 1.0, deck_m = 0.35, descent_m = 1.5, width_m = 3.2},
	],
	rollers = [], walls = [], spawns = [
		{id = "track_start", north_m = 39.0, east_m = -9.0, heading_rad = PI * 0.5, vehicle_up_m = 0.5}],
}


class FakeSimulation extends RefCounted:
	var tick := 0
	var state := PackedFloat64Array([39.0, -9.0, -0.3, 0.0, 0.0, 0.0,
		0.7071067811865476, 0.0, 0.0, 0.7071067811865476, 0.0, 0.0, 0.0])
	var fault_reason := ""


class FakeSession extends Node:
	var prepared := true
	var paused := true
	var run_valid := true
	var spawn_id := "track_start"
	var fault_reason := ""
	var sim := FakeSimulation.new()
	var vehicle := "mt8-bisonte"
	var track_data: Dictionary = SOURCE.duplicate(true)
	var telemetry := {
		ok = true, speed_m_per_s = 0.0, airborne = false,
		wheel_in_contact = PackedByteArray([1, 1, 1, 1]), hull_in_contact = PackedByteArray([0, 0]),
		damage = {stage = "intact", body_damage = 0.0, suspension_damage = 0.0, drive_scale = 1.0},
	}

	func fixed_dt() -> float:
		return 1.0 / 240.0

	func identities_snapshot() -> Dictionary:
		return {vehicle_id = vehicle, course = {id = "airfield-default", sha256 = "a".repeat(64)}}

	func course_snapshot() -> Dictionary:
		return {track = track_data.duplicate(true)}

	func telemetry_snapshot() -> Dictionary:
		return telemetry.duplicate(true)


var failures := 0
var checks := 0


func _initialize() -> void:
	_test_contract_and_validation()
	_test_gate_geometry()
	_test_complete_lap()
	_test_fast_circuit_finish_approach()
	_test_obstacles()
	_test_integrity_failures()
	print("GOD_CAR_COURSE_TESTS: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _options(mode: String, pace: String) -> Dictionary:
	return {aircraft = "mt8-bisonte", phase_timeout_s = 180, course = {
		format = "openrc-godtest-course-v1", kind = "car_track", course_id = "bisonte-dirt-circuit",
		mode = mode, pace = pace, target_speed_mps = 2.3 if pace == "slow" else 4.55,
		pace_min_ratio = 0.9, pace_max_ratio = 1.3, pace_hold_ticks = 120,
		laps = 1, min_airborne_ticks = 20 if mode != "circuit" and pace == "fast" else 0,
		settle_ticks = 120, stop_speed_mps = 0.3, contact_policy = "reject_damage"}}


func _new_pilot(mode: String, pace: String) -> Array:
	var owner := FakeSession.new()
	var pilot := Pilot.new()
	var result: Dictionary = pilot.configure(owner, FIELD, {}, _options(mode, pace))
	_check(bool(result.get("ok", false)), "valid synthetic course configures: " + str(result))
	if not result.get("ok", false):
		owner.free()
		return []
	owner.paused = false
	var started: Dictionary = pilot.begin_phase("car_course")
	_check(bool(started.get("ok", false)), "supported synthetic course starts: " + str(started))
	if not started.get("ok", false):
		owner.free()
		return []
	pilot.car_controls(0)
	return [owner, pilot]


func _test_contract_and_validation() -> void:
	var owner := FakeSession.new()
	var pilot := Pilot.new()
	var options := _options("circuit", "slow")
	options.course.erase("min_airborne_ticks")
	var configured: Dictionary = pilot.configure(owner, FIELD, {}, options)
	_check(configured.ok and configured.course.min_airborne_ticks == 0 and configured.route_contract.gates.size() == 6,
		"circuit permits omitted inapplicable jump field and gives six directed gates")
	if not configured.get("ok", false):
		owner.free()
		return
	_check(configured.course_identity.id == "airfield-default" and configured.route_contract.gates[0].id == "start"
		and configured.route_contract.gates[5].id == "finish", "profile contains detached course identity and full gate order")
	configured.route_contract.gates[0].east_m = 999.0
	_check(float(pilot.observe().route_contract.gates[0].east_m) != 999.0, "returned route geometry is detached")
	owner.free()

	for mutation: String in ["unknown", "wrong_speed", "wrong_pace_min", "wrong_pace_max", "wrong_pace_hold",
			"slow_jump", "fast_jump", "missing_jump", "nan", "wrong_type", "bad_laps"]:
		owner = FakeSession.new()
		pilot = Pilot.new()
		options = _options("tabletop", "slow")
		match mutation:
			"unknown": options.course.extra = true
			"wrong_speed": options.course.target_speed_mps = 4.55
			"wrong_pace_min": options.course.pace_min_ratio = 0.8
			"wrong_pace_max": options.course.pace_max_ratio = 2.0
			"wrong_pace_hold": options.course.pace_hold_ticks = 119
			"slow_jump": options.course.min_airborne_ticks = 20
			"fast_jump":
				options = _options("step_up", "fast")
				options.course.min_airborne_ticks = 0
			"missing_jump": options.course.erase("min_airborne_ticks")
			"nan": options.course.stop_speed_mps = NAN
			"wrong_type": options.course.settle_ticks = true
			"bad_laps": options.course.laps = 2
		_check(not pilot.configure(owner, FIELD, {}, options).get("ok", false), "refuses " + mutation)
		owner.free()
	owner = FakeSession.new()
	pilot = Pilot.new()
	owner.vehicle = "monster-car-2"
	_check(not pilot.configure(owner, FIELD, {}, _options("circuit", "slow")).get("ok", false),
		"requested and prepared cars must match")
	owner.free()


func _test_gate_geometry() -> void:
	var contract: Dictionary = Pilot.route_contract(SOURCE, _options("circuit", "slow").course)
	var gate: Dictionary = contract.gates[1]
	var forward: Dictionary = Pilot.gate_crossing(gate, 39.0, -0.1, 39.0, 0.1)
	var backward: Dictionary = Pilot.gate_crossing(gate, 39.0, 0.1, 39.0, -0.1)
	_check(forward.get("direction") == "forward" and backward.get("direction") == "backward",
		"directed gate distinguishes forward and reverse")
	_check(Pilot.gate_crossing(gate, 40.6, -0.1, 40.6, 0.1).is_empty(),
		"an exact aperture-edge crossing is excluded")
	_check(Pilot.gate_crossing(gate, 39.0, 0.0, 39.0, 0.1).is_empty(),
		"a segment starting on the plane cannot count twice")
	_check(absf(Pilot.cross_track(contract, 39.0, -9.0)) < 1.0e-9
		and absf(Pilot.cross_track(contract, 45.0, 18.0)) < 1.0e-9
		and Pilot.cross_track(contract, 45.0, 0.0) > float(contract.corridor_half_width_m),
		"stadium corridor recognizes straights, turn and internal shortcut")


func _test_complete_lap() -> void:
	var fixture := _new_pilot("circuit", "slow")
	if fixture.is_empty(): return
	var owner: FakeSession = fixture[0]
	var pilot: RefCounted = fixture[1]
	# The complete centerline, from the spawn through the finish on the next lap.
	# Sample spacing is 0.1 m, below the pilot's discontinuity guard.
	var length := 48.0 + 12.0 * PI
	var traveled := 3.0
	while traveled < length + 6.1 and not pilot.done and pilot.reason.is_empty():
		traveled += 0.1
		var point := _loop_point(traveled, length)
		_feed(owner, pilot, point[0], point[1], false, 2.3)
	var receipt: Dictionary = pilot.observe()
	_check(receipt.next_gate == 6 and receipt.completed_laps == 1 and not receipt.done,
		"ordered directed gates credit a full geometric lap but do not skip stopping")
	for _tick in 120:
		_feed(owner, pilot, owner.sim.state[0], owner.sim.state[1], false, 0.2)
	receipt = pilot.observe()
	_check(receipt.done and not receipt.failed and receipt.settle_ticks == 120,
		"a completed lap requires 120 supported stopped ticks")
	_check(receipt.subphases.size() == 2 and receipt.subphases[0].name == "lap"
		and receipt.subphases[0].status == "complete" and receipt.subphases[1].status == "complete",
		"lap and stopped-settle subphases retain outcomes")
	owner.free()


func _test_fast_circuit_finish_approach() -> void:
	var fixture := _new_pilot("circuit", "fast")
	if fixture.is_empty(): return
	var owner: FakeSession = fixture[0]
	var pilot: RefCounted = fixture[1]
	var length := 48.0 + 12.0 * PI
	var traveled := 3.0
	# Progress through the same ordered gates as a lap, without granting gates
	# or changing the controller's internal progress directly.
	while traveled < length + 1.7 and pilot.reason.is_empty():
		traveled += 0.1
		var point := _loop_point(traveled, length)
		_feed(owner, pilot, point[0], point[1], false, 4.55)
	_check(pilot.observe().next_gate == 5 and pilot.controls.brake == 0.0,
		"fast circuit does not brake early after the west turn")
	while traveled < length + 2.3 and pilot.reason.is_empty():
		traveled += 0.1
		var point := _loop_point(traveled, length)
		_feed(owner, pilot, point[0], point[1], false, 4.55)
	_check(pilot.observe().next_gate == 5 and pilot.controls.brake == 0.5 and pilot.controls.throttle == 0.0,
		"fast circuit slows before its actual finish gate")
	_feed(owner, pilot, 39.0, owner.sim.state[1] + 0.1, false, 1.0)
	_check(pilot.controls.brake == 0.0 and pilot.controls.throttle == 0.35,
		"fast circuit retains forward drive once slow enough to reach the finish")
	owner.free()


func _test_obstacles() -> void:
	var fixture := _new_pilot("tabletop", "slow")
	if fixture.is_empty(): return
	var owner: FakeSession = fixture[0]
	var pilot: RefCounted = fixture[1]
	_drive_east(owner, pilot, -1.8, false, 2.0)
	_check(pilot.observe().feature_seen and pilot.observe().feature_exit and pilot.observe().jump_episodes.is_empty(),
		"slow tabletop records target feature passage without inventing a jump")
	_settle(owner, pilot)
	_check(pilot.observe().done and not pilot.observe().target_jump_qualified,
		"slow tabletop completes only after supported stop")
	owner.free()

	fixture = _new_pilot("step_up", "slow")
	if fixture.is_empty(): return
	owner = fixture[0]
	pilot = fixture[1]
	_drive_east(owner, pilot, 7.9, false, 2.0)
	_check(pilot.observe().feature_seen and pilot.observe().feature_exit and not pilot.observe().done,
		"slow step-up requires its own feature and directed exit")
	for _tick in 60:
		_feed(owner, pilot, 39.0, owner.sim.state[1], false, 0.2)
	_feed(owner, pilot, 39.0, owner.sim.state[1], true, 0.2)
	for _tick in 119:
		_feed(owner, pilot, 39.0, owner.sim.state[1], false, 0.2)
	_check(not pilot.observe().done and pilot.observe().settle_resets == 1,
		"an unsupported tick interrupts, rather than completes, the settle interval")
	_feed(owner, pilot, 39.0, owner.sim.state[1], false, 0.2)
	_check(pilot.observe().done and pilot.observe().jump_episodes.size() == 1,
		"the complete supported interval passes while retaining an incidental hop")
	owner.free()

	fixture = _new_pilot("tabletop", "fast")
	if fixture.is_empty(): return
	owner = fixture[0]
	pilot = fixture[1]
	_drive_east(owner, pilot, -4.6, false, 4.1)
	for _tick in 20:
		_feed(owner, pilot, 39.0, owner.sim.state[1] + 0.1, true, 4.1)
	_feed(owner, pilot, 39.0, owner.sim.state[1] + 0.1, false, 3.8)
	_drive_east(owner, pilot, -1.8, false, 3.0)
	var receipt: Dictionary = pilot.observe()
	_check(receipt.target_jump_qualified and receipt.jump_episodes.size() == 1
		and receipt.jump_episodes[0].duration_ticks == 20 and not receipt.done,
		"fast obstacle credits the single contiguous target-airborne interval")
	_settle(owner, pilot)
	_check(pilot.observe().done, "fast target jump still requires a supported stopped hold")
	owner.free()

	fixture = _new_pilot("tabletop", "fast")
	if fixture.is_empty(): return
	owner = fixture[0]
	pilot = fixture[1]
	_drive_east(owner, pilot, -0.3, false, 4.0)
	_check(pilot.observe().failed and not pilot.observe().done and not pilot.observe().target_jump_qualified,
		"fast traversal without the required jump never passes")
	owner.free()

	fixture = _new_pilot("step_up", "fast")
	if fixture.is_empty(): return
	owner = fixture[0]
	pilot = fixture[1]
	_drive_east(owner, pilot, -4.6, false, 4.1)
	for _tick in 20:
		_feed(owner, pilot, 39.0, owner.sim.state[1] + 0.1, true, 4.1)
	_feed(owner, pilot, 39.0, owner.sim.state[1] + 0.1, false, 4.1)
	_drive_east(owner, pilot, 4.9, false, 4.1)
	_check(pilot.observe().jump_episodes.size() == 1 and not pilot.observe().jump_episodes[0].target
		and not pilot.observe().target_jump_qualified, "earlier tabletop flight cannot qualify the step-up")
	_drive_east(owner, pilot, 5.1, false, 4.1)
	for _tick in 20:
		_feed(owner, pilot, 39.0, owner.sim.state[1] + 0.1, true, 4.1)
	_feed(owner, pilot, 39.0, owner.sim.state[1] + 0.1, false, 3.8)
	_drive_east(owner, pilot, 7.9, false, 3.0)
	_check(pilot.observe().target_jump_qualified and pilot.observe().jump_episodes.size() == 2
		and pilot.observe().jump_episodes[1].target, "only the step-up jump qualifies the step-up")
	_settle(owner, pilot)
	_check(pilot.observe().done, "step-up completion includes a supported stop")
	owner.free()


func _test_integrity_failures() -> void:
	var fixture := _new_pilot("circuit", "slow")
	if fixture.is_empty(): return
	var owner: FakeSession = fixture[0]
	var pilot: RefCounted = fixture[1]
	for _tick in 500:
		_feed(owner, pilot, 39.0, -9.0, false, 0.0)
	_check(not pilot.observe().done and pilot.observe().next_gate == 0, "stationary time never scores a lap")
	owner.free()

	fixture = _new_pilot("circuit", "slow")
	if fixture.is_empty(): return
	owner = fixture[0]
	pilot = fixture[1]
	owner.sim.tick += 2
	pilot.car_controls(owner.sim.tick)
	_check(pilot.observe().failed and not pilot.observe().done, "skipped physical ticks fail closed")
	owner.free()

	fixture = _new_pilot("circuit", "slow")
	if fixture.is_empty(): return
	owner = fixture[0]
	pilot = fixture[1]
	_feed(owner, pilot, 39.0, -8.5, false, 2.0)
	_check(pilot.observe().failed, "position discontinuity fails closed")
	owner.free()

	fixture = _new_pilot("circuit", "slow")
	if fixture.is_empty(): return
	owner = fixture[0]
	pilot = fixture[1]
	_drive_east(owner, pilot, -5.8, false, 2.0)
	for _tick in 5:
		_feed(owner, pilot, 39.0, owner.sim.state[1] - 0.1, false, 1.0)
		if pilot.observe().failed: break
	_check(pilot.observe().failed and not pilot.observe().done, "wrong-way start-line recrossing fails")
	owner.free()

	fixture = _new_pilot("circuit", "slow")
	if fixture.is_empty(): return
	owner = fixture[0]
	pilot = fixture[1]
	owner.telemetry.damage.body_damage = 0.01 # still below the separate visible scuff stage
	_feed(owner, pilot, 39.0, -8.9, false, 2.0)
	_check(pilot.observe().failed, "reject_damage detects below-stage body damage")
	owner.free()

	fixture = _new_pilot("circuit", "slow")
	if fixture.is_empty(): return
	owner = fixture[0]
	pilot = fixture[1]
	owner.run_valid = false
	_feed(owner, pilot, 39.0, -8.9, false, 2.0)
	_check(pilot.observe().failed, "assisted or recovered run is rejected")
	owner.free()

	fixture = _new_pilot("circuit", "slow")
	if fixture.is_empty(): return
	owner = fixture[0]
	pilot = fixture[1]
	for index in 18:
		_feed(owner, pilot, 39.0 + 0.1 * (index + 1), -9.0, false, 1.0)
		if pilot.observe().failed: break
	_check(pilot.observe().failed and not pilot.observe().done, "leaving the center corridor fails")
	owner.free()


func _loop_point(distance_m: float, length: float) -> PackedFloat64Array:
	var distance := fposmod(distance_m, length)
	if distance < 24.0:
		return PackedFloat64Array([39.0, -12.0 + distance])
	distance -= 24.0
	if distance < PI * 6.0:
		var angle := -PI * 0.5 + distance / 6.0
		return PackedFloat64Array([45.0 + 6.0 * sin(angle), 12.0 + 6.0 * cos(angle)])
	distance -= PI * 6.0
	if distance < 24.0:
		return PackedFloat64Array([51.0, 12.0 - distance])
	distance -= 24.0
	var angle := PI * 0.5 + distance / 6.0
	return PackedFloat64Array([45.0 + 6.0 * sin(angle), -12.0 + 6.0 * cos(angle)])


func _feed(owner: FakeSession, pilot: RefCounted, north: float, east: float, airborne: bool, speed: float) -> void:
	owner.sim.tick += 1
	owner.sim.state[0] = north
	owner.sim.state[1] = east
	owner.sim.state[3] = speed
	owner.telemetry.speed_m_per_s = speed
	owner.telemetry.airborne = airborne
	owner.telemetry.wheel_in_contact = PackedByteArray([0, 0, 0, 0]) if airborne else PackedByteArray([1, 1, 1, 1])
	owner.telemetry.hull_in_contact = PackedByteArray([0, 0])
	pilot.car_controls(owner.sim.tick)


func _drive_east(owner: FakeSession, pilot: RefCounted, goal: float, airborne: bool, speed: float) -> void:
	while owner.sim.state[1] < goal and not pilot.done and pilot.reason.is_empty():
		_feed(owner, pilot, 39.0, owner.sim.state[1] + 0.1, airborne, speed)


func _settle(owner: FakeSession, pilot: RefCounted) -> void:
	for _tick in 120:
		_feed(owner, pilot, owner.sim.state[0], owner.sim.state[1], false, 0.2)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: " + message)
