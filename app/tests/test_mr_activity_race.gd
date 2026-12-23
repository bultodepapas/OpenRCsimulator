# DR-32/36b: the local practice race from the FPV quad activity. On the default field the activity prepares a race
# session, draws the gate frames from the course's solid boxes, shows the race line on the OSD, starts a countdown on
# request, highlights the next gate, reaches GO with the motors armed, cancels on a second request and writes the
# aborted record to the (isolated) results folder. Headless: no rendering, pacing or latency claim.
extends SceneTree

const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const Scene := preload("res://vehicles/multirotor/multirotor_scene.gd")
const Fixtures := preload("res://tests/mr_fixtures.gd")
const FC := preload("res://physics/multirotor/flight_controller.gd")
const RaceModel := preload("res://sim/race/race_model.gd")
const CourseVisual = preload("res://vehicles/multirotor/race_course_visual.gd")
const Director := preload("res://sim/race/race_director.gd")
const RaceRecords := preload("res://vehicles/multirotor/race_records.gd")

const DIR := "user://test_mr_activity_race"

var _count := 0
var _failures := 0
var _scene: Node3D


func _check(label: String, ok: bool, detail := "") -> void:
	_count += 1
	if not ok:
		_failures += 1
	print("%s %s %s" % ["ok  " if ok else "FAIL", label, detail])


func _initialize() -> void:
	_run.call_deferred()


func _clean() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for file: String in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(file))
		DirAccess.remove_absolute(DIR)


## Angle mode on the pad: arm switch OFF for the first ticks, then ON with the throttle low.
func _pilot(tick: int) -> PackedFloat64Array:
	return Fixtures.pilot(0.0, 0.0, 0.0, 0.0, 0 if tick < 4 else 1, 1)


func _phase() -> int:
	return int(_scene.session.sim.modes[RaceModel.MODE_PHASE])


## The OSD and the gate highlight are drawn from a later rendered frame's telemetry: let a few frames pass.
func _settle() -> void:
	for _i in 4:
		await process_frame


func _until(done: Callable, limit: int) -> bool:
	for _i in limit:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _test_crash_records() -> void:
	var original: Dictionary = _scene._records.duplicate(true)
	var gates: RefCounted = _scene.course_visual
	var graded: String = _scene.session.records_identity()
	_scene._records[graded] = {best_total_s = 65.221723}
	_scene._push_race_info()
	var note: Label = _scene.hud.race_note
	_check("graded starts with the oval record", note.text.begins_with("Best 1:05.22"), note.text)
	_scene.cycle_crash_model()
	var strict: String = _scene.session.records_identity()
	_check("strict with no result clears the graded best", strict != graded and note.text.begins_with("No finish yet."), note.text)
	_scene._records[strict] = {best_total_s = 68.5}
	_scene._push_race_info()
	_scene.cycle_crash_model()
	_check("graded recovers its own best", _scene.session.records_identity() == graded and note.text.begins_with("Best 1:05.22"), note.text)
	_scene.cycle_crash_model()
	_check("strict recovers its own best without rebuilding gates", _scene.course_visual == gates and note.text.begins_with("Best 1:08.50"), note.text)
	_scene._records = original
	_scene.cycle_crash_model()
	_check("empty graded record replaces the strict best", note.text.begins_with("No finish yet."), note.text)


## Model a terminal publication just before pause or reset. No simulation step uses the synthetic frame.
func _publish_finish(attempt: int, total: float) -> void:
	var s: Node = _scene.session
	s.sim.modes[RaceModel.MODE_PHASE] = Director.PHASE_FINISHED
	s.sim.modes[RaceModel.MODE_ATTEMPT] = attempt
	_scene._invalidate_telemetry()
	var lap := {duration_s = total / 3.0, valid = true}
	s._publish_result({phase = "FINISHED", attempt = attempt, valid = true, total_s = total, laps = [lap, lap, lap]})


