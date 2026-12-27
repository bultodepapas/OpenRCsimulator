## BG-05c / BG-05d / BG-09. Free flight from prepared starts. Only the test pilot reads
## exact state. After release it can change four radio commands only.
## --vertical-only isolates the hover and torque roll. --data=<path> compares installations.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Native := preload("res://sim/native_stage.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Prop := preload("res://physics/propulsion.gd")
const Trim := preload("res://physics/trim.gd")
const Wash := preload("res://physics/slipstream.gd")
const DT := 1. / 240.
const ID := "big-gasser-123"
var pilot: Script
var flight := Flight.new()
var native := false
var tape := HashingContext.new()
var failures := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	pilot = load(ProjectSettings.globalize_path("res://").path_join("../research/flight-test/pilot.gd"))
	var args := OS.get_cmdline_user_args()
	native = "--require-native" in args
	var path := "res://data/aircraft/big_gasser_123.json"
	for arg in args:
		if arg.begins_with("--data="):
			path = arg.trim_prefix("--data=")
	var backend := Native.BACKEND_NATIVE if native else Native.BACKEND_REFERENCE
	flight.input_enabled = false
	flight.crash_auto_restart = false
	flight.setup_stage_backend(backend)
	flight.setup(path, ID)
	flight.start_choice = Flight.START_AIRBORNE
	flight.reset()
	print("BG_BACKEND ", flight.stage_backend_identity())
	if not flight.is_flyable() or flight.stage_backend_identity().get("backend") != backend:
		printerr(flight.start_error, " ", flight.stage_backend_status())
		failures += 1
	else:
		_vertical(false)
		flight.reset()
		_vertical(true)
		if "--vertical-only" not in args:
			_check_high_alpha()
	flight.free()
	print("BG_3D failures ", failures)
	quit(1 if failures else 0)


func _check_high_alpha() -> void:
	flight.reset()
	_scan_high_alpha(flight.aircraft.model)
	_inverted_harrier()
	if not flight.trim_at(15.24).ok:
		failures += 1
		return
	flight.set_start_altitude(400.)
	for sign_z: float in [1., -1.]:
		for rudder: float in [-1., 1.]:
			for fraction: float in [.5, .8]:
				_spin(sign_z, rudder, fraction)


## Use one high-alpha seed so a retry on the attached
## branch cannot hide a root outside the rig's limits. Never fly that root.
func _scan_high_alpha(model: Dictionary) -> void:
	var limits: Dictionary = model.controls.throw_rad
	for speed: float in [12., 13., 14., 15., 16., 16.5, 17., 18.]:
		var seed := PackedFloat64Array([deg_to_rad(45.), deg_to_rad(-25.), .25, 0., 0., 0.])
		var t := Trim._solve_from("level", speed, model, 9.80665, limits, .25, 1.225, 1., seed)
		var row := {speed_mps = speed, accepted = t.ok, reason = t.message}
		if is_finite(t.residual):
			row.residual = t.residual
		if t.residual <= 1e-8 and absf(t.roll_command) <= 1. and absf(t.yaw_command) <= 1. and t.throttle >= 0. and t.throttle <= 1.:
			row.alpha_deg = rad_to_deg(t.alpha)
			row.elevator_up_deg = -rad_to_deg(t.elevator)
			row.elevator_reserve_deg = rad_to_deg(limits.elevator - absf(t.elevator))
			row.throttle = t.throttle
			var bounded := PackedFloat64Array([t.alpha, clampf(t.elevator, -limits.elevator, limits.elevator),
				t.throttle, t.beta, t.aileron, t.rudder])
			var actual := Trim._evaluate(bounded, "level", speed, model, 9.80665, 1.225, 1.)
			row.bounded_pitch_nm = actual.loads[4]
			row.airframe_pitch_nm = actual.aero_loads[4]
			row.prop_pitch_nm = actual.propulsion_loads[4]
			row.wash_pitch_nm = row.bounded_pitch_nm - row.airframe_pitch_nm - row.prop_pitch_nm
			# At trim all body rates are zero. Measure the geometric coverage
			# used by the segmented tail law at this same operating point.
			var prop: Dictionary = model.propulsion
			var v: PackedFloat64Array = actual.air.v_air
			var tq := Prop.thrust_torque(v, t.rpm, prop, 1.225)
			var wake := Wash.wake(v, tq[0], tq[1], prop, 1.225)
			var area := 0.
			for piece: Dictionary in prop.slipstream.pieces:
				if piece.surface == "horizontal":
					area += Wash.immersion(piece, wake, prop.slipstream.hub, prop, v, M.norm(v), model).area
			row.tail_fraction = area / model.surfaces.horizontal.area
		# BG-09. Preserve a high-incidence solution at every station and
		# flag lost authority. A newly attainable solution is welcome.
		var resolved: bool = row.has("bounded_pitch_nm") and row.alpha_deg > (35. if speed <= 13. else 18.) \
			and row.tail_fraction >= 0. and row.tail_fraction <= 1.
		if not resolved or not (absf(row.bounded_pitch_nm) <= 10.) \
				or (speed >= 17. and not t.ok) or (t.ok and absf(row.bounded_pitch_nm) > 1.e-6) \
				or (not t.ok and not (row.elevator_reserve_deg < 0. and row.bounded_pitch_nm < 0.)):
			printerr("BG_TRIM unresolved high-angle balance at ", speed, " m/s")
			failures += 1
		print("BG_TRIM ", JSON.stringify(row))


