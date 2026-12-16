## BG-02 to BG-09. Installed behavior and deterministic commands, not a physical identification.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Flight := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Log := preload("res://sim/flight_log.gd")
const Native := preload("res://sim/native_stage.gd")
const Prop := preload("res://physics/propulsion.gd")
const Dynamics := preload("res://physics/dynamics.gd")
const Air := preload("res://physics/air_data.gd")
const Aero := preload("res://physics/aero.gd")
const Controller := preload("res://input/controller_profile.gd")
const Commands := preload("res://input/commands.gd")
const RB := preload("res://physics/rigid_body.gd")
const M := preload("res://physics/math3d.gd")
const Builder := preload("res://render/airplane.gd")
const Scuffs := preload("res://render/crash/airframe_scuffs.gd")
const Custom := preload("res://render/aircraft_customization.gd")
const Smoke := preload("res://render/smoke/smoke_system.gd")
const ID := "big-gasser-123"
var failures := 0
var checks := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	var native := "--require-native" in OS.get_cmdline_user_args()
	var path := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--record="):
			path = arg.trim_prefix("--record=")
	var session := Flight.new()
	var backend := Native.BACKEND_NATIVE if native else Native.BACKEND_REFERENCE
	session.input_enabled = false
	session.crash_auto_restart = false
	check("request backend", session.setup_stage_backend(backend))
	session.setup(Catalog.data_for(ID), ID)
	var field := Field.load_from()
	check("field and aircraft load", field.ok and session.is_flyable() and session.set_field(field.field))
	if failures == 0:
		_installation(session)
		_presentations()
		for choice: String in [Flight.START_RUNWAY, Flight.START_AIRBORNE]:
			session.start_choice = choice
			session.reset()
			check(choice + " ready", session.is_flyable() and session.start_error.is_empty() and session.sim.tick == 0)
			check(choice + " actual backend", session.stage_backend_identity().get("backend") == backend)
			if failures > 0:
				printerr(session.start_error, " ", session.stage_backend_status())
				break
			var kernel: Object = session._native_stage._native if native else null
			var before := int(kernel.tick_stats().answers) if native else 0
			_controls(session, choice, path if choice == Flight.START_AIRBORNE else "")
			if native:
				check(choice + " native integration on every tick", session._native_stage.owns_stage(session)
					and int(kernel.tick_stats().answers) - before == session.sim.tick)
		if native and failures == 0:
			_native_wing_parity(session, field.field)
		if failures == 0:
			check("half fill accepted", session.set_fuel_start_fill(.5))
			session.reset()
			check("half fuel moves mass", absf(session.mass_properties().mass_kg - 12.636534) < .00001)
			_device_tape(session)
	session.free()
	print("Big Gasser ", backend, " ", checks, " checks, ", failures, " failed")
	quit(1 if failures else 0)


func _installation(session: Node) -> void:
	var model: Dictionary = session.aircraft.model
	check("wet mass and LE balance", absf(model.mass_kg - 12.9730683) < .00001 and absf(model.cg_le[0] - .160517) < .00001)
	check("reference geometry", absf(model.reference.b - 2.6416) < 1e-6 and absf(model.reference.S - 1.25563) < .00002)
	check("four gear substeps and liquid store", model.landing_gear.substeps == 4 and session.liquid_fuel_is_active())
	var prop: Dictionary = model.propulsion
	check("gasoline smoke family", Smoke.emissions_family(prop) == "gasoline_light")
	check("cut engine cannot pump", not Smoke.source_observation(prop, 4000., .7, false).pump_ready)
	check("running engine can pump", Smoke.source_observation(prop, 4000., .7, true).pump_ready)
	var previous := 0.0
	var still := PackedFloat64Array([0., 0., 0.])
	var points := []
	for i in 11:
		var rpm := Prop.steady_rpm(i/10., 0., prop, 1.225)
		var tq := Prop.thrust_torque(still, rpm, prop, 1.225)
		points.append([snappedf(rpm, .1), snappedf(tq[0], .01)])
		check("stable torque equilibrium %d" % i, absf(Prop.engine_torque(rpm, i/10., prop) - tq[1]) < .001)
		check("increasing static thrust %d" % i, tq[0] > previous)
		previous = tq[0]
		if i == 0:
			check("static idle", absf(rpm - 1500.) < .1)
		if i == 10:
			check("loaded shaft speed and thrust", rpm > 6400. and rpm < 7300. and absf(rpm - prop.max_rpm) < .1
				and tq[0] > 1.7 * model.mass_kg * 9.80665 and tq[0] < 2.4 * model.mass_kg * 9.80665)
	print("BG_STATIC_RPM_N ", JSON.stringify(points))
	_static_control_authority(model)
	_wing_loads(model)


