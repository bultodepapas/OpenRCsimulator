extends SceneTree
## Exercise benchmark pilots at their ordinary input boundaries.
const Pilot := preload("pilot.gd")
const ActivityPilot := preload("activity_pilot.gd")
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
	_test_nitro_dirt_drive()
	print("GOD_PILOT_TESTS: ", failures, " failed")
	quit(0 if failures == 0 else 1)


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
		_check(ok and pilot.done and pilot.brake_ticks > 0 and pilot.motion_ticks >= seconds * 240 \
			and pilot.forward_m >= ActivityPilot.MIN_FORWARD_M and pilot.speed <= ActivityPilot.STOPPED_MPS \
			and session.damage_visual_state().get("stage") == "intact",
			"Nitro dirt drive and brake at %d seconds: %s" % [seconds, str(pilot.observe())])
		session.free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
