## BG-02 to BG-09. Installed behavior and deterministic commands, not a physical identification.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Flight := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Log := preload("res://sim/flight_log.gd")
const Native := preload("res://sim/native_stage.gd")
const Prop := preload("res://physics/propulsion.gd")
const Trim := preload("res://physics/trim.gd")
const Dynamics := preload("res://physics/dynamics.gd")
const Wash := preload("res://physics/slipstream.gd")
const Data := preload("res://physics/aircraft_data.gd")
const Air := preload("res://physics/air_data.gd")
const Aero := preload("res://physics/aero.gd")
const Controller := preload("res://input/controller_profile.gd")
const Commands := preload("res://input/commands.gd")
const PauseMenu := preload("res://ui/pause_menu.gd")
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
	_elevator_polar(model)
	check("wet mass and LE balance", absf(model.mass_kg - 12.9730683) < .00001 and absf(model.cg_le[0] - .160517) < .00001)
	var inertia: PackedFloat64Array = model.inertia
	check("wet inertia with tapered panels and central joiner", absf(inertia[0] - 1.6508524) < .00001
		and absf(inertia[1] - 2.9442114) < .00001 and absf(inertia[2] - 4.3001257) < .00001)
	check("mirrored wing mass", absf(model.cg_le[1]) < 1e-12 and absf(inertia[3]) < 1e-12 and absf(inertia[5]) < 1e-12)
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
	_propeller_power(prop)
	_static_control_authority(model)
	_wing_loads(model)
	_hover_wash(model)
	_hub_loads(model)


## At positive thrust, even a lossless disk must supply induced power.
## Through the braking and windmilling regions the shaft can recover at
## most the power extracted by the axial drag. Sample between table knots.
func _propeller_power(prop: Dictionary) -> void:
	var rho := 1.225
	var rpm: float = prop.max_rpm
	var area: float = PI * prop.diameter ** 2 / 4.
	var margin := INF
	var peak := 0.
	var peak_j := 0.
	var windmilling := false
	for i in 1501:
		var speed: float = i / 1000. * rpm / 60. * prop.diameter
		var tq := Prop.thrust_torque(M.scale(Prop.axis(prop), speed), rpm, prop, rho)
		var power := tq[1] * TAU * rpm / 60.
		var minimum := tq[0] * speed
		if tq[0] > 0.:
			minimum = .5 * tq[0] * (speed + sqrt(speed ** 2 + 2. * tq[0] / (rho * area)))
			if power > 0. and tq[0] * speed / power > peak:
				peak = tq[0] * speed / power
				peak_j = tq[2]
		elif power < 0.:
			windmilling = true
		if not (power >= minimum and is_finite(power) and is_finite(minimum)):
			check("propeller power balance at J=%.3f" % tq[2], false)
			return
		margin = minf(margin, power - minimum)
	check("drive and windmill regions sampled", peak > 0. and windmilling)
	print("BG_POWER ", JSON.stringify({peak_efficiency = peak, advance_ratio = peak_j, least_margin_w = margin}))


func _elevator_polar(model: Dictionary) -> void:
	var tail: Dictionary = model.surfaces.horizontal
	var surfaces: Dictionary = model.surfaces
	var gain: float = tail.elevator_camber_gain
	check("split camber on free tail", gain > 0. and gain < tail.elevator_tau)
	var limit: float = surfaces.tail_local_limit
	var span: float = surfaces.tail_stall_end - limit
	var slope: float = tail.free_slope
	var cd: float = surfaces.tail_CD90
	for incidence: float in [0., limit, limit+span, PI/2., PI]:
		var camber := gain*deg_to_rad(30.)
		var positive := Aero.tail_lift(incidence+camber, slope, limit, span, cd, camber)
		var negative := Aero.tail_lift(-incidence-camber, slope, limit, span, cd, -camber)
		check("mirrored tail lift", absf(positive+negative) < 1.e-12)
		var left := Aero.tail_lift(incidence+camber-1.e-8, slope, limit, span, cd, camber)
		var right := Aero.tail_lift(incidence+camber+1.e-8, slope, limit, span, cd, camber)
		check("continuous tail lift", absf(left-right) < 1.e-6)
	var zero := M.v3(0., 0., 0.)
	for alpha: float in [4., 10., 25., 30., 43.]:
		var state := Trim.state_for(12., deg_to_rad(alpha), 0., 0., M.v3(0., 0., -100.), 0.)
		var previous := -INF
		for up in range(0, 36, 5):
			var d := {aileron_left = 0., aileron_right = 0., elevator = deg_to_rad(-up), rudder = 0.}
			var moment: float = Dynamics.evaluate(state, model, d, 0., 1.225, zero, 9.80665).loads[4]
			check("power-off pitch at alpha %s, elevator up %s" % [alpha, up], moment > previous)
			previous = moment