func _step(command: PackedFloat64Array) -> bool:
	var tick: int = flight.sim.tick
	flight.sim.inputs = command
	flight.sim.step()
	if flight.sim.tick == tick + 1:
		for block: PackedFloat64Array in [command, flight.sim.state, flight.sim.aux, flight.sim.continuous]:
			tape.update(block.to_byte_array())
		return true
	failures += 1
	printerr("BG tick ", tick, " ", flight.sim.fault_reason)
	return false


func _answers() -> int:
	return int(flight._native_stage._native.tick_stats().answers) if native else 0


func _result(label: String, data: Dictionary, before: int, ok: bool) -> void:
	data.tape_sha256 = tape.finish().hex_encode()
	if native:
		data.native_ticks = _answers() - before
		ok = ok and flight._native_stage.owns_stage(flight) and data.native_ticks == flight.sim.tick
	data.ok = ok
	print(label, " ", JSON.stringify(data))
	if not ok:
		failures += 1


## BG-05d. Inverted level root with alpha fixed at -40 deg and speed free.
## Full fuel and steady wake at release. Hold the same commands for six seconds.
func _inverted_harrier() -> void:
	var roll: float = 5.3601443125209 / flight.aircraft.model.controls.throw_deg.aileron
	var c := PackedFloat64Array([roll, -.86484010046887, -.45957961388959, .29377463373133])
	var start := Trim.state_for(12.2138211078465, deg_to_rad(-40.), 0., 0., M.v3(0., 0., -100.), .06491276581519, PI)
	flight.sim.state = start
	var rpm := Prop.steady_rpm(c[3], start[3], flight.aircraft.model.propulsion, flight.air_density())
	flight.sim.continuous[0] = rpm
	flight.sim.aux[Flight.AUX_RPM] = rpm
	for i in 3:
		flight.sim.aux[Flight.AUX_SERVO+i] = c[i]
	flight.sim.aux[flight.downwash_index()] = flight._wing_cl(start, flight.sim.aux, 0.)
	tape.start(HashingContext.HASH_SHA256)
	var before := _answers()
	var max_height := 0.
	var max_alpha := 0.
	var max_speed := 0.
	var max_rate := 0.
	for tick in 1440:
		if not _step(c):
			return
		var s: PackedFloat64Array = flight.sim.state
		max_height = maxf(max_height, absf(s[2]+100.))
		max_alpha = maxf(max_alpha, absf(rad_to_deg(pilot.alpha(s))+40.))
		max_speed = maxf(max_speed, absf(pilot.speed(s)-12.2138211078465))
		max_rate = maxf(max_rate, rad_to_deg(maxf(absf(s[10]), maxf(absf(s[11]), absf(s[12])))))
	_result("BG_INVERTED_HARRIER", {command = c, height_error_m = max_height,
		alpha_error_deg = max_alpha, speed_error_mps = max_speed, rate_dps = max_rate}, before,
		max_height < .25 and max_alpha < 1. and max_speed < .25 and max_rate < 3.)


