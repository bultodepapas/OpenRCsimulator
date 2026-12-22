## Sendero ESC response on the club tabletop and isolated torque checks.
extends SceneTree

const Field := preload("res://data/field_loader.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")
const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Session := preload("res://sim/ground_vehicle/session.gd")
const NEUTRAL := {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}
const DT := 1.0 / 240.0

var failures := 0
var checks := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)


func _initialize() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Data.SENDERO_PATH))
	for key in Data.ESC_FIELDS:
		var invalid := source.duplicate(true)
		invalid.parameters.erase(key)
		_check(not Data.validate(invalid).ok, "reject missing " + key)
		invalid = source.duplicate(true)
		invalid.parameters[key].value = 0.0
		_check(not Data.validate(invalid).ok, "reject zero " + key)
	source.parameters.esc_drag_brake_fraction.value = 1.01
	_check(not Data.validate(source).ok, "reject brake above capacity")
	var session := Session.new()
	var ready := session.prepare_airfield(Field.load_from(), {}, {}, "sendero-318")
	_check(ready, "load crawler on airfield")
	if ready:
		_motor(session.model_snapshot())
		_track(session)
	session.free()
	print("RCV crawler drive: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _flat(_n: float, _e: float) -> Dictionary:
	return {"height_m": 0.0, "normal_ned": PackedFloat64Array([0.0, 0.0, -1.0]),
		"mu": 0.85, "rolling": 0.025, "surface_id": "asphalt"}


func _motor(model: Dictionary) -> void:
	var start: PackedFloat64Array = Vehicle.initialize(model, _flat, 0.0, 0.0).state
	var free := start.duplicate()
	free[2] -= 1.0
	for direction in [1.0, -1.0]:
		var command := NEUTRAL.duplicate()
		command.reverse = direction < 0.0
		for i in 4:
			free[Vehicle.WHEEL_SPIN + i] = 0.0
		command.throttle = 0.01
		var crawl: Dictionary = Vehicle.begin_tick(free, model, command, DT, _flat).controls
		_check(crawl.brake > 0.7 and crawl.brake < model.esc_drag_brake_fraction,
			"ease out of neutral in either direction")
		command.throttle = 0.4
		var derated: Dictionary = Vehicle.begin_tick(free, model, command, DT, _flat).controls
		command.throttle = 0.8
		var healthy: Dictionary = Vehicle.begin_tick(free, model, command, DT, _flat).controls
		_check(derated.throttle < healthy.throttle and healthy.throttle < 1.0,
			"reduced throttle still reduces stall torque")
		command.throttle = 0.35
		for i in 4:
			free[Vehicle.WHEEL_SPIN + i] = direction * 32.0
		var sample := Vehicle.telemetry(free, model, _flat, command)
		for torque in sample.wheel_brake_torque_n_m:
			_check(torque * direction < 0.0, "overrun brake opposes spin")
		command.brake = 1.0
		_check(Vehicle.begin_tick(free, model, command, DT, _flat).controls.brake == 1.0,
			"preserve stronger manual brake")
	for i in 4:
		start[Vehicle.WHEEL_SPIN + i] = 1.7 / model.tire_radius_m
	start[Vehicle.VEL] = 1.7
	var command := NEUTRAL.duplicate()
	command.throttle = 0.55
	var travel: Array[float] = []
	for subdivisions in [1, 2, 4]:
		var x := start.duplicate()
		for i in 48 * subdivisions:
			x = Vehicle.step(x, model, command, DT / subdivisions, _flat)
		travel.append(x[0])
		_check(x[Vehicle.VEL] > 1.1 and x[Vehicle.VEL] < 1.5, "settle to partial throttle")
	_check(absf(travel[0] - travel[2]) < 0.001 and absf(travel[1] - travel[2]) < 0.001,
		"overrun travel agrees within 1 mm under timestep refinement")


func _track(session: Session) -> void:
	for release in [true, false]:
		var ready := session.reset("track_start") and session.tick_once(NEUTRAL) and session.resume()
		_check(ready, "start club circuit")
		if not ready:
			return
		var start := session.state_snapshot()
		var command := NEUTRAL.duplicate()
		command.throttle = 0.72 if release else 0.55
		var peak_n := start[0]
		var peak_v := 0.0
		var rise := 0.0
		for i in (1200 if release else 1680):
			if release and i == 500:
				command.throttle = 0.0
			if not session.tick_once(command):
				_check(false, "complete tabletop drive")
				return
			var x := session.state_snapshot()
			peak_n = maxf(peak_n, x[0])
			peak_v = maxf(peak_v, x[Vehicle.VEL])
			rise = maxf(rise, start[2] - x[2])
		var end := session.state_snapshot()
		if not release:
			_check(rise > 0.45 and end[0] - start[0] > 4.0 and peak_v < 1.8,
				"clear tabletop without runaway descent at 55 percent")
			continue
		_check(start[2] - end[2] > 0.2 and peak_n - end[0] < 0.02 and absf(end[Vehicle.VEL]) < 0.01,
			"settle and hold on the uphill face")
		var tape := session.control_tape_snapshot()
		_check(tape[0] == 0.72 and tape[-2] == 0.0 and session.replay(tape)
			and session.state_snapshot().to_byte_array() == end.to_byte_array(), "replay driver inputs exactly")
		var loose := session.model_snapshot()
		loose.tire_friction_scale *= 0.15
		var slip := end.duplicate()
		for i in 96:
			slip = Vehicle.step(slip, loose, NEUTRAL, DT, session._road)
		_check(slip[0] < end[0] - 0.1, "insufficient traction still allows sliding")
		_check(session.tick_once(NEUTRAL) and session.resume(), "resume after replay")
		command.throttle = 0.17
		for i in 480:
			if not session.tick_once(command):
				_check(false, "restart under load")
				return
		_check(session.state_snapshot()[0] > end[0] + 0.06, "light throttle pulls uphill")
