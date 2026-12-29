## RCV-53. A synthetic driver follows the marked bridge route with the production
## pad sampler. Uses accepted poses for feedback and never edits the vehicle.
extends SceneTree

const Field := preload("res://data/field_loader.gd")
const Session := preload("res://sim/ground_vehicle/session.gd")
const Controls := preload("res://input/ground_vehicle_input.gd")
const Trail := preload("res://vehicles/ground/precision_trail.gd")

var car := Session.new()
var pad := Controls.new()
var trail := Trail.new()
var start: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(trail)
	var ok := drive()
	if not ok:
		printerr("Route incomplete at stage %d, tick %d. %s %s" % [trail.stage, car.tick, car.load_error, car.fault_reason])
	trail.free()
	car.free()
	quit(0 if ok else 1)


func drive() -> bool:
	if not car.prepare_airfield(Field.load_from(), {}, {}, "neve-360") or not car.reset(Trail.SPAWN):
		return false
	print("Route backend ", car._prepared_backend_identity.backend, " body ", car._prepared_body_backend_identity.backend)
	var course := car.course_snapshot()
	for spawn: Dictionary in course.spawns:
		if spawn.id == Trail.SPAWN:
			start = spawn
	if not trail.setup(course, car.environment.road) or not car.tick_once(sample(0, 0, 0)) or not car.resume():
		return false
	car.tick_advanced.connect(func(tick: int, _time: float, state: PackedFloat64Array, tele: Dictionary):
		trail.observe(tick, state, tele, car.sim.inputs[2]))
	var controls := {}
	for i in 40 * Session.FIXED_HZ:
		var stage := trail.stage
		if i % 4 == 0:
			controls = steer(car.state_snapshot())
		if not car.tick_once(controls) or car.tick != i + 1:
			return false
		if trail.stage != stage or car.tick % Session.FIXED_HZ == 0:
			var x := car.state_snapshot()
			var p := position_on_course(x)
			print("tick %d stage %d along %.3f across %.3f yaw %.1f speed %.3f" % [
				car.tick, trail.stage, p.x, p.y, rad_to_deg(heading(x)), x[3]])
		if trail.stage == Trail.Stage.COMPLETE:
			break
	if trail.stage != Trail.Stage.COMPLETE:
		return false
	var end := car.state_snapshot().to_byte_array()
	var clean := car.run_valid and trail.clean_gates == 4 and trail.recoveries == 0
	var exact := car.replay(car.control_tape_snapshot()) and end == car.state_snapshot().to_byte_array()
	print("Bridge route %.3f s · clean %d/4 · stop error %.3f m · recoveries %d · replay %s" % [
		trail.elapsed_ticks * Session.DT, trail.clean_gates, trail.stop_error_m, trail.recoveries, exact])
	return clean and exact


func position_on_course(x: PackedFloat64Array) -> Vector2:
	return Vector2(x[0] - start.north_m, x[1] - start.east_m).rotated(-float(start.heading_rad))


func heading(x: PackedFloat64Array) -> float:
	var yaw := atan2(2.0 * (x[6] * x[9] + x[7] * x[8]), 1.0 - 2.0 * (x[8] * x[8] + x[9] * x[9]))
	return wrapf(yaw - float(start.heading_rad), -PI, PI)


func sample(throttle: float, steering: float, brake: float) -> Dictionary:
	var controls := pad.sample({}, {"connected": true, "device_id": 0, "left_x": steering,
		"reverse": throttle < 0.0, "right_trigger": absf(throttle), "left_trigger": brake})
	Controls.apply_direction(controls, car.forward_speed_m_per_s(), false)
	return controls


# Look ahead to the centre of the next gate. Cut throttle during the two
# low-speed pivots and hold the brake on the slope before the final crossing.
func steer(x: PackedFloat64Array) -> Dictionary:
	var stage := trail.stage
	var offset: Vector2 = Trail.GOALS[stage] - position_on_course(x)
	if stage == Trail.Stage.STOP and offset.x < 0.08:
		return sample(0, 0, 1)
	var target := PI / 2 if stage <= Trail.Stage.REVERSE else atan2(offset.y, maxf(offset.x, 0.38))
	var error := wrapf(target - heading(x), -PI, PI)
	var lead := error - 0.065 * x[12]
	var turn := signf(lead) * minf(0.78, 0.21 + absf(lead) * 1.3) if absf(lead) > 0.015 else 0.0
	if stage == Trail.Stage.PIVOT or absf(error) > deg_to_rad(35.0):
		return sample(0, turn, 0)
	if stage == Trail.Stage.REVERSE:
		return sample(-0.23, turn, 0)
	return sample(0.38 if stage <= Trail.Stage.RIGHT else 0.44, turn, 0)
