## Third ground activity, optional body, open chassis and a reproducible airfield drive.
extends SceneTree

const Activity := preload("res://vehicles/ground/ground_scene.gd")
const AppRoot := preload("res://app_root.gd")
const UiDriver := preload("res://tests/ui_driver.gd")
const Dynamics := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Model := preload("res://vehicles/ground/sendero_318_model.gd")
const Lamps := preload("res://vehicles/ground/ground_lamps.gd")
const ID := "sendero-318"
const NEUTRAL := {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}

var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)


func _factory() -> Node3D:
	var activity := Activity.new()
	activity.enable_audio = false
	activity.enable_course_visual = false
	return activity


func _run() -> void:
	_check_practice()
	var ui := UiDriver.new(self)
	var app := AppRoot.new()
	app.user_args = PackedStringArray()
	app.preferences_path = "user://test_rcv_sendero.cfg"
	app.update_check_url = "http://127.0.0.1:1/unavailable"
	app.ground_vehicle_factory = _factory
	root.add_child(app)
	await process_frame
	await process_frame
	var button: int = app.home._catalog_ids.find(ID)
	check(button >= 0, "Home offers the crawler")
	if button >= 0:
		app.home._catalog_buttons[button].pressed.emit()
		await process_frame
		app.set_livery("") # Home can choose a different paint on each visit.
		app.home.fly_button.pressed.emit()
		await process_frame
		await process_frame
	var activity: Node3D = app.ground_vehicle
	check(activity != null and activity.startup_error.is_empty(), "Home opens the crawler garage")
	if activity != null and activity.startup_error.is_empty():
		activity.set_physics_process(false)
		activity.set_process(false)
		_exercise(activity)
		check(activity._lens != null and absf(activity._lens._mass_kg - 2.44) < 1e-9 and activity._lens._seed == hash(ID),
			"the driver is struck by this vehicle's own mass")
		activity.open_garage()
		activity.handle_action("home")
		await process_frame
		await process_frame
		check(app.home != null and app.home.ground_vehicle_id == ID, "Home remembers the crawler")
		if app.home != null:
			app.set_livery("cumbre_318")
			app.home.fly_button.pressed.emit()
			await process_frame
			await process_frame
			_check_pickup(app.ground_vehicle)
	await ui.close_app(app)
	var direct := AppRoot.new()
	direct.user_args = PackedStringArray(["--vehicle=" + ID])
	direct.ground_vehicle_factory = _factory
	root.add_child(direct)
	await process_frame
	await process_frame
	check(direct.ground_vehicle != null and direct.ground_vehicle.vehicle_id == ID, "direct launch")
	await ui.close_app(direct)
	print("RCV Sendero: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_pickup(activity: Node3D) -> void:
	var ready: bool = activity != null and activity.startup_error.is_empty() and activity.visual.nodes.has("Body")
	check(ready, "Home launches the selected pickup")
	if not ready: return
	var n: Dictionary = activity.visual.nodes
	check(activity.dashboard.crawler and activity.dashboard.has_shell and activity._damage_view != null,
		"pickup keeps the 1:10 crawler garage and enables damage")
	activity.handle_action("body")
	check(not n.Body.visible and n.Frame.visible and n.FR_WheelMesh.visible, "remove only the pickup shell")
	activity.handle_action("body")
	check(n.Body.visible and activity._effects.diagnostic_snapshot().grime_shell_mesh_count == 1,
		"refit the pickup with grime and wet sheen")


func _exercise(activity: Node3D) -> void:
	var session: Node = activity.session
	var visual: Dictionary = activity.visual
	var n: Dictionary = visual.nodes
	check(activity.vehicle_id == ID and session.paused and activity.dashboard.menu_visible, "paused garage")
	var pods: Dictionary = visual.bumper_lamps
	var beam: SpotLight3D = activity._effects._headlight_lights[0]
	check(not n.has("Body") and not activity.dashboard.has_shell and activity.dashboard.headlights_button != null,
		"exposed chassis has a garage light switch")
	check(beam.visible and not beam.shadow_enabled and beam.position.z < n.Bumper_F.position.z
		and beam.position.y > n.Bumper_F.position.y and beam.basis.z.y > 0.0 and beam.basis.z.z > 0.0
		and pods.head.emission_energy_multiplier > 0.0, "bumper beam aims forward and down")
	activity.handle_action("body")
	activity.handle_action("lights")
	activity._process(0.0)
	check(n.Frame.visible and activity._damage_view == null and not beam.visible
		and pods.head.emission_energy_multiplier == 0.0 and pods.tail.emission_energy_multiplier == 0.0,
		"lights switch off without hiding the chassis")
	activity._effects.refresh_lights({"brake": 1.0})
	# The lens follows the live exposure, which moves with the Home light: compare with the brake level at this exposure.
	var brake_lens := Lamps.lens_energy(Lamps.tail_energy(true, false))
	check(brake_lens > Lamps.lens_energy(Lamps.tail_energy(false, true))
		and is_equal_approx(pods.tail.emission_energy_multiplier, brake_lens) and not beam.visible, "independent brake lamps")
	activity._effects.refresh_lights({"reverse": true})
	check(pods.backup.emission_energy_multiplier > 0.0 and pods.tail.emission_energy_multiplier == 0.0,
		"independent reverse lamps")
	activity.handle_action("lights")
	check(beam.visible and pods.tail.emission_energy_multiplier > 0.0 and pods.backup.emission_energy_multiplier == 0.0,
		"running lights restored in garage")
	check(activity._effects._wheel_nodes.size() == 4 and activity._wet_effects != null
		and activity.camera_rig._has_front_mount, "wheel effects and front bumper camera")
	var initial: PackedFloat64Array = session.state_snapshot()
	check(initial.size() == 31 and activity.checkpoint_path.contains(ID), "dedicated electric checkpoint")
	var articulated := initial.duplicate()
	articulated[13] = 0.020
	articulated[14] = -0.004
	articulated[25] = 0.72
	check(Model.draw(visual, articulated, 0.025), "articulation pose")
	var left: Vector3 = n.FL_WheelMesh.position
	var right: Vector3 = n.FR_WheelMesh.position
	check(absf(left.y - right.y - 0.024) < 0.001 and absf(left.distance_to(right) - Model.TRACK) < 0.0001,
		"front axle rolls while holding its track")
	articulated[29] = 0.31
	check(Model.draw(visual, articulated, 0.025), "steering pose")
	check(n.FL_Spring.basis.determinant() < n.FR_Spring.basis.determinant()
		and not n.Spur.basis.is_equal_approx(Basis.IDENTITY)
		and not n.Horn.basis.is_equal_approx(Basis.IDENTITY)
		and not n.FL_Knuckle.basis.is_equal_approx(n.FL_WheelMesh.basis), "spring, servo, steering and wheel spin")
	check(session.state_snapshot() == initial, "drawing does not advance the solver")
	session.tick_once(NEUTRAL)
	activity.handle_action("resume")
	check(not session.paused, "neutral resume")
	_drive(session, NEUTRAL, 120)
	var settled: PackedFloat64Array = session.state_snapshot()
	check(absf(initial[2] - settled[2]) < 0.003, "airfield starts supported")
	var input := NEUTRAL.duplicate()
	input.throttle = 1.0
	input.steering = 0.25
	_drive(session, input, 360)
	var moving: PackedFloat64Array = session.state_snapshot()
	check(moving[3] > 1.0 and moving[3] < 2.7 and moving[29] > 0.05, "low gearing and steering")
	input.throttle = 0.0
	input.steering = 0.0
	input.brake = 1.0
	_drive(session, input, 240)
	check(absf(session.state_snapshot()[3]) < 0.1, "brake")
	input.brake = 0.0
	input.throttle = 0.7
	input.reverse = true
	_drive(session, input, 240)
	var finish: PackedFloat64Array = session.state_snapshot()
	check(finish[3] < -0.5, "reverse")
	var save: Dictionary = session.checkpoint()
	var tape: PackedFloat64Array = session.control_tape_snapshot()
	check(save.vehicle_id == ID and session.can_restore_checkpoint(save), "crawler checkpoint round trip")
	check(session.replay(tape) and session.state_snapshot().to_byte_array() == finish.to_byte_array(),
		"complete exact airfield replay")
	print("Sendero ", Dynamics.backend_identity().backend, " ticks ", session.tick, " forward ", moving[3],
		" reverse ", finish[3], " settle delta ", initial[2] - settled[2])


func _drive(session: Node, input: Dictionary, count: int) -> void:
	var start: int = session.tick
	for i in count:
		if not session.tick_once(input): break
	check(session.tick == start + count, "all requested ticks accepted")


func _check_practice() -> void:
	var session := preload("res://sim/ground_vehicle/session.gd").new()
	var ok := session.prepare_default({}, ID)
	check(ok, "practice setup")
	if ok:
		var start := session.state_snapshot()
		check(absf(start[2] + 0.092) < 0.001 and session.reset() and session.state_snapshot() == start,
			"practice resets at crawler ride height")
		var settings := {"gravity_scale": 1.0, "grip_scale": 1.0, "spring_scale": 0.8,
			"damper_scale": 1.0, "ballast_kg": 0.0, "ballast_height_m": 0.1}
		check(session.set_experiment(settings) and session.reset()
			and absf(session.state_snapshot()[2] + 0.0895) < 0.001, "practice accounts for spring changes")
	var data := preload("res://physics/ground_vehicle/vehicle_data.gd").load_vehicle(ID)
	var practice := preload("res://physics/ground_vehicle/course.gd").load_default()
	practice.course.spawns[0].heading_rad = PI * 0.5
	check(session.prepare(data, practice, {}, 0.003) and session.reset()
		and absf(session.state_snapshot()[2] + 0.095) < 0.001
		and absf(session.state_snapshot()[9] - sqrt(0.5)) < 0.00001,
		"direct preparation preserves heading and height offset")
	check(session.manual_recovery() and absf(session.state_snapshot()[2] + 0.095) < 0.001,
		"recovery retains the adjusted height")
	session.free()