## BG-05c. Freeze nose up in still air. Separate neutral torque from the
## odd control moment. A thrust surplus alone cannot establish a held hover.
func _static_control_authority(model: Dictionary) -> void:
	var zero := M.v3(0., 0., 0.)
	var state := RB.make_state(M.v3(0., 0., -100.), zero, M.q_from_euler(0., PI/2., 0.), zero)
	var low := 0.
	var high := 1.
	for i in 30:
		var mid := (low + high)/2.
		var rpm := Prop.steady_rpm(mid, 0., model.propulsion, 1.225)
		if Prop.thrust_torque(zero, rpm, model.propulsion, 1.225)[0] < model.mass_kg * 9.80665:
			low = mid
		else:
			high = mid
	var idle_projection := PackedFloat64Array()
	for throttle: float in [0., high, 1.]:
		var rpm := Prop.steady_rpm(throttle, 0., model.propulsion, 1.225)
		var neutral := _control_loads(state, model, rpm, "roll", 0.)
		var moments := PackedFloat64Array()
		for axis in 3:
			var name: String = ["roll", "pitch", "yaw"][axis]
			for travel: float in [5., 15., 30.]:
				var u: float = travel / (30. if axis == 0 else 35.)
				var plus := _control_loads(state, model, rpm, name, u)
				var minus := _control_loads(state, model, rpm, name, -u)
				var moment := (plus[3 + axis] - minus[3 + axis]) * .5
				check("finite static " + name, is_finite(moment))
				moments.append(moment)
		if throttle == 0.:
			idle_projection = moments
		else:
			check("propwash increases pitch and yaw authority", absf(moments[5]) > absf(idle_projection[5])
				and absf(moments[8]) > absf(idle_projection[8]))
		print("BG_STATIC_CONTROLS ", JSON.stringify({throttle = throttle, rpm = rpm,
			neutral_loads = Array(neutral), roll_pitch_yaw_Nm_5_15_30_deg = Array(moments)}))

		if throttle > 0.:
			_roll_margin(model, throttle)


## Freeze the vertical climb at each axial speed. Keep throttle fixed,
## re-solve shaft speed and include the reaction in both endpoint loads.
func _roll_margin(model: Dictionary, throttle: float) -> void:
	var zero := M.v3(0., 0., 0.)
	var previous := -1.
	for speed: float in [0., 3., 6., 9.]:
		var state := RB.make_state(M.v3(0., 0., -100.), M.v3(speed, 0., 0.), M.q_from_euler(0., PI/2., 0.), zero)
		var rpm := Prop.steady_rpm(throttle, speed, model.propulsion, 1.225)
		var left := _control_loads(state, model, rpm, "roll", -1.)[3]
		var neutral := _control_loads(state, model, rpm, "roll", 0.)[3]
		var right := _control_loads(state, model, rpm, "roll", 1.)[3]
		var authority := (right - left) * .5
		check("increasing roll authority at %.1f m/s" % speed, authority > previous)
		check("balanced aileron increments", absf((right + left) * .5 - neutral) < 1e-8)
		if speed == 0.:
			check("tail-only wake leaves a static torque deficit", neutral < 0. and is_zero_approx(authority))
		if speed == 3.:
			check("full right still short of neutral torque", right < 0.)
		if speed >= 6.:
			check("both roll directions available in axial climb", left < 0. and right > 0.)
		previous = authority
		print("BG_ROLL_MARGIN ", JSON.stringify({throttle = throttle, speed_mps = speed, rpm = rpm,
			left_neutral_right_nm = [left, neutral, right]}))