## BG-03. A moving hub in still air should lose mechanical power through
## in-plane drag. Check only this contribution, excluding shaft and P-factor.
func _hub_loads(model: Dictionary) -> void:
	var prop: Dictionary = model.propulsion
	var old := prop.duplicate()
	old.erase("hover_h_force")
	var rho := 1.225
	var rpm := 4659.88
	var zero := M.v3(0., 0., 0.)
	var arm := M.v3(-prop.offset[0], prop.offset[1], -prop.offset[2])
	var area: float = PI*prop.diameter*prop.diameter/4.
	var tip: float = TAU*rpm/60.*prop.diameter/2.
	var expected: float = .5*rho*area*tip*prop.hover_h_force
	var lateral := M.v3(0., .001, 0.)
	check("table alone loses the transverse force", M.norm(Prop.normal_force(lateral, rpm, old, rho)) == 0.)
	check("small-crossflow slope", absf(Prop.normal_force(lateral, rpm, prop, rho)[1]/.001 + expected) < 1e-8)
	check("no normal force on axis", M.norm(Prop.normal_force(M.v3(2., 0., 0.), rpm, prop, rho)) == 0.)
	# With zero advance the old table is exactly zero. Check the transverse
	# fade independently, including the flat tangent on both sides of its end.
	for fraction: float in [.5, .999, .9995, 1., 1.01]:
		var flow := M.v3(0., .3*tip*fraction, 0.)
		var ratio := -Prop.normal_force(flow, rpm, prop, rho)[1]/(expected*flow[1])
		var gap := maxf(0., 1. - fraction)
		check("transverse fade %.4f" % fraction, absf(ratio - gap*gap*(1.+2.*fraction)) < 1e-12)
	var tilted := prop.duplicate()
	tilted.axis = M.v3(.96, .28, 0.)
	var transverse := M.v3(-.28, .96, 0.)
	var disk_force := Prop.normal_force(transverse, rpm, tilted, rho)
	check("force in tilted disc", absf(M.dot(tilted.axis, disk_force)) < 1e-12 and M.dot(disk_force, transverse) < 0.)
	for axial: float in [-2., 0., 2., 10., .1*tip, 35.]:
		var v := M.v3(axial, 1., -2.)
		var force := Prop.normal_force(v, rpm, prop, rho)
		var opposite := Prop.normal_force(M.v3(axial, -1., 2.), rpm, prop, rho)
		check("in-plane damping and mirror", force[0] == 0. and M.dot(v, force) < 0.
			and M.norm(M.add(force, opposite)) == 0.)
		if axial >= .1*tip:
			check("cruise table unchanged", Prop.loads(v, rpm, prop, rho).to_byte_array()
				== Prop.loads(v, rpm, old, rho).to_byte_array())
	var d := {aileron_left = 0., aileron_right = 0., elevator = 0., rudder = 0.}
	for rates: PackedFloat64Array in [M.v3(0., 1., 0.), M.v3(0., 0., -1.), M.v3(.8, -.4, .6)]:
		var s := RB.make_state(M.v3(0., 0., -100.), zero, M.q_identity(), rates)
		var air := Air.compute(s, zero)
		var local := Prop.stage_air_velocity(s, air, prop)
		var v := M.cross(rates, arm)
		check("rigid hub velocity", local.ok and local.velocity_body == v)
		var explicit := {v_air = zero, propulsion_air_body = v}
		check("complete spatial sample used once", Prop.stage_air_velocity(s, explicit, prop).velocity_body == v)
		var force := Prop.normal_force(v, rpm, prop, rho)
		var loads := Prop.loads(v, rpm, prop, rho)
		var bare := prop.duplicate()
		bare.erase("normal_force")
		var other := Prop.loads(v, rpm, bare, rho)
		var moment := M.sub(loads.slice(3, 6), other.slice(3, 6))
		var power := M.dot(moment, rates)
		check("hub drag dissipates rotational power", power < 0. and absf(power - M.dot(force, v)) < 1e-10)
		var joint := Dynamics.evaluate(s, model, d, rpm, rho, zero, 9.80665)
		check("local propeller and wake share the point", joint.propulsion_loads == loads
			and Wash.loads(s, air, d, model, rpm, rho) == Wash.stage_loads(s, air, d, model, rpm,
				rho, NAN, PackedFloat64Array(), 1, Prop.thrust_torque(v, rpm, prop, rho)))
		var stopped := Dynamics.evaluate(s, model, d, .5, rho, zero, 9.80665)
		check("no loads below propeller cutoff", stopped.propulsion_loads == PackedFloat64Array([0., 0., 0., 0., 0., 0.]))
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.data_for(ID)))
	var legacy := Data.legacy_v1_input(raw)
	legacy.aero.surfaces.horizontal.erase("elevator_camber_fraction")
	legacy.controls.erase("servo_integration")
	var verdict := Data.validate_and_derive(legacy)
	check("H-force requires v2", not verdict.ok and "propulsion.propeller.hover_h_force requires openrc-aircraft v2" in verdict.errors)
	raw.propulsion.propeller.hover_h_force.value = -.1
	check("negative H-force coefficient refused", not Data.validate_and_derive(raw).ok)
	print("BG_HUB N_s_per_m ", expected)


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
			var surface: String = ["aileron", "elevator", "rudder"][axis]
			for travel: float in [5., 15., 30.]:
				var u: float = travel / model.controls.throw_deg[surface]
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
		check("net roll can be reversed", left < neutral and neutral < 0. and right > 0.)
		if speed == 0.:
			var previous_stop := _control_loads(state, model, rpm, "roll", 30. / model.controls.throw_deg.aileron)[3]
			check("extra aileron travel increases the torque roll braking moment", right > previous_stop)
			var tail_only := model.duplicate(true)
			tail_only.propulsion.slipstream.erase("wing_stations")
			var reaction := _control_loads(state, tail_only, rpm, "roll", 1.)[3]
			check("swirl partially recovers reaction torque", reaction < neutral and neutral < 0.)
			check("tail alone has zero aileron increment", reaction == _control_loads(state, tail_only, rpm, "roll", -1.)[3])
		previous = authority
		print("BG_ROLL_MARGIN ", JSON.stringify({throttle = throttle, speed_mps = speed, rpm = rpm,
			left_neutral_right_nm = [left, neutral, right]}))


