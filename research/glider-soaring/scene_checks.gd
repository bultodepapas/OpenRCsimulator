extends "res://vehicles/glider/glider_scene.gd"


func quit(code: int) -> void:
	get_tree().quit(code)


func _smoke_test() -> void:
	var initial := plane.position
	var roll: Node3D = bindings.aileron_right.pivot
	var rest := roll.basis
	flight.read_raw = func() -> Dictionary: return {roll = 0.25, pitch = 0.0, yaw = 0.0, throttle = 1.0}
	flight.resume()
	for i in 12:
		flight._physics_process(flight.sim.dt())
		flight.sim.step()
	inspect = false
	_draw_flight()
	var ok: bool = not flight.sim.paused and flight.sim.inputs[3] == 0.0 and flight.sim.tick == 12 and flight.sim.fault_reason.is_empty() and plane.position != initial \
		and not rest.is_equal_approx(roll.basis) and (plane.transform * cg).distance_to(camera.position) > 30.0
	flight.reset()
	_draw_flight()
	ok = ok and flight.sim.tick == 0 and plane.position.is_equal_approx(initial) and rest.is_equal_approx(roll.basis)
	print("Glider scene smoke ", "passed" if ok else "failed")
	quit(0 if ok else 1)


func _landing_test() -> void:
	flight.input_enabled = false
	flight.set_start_altitude(1.6)
	flight.reset()
	var ok: bool = adapter.profile.landing_available and adapter.profile.support_kind == "authored_hull"
	for tick in 600:
		if tick > 240: flight.sim.inputs[0] = -1.0
		flight.sim.step()
		if not debrief.is_empty(): break
	print("Banked approach ", flight.sim.tick, " ", debrief)
	ok = ok and debrief == "CONTACT INCIDENT" and flight.sim.fault_reason.is_empty()
	flight.set_start_altitude(1.4)
	flight.reset()
	ok = ok and debrief.is_empty() and detector.last_observed_tick() == 0
	var touchdown := -1
	for tick in 1650:
		flight.sim.step()
		if touchdown < 0 and not flight.soft_contacts.is_empty():
			touchdown = flight.sim.tick
			ok = ok and debrief.is_empty()
		if not debrief.is_empty(): break
	_draw_flight()
	print("Level approach contact ", touchdown, " result ", flight.sim.tick, " ", debrief)
	ok = ok and touchdown > 0 and flight.sim.tick > touchdown and flight.sim.fault_reason.is_empty() \
		and hud.text.contains("CONTROLLED FULL STOP") and not detector.continuity_lost()
	var summary := debrief
	for tick in 48: flight.sim.step()
	_draw_flight()
	ok = ok and debrief == summary and hud.text.contains(summary) and detector.flight.is_empty()
	flight.reset()
	_draw_flight()
	ok = ok and debrief.is_empty() and not hud.text.contains("CONTROLLED FULL STOP")
	print("Glider landing smoke ", "passed" if ok else "failed")
	quit(0 if ok else 1)