## Isolate separated pressure and ground proximity at the same body state.
func _wing_loads(model: Dictionary) -> void:
	var fixed := model.duplicate(true)
	fixed.surfaces.erase("wing_separated_force_offset")
	var zero := M.v3(0., 0., 0.)
	var d := Aero.deflections_from_surfaces(Commands.surface_deflections_deg(
		{roll = 0., pitch = 0., yaw = 0.}, model.controls.throw_deg))
	for degrees: float in [-45., -4., 4., 45.]:
		var angle := deg_to_rad(degrees)
		var velocity := M.v3(15. * cos(angle), 0., 15. * sin(angle))
		var state := RB.make_state(M.v3(0., 0., -.45), velocity, M.q_identity(), zero)
		var air := Air.compute(state, zero)
		var old := Aero.loads(state, air, d, fixed, 1.225)
		var free := Aero.loads(state, air, d, model, 1.225)
		var near := Aero.loads(state, air, d, model, 1.225, NAN, 0.)
		var far := Aero.loads(state, air, d, model, 1.225, NAN, -10.)
		check("out of ground effect exact", free.to_byte_array() == far.to_byte_array())
		if absf(degrees) == 4.:
			check("attached flight exact", old.to_byte_array() == free.to_byte_array())
			check("ground increases normal force and opposes pitch", (near[2] - free[2]) * angle < 0.
				and (near[4] - free[4]) * angle < 0.)
		else:
			check("restoring separated moment", (free[4] - old[4]) * angle < 0.)
			for i in [0, 1, 2, 3, 5]:
				check("separated shift changes pitch alone", old[i] == free[i])
		print("BG_WING ", JSON.stringify({alpha_deg = degrees, delta_pitch_nm = free[4] - old[4],
			free_fz_n = free[2], near_fz_n = near[2], ground_delta_pitch_nm = near[4] - free[4]}))


## Exercise both optional wing laws in installed liquid stages, outside the
## nominal flight tape. Compare accepted state including actuators and fuel.
func _native_wing_parity(native: Node, field: Dictionary) -> void:
	var reference := Flight.new()
	reference.input_enabled = false
	reference.crash_auto_restart = false
	check("request reference", reference.setup_stage_backend(Native.BACKEND_REFERENCE))
	reference.setup(Catalog.data_for(ID), ID)
	check("reference field", reference.set_field(field))
	for degrees: float in [-45., 4., 45.]:
		var angle := deg_to_rad(degrees)
		for flight: Node in [reference, native]:
			flight.start_choice = Flight.START_AIRBORNE
			flight.reset()
			flight.sim.state = RB.make_state(M.v3(0., 0., -.75 if degrees == 4. else -100.),
				M.v3(15. * cos(angle), 0., 15. * sin(angle)), M.q_identity(), M.v3(0., 0., 0.))
			flight.sim.inputs[3] = 1. if degrees > 4. else 0.
		var kernel: Object = native._native_stage._native
		var before := int(kernel.tick_stats().answers)
		for tick in 12:
			reference.sim.step()
			native.sim.step()
			check("wing parity %.0f deg tick %d" % [degrees, tick + 1],
				native.sim.tick == tick + 1 and reference.sim.tick == native.sim.tick
				and native.sim.state.to_byte_array() == reference.sim.state.to_byte_array()
				and native.sim.aux.to_byte_array() == reference.sim.aux.to_byte_array()
				and native.sim.continuous.to_byte_array() == reference.sim.continuous.to_byte_array())
		check("both wing backends active", reference.stage_backend_identity().backend == Native.BACKEND_REFERENCE
			and native._native_stage.owns_stage(native) and int(kernel.tick_stats().answers) - before == 12)
	reference.free()


func _control_loads(state: PackedFloat64Array, model: Dictionary, rpm: float, axis: String,
		u: float) -> PackedFloat64Array:
	var controls := {roll = 0., pitch = 0., yaw = 0.}
	controls[axis] = u
	var angles := Commands.surface_deflections_deg(controls, model.controls.throw_deg)
	return Dynamics.loads(state, model, Aero.deflections_from_surfaces(angles), rpm, 1.225, M.v3(0., 0., 0.))


