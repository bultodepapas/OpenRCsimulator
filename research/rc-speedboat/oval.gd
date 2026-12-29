## RCB-08. Offline driver for course feasibility. Never connected to player controls.
extends SceneTree

const Pilot := preload("res://../research/performance/godtest/activity_pilot.gd")
const Session := preload("res://sim/boat/session.gd")


func _initialize() -> void:
	var session := Session.new()
	var args := OS.get_cmdline_user_args()
	var waves := "--waves" in args
	var id := Session.Design.SPRINT
	if "--electric" in args:
		id = Session.Design.ELECTRIC
	elif "--nitro" in args:
		id = Session.Design.NITRO
	var endurance := "--endurance" in args
	var expect_empty := "--expect-empty" in args
	var option := 0
	for arg in args:
		if arg.begins_with("--supply="):
			var value := arg.trim_prefix("--supply=")
			option = value.to_int() if value in ["0", "1", "2"] else -1
	var ready := session.prepare(waves, true, id, option) and session.launch(true, true, false, false,
			PackedFloat64Array(), endurance) and session.arm(0.0, 0.0)
	if ready:
		print(id, " | hull=", session.sim.model.identity.hull, " waves=", waves, " supply=", option)
		for i in (180000 if endurance else 18000):
			if not session.tick_once(0.88, Pilot.oval_steer(session.sim.state)) or session.paused or session.depleted():
				break
		var course := session.course
		print("laps=", course.laps, " invalid=", course.invalid, " time_s=", course.elapsed(session.sim.tick),
				" tick=", session.sim.tick, " remaining_fraction=", session.sim.continuous[2])
		ready = course.laps == course.lap_target and not course.invalid and course.finish_tick > course.start_tick \
				and session.paused and session.sim.modes[0] == 0 and session.best_seconds.has(session.result_key())
		if expect_empty:
			ready = session.depleted() and not session.armed and session.error.is_empty() and not course.invalid \
					and course.laps > 0 and course.laps < course.lap_target and session.best_seconds.is_empty()
	if not ready:
		printerr(id, " oval incomplete: ", session.error)
	session.free()
	quit(0 if ready else 1)