func _test_result_reset() -> void:
	var hud: CanvasLayer = _scene.hud
	var identity: String = _scene.session.records_identity()
	_publish_finish(1, 65.25)
	_scene._open_menu("Flight paused")
	_check("pause immediately after the finish keeps its title", hud.menu_reason.text.contains("FIRST FINISH!"))
	_check("pad restart clears the result but keeps the record", _scene.restart_on_pad()
		and not hud.menu_reason.text.contains("FIRST FINISH!") and hud.race_card_text().title == ""
		and not hud.race_card.visible and hud.race_note.text.begins_with("Best 1:05.25"))
	_publish_finish(1, 64.5)
	_check("a same-course reset before deferred publication keeps only the new best", _scene.restart_on_pad()
		and hud.race_card_text().title == "" and hud.race_note.text.begins_with("Best 1:04.50"))
	_scene.hud.hide_menu()
	_publish_finish(1, 63.0)
	_scene.begin_exit_guard()
	_scene._flush_race_publications()
	_scene.end_exit_guard()
	_check("Stay after a guarded exit shows the finish that arrived while the menu was open",
		hud.menu_visible and hud.menu_reason.text.contains("NEW RECORD!"))
	_scene.cycle_course()
	var saved: Dictionary = RaceRecords.load_file(_scene.records_path()).records[identity]
	_check("the next course starts without a previous result", _scene.session.records_identity() != identity
		and hud.race_card_text().title == "" and not hud.menu_reason.text.contains("NEW RECORD!")
		and hud.race_note.text.begins_with("No finish yet."))
	_check("all finishes reached the original book once", saved.finishes == 3 and saved.best_total_s == 63.0)


## Revisit the same gate on different laps without a rendered intermediate gate.
func _test_guidance() -> void:
	var cv: RefCounted = _scene.course_visual
	var course: Dictionary = _scene.session.course
	var last: int = course.gates.size() - 1
	var frames: Array = cv.gate_frames
	var laps := []
	laps.resize(course.laps)
	for gate in [0, 1, last]:
		for completed in int(course.laps):
			_scene._update_gates({phase = "RACING", next_gate = gate, valid_laps = completed, laps = laps})
			var launch: bool = gate == 0 and completed == 0
			var previous: Dictionary = frames[last if gate == 0 else gate - 1]
			var start: Vector3 = cv._pad_render + Vector3.UP * 0.4 if launch else previous.centre + previous.normal * 0.8
			var end: Vector3 = frames[gate].centre - frames[gate].normal * 0.8
			var dots := clampi(int(start.distance_to(end) / CourseVisual.PATH_SPACING_M), 2, CourseVisual.PATH_MAX_DOTS)
			var path: MultiMesh = cv.path.multimesh
			var correct := path.visible_instance_count == dots
			if correct and DisplayServer.get_name() != "headless":
				correct = path.get_instance_transform(0).origin.is_equal_approx(start) \
					and path.get_instance_transform(dots - 1).origin.is_equal_approx(end)
			var final_gate: bool = gate == last and completed + 1 == course.laps
			var following := CourseVisual.GateState.CALM if final_gate else CourseVisual.GateState.AFTER
			_check("%s lap %d gate %d guidance" % [course.track_name, completed + 1, gate + 1],
				correct and cv.gate_states[gate] == CourseVisual.GateState.NEXT
				and cv.gate_states[(gate + 1) % frames.size()] == following,
				"%d dots expected %d" % [path.visible_instance_count, dots])
	_scene._update_gates({phase = "FINISHED"})
	_check("finish hides the path and clears gate advice", not cv.path.visible and not cv.chevron.visible
		and cv.gate_states.all(func(state: int) -> bool: return state == CourseVisual.GateState.CALM))