## Compare the immersed span integral against refined quadrature, then move
## the hinge outside the jet while leaving the exposed fixed wing in place.
func _hover_wash(model: Dictionary) -> void:
	var zero := M.v3(0., 0., 0.)
	var state := RB.make_state(M.v3(0., 0., -100.), zero, M.q_from_euler(0., PI/2., 0.), zero)
	var air := Air.compute(state, zero)
	var rpm := Prop.steady_rpm(.35, 0., model.propulsion, 1.225)
	var d := Aero.deflections_from_surfaces(Commands.surface_deflections_deg(
		{roll = 1., pitch = 0., yaw = 0.}, model.controls.throw_deg))
	var refined := Wash.loads(state, air, d, model, rpm, 1.225, NAN, PackedFloat64Array(), 16)
	for n in [1, 2, 4]:
		var loads := Wash.loads(state, air, d, model, rpm, 1.225, NAN, PackedFloat64Array(), n)
		var error := absf(loads[3] - refined[3])
		print("BG_WASH_REFINEMENT ", n, " roll_error_Nm ", error)
		check("hover roll integral within 0.01 Nm", error < .01)
	var fixed := model.duplicate(true)
	fixed.propulsion.slipstream.wing_stations[1] = .6
	check("fixed skin cannot act as an aileron", _control_loads(state, fixed, rpm, "roll", 1.)[3]
		== _control_loads(state, fixed, rpm, "roll", -1.)[3])
	var symmetric := model.duplicate(true)
	symmetric.propulsion.slipstream.swirl_factor = 0.
	var plus := _control_loads(state, symmetric, rpm, "roll", 1.)
	var minus := _control_loads(state, symmetric, rpm, "roll", -1.)
	var neutral := _control_loads(state, symmetric, rpm, "roll", 0.)
	check("zero swirl mirror symmetry", absf(plus[3]+minus[3]-2.*neutral[3]) < 1e-10
		and absf(plus[2]-minus[2]) < 1e-10 and plus[0] < neutral[0])
	var old := model.duplicate(true)
	old.propulsion.slipstream.erase("wing_stations")
	for speed: float in [-6., 22.]:
		state[RB.VEL] = speed
		check("outside hover range exact", _control_loads(state, old, rpm, "roll", 1.).to_byte_array()
			== _control_loads(state, model, rpm, "roll", 1.).to_byte_array())
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.data_for(ID)))
	for stations in [[.1, .09, 1., .4], [.1, .3, 1.5, .4], [.1, .3, 1., .05], [.1, .3, 1., 1.5], [.1, .3]]:
		raw.propulsion.propeller.slipstream.wing_stations.value = stations
		check("invalid wing geometry refused", not Data.validate_and_derive(raw).ok)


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
	for degrees: float in [-45., 0., 4., 45.]:
		var angle := deg_to_rad(degrees)
		for flight: Node in [reference, native]:
			flight.start_choice = Flight.START_AIRBORNE
			flight.reset()
			flight.sim.state = RB.make_state(M.v3(0., 0., -.75 if degrees == 4. else -100.),
				M.v3(15. * cos(angle), 0., 15. * sin(angle)), M.q_identity(), M.v3(0., 0., 0.))
			flight.sim.inputs[3] = 1. if degrees > 4. else 0.
			if degrees == 0.:
				flight.sim.state = RB.make_state(M.v3(0., 0., -100.), M.v3(0., .2, -.3),
					M.q_from_euler(0., PI/2., 0.), M.v3(-.2, .1, .1))
				flight.sim.inputs = PackedFloat64Array([.7, .45, .16, .35])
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
		check("source and show smoke " + paint.id, mounts.ok and mounts.handles.endpoints.size() == 5
			and caps.source_available and caps.show_available and airplane.exhausts[0].pump)
		check("rig " + paint.id, airplane.hinges.size() == 4 and airplane.propeller is Node3D)
		_scuff_coverage(airplane.root, paint.id)
		airplane.root.free()


