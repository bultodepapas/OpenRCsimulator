## RCV-53b. Differential belt dynamics, contact loads and accepted run history.
extends SceneTree

const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Session := preload("res://sim/ground_vehicle/session.gd")
const DT := 1.0 / 240.0

var failures := 0
var checks := 0
var model: Dictionary


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)


func _initialize() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Data.NEVE_PATH))
	for field in Data.TRACK_FIELDS:
		var invalid := source.duplicate(true)
		invalid.parameters.erase(field)
		_check(not Data.validate(invalid).ok, "reject missing " + field)
		invalid = source.duplicate(true)
		invalid.parameters[field].value = 0.0
		_check(not Data.validate(invalid).ok, "reject zero " + field)
	source.drive_configuration = "electric_4wd"
	_check(not Data.validate(source).ok, "reject differential commands on steering axles")
	var loaded := Data.load_vehicle("neve-360")
	_check(loaded.ok, "load Névé 360 " + str(loaded.errors))
	if loaded.ok:
		model = loaded.model
		var rest := Vehicle.initialize(model, _flat)
		_check(rest.ok, "static support")
		if rest.ok:
			_oracles(rest.state)
			_driving(rest.state)
			_pivot(rest.state)
			_session()
	print("RCV Névé drive: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _flat(_n: float, _e: float) -> Dictionary:
	return {"height_m": 0.0, "normal_ned": PackedFloat64Array([0.0, 0.0, -1.0]),
		"mu": 0.85, "rolling": 1.0, "surface_id": "asphalt"}


func _command(throttle := 0.0, steering := 0.0, brake := 0.0) -> Dictionary:
	return {"throttle": absf(throttle), "steering": steering, "brake": brake, "reverse": throttle < 0.0, "armed": true}


func _run(state: PackedFloat64Array, command: Dictionary, ticks: int, road: Callable, dt := DT) -> PackedFloat64Array:
	for tick in ticks:
		state = Vehicle.step(state, model, command, dt, road)
		if state.size() != Vehicle.STATE_SIZE:
			_check(false, "valid integration at tick %d" % tick)
			return state
		for offset in [Vehicle.WHEEL_SPIN, Vehicle.WHEEL_ANGLE]:
			if state[offset] != state[offset + 2] or state[offset + 1] != state[offset + 3]:
				_check(false, "front and rear contacts share one belt motion")
				return PackedFloat64Array()
	return state


func _oracles(rest: PackedFloat64Array) -> void:
	var support := Vehicle.telemetry(rest, model, _flat)
	var load := 0.0
	for force in support.wheel_load_n:
		load += force
	_check(absf(load - 3.2 * 9.80665) < 1.0e-8 and not support.hull_in_contact.has(1),
		"the four belt patches alone support the estimated operating mass")
	var geometry := Vehicle._corner_geometry(rest, model, 1.0, 0.5, 0.2)
	for i in 4:
		# The FRD axle points left. Compare coordinates directly because cross
		# products with a straight wheel can produce either sign of zero.
		var axis: PackedFloat64Array = geometry.spin_axis_body[i]
		_check(axis[0] == 0.0 and axis[1] == -1.0 and axis[2] == 0.0
			and geometry.steering_rate_body[i] == 0.0 and geometry.steering_acceleration_body[i] == 0.0
			and geometry.hub_position_body[i][1] == model.corner_y_m[i], "fixed belt plane %d" % i)
	var unloaded := rest.duplicate()
	unloaded[2] -= 1.0
	var output_rev_s := 3000.0 * 7.4 / (60.0 * 20.25)
	for i in 4:
		unloaded[Vehicle.WHEEL_SPIN + i] = TAU * output_rev_s
	var rate := Vehicle.derivative(unloaded, model, _command(1.0), _flat)
	_check(absf(model.drive_torque_fade_rad_s * model.tire_radius_m - 0.168 * output_rev_s) < 1.0e-10
		and absf(rate[Vehicle.WHEEL_SPIN]) < 1.0e-8, "zero unloaded torque at the 2S gearing limit")


func _driving(rest: PackedFloat64Array) -> void:
	var forward := _run(rest, _command(1.0), 120, _flat)
	var reverse := _run(rest, _command(-1.0), 120, _flat)
	var crawl := _run(rest, _command(0.05), 84, _flat)
	if forward.is_empty() or reverse.is_empty() or crawl.is_empty(): return
	_check(forward[3] > 1.0 and forward[3] < 3.07 and absf(forward[3] + reverse[3]) < 0.01,
		"opposite propulsion from rest at equal duty")
	_check(crawl[3] > 0.02 and crawl[3] < 0.25, "low duty crawl")
	var stopped := _run(forward, _command(1.0, 1.0, 1.0), 120, _flat)
	var coast := _run(forward, _command(), 60, _flat)
	_check(not stopped.is_empty() and absf(stopped[3]) < 0.2 and absf(stopped[12]) < 0.05,
		"service brake overrides both motors")
	_check(not coast.is_empty() and absf(coast[3]) < forward[3], "neutral speed control dissipates energy")
	var split := func(n: float, e: float) -> Dictionary:
		var sample := _flat(n, e)
		if e < 0.0: sample.mu = 0.15
		return sample
	var mixed := _run(rest, _command(0.6), 48, split)
	_check(not mixed.is_empty() and mixed[12] < -0.1 and mixed[21] > mixed[22],
		"left belt slips and the high-grip right belt turns the vehicle left")
	var grade := deg_to_rad(8.0)
	var hill := func(n: float, e: float) -> Dictionary:
		var sample := _flat(n, e)
		sample.height_m = n * tan(grade)
		sample.normal_ned = PackedFloat64Array([-sin(grade), 0.0, -cos(grade)])
		return sample
	var inclined := rest.duplicate()
	inclined[2] /= cos(grade)
	inclined[Vehicle.ATT] = cos(grade / 2.0)
	inclined[Vehicle.ATT + 2] = sin(grade / 2.0)
	var climbed := _run(inclined, _command(0.6), 60, hill)
	_check(not climbed.is_empty() and climbed[0] > 0.025 and climbed[2] < inclined[2],
		"positive climb on a uniform eight-degree grade")


func _pivot(rest: PackedFloat64Array) -> void:
	var right := _run(rest, _command(0.0, 1.0), 48, _flat)
	var left := _run(rest, _command(0.0, -1.0), 48, _flat)
	var finer := _run(rest, _command(0.0, 1.0), 96, _flat, DT * 0.5)
	if right.is_empty() or left.is_empty() or finer.is_empty(): return
	_check(right[21] > 0.0 and right[22] < 0.0 and right[12] > 1.0 and absf(right[0]) + absf(right[1]) < 0.002,
		"zero throttle pivot uses opposite belt speeds with negligible drift")
	_check(absf(right[12] + left[12]) < 0.001 and absf(right[9] + left[9]) < 0.001, "mirror symmetry")
	_check(absf(right[12] - finer[12]) < 0.005 and absf(right[25] - finer[25]) < 0.005,
		"pivot yaw rate and sprocket angle converge at 480 Hz")
	var contact := Vehicle.telemetry(right, model, _flat, _command(0.0, 1.0))
	_check(contact.wheel_lateral_force_n[0] < 0.0 and contact.wheel_lateral_force_n[2] > 0.0,
		"fore and aft lateral scrub opposes yaw")
	for i in 4:
		var fx: float = contact.wheel_longitudinal_force_n[i]
		var fy: float = contact.wheel_lateral_force_n[i]
		_check(sqrt(fx * fx + fy * fy) <= 0.85 * model.tire_friction_scale * contact.wheel_load_n[i] + 1.0e-8,
			"combined friction limit %d" % i)


func _session() -> void:
	var session := Session.new()
	var ready := session.prepare_default({}, "neve-360") and session.tick_once(_command()) and session.resume()
	_check(ready, "direct practice spawn and arming")
	if ready:
		for offset in [Vehicle.WHEEL_SPIN, Vehicle.WHEEL_ANGLE]:
			for side in 2:
				var invalid := session.state_snapshot()
				invalid[offset + side] += 0.01
				_check(not session._state_is_valid(invalid)
					and not Vehicle.begin_tick(invalid, model, _command(), DT, _flat).ok
					and Vehicle.step(invalid, model, _command(), DT, _flat).is_empty()
					and Vehicle.derivative(invalid, model, _command(), _flat).is_empty()
					and not Vehicle.telemetry(invalid, model, _flat).ok
					and is_nan(Vehicle.energy(invalid, model, _flat)), "reject unlinked belt state %d" % (offset + side))
		for i in 32:
			if not session.tick_once(_command(0.0, 1.0) if i < 20 else _command(-0.2, 0.1)): break
		var saved := session.checkpoint()
		var expected := session.state_snapshot().to_byte_array()
		var tape := session.control_tape_snapshot()
		_check(session.tick == 32 and session.tick_once(_command()) and session.restore_checkpoint(saved)
			and session.state_snapshot().to_byte_array() == expected, "restore a mixed drive checkpoint")
		_check(session.replay(tape) and session.state_snapshot().to_byte_array() == expected,
			"replay preserves both belt phases")
		print("Névé body backend ", saved.solver_identity.backend_identity.backend)
	session.free()