func _presentations() -> void:
	var paints := Builder.stock_livery_choices(ID)
	# The four delivered GLBs come first. Additional paint kits reuse the base rig.
	check("delivered finishes", paints.slice(0, 4).map(func(paint: Dictionary): return paint.id)
		== ["base", "hot_rod", "delirio", "transparent"])
	for paint: Dictionary in paints:
		var airplane := Builder.build(ID, NAN, {}, paint.id)
		check("build " + paint.id, not airplane.is_empty())
		if airplane.is_empty():
			continue
		var mounts := Custom.resolve_smoke_bindings(airplane)
		var caps := Smoke.capabilities(airplane.customization_bindings)
		check("source and show smoke " + paint.id, mounts.ok and mounts.handles.endpoints.size() == 2
			and caps.source_available and caps.show_available and airplane.exhausts[0].pump)
		check("rig " + paint.id, airplane.hinges.size() == 4 and airplane.propeller is Node3D)
		_scuff_coverage(airplane.root, paint.id)
		airplane.root.free()


func _scuff_coverage(plane: Node3D, paint: String) -> void:
	root.add_child(plane)
	var scuffs := Scuffs.new()
	var candidates := scuffs.pose_candidates(plane)
	check("compact exterior scuff set " + paint, candidates.size() <= 16)
	for point: Vector3 in [Vector3(0., -.12, -.25), Vector3(0., -.12, .5),
			Vector3(.9, -.06, .2), Vector3(-.9, -.06, .2), Vector3(.3, .1, 1.45),
			Vector3(.25, -.32, .05), Vector3(-.25, -.32, .05)]:
		check("scuff surface %s %s" % [paint, point], not Scuffs._surface_hit(candidates, plane, point).is_empty())
	plane.rotate_z(PI)
	var hit := Scuffs._surface_hit(scuffs.pose_candidates(plane), plane, Vector3(0., -.3, .45))
	var canopy := false
	if not hit.is_empty():
		var mesh: Mesh = hit.node.mesh
		for i in mesh.get_surface_count():
			if mesh.surface_get_material(i).resource_name == "Canopy_PETG_Claro":
				canopy = true
	check("inverted canopy scuff " + paint, canopy and absf(hit.point.y + .278) < .002 and hit.normal.y < -.95)
	scuffs.clear()


