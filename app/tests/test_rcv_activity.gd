extends SceneTree
const Activity = preload("res://vehicles/ground/ground_scene.gd")
const M = preload("res://physics/math3d.gd")
const VehicleDynamics = preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const TICK_DT := 1.0 / 240.0
const JUMP_APPROACH_SPEED_MPS := 4.55
# On the figure-eight, takeoff already precedes the old circuit's tick 280.
# Sample the approach at one second and the flight near its midpoint.
const APPROACH_CHECKPOINT := 240
const AIRBORNE_CHECKPOINT := 330
const SETTLING_CHECKPOINT := 486
var failures := 0
var checks := 0
const NEUTRAL := {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}
var activity: Node3D

const ContactDebug := preload("res://vehicles/ground/contact_debug.gd")
const Session := preload("res://sim/ground_vehicle/session.gd")

# Keep the original segment arithmetic as a byte-level mesh oracle.
class DirectContacts extends ContactDebug:
	func _circle(center: Vector3, radius: float, color: Color) -> void:
		for axis in 3:
			for i in 16:
				var a := float(i) * TAU / 16.0
				var b := float(i + 1) * TAU / 16.0
				var p := Vector3(cos(a) * radius, sin(a) * radius, 0)
				var q := Vector3(cos(b) * radius, sin(b) * radius, 0)
				if axis == 1:
					p = Vector3(p.x, 0, p.y)
					q = Vector3(q.x, 0, q.y)
				elif axis == 2:
					p = Vector3(0, p.x, p.y)
					q = Vector3(0, q.x, q.y)
				_line(center + p, center + q, color)

func _test_contacts() -> void:
	var display := ContactDebug.new()
	var direct := DirectContacts.new()
	root.add_child(display)
	root.add_child(direct)
	for id in ["mt8-bisonte", "monster-car-2"]:
		var session := Session.new()
		var prepared := session.prepare_default({}, id)
		check(prepared, id + " contacts fixture")
		if prepared:
			var model := session.model_snapshot()
			var state := session.state_snapshot()
			var telemetry := session.telemetry_snapshot()
			for stage in 4:
				if stage == 1:
					display.visible = false
					display.update_snapshot(state, model, telemetry)
					check(display.lines.get_surface_count() == 0, id + " hidden display clears")
					display.visible = true
					telemetry.wheel_wall_in_contact = PackedByteArray([0, 1, 0, 1])
					telemetry.hull_in_contact = [true]
					telemetry.wheel_load_n = [0.0, 55.0, 8.0, 120.0]
					state[13] += 0.002
					state[0] += 1.2
				if stage == 2:
					model.hull_probe_radii_m[0] += 0.001
					model.tire_radius_m += 0.003
				var road := session._road if stage != 3 else Callable()
				direct.update_snapshot(state, model, telemetry, road)
				display.update_snapshot(state, model, telemetry, road)
				var actual := display.lines.surface_get_arrays(0)
				var expected := direct.lines.surface_get_arrays(0)
				check(display.global_transform == direct.global_transform and var_to_bytes(actual) == var_to_bytes(expected)
					and (DisplayServer.get_name() == "headless" or actual[Mesh.ARRAY_VERTEX].size() > 900),
					"%s contact positions and colors match at stage %d" % [id, stage])
		session.free()
	display.free()
	direct.free()

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + description)

