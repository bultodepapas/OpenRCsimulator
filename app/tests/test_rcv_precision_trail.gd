## RCV-53. The lesson observes a sequence of accepted poses on the shipped ramp.
extends SceneTree

const Trail := preload("res://vehicles/ground/precision_trail.gd")
const Course := preload("res://physics/ground_vehicle/airfield_course.gd")
const Field := preload("res://data/field_loader.gd")

var _lesson := Trail.new()
var _tick := 0
var _spawn: Dictionary
var _checks := 0
var _failed := 0


func _check(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FAIL: " + description)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var built := Course.build(Field.load_from())
	_check(built.ok, "airfield course loaded")
	if not built.ok:
		_lesson.free()
		quit(1)
		return
	var course: Dictionary = built.course
	var road := func(n: float, e: float) -> Dictionary: return Course.sample(course, n, e)
	for point: Dictionary in course.spawns:
		if point.id == Trail.SPAWN:
			_spawn = point
	root.add_child(_lesson)
	_check(not _lesson.setup({}, road), "no lesson outside the circuit")
	var before := course.duplicate(true)
	var started := _lesson.setup(course, road)
	_check(started and course == before, "the lesson reads the course without editing it")
	if not started:
		_lesson.free()
		quit(1)
		return
	_check(_lesson._markers.size() == 6 and _lesson._markers[0].visible and _lesson._markers[1].visible \
		and not _lesson._markers[2].visible, "the active target and next target appear")
	var initial := _lesson._markers[0].mesh.get_aabb()
	var bay := _lesson._markers[Trail.Stage.STOP].mesh.get_aabb()
	_check(bay.position.y > initial.end.y + 0.3 and bay.size.y > 0.18, "the braking box follows the incline")
	_lesson.hide()
	_check(not _lesson._layer.visible, "garage hides the instructions")
	_lesson.show()
	_check(_lesson._layer.visible, "drive restores the instructions")
	_lesson._es = false
	_pose(0, 0, 0)
	for angle in [-60, -120, -180, -240, -270]:
		_pose(0, 0, angle)
	_pose(0, 0, -270, 0, Trail.PIVOT_TICKS)
	_check(_lesson.stage == Trail.Stage.PIVOT, "a left three-quarter turn cannot replace a right quarter turn")
	_lesson.restart()
	_pose(0, 0, 0)
	for angle in [80, 160, 240, 320, 360, 410]:
		_pose(0, 0, angle, 0.1)
	_pose(0, 0, 450, 0, Trail.PIVOT_TICKS)
	_check(_lesson.stage == Trail.Stage.PIVOT, "passing the start heading at speed cannot reset the sweep")
	_lesson.restart()
	_pose(0, 0, 0)
	_pose(0.35, 0, 90, 0, 80)
	_pose(0, 0, 90, 0, 80)
	_check(_lesson.stage == Trail.Stage.PIVOT, "returning at the exit heading cannot skip the pivot")
	_pose(0, 0, 0)
	_lesson._update_guide(Vector2.ZERO, deg_to_rad(74), deg_to_rad(250))
	_check("Release now" in _lesson._guide.text, "cue anticipates coast before reaching 90 degrees")
	_lesson._update_guide(Vector2.ZERO, deg_to_rad(122))
	_check("left" in _lesson._guide.text and "Left 32°" in _lesson._guide.text, "overshoot prompts a left correction")
	_pose(0, 0, 90)
	_lesson._update_guide(Vector2.ZERO, PI / 2)
	_check("centred" in _lesson._guide.text and "Hold" in _lesson._guide.text, "successful hold asks for neutral")
	_pose(0, 0, 90, 0, Trail.PIVOT_TICKS - 1)
	_check(_lesson.stage == Trail.Stage.REVERSE, "a settled right pivot arms reverse")
	_lesson._update_guide(Vector2(0.2, 0), PI / 2)
	_check("20 cm right" in _lesson._guide.text and "Left 14°" in _lesson._guide.text and "C cycles" in _lesson._guide.text,
		"reverse guide names the offset, compensating nose direction and view control")
	_lesson.camera_button = "X"
	_lesson._update_guide(Vector2(-0.2, 0), PI / 2)
	_check("20 cm left" in _lesson._guide.text and "Right 14°" in _lesson._guide.text and "X cycles" in _lesson._guide.text,
		"reverse guide mirrors the correction and uses the selected gamepad button")
	_pose(0, -0.81, 90, 0.1)
	_check(_lesson.stage == Trail.Stage.REVERSE, "crossing without negative body speed is a miss")
	_pose(0, -0.72, 90, 0.1)
	_pose(0, -0.81, 90, -0.1)
	_check(_lesson.stage == Trail.Stage.LEFT and _lesson.clean_gates == 0, "retry is allowed and scored")
	_pose(1.20, 0.08, 0, 0.3)
	_check(_lesson.stage == Trail.Stage.LEFT, "outside track clips gate even if the centre fits")
	_pose(1.10, -0.36, 0, -0.2)
	_pose(1.20, -0.36, 0, 0.3)
	_pose(2.80, 0.36, 0, 0.3, 1, true)
	_check(_lesson.stage == Trail.Stage.RIGHT, "an airborne crossing earns no gate")
	_pose(2.70, 0.36, 0, -0.2)
	_pose(2.80, 0.36, 0, 0.3)
	_lesson._update_guide(Vector2(2.75, 0.36), 0)
	_check("Left 14°" in _lesson._guide.text, "centre approach corrects the previous gate offset")
	_lesson._update_guide(Vector2(4.2, 0.36), 0)
	_check("Back up" in _lesson._guide.text and "11 cm too far right" in _lesson._guide.text, "tell the driver how far the track misses")
	_lesson._update_guide(Vector2(4.2, -0.36), 0)
	_check("11 cm too far left" in _lesson._guide.text, "opposite lateral miss")
	_lesson._update_guide(Vector2(3.90, 0), 0)
	_check("Move forward" in _lesson._guide.text, "no brake cue while still five centimetres short")
	_lesson._update_guide(Vector2(4.20, 0.25), 0)
	_check("Hold the brake" in _lesson._guide.text, "square vehicle fits at the lateral limit")
	_lesson._update_guide(Vector2(4.20, 0), deg_to_rad(30))
	_check("Line up" in _lesson._guide.text, "align with the bridge before braking")
	_lesson._update_guide(Vector2(4.55, 0), 0)
	_check("Past the box by 10 cm" in _lesson._guide.text, "longitudinal overshoot")
	_pose(4.20, 0, 0, 0.2, Trail.HOLD_TICKS, false, 1.0)
	_check(_lesson.stage == Trail.Stage.STOP, "rolling through the box cannot finish the grade")
	_pose(4.20, 0.08, 0, 0, Trail.HOLD_TICKS)
	_check(_lesson.stage == Trail.Stage.STOP, "stationary without braking is insufficient")
	_pose(4.20, 0.08, 0, 0, Trail.HOLD_TICKS - 1, false, 1.0)
	_pose(4.20, 0.08, 0)
	_check(_lesson._stopped_ticks == 0, "releasing the brake restarts the timed hold")
	_pose(4.20, 0.08, 0, 0, Trail.HOLD_TICKS - 1, false, 1.0)
	_tick += 1
	_pose(4.20, 0.08, 0, 0, 1, false, 1.0)
	_check(_lesson.stage == Trail.Stage.STOP, "dropped ticks break a continuous hold")
	_pose(4.20, 0.08, 0, 0, Trail.HOLD_TICKS - 1, false, 1.0)
	_check(_lesson.stage == Trail.Stage.CREST and absf(_lesson.stop_error_m - 0.08) < 1e-5, "stop error recorded in metres")
	_pose(5.90, 0, 0, 0.8)
	_check(_lesson.stage == Trail.Stage.COMPLETE and _lesson.clean_gates == 1, "completion scores clean gates")
	var total := _lesson.elapsed_ticks
	_pose(6, 0, 0, 0.2)
	_check(_lesson.elapsed_ticks == total, "completion freezes time")
	_lesson.restart(true)
	_check(_lesson.stage == Trail.Stage.PIVOT and _lesson.recoveries == 1 and _lesson.clean_gates == 0,
		"recovery counts assistance and re-arms the lesson")
	_lesson.restart()
	_check(_lesson.recoveries == 0 and _lesson.elapsed_ticks == 0, "fresh run clears the tally")
	_lesson.free()
	print("RCV precision trail: %d checks, %d failures" % [_checks, _failed])
	quit(1 if _failed else 0)


func _pose(along: float, across: float, heading_deg: float, speed := 0.0, count := 1, airborne := false, brake := 0.0) -> void:
	var state := PackedFloat64Array()
	state.resize(13)
	var h: float = _spawn.heading_rad
	state[0] = _spawn.north_m + along * cos(h) - across * sin(h)
	state[1] = _spawn.east_m + along * sin(h) + across * cos(h)
	state[3] = speed
	state[6] = cos((h + deg_to_rad(heading_deg)) / 2)
	state[9] = sin((h + deg_to_rad(heading_deg)) / 2)
	var original := state.duplicate()
	for i in count:
		_tick += 1
		_lesson.observe(_tick, state, {"airborne": airborne}, brake)
	_check(state == original, "guidance leaves the accepted pose unchanged")