func _vertical(disturbed: bool) -> void:
	# Static trim at sea level. Balance all three moments and align the resultant
	# with gravity. The small normal force puts the nose 1.89 deg off vertical.
	# Reproduce the physical aileron angle at release even when the linkage changes.
	var roll: float = 16.329107799 / flight.aircraft.model.controls.throw_deg.aileron
	var trim := PackedFloat64Array([roll, .4010191514, .1632836955, .3492064707])
	var rpm := Prop.steady_rpm(trim[3], 0., flight.aircraft.model.propulsion, flight.air_density())
	var attitude := M.q_from_euler(0., PI/2. + atan2(4.19788343, 127.15306338), atan2(.00927398, 4.19788343))
	var zero := M.v3(0., 0., 0.)
	var velocity := zero
	if disturbed:
		attitude = M.q_from_euler(0., PI/2. + deg_to_rad(4.), 0.)
		velocity = M.v3(-.2, .25, -.25)
	flight.sim.state = RB.make_state(M.v3(0., 0., -100.), velocity, attitude, zero)
	flight.sim.continuous[0] = rpm
	flight.sim.aux[Flight.AUX_RPM] = rpm
	flight.sim.aux[flight.downwash_index()] = 0.
	for i in 3:
		flight.sim.aux[Flight.AUX_SERVO+i] = trim[i]
	tape.start(HashingContext.HASH_SHA256)
	var before := _answers()
	var turn := 0.
	var braking := false
	var drift := 0.
	var height_error := 0.
	var tilt := 0.
	var data := {disturbed = disturbed, trim = trim, rpm = rpm}
	var held := trim.duplicate()
	for tick in 3600:
		var s: PackedFloat64Array = flight.sim.state
		var up: PackedFloat64Array = pilot.up_body(s)
		var c := trim.duplicate()
		if tick < 3120:
			drift = maxf(drift, sqrt(s[0]*s[0] + s[1]*s[1]))
			height_error = maxf(height_error, absf(s[2] + 100.))
			tilt = maxf(tilt, rad_to_deg(acos(clampf(up[0], -1., 1.))))
		if tick == (1440 if disturbed else 480):
			data.hold_speed_mps = pilot.speed(s)
			data.hold_turn_deg = rad_to_deg(turn)
		if tick == 3120:
			data.turn_deg = rad_to_deg(turn)
			data.stop_dps = rad_to_deg(s[10])
		if not disturbed and not braking and turn < -4.:
			braking = true
			data.brake_start_s = tick*DT
			data.free_roll_dps = rad_to_deg(s[10])
		if braking and not data.has("arrest_s") and absf(rad_to_deg(s[10])) < 5.:
			data.arrest_s = tick*DT - data.brake_start_s
		if disturbed or tick >= 480:
			c[0] = clampf(trim[0] - 1.25*s[10] - .75*(turn + TAU), -1., 1.) if braking else 0.
			c[1] = clampf(trim[1] - 2.8*s[11] - 10.*(up[2]-.033) + .93*s[5], -1., 1.)
			c[2] = clampf(trim[2] - 2.8*s[12] + 10.*(up[1]-.00007) - .93*s[4], -1., 1.)
			c[3] = clampf(trim[3] - .03*s[3] + .009*(s[2]+100.), 0., 1.)
		if tick >= 3120:
			c[3] = .75
		if disturbed:
			c[0] = clampf(trim[0] - 1.25*s[10] - .75*turn, -1., 1.) if tick < 1440 else 1.
			if tick >= 480 and tick < 600:
				c[3] += .05 if tick < 540 else -.05
			if tick == 2160:
				data.reverse_dps = rad_to_deg(s[10])
				data.reverse_turn_deg = rad_to_deg(turn)
				break
		# Hold each correction for 50 ms. The integration stays at 240 Hz.
		if tick % 12 == 0:
			held = c
		if tick % 120 == 0:
			print("BG_VERTICAL_SAMPLE ", [tick*DT, rad_to_deg(turn), rad_to_deg(s[10]), s[2]+100., up[0], held[0]])
		turn += s[10]*DT
		if not _step(held):
			return
	data.max_drift_m = drift
	data.max_height_error_m = height_error
	data.max_tilt_deg = tilt
	if disturbed:
		_result("BG_HOVER", data, before, data.hold_speed_mps < .5 and drift < 2. and height_error < 2.
			and tilt < 10. and absf(data.hold_turn_deg) < 15. and data.reverse_dps > 5.)
		return
	data.exit_climb_mps = pilot.climb_rate(flight.sim.state)
	data.exit_nose_deg = rad_to_deg(pilot.nose_elevation(flight.sim.state))
	_result("BG_VERTICAL", data, before, data.has("arrest_s") and data.hold_speed_mps < .1 and drift < 2. and height_error < 2.
		and tilt < 10. and absf(data.turn_deg + 360.) < 15. and absf(data.stop_dps) < 5.
		and data.exit_climb_mps > 4. and data.exit_nose_deg > 70.)


