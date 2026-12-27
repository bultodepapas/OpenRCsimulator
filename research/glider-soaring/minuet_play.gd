## Airborne motor-glider study. Pass --model=/absolute/path/to/Minuet-42.glb.
extends "play.gd"


func _create_scene() -> Scene:
	return Minuet.new()


func _run(args: PackedStringArray) -> void:
	if "--smoke" in args:
		scene._smoke_test()


class Minuet extends "scene_checks.gd":
	const Setup := preload("minuet_setup.gd")
	const LE_AFT_M := 0.529
	var hinges := {}
	var rods := []
	var phase := 0.0
	var last_time := 0.0


	func _install(next: Lesson) -> bool:
		# Choose the air mass at launch. Never enter the trainer's hand release.
		if next == Lesson.THROW:
			notice = "Minuet supports airborne starts only."
			return false
		vehicle_id = "minuet_e"
		var candidate := Flight.new()
		candidate.crash_auto_restart = false
		candidate.read_raw = Keyboard.read_airplane
		candidate.external_controller_selection = true
		if prefer_native:
			candidate.setup_stage_backend("native")
		notice = Setup.prepare(candidate, Thermal.weather() if next == Lesson.LIFT else {})
		if not notice.is_empty():
			candidate.free()
			return false
		candidate.sim.set_paused(true)
		flight = candidate
		recorder = Log.new(flight)
		world.add_child(flight)
		_begin_observation()
		flight.statistics_lifecycle.connect(_begin_observation)
		adapter.attach()
		print("Minuet ", flight.stage_backend_status())
		return true


	func _load_plane() -> bool:
		var path := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--model="): path = arg.trim_prefix("--model=")
		notice = "Expected --model=/absolute/path/to/Minuet-42.glb"
		if not path.is_absolute_path() or not FileAccess.file_exists(path): return false
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		if document.append_from_file(path, state) != OK: return false
		plane = document.generate_scene(state) as Node3D
		if plane == null: return false
		world.add_child(plane)
		cg = Frames.cg_in_model_frame(flight.aircraft.model.cg_le, LE_AFT_M, 0.0)
		span = flight.aircraft.model.reference.b
		# Both elevators share one accepted command. All control pivots rotate
		# around local X, including the vertical axis of the rudder.
		for role: String in ["aileron_left", "aileron_right", "elevator_left", "elevator_right",
				"rudder", "elevator_servo", "rudder_servo", "blade_left", "blade_right", "propeller"]:
			var key := role if role == "propeller" else role + "_hinge"
			var pivot := plane.find_child(key, true, false) as Node3D
			if pivot == null:
				notice = "Missing Minuet pivot " + key
				return false
			hinges[role] = pivot
			if role in ["aileron_left", "aileron_right", "elevator_left", "rudder"]:
				var command := "elevator" if role == "elevator_left" else role
				bindings[command] = {pivot = pivot, rest = pivot.basis, sign = 1 if role == "rudder" else -1}
		for key: String in ["left", "right", "elevator", "rudder", "servo_rudder", "servo_elevator"]:
			var socket := plane.find_child("pushrod_socket_" + key, true, false) as Node3D
			var ball := plane.find_child("ball_" + key, true, false) as Node3D
			if socket == null or ball == null:
				notice = "Missing Minuet pushrod " + key
				return false
			rods.append({socket = socket, ball = ball, length = socket.global_position.distance_to(ball.global_position)})
		notice = ""
		return true


	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventKey and event.physical_keycode in [KEY_1, KEY_2, KEY_3]: return
		super._unhandled_input(event)


	func _draw_flight() -> void:
		super._draw_flight()
		hinges.elevator_right.basis = hinges.elevator_left.basis
		var angles := flight.surface_angles_deg() if tow == null else tow.surfaces()
		hinges.elevator_servo.rotation.y = -1.52 * deg_to_rad(angles.elevator)
		hinges.rudder_servo.rotation.y = -1.52 * deg_to_rad(angles.rudder)
		for rod: Dictionary in rods:
			var socket: Node3D = rod.socket
			var direction: Vector3 = socket.get_parent().to_local(rod.ball.global_position) - socket.position
			socket.basis = Basis(Quaternion(Vector3.BACK, direction.normalized()))
			socket.scale.z = direction.length() / rod.length
		heading.text = heading.text.replace("GLIDER", "MINUET 42").replace(tr("Calm glide"), "Still air")
		if tow != null:
			hinges.propeller.rotation.z = 0.0
			hinges.blade_left.rotation.y = deg_to_rad(79)
			hinges.blade_right.rotation.y = -deg_to_rad(79)
			hud.text += "\n" + tr("Motor off    ·    Propeller folded")
			return
		controls.text = "Space   Play / pause       R   Reset       C   View       L   Log       Esc   Leave"
		if flight.sim.paused:
			controls.text += "\nArrows   Roll / pitch       A / D   Rudder       4   AI tow       5   Tow in wind"
			controls.text += "       W / S   Throttle" if flight.engine_running else "       Motor off for soaring"
		var pack := flight.electrical_state()
		if not pack.ok: return
		# Visual indexing and fold only. Advance the shaft on simulation time.
		var now: float = flight.sim.time()
		if now <= 0.0 or pack.rpm == 0.0: phase = 0.0
		else: phase = fposmod(phase + TAU * pack.rpm / 60.0 * maxf(0.0, now - last_time), TAU)
		last_time = now
		hinges.propeller.rotation.z = -phase
		var fold := deg_to_rad(79.0) if pack.rpm == 0.0 else 0.0
		hinges.blade_left.rotation.y = fold
		hinges.blade_right.rotation.y = -fold
		hud.text += "\nMotor %.0f%%    %.0f rpm    %.2f V    %.1f A    %.0f W    Battery %.1f%%" % [
			100.0 * pack.duty, pack.rpm, pack.bus_voltage_v, pack.pack_current_a,
			pack.pack_terminal_power_w, 100.0 * pack.soc]


	func _smoke_test() -> void:
		var initial := plane.position
		var charge: float = flight.electrical_state().remaining_charge_c
		var throttle: float = flight.sim.inputs[3]
		flight.read_raw = func() -> Dictionary:
			return {roll = 0.25, pitch = 0.0, yaw = 0.0, throttle = -1.0, airplane_keys = true}
		flight.resume()
		for tick in 24:
			flight._physics_process(flight.sim.dt())
			flight.sim.step()
		_draw_flight()
		var pack := flight.electrical_state()
		var ok: bool = flight.sim.tick == 24 and flight.sim.fault_reason.is_empty() and plane.position != initial \
			and pack.ok and pack.remaining_charge_c < charge \
			and not hinges.aileron_right.basis.is_equal_approx(bindings.aileron_right.rest)
		if lesson == Lesson.LIFT:
			ok = ok and not flight.engine_running and pack.rpm == 0.0 and flight.sim.inputs[3] == 0.0 \
				and absf(hinges.blade_left.rotation.y) > 1.3 and flight.start.V == Setup.ENTRY_MPS
		else:
			ok = ok and pack.rpm > 0.0 and flight.sim.inputs[3] < throttle and hinges.blade_left.rotation.y == 0.0
		if prefer_native: ok = ok and flight.stage_backend_identity().backend == "native"
		flight.reset()
		_draw_flight()
		ok = ok and flight.sim.tick == 0 and plane.position.is_equal_approx(initial)
		print("Minuet scene smoke ", "passed" if ok else "failed")
		quit(0 if ok else 1)