func _scuff_coverage(plane: Node3D, paint: String) -> void:
	root.add_child(plane)
	var scuffs := Scuffs.new()
	var candidates := scuffs.pose_candidates(plane)
	check("compact exterior scuff set " + paint, candidates.size() <= 16)
	var source := 0
	var prepared := 0
	var counted := {}
	for candidate: Dictionary in candidates:
		var mesh: Mesh = candidate.node.mesh
		if counted.has(mesh): continue
		counted[mesh] = true
		source += mesh.get_faces().size()
		prepared += candidate.bvh.get_faces().size()
	print("BG_SCUFF ", paint, " triangles ", source / 3, " -> ", prepared / 3)
	check("skip mixed assembly interiors " + paint, prepared > 0 and prepared < .9 * source)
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
	check("precision travel and expo", is_equal_approx(low.roll * 35., 8.5)
		and is_equal_approx(low.pitch * 35., 11.) and is_equal_approx(low.yaw * 35., 20.))
	session.rate_profile = "sport"
	check("sport half stick", is_equal_approx(session.flown_commands().roll * 35., 10.375))
	for sign_value: float in [-1., 1.]:
		session.commands.roll = sign_value
		check("sport opens roll travel", is_equal_approx(session.flown_commands().roll, sign_value))
		session.commands.roll = sign_value * .001
		var sport: Dictionary = session.flown_commands()
		session.rate_profile = "normal"
		var normal: Dictionary = session.flown_commands()
		check("matching roll slope and unchanged pitch/yaw", absf((sport.roll - normal.roll) * 35.) < 2e-8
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
				check("aileron signs", is_equal_approx(angles.aileron_right, expected*35.)
					and is_equal_approx(angles.aileron_left, -expected*35.))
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
			if kind == "radio":
				check("transmitter owns rate switch", not session.toggle_rate_profile())
			elif not sport:
				check(kind + " Sport to Full", session.toggle_rate_profile() and session.rate_profile == "full")
				check(kind + " Full to Normal", session.toggle_rate_profile() and session.rate_profile == "normal")
			elif session.rate_profile != "sport":
				check(kind + " Normal to Sport", session.toggle_rate_profile() and session.rate_profile == "sport")
			for tick in 30:
				session.radio.poll(sample, session.sim.dt())
				session.commands = session.radio.sticks()
				session.sim.inputs = session._inputs()
				session.sim.step()
			var expected := .5 if kind == "radio" else (10.375 / 35. if sport else 8.5 / 35.)
			if pad:
				expected = session.commands.roll * (27.5 / 35. if sport else 20. / 35.)
			check(kind + " conditioned and accepted", session.commands.roll > 0. and session.sim.fault_reason.is_empty()
				and absf(session.sim.inputs[0] - expected) < 1e-7 and absf(session.surfaces().roll - expected) < 1e-7)
		_pause_rates(session, kind, sample, axes)
		session.radio.disconnect_device()


func _pause_rates(session: Node, kind: String, sample: Callable, axes: PackedFloat64Array) -> void:
	var pause := PauseMenu.new()
	session.sim.set_paused(true)
	root.add_child(pause)
	pause.show_for(session)
	pause.set_more_options_open(true)
	var picker := pause.rates_picker
	var simulator := kind != "radio"
	check(kind + " pause rate ownership", picker.is_visible_in_tree() == simulator)
	if simulator:
		check(kind + " starts on Sport", picker.selected == 1)
		picker.select(2)
		picker.item_selected.emit(2)
		check(kind + " Full to Normal", session.rate_profile == "full"
			and session.toggle_rate_profile() and session.rate_profile == "normal")
		check(kind + " cycles through Sport", session.toggle_rate_profile() and session.rate_profile == "sport")
		check(kind + " returns to Full", session.toggle_rate_profile() and session.rate_profile == "full")
	else:
		check("transmitter refuses simulator rates", not session.select_rate_profile("full"))
	pause.free()
	session.sim.set_paused(false)
	for direction: float in [1., -1.]:
		for name: String in ["pitch", "yaw"]:
			var channel: Dictionary = session.radio.profile[name]
			axes[channel.axis] = -direction if channel.invert else direction
			session.radio.on_motion(7, channel.axis, axes[channel.axis])
		var start: int = session.sim.tick
		# Two 100 ms half strokes allow a complete reversal between stops.
		for tick in 48:
			session.radio.poll(sample, session.sim.dt())
			session.commands = session.radio.sticks()
			session.sim.inputs = session._inputs()
			session.sim.step()
		var angles: Dictionary = session.surface_angles_deg()
		check(kind + " full tail travel " + str(direction), session.sim.tick == start + 48
			and session.sim.fault_reason.is_empty() and absf(session.surfaces().roll - session.commands.roll) < 1e-7
			and is_equal_approx(angles.elevator, direction * 35.) and is_equal_approx(angles.rudder, direction * 35.))