func _spin(sign_z: float, rudder: float, fraction: float) -> void:
	flight.reset()
	tape.start(HashingContext.HASH_SHA256)
	var before := _answers()
	if sign_z < 0.:
		# Reflect the level entry through the longitudinal axis.
		var initial: PackedFloat64Array = flight.sim.state
		initial[5] *= -1.
		var q := M.q_from_euler(pilot.euler(initial)[0], -pilot.alpha(initial), PI)
		for i in 4:
			initial[6+i] = q[i]
		flight.sim.aux[Flight.AUX_SERVO+1] *= -1.
		flight.sim.aux[flight.downwash_index()] *= -1.
	var turn := 0.
	var late := 0.
	var min_alpha := INF
	var roll := 0.
	var descent := 0.
	var elevation := 0.
	var peak_speed := 0.
	var loss_at_stop := 0.
	var pullout := 0.
	var peak_specific_g := 0.
	var previous_velocity := PackedFloat64Array()
	var recovery := 0.
	var stopped := -1.
	var recovered := false
	var ctx := {}
	var loss := 0.
	var at_release := {}
	var a1: float = flight.aircraft.model.envelope.a1
	for tick in 4200:
		var s: PackedFloat64Array = flight.sim.state
		var up: PackedFloat64Array = pilot.up_body(s)
		var earth := -(s[10]*up[0] + s[11]*up[1] + s[12]*up[2])
		var c := PackedFloat64Array([0., 0., 0., 0.])
		loss = maxf(loss, 400. + s[2])
		peak_speed = maxf(peak_speed, pilot.speed(s))
		if tick >= 60 and tick < 1500:
			c[1] = sign_z*14./35.
			c[2] = rudder*29./35.
			turn += earth * DT / TAU
			if tick >= 960:
				min_alpha = minf(min_alpha, sign_z*pilot.alpha(s))
				late += earth/540.
				roll += s[10]/540.
				descent -= pilot.climb_rate(s)/540.
				elevation += pilot.nose_elevation(s)/540.
		elif tick >= 1500:
			if tick == 1500:
				at_release = {rpm = flight.sim.aux[Flight.AUX_RPM], surfaces = flight.surfaces(), loss_m = 400.+s[2]}
			if stopped < 0. and absf(earth) < .5:
				stopped = (tick-1500)*DT
				loss_at_stop = 400. + s[2]
			if stopped < 0.:
				recovery += absf(earth)*DT/TAU
				c[1] = 0.
				c[2] = -rudder
			else:
				var velocity: PackedFloat64Array = pilot.to_earth(s, s.slice(RB.VEL, RB.VEL+3))
				if not previous_velocity.is_empty():
					var acceleration := M.scale(M.sub(velocity, previous_velocity), 1./DT)
					acceleration[2] -= 9.80665
					peak_specific_g = maxf(peak_specific_g, M.norm(acceleration)/9.80665)
				previous_velocity = velocity
				var k: float = pilot.schedule(s, 22.)
				var upright: bool = absf(pilot.euler(s)[2]) < PI/6.
				c[0] = pilot.bank(s, 0., k)
				c[1] = pilot.alpha_hold(s, fraction*a1 if upright else 0., k, ctx, DT)
				c[2] = pilot.ball(s, k, ctx, DT)
				if upright and pilot.climb_rate(s) > 0. and (tick-1500)*DT > stopped + .5:
					recovered = true
					pullout = (tick-1500)*DT - stopped
					break
		if s[2] >= 0. or not _step(c):
			break
	var data := {release = at_release, inverted = sign_z < 0., rudder = rudder, turns = turn, rate_rad_s = late,
		min_signed_alpha_deg = rad_to_deg(min_alpha), roll_dps = rad_to_deg(roll), descent_mps = descent,
		mean_elevation_deg = rad_to_deg(elevation), peak_speed_mps = peak_speed,
		target_fraction = fraction, peak_specific_g = peak_specific_g,
		loss_at_stop_m = loss_at_stop, pullout_s = pullout,
		stop_s = stopped, recovery_turns = recovery, loss_m = loss, recovered = recovered}
	_result("BG_SPIN", data, before, min_alpha > a1 and late*rudder*sign_z > TAU/3.
		and descent > 0. and recovered and loss < 400.)
