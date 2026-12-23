# E3d1: in the production flight scene a wingtip brush continues the flight and leaves presentation feedback (a mark
# along the slide and a small puff), while the source airplane stays visible and the crash aftermath stays idle.
# US-V12: the brush also scuffs the low wing, and restart removes the scuff.
# Run: godot --headless --path . --script res://tests/test_soft_contact_feedback.gd
extends SceneTree

const MainScene = preload("res://main.tscn")
const M = preload("res://physics/math3d.gd")
const RB = preload("res://physics/rigid_body.gd")
const STIK := "jensen-das-ugly-stik-60"

class CountingScuffs extends "res://render/crash/airframe_scuffs.gd":
	var scans := 0

	func pose_candidates(aircraft: Node3D) -> Array[Dictionary]:
		scans += 1
		return super.pose_candidates(aircraft)


var _count := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if not ok:
		_failures += 1
	print(("ok   " if ok else "FAIL ") + label + ("  " + detail if not detail.is_empty() else ""))


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var main: Variant = MainScene.instantiate()
	main.set("aircraft_id", STIK)
	root.add_child(main)
	await process_frame
	var session: Variant = main.get("session")
	var director: Variant = main.get("_crash_director")
	_check("production flight enables soft hull contacts", session != null and session.soft_hull_contacts)
	_check("production flight has a crash director", director != null)
	if session == null or director == null:
		_finish(main)
		return
	var marks := CountingScuffs.new()
	director.scuffs = marks
	session.input_enabled = false
	session.set_physics_process(false)
	# Bank 40°, 15 m/s, sinking 0.5 m/s, the low wingtip 1 cm above the field.
	var q := M.q_from_euler(0.0, 0.0, deg_to_rad(40.0))
	var hull: PackedFloat64Array = session.aircraft.model.crash_hull
	var lowest := -INF
	for i in range(0, hull.size(), 3):
		lowest = maxf(lowest, M.q_rotate(q, hull.slice(i, i + 3))[2])
	var s := RB.make_state(M.v3(0, 0, -(lowest + 0.01)), M.q_rotate(M.q_conj(q), M.v3(15, 0, 0.5)), q, M.v3(0, 0, 0))
	session.sim.reset(s)
	session.sim.set_paused(false)
	var touched := false
	var marks_seen := 0
	var puff_seen := false
	var repeated_checked := false
	for t in 60:
		session._physics_process(session.sim.dt())
		if not session.soft_contacts.is_empty():
			touched = true
		# As main._process does: draw the pose, then let the director read it.
		main._render_pose(main._current_pose(), session.surfaces(), 0.0)
		director.update(session.sim.dt())
		if not repeated_checked and session.soft_contacts.any(func(c): return bool(c.new)):
			repeated_checked = true
			var original: Array = session.soft_contacts
			var contact: Dictionary = original.filter(func(c): return bool(c.new))[0]
			var scans := marks.scans
			director.reset()
			session.soft_contacts = [contact, contact, contact, contact]
			director.update(session.sim.dt())
			_check("four simultaneous contacts use one pose and create four scuffs",
				marks.scans == scans + 1 and marks.marks.size() == 4)
			director.reset()
			var wet := contact.duplicate()
			wet.normal_ned = PackedFloat64Array([0.0, 0.0, -1.0])
			session.soft_contacts = [wet]
			director.update(session.sim.dt())
			_check("water skips the airframe scan", marks.scans == scans + 1 and marks.marks.is_empty())
			director.reset()
			session.soft_contacts = original
			director.update(session.sim.dt())
			_check("fresh observations resample the pose", marks.scans == scans + 2)
			var checkpoint: Dictionary = session.sim.checkpoint()
			var serial: int = director.scuffs._serial
			var marks_before: int = director.effects._mark_index
			var sound_state: int = director.audio._rng.state
			var repeat_clock := Time.get_ticks_usec()
			for frame in 12: director.update(1.0 / 144.0)
			print("feedback_repeat_12_frames_us=", Time.get_ticks_usec() - repeat_clock)
			_check("repeated render frames do not duplicate scuffs", director.scuffs._serial == serial)
			_check("repeated render frames do not duplicate ground marks", director.effects._mark_index == marks_before)
			_check("repeated render frames do not replay touch audio", director.audio._rng.state == sound_state)
			session.hold("scuff-regression")
			for frame in 12: director.update(1.0 / 60.0)
			_check("a hold freezes touch dust without a crash", director.effects.emitters.all(
				func(p: CPUParticles3D) -> bool: return p.speed_scale == 0.0))
			_check("a hold does not repeat scuffs or marks", director.scuffs._serial == serial and director.effects._mark_index == marks_before)
			session.release("scuff-regression")
			# Releasing a shell hold deliberately leaves the simulator paused until resume.
			session.sim.set_paused(false)
			director.update(1.0 / 60.0)
			_check("resume without a new tick does not repeat a touch", director.scuffs._serial == serial)
			_check("touch dust moves again after the hold", director.effects.emitters.all(
				func(p: CPUParticles3D) -> bool: return p.speed_scale == 1.0))
			_check("feedback does not change the solver checkpoint", session.sim.checkpoint() == checkpoint)
			director.reset()
			director.update(session.sim.dt())
			_check("reset permits another touch at the same tick", director.scuffs._serial == serial + 1 and director.scuffs.marks.size() == 1)
			director.reset()
			session.hold("unseen-scuff")
			director.update(1.0 / 60.0)
			_check("a hold defers an unseen touch", director.scuffs.marks.is_empty() and director.effects._mark_index == 0)
			session.release("unseen-scuff")
			session.sim.set_paused(false)
			director.update(1.0 / 60.0)
			_check("an unseen touch is delivered on resume", director.scuffs._serial == serial + 2 and director.scuffs.marks.size() == 1)
			_check("reset and resume feedback preserve the solver checkpoint", session.sim.checkpoint() == checkpoint)

		marks_seen = maxi(marks_seen, _visible_marks(director.effects))
		puff_seen = puff_seen or director.effects.touch_dust.emitting
		if not session.crash.is_empty():
			break
		session.sim.step()
	_check("the repeat-frame regression was exercised", repeated_checked)
	_check("the wingtip touches in production", touched)
	_check("the brush does not end the flight", session.crash.is_empty())
	_check("the touch leaves a ground mark", marks_seen >= 1, "%d marks" % marks_seen)
	var scuffs: Array = director.scuffs.marks
	var on_wing := not scuffs.is_empty()
	for scuff: Node in scuffs:
		var cursor: Node = scuff
		var wing := false
		while cursor != null:
			wing = wing or String(cursor.name).begins_with("wing_frame_")
			cursor = cursor.get_parent()
		on_wing = on_wing and wing
	_check("the brush scuffs the low wing", on_wing, "%d scuffs" % scuffs.size())
	var surface: String = director.surface_at(main.get("field"), 0.0, 0.0)
	var soft_ground: bool = not director.effects.dust_profile(surface).is_empty()
	_check("the touch throws a puff only on soft ground (%s)" % surface, puff_seen == soft_ground)
	_check("the crash aftermath stays idle", not director.active and not director.wreck.stats().started)
	_check("the source airplane stays visible", main.get("_airplane").root.visible)
	_check("touch feedback stays inside the effects budget", int(director.effects.stats().particles) <= 700 and _visible_marks(director.effects) <= director.effects.MAX_MARKS)
	session.reset()
	director.update(session.sim.dt())
	_check("restart clears the touch marks", _visible_marks(director.effects) == 0 and session.soft_contacts.is_empty())
	_check("restart removes the airframe scuffs", director.scuffs.marks.is_empty())
	_finish(main)


func _visible_marks(effects: Variant) -> int:
	var n := 0
	for mark: MeshInstance3D in effects.marks:
		if mark.visible:
			n += 1
	return n


func _finish(main: Variant) -> void:
	main.queue_free()
	await process_frame
	await process_frame
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures else 0)
