extends SceneTree
## Exercise benchmark pilots at their ordinary input boundaries.
const Pilot := preload("pilot.gd")
const ActivityPilot := preload("activity_pilot.gd")
const AirshipSession := preload("res://sim/airship/session.gd")
const GroundSession := preload("res://sim/ground_vehicle/session.gd")
const Field := preload("res://data/field_loader.gd")
const HeldKeys := preload("res://ui/held_keys.gd")
var failures := 0

class KeyboardSession extends Node:
	var read_raw: Callable


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var pilot := Pilot.new()
	var session := KeyboardSession.new()
	var physical_reads := pilot.last_tick
	pilot.release_for_menu()
	HeldKeys.mask(session, pilot.read_raw)
	_check(session.read_raw == pilot.read_raw, "Continue installs the declared benchmark reader, without a permanently masked feedback axis")
	_check(not pilot.menu_release_pending, "the menu boundary consumes its one released virtual sample")
	_check(pilot.last_tick == physical_reads, "menu polling consumes no physical tick")
	_check(not pilot.begin_phase("invalid").ok, "unsupported phase rejected")
	_check(not pilot.begin_phase("landing").ok, "unconfigured session cannot begin a maneuver")
	session.free()
	_test_club_guards()
	_test_nitro_dirt_drive()
	_test_maneuvers()
	print("GOD_PILOT_TESTS: ", failures, " failed")
	quit(0 if failures == 0 else 1)


func _test_club_guards() -> void:
	var club := Pilot.ClubPass.new()
	var station := {north = 0.0, east = 0.0}
	_check(not club.configure(station, []) and not club.configure(station, [0, 22]), "reject missing or rotated club")
	var velocity := PackedFloat64Array([0, 20, -2])
	for fault in ["range", "gap", "jump", "nonfinite", "contact"]:
		club = Pilot.ClubPass.new()
		_check(club.configure(station, [-22, 0]), "resolve club")
		var state := PackedFloat64Array([15, 221 if fault == "range" else 0])
		club.step(state, velocity, 0.25, 0, 1, 0, true)
		if fault == "jump": state[1] += 2
		if fault == "nonfinite": state[0] = NAN
		if fault == "contact":
			for i in range(1, 161):
				club.step(state, velocity, 0.25 + 0.1 * i, 0, 20, i * 4, false)
			_check(club.stage == "outbound" and club.reason.is_empty(), "climb after sustained separation")
			club.step(state, velocity, 16.25, 0, 20, 644, true)
		else:
			club.step(state, velocity, 0.25, 0, 1, 8 if fault == "gap" else 4, false)
		_check(not club.reason.is_empty() and club.stage != "complete", "reject club " + fault)


func _test_nitro_dirt_drive() -> void:
	var field := Field.load_from()
	for seconds in [2, 6, 8]:
		var session := GroundSession.new()
		var pilot := ActivityPilot.new()
		var options := {aircraft = "monster-car-2", sample_s = seconds}
		var ok := session.prepare_airfield(field, {}, {}, "monster-car-2") and session.reset("track_start")
		ok = ok and pilot.configure(session, field, {}, options).get("ok", false)
		var neutral := {armed = true, reverse = false, throttle = 0.0, steering = 0.0, brake = 0.0}
		ok = ok and session.tick_once(neutral) and session.resume()
		ok = ok and pilot.begin_phase("car_drive").get("ok", false)
		for tick in 4000:
			if not ok or pilot.done or not pilot.reason.is_empty():
				break
			ok = session.tick_once(pilot.car_controls(session.sim.tick))
		# The straight line leaves the track over a mound. At 5 m/s the truck may scuff its nose there, not more.
		_check(ok and pilot.done and pilot.brake_ticks > 0 and pilot.motion_ticks >= seconds * 240 \
			and pilot.forward_m >= ActivityPilot.MIN_FORWARD_M and pilot.speed <= ActivityPilot.STOPPED_MPS \
			and session.damage_visual_state().get("stage") in ["intact", "scuffed"],
			"Nitro dirt drive and brake at %d seconds: %s" % [seconds, str(pilot.observe())])
		session.free()


func _test_maneuvers() -> void:
	var field := Field.load_from()
	for id: String in ["bisonte-ramp", "bisonte-ramp-full", "blimp-turn"]:
		var car := id != "blimp-turn"
		var session: Node = GroundSession.new() if car else AirshipSession.new()
		var pilot := ActivityPilot.new()
		var options := {id = id, aircraft = "mt8-bisonte" if car else "rc-blimp-5m", sample_s = 4}
		var ok: bool = (session.prepare_airfield(field) and session.reset("track_start")) if car else session.prepare(field, {})
		ok = ok and pilot.configure(session, field, {}, options).get("ok", false)
		if car:
			var neutral := {armed = true, reverse = false, throttle = 0.0, steering = 0.0, brake = 0.0}
			ok = ok and session.tick_once(neutral) and session.resume()
		else:
			ok = ok and session.resume(PackedFloat64Array([0, 0, 0, 0]))
		ok = ok and pilot.begin_phase("car_drive" if car else "airship_cruise").get("ok", false)
		for tick in 9600:
			if not ok or pilot.done or not pilot.reason.is_empty(): break
			var input: Variant = pilot.car_controls(session.sim.tick) if car else pilot.airship_sticks(session.sim.tick)
			ok = session.tick_once(input)
		ok = ok and pilot.done and pilot.reason.is_empty() and pilot.steer_ticks >= 60
		if car:
			ok = ok and pilot.landing - pilot.launch >= 20 and pilot.settled and pilot.stopped_ticks >= 60 \
				and session.sim.state[0] <= 39.6 and session.sim.state[1] >= 15.0
			if id == "bisonte-ramp-full":
				ok = ok and pilot.full_ticks == pilot.launch - pilot.start_tick
			else:
				ok = ok and session.damage_visual_state().stage == "intact"
		else:
			ok = ok and pilot.abeam > pilot.entry and session.sim.state[0] < 13.0 and session.sim.state[1] < 5.0
		_check(ok, id + " accepted motion: " + str(pilot.observe()))
		session.free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