func _controls(session: Node, choice: String, path: String) -> void:
	var initial: Dictionary = session.mass_properties()
	var original: Dictionary = session.commands.duplicate()
	var trims: Dictionary = session.trims.duplicate()
	session.trims = {roll = 0., pitch = 0., yaw = 0.}
	session.commands = {roll = .5, pitch = 1., yaw = 1., throttle = .5}
	session.rate_profile = "normal"
	var low: Dictionary = session.flown_commands()
	check("precision travel and expo", is_equal_approx(low.roll * 30., 8.5)
		and is_equal_approx(low.pitch * 35., 11.) and is_equal_approx(low.yaw * 35., 20.))
	session.rate_profile = "sport"
	check("sport half stick", is_equal_approx(session.flown_commands().roll * 30., 9.75))
	for sign_value: float in [-1., 1.]:
		session.commands.roll = sign_value
		check("sport opens roll travel", is_equal_approx(session.flown_commands().roll, sign_value))
		session.commands.roll = sign_value * .001
		var sport: Dictionary = session.flown_commands()
		session.rate_profile = "normal"
		var normal: Dictionary = session.flown_commands()
		check("matching roll slope and unchanged pitch/yaw", absf((sport.roll - normal.roll) * 30.) < 2e-8
			and sport.pitch == normal.pitch and sport.yaw == normal.yaw)
		session.rate_profile = "sport"
	session.commands.roll = .5
	session.rate_profile = "full"
	check("full is linear", session.flown_commands() == session.commands)
	session.trims = trims
	session.commands = original
	var writer := Log.new(session)
	if not path.is_empty():
		check("log opens", writer.start(path) == OK)
	var runway := choice == Flight.START_RUNWAY
	if runway:
		# Centre the servos before timing a full stroke from the trimmed runway start.
		for i in 24:
			for axis in 3:
				session.sim.inputs[axis] = 0.
			session.sim.step()
		var centered: Dictionary = session.surfaces()
		check("surfaces centered", is_zero_approx(centered.roll)
			and is_zero_approx(centered.pitch) and is_zero_approx(centered.yaw))
	var start_tick: int = session.sim.tick
	var rpm0: float = session.sim.aux[Flight.AUX_RPM]
	for tick in (72 if runway else 360):
		var inputs: PackedFloat64Array = session.sim.inputs.duplicate()
		inputs[0] = (1.0 if tick < 24 else -1.0) if runway else (.08 if tick < 60 else -.04)
		inputs[1] = inputs[0] if runway else trims.pitch
		inputs[2] = inputs[0] if runway else trims.yaw
		inputs[3] = 0. if runway else (1. if tick < 240 else .25)
		session.sim.inputs = inputs
		session.sim.step()
		if session.sim.tick != start_tick + tick + 1 or not session.sim.fault_reason.is_empty():
			check("continuous accepted ticks " + choice, false)
			printerr(session.sim.fault_reason)
			break
		if runway:
			var expected := (tick + 1)/24. if tick < 24 else 1. - (tick - 23)/24.
			var achieved: Dictionary = session.surfaces()
			for axis: String in ["roll", "pitch", "yaw"]:
				check("%s slew at tick %d" % [axis, tick+1], absf(achieved[axis] - expected) < 1e-8)
			if tick == 23 or tick == 71:
				var angles: Dictionary = session.surface_angles_deg()
				check("aileron signs", is_equal_approx(angles.aileron_right, expected*30.)
					and is_equal_approx(angles.aileron_left, -expected*30.))
		elif tick == 239:
			check("open throttle spins up", session.sim.aux[Flight.AUX_RPM] > rpm0)
	if not path.is_empty():
		check("log closes", writer.stop() == OK)
	var remaining: Dictionary = session.mass_properties()
	check(choice + " fuel burns", remaining.fuel_remaining_kg < initial.fuel_remaining_kg and remaining.mass_kg < initial.mass_kg)
	check(choice + " stays flyable", session.crash.is_empty() and not session.sim.paused)
	print("BG_FLIGHT ", choice, " ", session.sim.tick, " ticks ", session.stage_backend_identity(),
		" RPM ", rpm0, " to ", session.sim.aux[Flight.AUX_RPM])


## Feed a calibrated stick through the device, rate switch, tick inputs and achieved travel.
func _device_tape(session: Node) -> void:
	for kind: String in ["joystick", "gamepad", "radio"]:
		session.start_choice = Flight.START_RUNWAY
		session.reset()
		session.trims = {roll = 0., pitch = 0., yaw = 0.}
		session.rate_profile = "sport"
		var pad := kind == "gamepad"
		var profile := Controller.defaults(kind, "mode2" if pad else "radio_custom")
		session.radio.connect_device(7, {known = pad, name = "Fixture " + kind}, profile)
		var axes := PackedFloat64Array([0., 0., 0. if pad else -1., 0.])
		var sample := func(_id: int, axis: int) -> float: return axes[axis] if axis < axes.size() else 0.
		for axis in axes.size():
			session.radio.on_motion(7, axis, axes[axis])
		for i in 120:
			session.radio.poll(sample, session.sim.dt())
		check(kind + " low-throttle ready", session.radio.armed)
		axes[2 if pad else 0] = .5
		session.radio.on_motion(7, 2 if pad else 0, .5)
		for sport: bool in [true, false, true]:
			if sport != (session.rate_profile == "sport"):
				check(kind + " rate switch ownership", session.toggle_rate_profile() == (kind != "radio"))
			for tick in 30:
				session.radio.poll(sample, session.sim.dt())
				session.commands = session.radio.sticks()
				session.sim.inputs = session._inputs()
				session.sim.step()
			var expected := .5 if kind == "radio" else (9.75 / 30. if sport else 8.5 / 30.)
			if pad:
				expected = session.commands.roll * (1. if sport else 2. / 3.)
			check(kind + " conditioned and accepted", session.commands.roll > 0. and session.sim.fault_reason.is_empty()
				and absf(session.sim.inputs[0] - expected) < 1e-7 and absf(session.surfaces().roll - expected) < 1e-7)
		session.radio.disconnect_device()