func _press(code: Key, repeat := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	event.echo = repeat
	_unhandled_input(event)


func _lesson_test() -> void:
	_press(KEY_2)
	var release: PackedFloat64Array = flight.sim.state.duplicate()
	var ok: bool = lesson == Lesson.THROW and held and flight.sim.paused
	_press(KEY_SPACE)
	_press(KEY_SPACE, true)
	_press(KEY_L)
	ok = ok and not countdown.is_stopped() and not recorder.recording
	_press(KEY_SPACE)
	countdown.timeout.emit()
	ok = ok and countdown.is_stopped() and held and not recorder.recording and flight.sim.tick == 0
	_press(KEY_SPACE)
	get_window().focus_exited.emit()
	ok = ok and countdown.is_stopped() and release_state == Release.HELD
	_press(KEY_SPACE)
	flight.read_raw = func() -> Dictionary: return {roll = 1.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
	countdown.timeout.emit()
	ok = ok and held and not recorder.recording and flight.sim.tick == 0
	flight.read_raw = Keyboard.read_airplane
	_press(KEY_SPACE)
	countdown.timeout.emit()
	var path := recorder.path
	ok = ok and recorder.recording and not held and not flight.sim.paused
	_press(KEY_SPACE, true)
	countdown.timeout.emit()
	_press(KEY_3)
	ok = ok and recorder.path == path and lesson == Lesson.THROW and flight.sim.state == release
	for i in 24: flight.sim.step()
	_press(KEY_R)
	ok = ok and held and flight.sim.paused and not recorder.recording and flight.sim.state == release
	if recorder.created_file and FileAccess.file_exists(path):
		var read := preload("res://tools/flight_log_cli.gd").inspect(path)
		ok = ok and read.ok and read.header.metadata.launch_kind == Flight.Scenarios.TRAINER_THROW
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	else:
		ok = false
	print("Hand release and cancellation ", ok)
	_press(KEY_3)
	_draw_flight()
	ok = ok and lesson == Lesson.LIFT and flight.sim.paused and hud.text.contains("warming up")
	_press(KEY_SPACE)
	for i in 132: flight.sim.step()
	_draw_flight()
	ok = ok and flight.sim.tick == 132 and not hud.text.contains("warming up") and thermal.climb_mps() > 0.0
	_press(KEY_R)
	_draw_flight()
	ok = ok and flight.sim.tick == 0 and hud.text.contains("warming up")
	_press(KEY_1)
	ok = ok and lesson == Lesson.GLIDE and flight.weather_is_calm() and flight.sim.state[2] == -30.0
	print("Glider lessons smoke ", "passed" if ok else "failed")
	quit(0 if ok else 1)


func _tow_test() -> void:
	var pair := tow.pair
	var visual := tow.visual
	var sim := pair.sim
	var ok := sim.paused and sim.tick == 0 and visual._cable.visible and "ON TOW" in heading.text
	if prefer_native: ok = ok and pair.tug.native and pair.glider.native
	var start := plane.position
	var tug := visual.plane.position
	var solo: PackedFloat64Array = flight.sim.state.duplicate()
	_press(KEY_J)
	_press(KEY_L)
	ok = ok and tow.tape.recording
	_press(KEY_SPACE)
	_press(KEY_4)
	flight.read_raw = func() -> Dictionary:
		return {roll = 0.2, pitch = 0.0, yaw = 0.0, throttle = 1.0, airplane_keys = true}
	for i in 13: _physics_process(sim.dt())
	_draw_flight()
	ok = ok and sim.tick == 13 and pair.attached() and sim.aux[pair.tc] > pair.glider.controls[0] \
		and plane.position != start and visual.plane.position != tug and sim.aux[pair.tc+3] == 0
	_press(KEY_J)
	_pause()
	_press(KEY_SPACE)
	_press(KEY_J, true)
	_physics_process(sim.dt())
	ok = ok and pair.attached()
	_press(KEY_J)
	_physics_process(sim.dt())
	_draw_flight()
	ok = ok and not pair.attached() and sim.modes[2] == 14 and not visual._cable.visible and "RELEASED" in heading.text
	_press(KEY_C)
	_press(KEY_R)
	_draw_flight()
	ok = ok and sim.paused and pair.attached() and sim.tick == 0 and pair.generation == 2 \
		and visual._cable.visible and not tow.tape.recording and tow.tape.failure.is_empty()
	_press(KEY_4)
	ok = ok and tow == null and flight.sim.paused and solo == flight.sim.state and not is_instance_valid(visual.plane)
	_press(KEY_4)
	ok = ok and tow != null and tow.pair.attached() and tow.pair.sim.paused
	print("Tow scene ", vehicle_id, " passed " if ok else " FAILED ", heading.text)
	quit(0 if ok else 1)
