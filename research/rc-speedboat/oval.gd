## RCB-08. Offline driver for course feasibility. Never connected to player controls.
extends SceneTree

const Pilot := preload("res://../research/performance/godtest/activity_pilot.gd")
const Session := preload("res://sim/boat/session.gd")


func _initialize() -> void:
	var session := Session.new()
	var waves := "--waves" in OS.get_cmdline_user_args()
	var ready := session.prepare(waves) and session.launch(true) and session.arm(0.0, 0.0)
	if ready:
		print("Sprint 460 | hull=", session.sim.model.identity.hull, " waves=", waves)
		for i in 18000:
			if not session.tick_once(0.88, Pilot.oval_steer(session.sim.state)) or session.paused:
				break
		var course := session.course
		print("laps=", course.laps, " invalid=", course.invalid, " time_s=", course.elapsed(session.sim.tick),
				" tick=", session.sim.tick, " charge=", session.sim.continuous[2])
		ready = course.laps == Session.Course.LAPS and not course.invalid and course.finish_tick > course.start_tick \
				and session.paused and session.sim.modes[0] == 0 and session.best_seconds.has(session.result_key())
	if not ready:
		printerr("Sprint oval incomplete: ", session.error)
	session.free()
	quit(0 if ready else 1)