func _run() -> void:
	TranslationServer.set_locale("en")
	_test_contacts()
	activity = Activity.new()
	activity.use_practice_fixture = true # Historical jump regression; production opens the shared airfield.
	activity.enable_audio = false
	activity.enable_course_visual = false
	root.add_child(activity)
	activity.set_physics_process(false)
	activity.set_process(false)
	check(activity.startup_error.is_empty(), "activity prepares: " + activity.startup_error)
	if not activity.startup_error.is_empty():
		activity.free()
		quit(1)
		return
	check(activity.session.paused and activity.dashboard.menu_visible, "starts paused in garage")
	activity.session.tick_once({"throttle": 1.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true})
	# The activity rechecks current input at the click boundary, not a cached tick.
	var held_key := InputEventKey.new()
	held_key.physical_keycode = KEY_W
	held_key.keycode = KEY_W
	held_key.pressed = true
	Input.parse_input_event(held_key)
	await process_frame
	await process_frame
	activity.handle_action("resume")
	check(activity.session.paused, "held throttle cannot resume")
	held_key = held_key.duplicate()
	held_key.pressed = false
	Input.parse_input_event(held_key)
	await process_frame
	await process_frame
	activity.session.tick_once(NEUTRAL)
	activity.handle_action("resume")
	check(not activity.session.paused and not activity.dashboard.menu_visible, "explicit neutral resume starts driving")
	for i in 24:
		activity.session.tick_once(NEUTRAL)
	check(activity.session.tick == 24, "fixed-tick session advances")
	var state_before: PackedFloat64Array = activity.session.state_snapshot()
	for i in 4:
		activity._process(1.0 / 30.0)
		activity.handle_action("camera")
		activity.handle_action("body")
		activity.handle_action("contacts")
	check(activity.session.state_snapshot() == state_before and activity.session.tick == 24, "camera and HUD are read-only observers")
	activity.open_garage()
	activity.session.tick_once(NEUTRAL)
	check(activity.session.tick == 24, "garage freezes simulation time")
	activity._select_mode(2)
	check(activity.dashboard.lab.visible, "physics lab exposes parameters")
	activity._experiment({"gravity_scale": 1.0, "grip_scale": 0.8, "spring_scale": 1.2, "damper_scale": 1.1, "ballast_kg": 0.2, "ballast_height_m": 0.2})
	check(activity.session.tick == 0 and activity.session.paused, "experiment resets transactionally and remains paused")
	check(activity.session.model_snapshot().sprung_mass_kg > 3.0, "ballast reaches physical model")
	activity.handle_action("recover")
	check(not activity.session.run_valid and activity.session.paused, "manual recovery is assisted and paused")
	activity.handle_action("reset")
	check(activity.session.run_valid and activity.session.paused, "reset starts a new valid run")
	activity._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(activity.session.paused and activity.dashboard.menu_visible, "focus loss opens garage")
	activity._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(activity.session.paused, "focus return never auto-resumes")
	check(activity.session.reset("jump_start"), "jump scenario selects the supported jump_start spawn")
	activity._after_reset()
	activity.scripted_controls = Callable(self, "_jump_controls")
	activity.session.tick_once(NEUTRAL)
	activity.handle_action("resume")
	check(not activity.session.paused, "jump scenario resumes after neutral input")
	var jump_event: Dictionary = {}
	var landing_event: Dictionary = {}
	var airborne_feedback := false
	var landed_feedback := false
	var landing_contact_count := 0
	var landing_upright_dot := -1.0
	var peak_jump_speed_mps := 0.0
	for _tick in 1200:
		activity._physics_process(TICK_DT)
		var current_telemetry: Dictionary = activity.session.telemetry_snapshot()
		peak_jump_speed_mps = maxf(peak_jump_speed_mps,
			float(current_telemetry.get("speed_m_per_s", 0.0)))
		var events: Array[Dictionary] = activity.session.event_tape_snapshot()
		for event in events:
			if str(event.get("type", "")) == "jump" and jump_event.is_empty():
				jump_event = event.duplicate(true)
				activity._process(0.0)
				airborne_feedback = activity.dashboard.telemetry.text.contains("AIR")
			if str(event.get("type", "")) == "landing" and not jump_event.is_empty() \
					and int(event.get("tick", -1)) > int(jump_event.get("tick", -1)) and landing_event.is_empty():
				landing_event = event.duplicate(true)
				activity._process(0.0)
				landed_feedback = not activity.dashboard.telemetry.text.contains("AIR")
				var landing_telemetry: Dictionary = activity.session.telemetry_snapshot()
				var landing_contacts: PackedByteArray = landing_telemetry.wheel_in_contact
				for contact in landing_contacts:
					landing_contact_count += int(contact != 0)
				landing_upright_dot = _upright_dot(activity.session.state_snapshot())
		if not jump_event.is_empty() and not landing_event.is_empty():
			break
	var airtime := float(landing_event.get("time_s", -1.0)) - float(jump_event.get("time_s", 0.0))
	var accepted_control_tape: PackedFloat64Array = activity.session.control_tape_snapshot()
	var ordinary_controls_accepted: bool = accepted_control_tape.size() == activity.session.tick * 4
	var takeoff_tick := int(jump_event.get("tick", -1))
	for accepted_tick in range(1, int(accepted_control_tape.size() / 4) + 1):
		var offset := (accepted_tick - 1) * 4
		var throttle := accepted_control_tape[offset]
		ordinary_controls_accepted = ordinary_controls_accepted \
			and throttle >= 0.0 and throttle <= 1.0 \
			and accepted_control_tape[offset + 1] == 0.0 \
			and accepted_control_tape[offset + 2] == 0.0 \
			and accepted_control_tape[offset + 3] == 0.0
		if takeoff_tick >= 0 and accepted_tick > takeoff_tick and throttle != 0.0:
			ordinary_controls_accepted = false
	print("RCV activity jump: takeoff=", jump_event, " landing=", landing_event,
		" peak_speed=", peak_jump_speed_mps, " airtime=", airtime,
		" contact_count=", landing_contact_count, " upright=", landing_upright_dot,
		" air_feedback=", airborne_feedback, " landed_feedback=", landed_feedback,
		" hud=", activity.dashboard.telemetry.text)
	check(ordinary_controls_accepted,
		"Session tape records bounded throttle only, released from the first airborne tick")
	check(not jump_event.is_empty() and not landing_event.is_empty(), "real course drive records jump and landing events")
	check(peak_jump_speed_mps >= 4.4 and peak_jump_speed_mps < 6.0,
		"speed-limited jump reaches the controlled 4.55 m/s approach band (peak %.2f m/s)" % peak_jump_speed_mps)
	check(airborne_feedback and landed_feedback,
		"HUD reports AIR during flight and leaves AIR at wheel contact (air=%s landed=%s)" % [airborne_feedback, landed_feedback])
	check(airtime > 0.08 and float(activity._airtime) > 0.08,
		"activity derives airtime from observed physics events (event %.3f s, scene %.3f s)" % [airtime, activity._airtime])
	check(landing_contact_count > 0 and landing_upright_dot > 0.65,
		"landing has wheel support and upright attitude (contacts %d, upright %.4f)" % [landing_contact_count, landing_upright_dot])
	for _tick in 24:
		activity._physics_process(TICK_DT)
	check(activity.session.run_valid and not activity.session.paused, "unassisted jump landing preserves a valid driving run")
	check(activity.session.event_tape_snapshot().all(func(event: Dictionary) -> bool: return str(event.get("type", "")) != "manual_recovery"), "jump test does not use manual recovery")
	activity.free()
	await process_frame
	_test_jump_restore()
	activity.free()
	await process_frame
	print("RCV activity: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _test_jump_restore() -> void:
	activity = Activity.new()
	activity.enable_audio = false
	activity.enable_course_visual = false
	root.add_child(activity)
	activity.set_physics_process(false)
	activity.set_process(false)
	if not activity.startup_error.is_empty() or not activity.session.reset("track_start"):
		check(false, "production circuit ramp fixture prepares")
		return
	activity._after_reset()
	activity.scripted_controls = Callable(self, "_jump_controls")
	activity.handle_action("resume")
	var checkpoints := []
	var takeoff_tick := -1
	var landing_tick := -1
	for i in 900:
		activity._physics_process(TICK_DT)
		if activity.session.tick in [APPROACH_CHECKPOINT, AIRBORNE_CHECKPOINT]:
			checkpoints.append(activity.session.checkpoint())
		if activity._jump_time >= 0.0 and takeoff_tick < 0:
			takeoff_tick = activity.session.tick
		if activity._landing_pending:
			landing_tick = activity.session.tick
			break
	print("Circuit jump takeoff ", takeoff_tick, " landing ", landing_tick)
	check(landing_tick > 0, "circuit jump reaches touchdown")
	if landing_tick > 0:
		var award_tick := landing_tick + 120
		var airtime := float(landing_tick) * TICK_DT - float(takeoff_tick) * TICK_DT
		for i in range(landing_tick + 1, award_tick + 1):
			activity._physics_process(TICK_DT)
			if activity.session.tick == SETTLING_CHECKPOINT:
				checkpoints.append(activity.session.checkpoint())
		var reference: PackedByteArray = activity.session.state_snapshot().to_byte_array()
		check(activity._best_jump == airtime and activity.dashboard.toast.text.contains("Landed!"),
			"uninterrupted run scores the exact flight interval")
		checkpoints.append(activity.session.checkpoint())
		check(checkpoints.size() == 4 and APPROACH_CHECKPOINT < takeoff_tick and takeoff_tick < AIRBORNE_CHECKPOINT
			and AIRBORNE_CHECKPOINT < landing_tick and landing_tick < SETTLING_CHECKPOINT and SETTLING_CHECKPOINT < award_tick,
			"checkpoints bracket takeoff, flight, settling and completed award")
		for saved: Dictionary in checkpoints:
			activity._best_jump = 0.0
			activity.open_garage()
			activity._checkpoint = saved
			activity.handle_action("restore")
			check(activity.session.tick == saved.tick, "restore jump checkpoint at %d" % saved.tick)
			if saved.tick == SETTLING_CHECKPOINT:
				check(activity._landing_pending, "the restored landing is settling")
				activity._event({type = "jump", tick = saved.tick, time_s = saved.tick * TICK_DT})
				check(not activity._landing_pending and activity._jump_time == saved.tick * TICK_DT,
					"a bounce replaces the pending landing after restore")
				activity.handle_action("restore")
				check(activity._landing_pending and activity._jump_time < 0.0, "another restore discards the bounce")
			activity.handle_action("resume")
			for i in range(saved.tick, award_tick):
				activity._physics_process(TICK_DT)
				if activity.session.tick < award_tick and activity._best_jump != 0.0:
					check(false, "no early award")
					break
			check(activity.session.run_valid and activity.session.state_snapshot().to_byte_array() == reference,
				"restoring at %d reproduces the same truck state" % saved.tick)
			if saved.tick == award_tick:
				activity._update_landing_award()
				check(not activity._landing_pending and activity._best_jump == 0.0, "a completed landing never scores twice")
			else:
				check(activity._best_jump == airtime and not activity._landing_pending,
					"restoring at %d scores once at %d" % [saved.tick, award_tick])


func _jump_controls(_tick: int) -> Dictionary:
	var controls: Dictionary = NEUTRAL.duplicate(true)
	# The practice spawn can emit a startup landing before a real jump. Keep the
	# ordinary speed-limited throttle until the jump event, then coast through flight.
	var takeoff_recorded := false
	for event in activity.session.event_tape_snapshot():
		if str(event.get("type", "")) == "jump":
			takeoff_recorded = true
			break
	if not takeoff_recorded:
		var state: PackedFloat64Array = activity.session.state_snapshot()
		# Keep full throttle until within 0.5 m/s of the target on the ramp.
		controls.throttle = clampf((JUMP_APPROACH_SPEED_MPS - absf(state[VehicleDynamics.VEL])) / 0.5, 0.0, 1.0)
	return controls


func _upright_dot(state: PackedFloat64Array) -> float:
	var x := state[VehicleDynamics.ATT + 1]
	var y := state[VehicleDynamics.ATT + 2]
	return 1.0 - 2.0 * (x * x + y * y)