func _run() -> void:
	_clean()
	_scene = Scene.new()
	_scene.enable_audio = false
	_scene.enable_world = false
	_scene.departure_managed = true
	_scene.scripted_pilot = _pilot
	_scene.results_directory = DIR
	root.add_child(_scene)
	await process_frame
	await process_frame
	var s: Node = _scene.session
	_check("the activity prepares a race session on the default field", _scene.startup_error.is_empty() and s != null and s.prepared
		and s.race != null and str(s.options.race_track) == Scene.RACE_TRACK, _scene.startup_error)
	if s == null or not s.prepared or s.race == null:
		_finish()
		return
	_test_crash_records()
	_test_guidance()
	# DR-32: each gate is one merged mesh drawing its four collision boxes; every drawn box is its collision box, and
	# the mesh's bounds are exactly the union of the boxes (nothing drawn outside a solid, no solid undrawn).
	var cv0: RefCounted = _scene.course_visual
	var exact: bool = _scene._gate_views.size() == s.course.gates.size()
	var detail := ""
	for g in s.course.gates.size():
		var frames: Array = s.course.gates[g].frames
		var drawn: Array = cv0.gate_boxes[g]
		exact = exact and drawn.size() == 4 and frames.size() == 4
		var view: MeshInstance3D = _scene._gate_views[g][0]
		var union := AABB()
		for k in mini(drawn.size(), frames.size()):
			var box: Dictionary = frames[k]
			var size := Vector3(2.0 * float(box.half_z), 2.0 * float(box.half_down), 2.0 * float(box.half_x))
			var at := Vector3(float(box.east), -float(box.down), -float(box.north))
			exact = exact and (drawn[k].position as Vector3).is_equal_approx(at) and (drawn[k].size as Vector3).is_equal_approx(size)
			var local := view.transform.affine_inverse() * at
			var part := AABB(local - 0.5 * size, size)
			union = part if k == 0 else union.merge(part)
		var bounds: AABB = view.mesh.get_aabb()
		if not (bounds.position.is_equal_approx(union.position) and bounds.size.is_equal_approx(union.size)):
			exact = false
			detail = "gate %d mesh %s against boxes %s" % [g, bounds, union]
	_check("every gate is drawn as exactly its four solid frame boxes (one merged mesh per gate)", exact, detail)
	_scene.handle_action("resume")
	await _until(func() -> bool: return int(s.sim.tick) >= 8, 240)
	await _settle()
	_check("DR-37 on the pad, armed, the OSD says how to start (G, throttle low until GO)", _phase() == Director.PHASE_IDLE
		and _scene.hud.race_label.visible and _scene.hud.race_label.text == "Race: press G to start, throttle low until GO",
		_scene.hud.race_label.text)
	_check("DR-40 the pause menu shows the course's first medal target before any finish", _scene.hud.race_note.visible
		and _scene.hud.race_note.text.begins_with("No finish yet. Bronze target "), _scene.hud.race_note.text)
	_scene.request_race()
	await _until(func() -> bool: return _phase() == Director.PHASE_COUNTDOWN, 240)
	await _settle()
	_check("a race request starts the countdown: the OSD counts seconds and the first gate is highlighted",
		_phase() == Director.PHASE_COUNTDOWN and _scene.hud.countdown_label.visible
		and _scene.hud.countdown_label.text in ["3", "2", "1"] and _scene.hud.race_label.text == "THROTTLE LOW UNTIL GO"
		and _scene.course_visual.next_gate == 0
		and _scene.course_visual.gate_states[0] == CourseVisual.GateState.NEXT
		and _scene.course_visual.gate_states[1] == CourseVisual.GateState.AFTER
		and _scene.course_visual.gate_states[2] == CourseVisual.GateState.CALM, _scene.hud.countdown_label.text)
	var cv: RefCounted = _scene.course_visual
	_check("countdown red reaches both banks on both faces", cv._start_spots.size() == 4 and cv._start_spots.all(
		func(s: SpotLight3D) -> bool: return s.visible and s.light_energy > 0.0 and s.light_color == CourseVisual.LAMP_RED))
	var red: Color = cv.lamp_color(0)
	_check("DR-32 the countdown shows the guidance: chevron at gate 1 (its light only from dusk), a dotted path from the pad, red start lamps",
		cv.chevron.visible and cv.gate_light.visible == (cv.night >= cv.GATE_LIGHT_NIGHT) and cv.path.visible and cv.path.multimesh.visible_instance_count > 2
		and cv.chevron.position.distance_to((cv.gate_frames[0].top as Vector3) + (cv.gate_frames[0].up as Vector3) * cv.CHEVRON_LIFT_M) < 1.0e-4
		and red.r > 4.0 * red.g, "lamp %s, %d dots" % [red, cv.path.multimesh.visible_instance_count])
	var saved_level := ScenePolicy.level
	var countdown := {"phase": "COUNTDOWN", "countdown_s_left": 3.0}
	ScenePolicy.level = 1
	cv.update(0.0, countdown)
	_check("Essential keeps the countdown lenses while withdrawing the four native start lamps",
		cv.lamp_color(0) == red and cv._start_spots.all(func(spot: SpotLight3D) -> bool:
			return not spot.visible and spot.light_energy == 0.0))
	var first_id: String = cv.gate_light.get_meta("scene_light_fixture_id")
	var first_revision: int = cv.gate_light.get_meta("scene_light_binding_revision")
	cv.set_next(1)
	_check("pooled gate changes traced identity when it moves", first_id != cv.gate_light.get_meta("scene_light_fixture_id")
		and first_revision + 1 == cv.gate_light.get_meta("scene_light_binding_revision"))
	cv.set_next(0)
	ScenePolicy.level = 3
	cv.update(0.0, countdown)
	_check("Scene detail restores both banks with identical countdown and exposure",
		cv._start_spots.all(func(spot: SpotLight3D) -> bool: return spot.visible and spot.light_energy > 0.0))
	ScenePolicy.level = saved_level
	_check("DR-28 the pause menu offers the field's other course", _scene.hud.course_button.visible
		and _scene.hud.course_button.text == "Course: Club race circuit", _scene.hud.course_button.text)
	cv.gate_passed(3)
	cv.update(0.1, {})
	_check("DR-32 a scored gate flashes white, then fades", float(cv.gate_materials[3][0].get_shader_parameter("flash")) > 0.5)
	cv.update(1.0, {})
	_check("DR-32 the flash is over after its time", float(cv.gate_materials[3][0].get_shader_parameter("flash")) == 0.0)
	var racing: bool = await _until(func() -> bool: return _phase() == Director.PHASE_RACING, 1500)
	await _settle()
	_check("GO after the countdown with the motors armed: RACING and the lap line on the OSD", racing
		and s.sim.modes[FC.MODE_MOTOR] == FC.MOTOR_ARMED and _scene.hud.race_label.text.begins_with("Lap 1/3   Gate 1/14"),
		_scene.hud.race_label.text)
	_scene.request_race()
	await _until(func() -> bool: return _phase() == Director.PHASE_ABORTED, 240)
	await _settle()
	var files := PackedStringArray()
	if DirAccess.dir_exists_absolute(DIR):
		for file: String in DirAccess.get_files_at(DIR):
			if file.begins_with("race-"):
				files.append(file)
	_check("a second request cancels the race: ABORTED on the OSD, the record written once to the results folder",
		_phase() == Director.PHASE_ABORTED and _scene.hud.race_label.text == "Race aborted" and files.size() == 1
		and s.results.is_empty() and _scene.course_visual.next_gate == -1, "%s, %d files" % [_scene.hud.race_label.text, files.size()])
	if files.size() == 1:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join(files[0])))
		_check("the saved record is the aborted attempt of this course", typeof(parsed) == TYPE_DICTIONARY and parsed.get("valid") == false
			and parsed.get("phase") == "ABORTED" and parsed.get("course_identity") == str(s.course.identity)
			and parsed.get("records_identity") == s.records_identity() and parsed.get("saved") == true)
	var book: Dictionary = RaceRecords.load_file(_scene.records_path())
	var entry: Dictionary = book.records.get(s.records_identity(), {})
	_check("DR-40 a cancelled race enters the record book as no attempt (the pilot left it), no finish, no best total",
		book.ok and not entry.is_empty() and int(entry.get("attempts", -1)) == 0 and int(entry.get("finishes", -1)) == 0
		and float(entry.get("best_total_s", -1.0)) == 0.0, str(entry))
	_check("DR-37 the results card shows why the attempt ended and how to race again", _scene.hud.race_card.visible
		and _scene.hud.race_card_title.text == "ATTEMPT OVER" and _scene.hud.race_card_body.text.contains("Race cancelled (G).")
		and _scene.hud.race_card_body.text.contains("G: race again"), _scene.hud.race_card_body.text)
	_check("DR-37 every start refusal names what the pilot must do", _scene.race_refusal_text("go_refused_not_armed").begins_with("False start")
		and _scene.race_refusal_text("go_refused_throttle").begins_with("Jump start")
		and _scene.race_refusal_text("start_refused_moving").begins_with("Hold still"))
	# DR-37 one-key retry: off the pad, G returns the quad to the pad, flies on and stages the start.
	s.sim.state[0] += 6.0
	_scene._invalidate_telemetry()
	var off_pad: bool = not _scene._on_race_pad()
	_scene.request_race()
	var retried: bool = await _until(func() -> bool: return _phase() == Director.PHASE_COUNTDOWN, 240)
	_check("DR-37 G off the pad returns to the pad and starts the countdown at once", off_pad and retried and not s.paused
		and _scene._on_race_pad() and not _scene.hud.race_card.visible, "phase %d paused %s" % [_phase(), s.paused])
	_scene.request_race()
	await _until(func() -> bool: return _phase() == Director.PHASE_IDLE, 240)
	# DR-28/32: T switches to the next course of this field; the quad is back on the pad and the new gates are drawn.
	var oval: String = str(s.course.identity)
	_scene.cycle_course()
	await _settle()
	await process_frame
	var tower: bool = str(s.course.track_id) == "openrc-tower-sprint-2" and str(s.course.identity) != oval
	_check("T switches to the tower sprint: prepared on the pad, its seven gates drawn at their collision boxes", tower
		and int(s.sim.tick) == 0 and s.paused and _phase() == Director.PHASE_IDLE
		and _scene.course_visual.course_identity == str(s.course.identity) and _scene._gate_views.size() == 7
		and (_scene.course_visual.gate_boxes[2][0].position as Vector3).is_equal_approx(Vector3(float(s.course.gates[2].frames[0].east),
			-float(s.course.gates[2].frames[0].down), -float(s.course.gates[2].frames[0].north)))
		and _scene.find_children("RaceCourse", "Node3D", false, false).size() == 1,
		"%s, %d gates, tick %d paused %s phase %d visual %s roots %d" % [s.course.track_id, _scene._gate_views.size(), s.sim.tick,
			s.paused, _phase(), _scene.course_visual.course_identity == str(s.course.identity),
			_scene.find_children("RaceCourse", "Node3D", false, false).size()])
	_test_guidance()
	_scene.cycle_course()
	await _settle()
	await process_frame
	_check("T again returns to the club circuit", str(s.course.track_id) == "openrc-club-circuit-1" and _scene._gate_views.size() == 14
		and _scene.find_children("RaceCourse", "Node3D", false, false).size() == 1)
	_test_result_reset()
	_scene.race_track = ""
	_check("without a course the activity falls back to plain free flight", _scene._load_field() and _scene._race_option.is_empty())
	_finish()


func _finish() -> void:
	if _scene != null:
		_scene.queue_free()
	_clean()
	print("%d checks, %d failed" % [_count, _failures])
	quit(1 if _failures > 0 else 0)
