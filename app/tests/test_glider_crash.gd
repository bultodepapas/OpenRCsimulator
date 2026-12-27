## Exercise lesson impact presentation with accepted fixed-wing contacts.
## Pass --model=/absolute/path/to/Minuet-42.glb to check the external study mesh too.
extends SceneTree

const Glider := preload("res://vehicles/glider/glider_scene.gd")
const Crash := preload("res://vehicles/glider/glider_crash.gd")
const Flight := preload("res://sim/flight_session.gd")
const Frames := preload("res://render/frames.gd")
const M := preload("res://physics/math3d.gd")
var failures := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	_trainer(true)
	_trainer(false)
	_minuet()
	print("Glider crash failures=", failures)
	quit(1 if failures else 0)


func _trainer(enabled: bool) -> void:
	var scene := Glider.new()
	scene.prefer_native = false
	scene.crash_effects_enabled = enabled
	root.add_child(scene)
	var fx := scene.crash_director
	_check(scene.startup_error.is_empty() and (fx != null) == enabled, "independent crash effects switch")
	if not scene.startup_error.is_empty() or (fx == null and enabled):
		scene.free()
		return
	var flight := scene.flight
	flight.input_enabled = false
	if enabled:
		flight.set_start_altitude(0.6)
		flight.reset()
		flight.sim.set_paused(false)
		for tick in 480:
			flight.sim.step()
			if not flight.soft_contacts.is_empty(): break
		scene._process(0.01)
		_check(not flight.soft_contacts.is_empty() and scene.plane.visible and not fx.active, "belly contact keeps the glider intact")
		flight.reset()
		if _strike(flight, 12.0):
			scene._process(0.02)
			var local_hit := fx.wreck.stats()
			print("Glider local grade=", local_hit.class_level, " released=", local_hit.release_kinds)
			_check(local_hit.component_hint == "right_wing_tip" and local_hit.release_kinds == ["wing_right"],
				"a local scrape severe enough to break the right tip preserves the opposite wing and tail")
		flight.reset()
	if _strike(flight):
		var accepted: PackedByteArray = flight.sim.state.to_byte_array()
		scene._process(0.02)
		_check(flight.sim.state.to_byte_array() == accepted and scene.plane.visible != enabled, "impact presentation is read-only")
		_check(not scene.repair_report.is_empty() and scene.repair_report.lines[0].id == "right_wing_tip"
			and scene.repair_report.total_minor == null, "wing inspection independent of effects")
		if enabled:
			_verify_wreck(fx)
			_check(fx.effects.stats().fire == 0.0, "unpowered trainer has no fire")
			_press(scene, KEY_SPACE)
			_check(fx.wreck.stats().paused and flight.sim.paused, "Space freezes the wreck")
			_press(scene, KEY_SPACE)
			_check(not fx.wreck.stats().paused and flight.sim.paused, "Space resumes only the wreck")
			scene._pause()
			_check(fx.wreck.stats().paused, "focus loss freezes debris")
			_press(scene, KEY_R)
			_check(scene.plane.visible and not fx.active and fx.effects.stats().marks == 0 and scene.repair_report.is_empty(), "reset restores the source mesh and grass")
			_press(scene, KEY_2)
			_check(scene.flight != flight and fx.context.session == scene.flight and scene.held, "new lesson binds the replacement flight")
	scene.free()


func _press(scene: Glider, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	scene._unhandled_input(event)


func _strike(flight: Flight, sink := 28.0) -> bool:
	var sim := flight.sim
	var body: PackedFloat64Array = sim.state.duplicate()
	var attitude := M.q_from_euler(0.0, -0.5, 0.95)
	for i in 4: body[6 + i] = attitude[i]
	var hull: PackedFloat64Array = flight.aircraft.model.crash_hull
	var bottom := -INF
	for index in range(0, hull.size(), 3):
		bottom = maxf(bottom, M.q_rotate(attitude, hull.slice(index, index + 3))[2])
	body[2] = -bottom - 0.01
	var velocity := M.q_rotate(M.q_conj(attitude), PackedFloat64Array([7.0, 0.0, sink]))
	for axis in 3: body[3 + axis] = velocity[axis]
	sim.previous = body.duplicate()
	sim.state = body
	sim.set_paused(false)
	sim.step()
	if flight.crash.is_empty(): flight._physics_process(sim.dt())
	_check(not flight.crash.is_empty() and sim.paused, "terminal strike " + flight.expected_aircraft_id + " " + sim.fault_reason)
	return not flight.crash.is_empty()


func _verify_wreck(fx: Crash) -> void:
	var stats := fx.wreck.stats()
	var groups: Array = stats.fragment_groups
	print("Glider ", fx.context.aircraft_id, " grade=", stats.class_level, " contact=", stats.component_hint,
		" detached=", stats.detached_group_count, " marks=", fx.effects.stats().marks)
	_check(stats.started and stats.detached_group_count > 0, "strong impact separates real parts")
	_check(fx.active and fx.effects.stats().marks > 0, "accepted impact marks the turf")
	for part in ["wing_left", "wing_right", "horizontal_tail", "vertical_tail"]:
		_check(groups.has(part), "strong impact uses " + part)


func _minuet() -> void:
	var flight := Flight.new()
	flight.crash_auto_restart = false
	flight.input_enabled = false
	flight.setup("res://data/aircraft/glider/minuet_e.json", "minuet_e")
	root.add_child(flight)
	_check(flight.is_flyable(), "Minuet setup " + flight.pause_reason)
	if flight.is_flyable() and _strike(flight):
		var inspection := Glider.FlightIncident.glider(flight.aircraft, flight.crash)
		_check(not inspection.is_empty() and inspection.lines[0].id == "right_wing_tip", "Minuet gets its own wing inspection")
		for arg in OS.get_cmdline_user_args():
			if not arg.begins_with("--model="): continue
			var doc := GLTFDocument.new()
			var state := GLTFState.new()
			var result := doc.append_from_file(arg.trim_prefix("--model="), state)
			_check(result == OK, "Minuet external model")
			if result != OK: break
			var plane := doc.generate_scene(state) as Node3D
			root.add_child(plane)
			var fx := Crash.new()
			root.add_child(fx)
			var cg := Frames.cg_in_model_frame(flight.aircraft.model.cg_le, 0.529, 0.0)
			if fx.prepare_lesson(flight, plane, cg, null):
				fx.present(0.02, false)
				_verify_wreck(fx)
				_check(fx.wreck.stats().fragment_groups.has("propeller"), "Minuet folding propeller follows the wreck")
			else:
				_check(false, "Minuet crash presentation")
			fx.free()
			plane.free()
	flight.free()
