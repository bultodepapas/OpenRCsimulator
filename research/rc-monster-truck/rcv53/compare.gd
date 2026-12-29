## RCV-53. Scripted controller comparison on the default runway and dirt tabletop.
## A successful run checks integration, entry conditions and replay. Handling
## measurements are observations for review, not acceptance thresholds.
extends SceneTree

const Field := preload("res://data/field_loader.gd")
const Session := preload("res://sim/ground_vehicle/session.gd")
const Controls := preload("res://input/ground_vehicle_input.gd")
const RATE := 240.0
const TRACKED := "neve-360"
const NITRO := "monster-car-2"

var car := Session.new()
var pad := Controls.new()
var vehicle := ""
var errors := 0


func _initialize() -> void:
	for id: String in [TRACKED, "sendero-318", "mt8-bisonte", NITRO]:
		vehicle = id
		if not car.prepare_airfield(Field.load_from(), {}, {}, id):
			fail(car.load_error)
			continue
		print(id, " backend ", car._prepared_backend_identity.backend, " body ", car._prepared_body_backend_identity.backend)
		turn(1.0, 0.0, 60)
		turn(1.0, 1.0, 60)
		if id != NITRO:
			turn(1.0, -1.0, 60)
		stop(1.0)
		stop(0.0)
		if id in [TRACKED, "sendero-318"]:
			hill(0.72, 0.20, 0.0)
			hill(0.72, 0.20, 1.0)
			for raw: float in [0.05, 0.10, 0.15, 0.25, 0.50, 1.0]:
				crawl(raw)
		if id == TRACKED:
			for raw: float in [0.15, 0.20, 0.25, 0.30, 0.50, 0.75, 1.0]:
				turn(raw, 0.0, 120)
			for ticks: int in [12, 24, 36, 48, 72, 96]:
				turn(1.0, 0.0, ticks)
			for speed: float in [0.0, 1.5, 2.2]:
				for rt: float in [0.0, 0.4, 0.7, 1.0]:
					swerve(speed, rt)
			swerve(0.0, 1.0, -1.0)
			for rise: float in [0.10, 0.20, 0.30]:
				if rise != 0.20:
					hill(0.72, rise, 1.0)
				hill(1.0, rise, 1.0)
			hill(0.72, 0.20, 1.0, -0.5)
	car.free()
	print("Comparison complete with ", errors, " errors")
	quit(1 if errors else 0)


func fail(message: String) -> void:
	if errors == 0:
		printerr("FAIL ", vehicle, " ", message)
	errors += 1


## Negative RT means hold the reverse button with the given trigger magnitude.
func sample(rt: float, lx: float, lt: float) -> Dictionary:
	var controls := pad.sample({}, {"connected": true, "device_id": 0, "left_x": lx,
		"reverse": rt < 0.0, "right_trigger": absf(rt), "left_trigger": lt})
	Controls.apply_direction(controls, car.forward_speed_m_per_s(), vehicle == NITRO)
	return controls


func step(rt := 0.0, lx := 0.0, lt := 0.0) -> PackedFloat64Array:
	if not car.tick_once(sample(rt, lx, lt)):
		fail(car.fault_reason)
	return car.state_snapshot()


func start(speed := 0.0, spawn := "start") -> PackedFloat64Array:
	pad.reset()
	if not car.reset(spawn) or not car.tick_once(sample(0.0, 0.0, 0.0)) or not car.resume():
		fail("start " + car.load_error)
	var x := car.state_snapshot()
	for i in 1200:
		if absf(x[3]) >= absf(speed):
			return x
		x = step(signf(speed))
	fail("entry speed missed")
	return x


func heading(x: PackedFloat64Array) -> float:
	return atan2(2.0 * (x[6] * x[9] + x[7] * x[8]), 1.0 - 2.0 * (x[8] * x[8] + x[9] * x[9]))


func distance(x: PackedFloat64Array, y: PackedFloat64Array) -> float:
	return sqrt((x[0] - y[0]) ** 2 + (x[1] - y[1]) ** 2)


func check_replay(final: PackedFloat64Array) -> void:
	var tape := car.control_tape_snapshot()
	var exact := car.replay(tape) and car.state_snapshot().to_byte_array() == final.to_byte_array()
	print(vehicle, " replay ", exact, " ticks ", tape.size() / 4)
	if not exact:
		fail("replay mismatch")


func turn(lx: float, rt: float, ticks: int) -> void:
	var x := start(1.5 * signf(rt))
	var y := x
	var yaw := 0.0
	var peak := 0.0
	for j in ticks:
		var z := step(rt, lx)
		yaw += wrapf(heading(z) - heading(y), -PI, PI)
		y = z
		peak = maxf(peak, absf(y[12]))
	var end := y
	var after := 0.0
	for j in 120:
		var z := step()
		after += wrapf(heading(z) - heading(end), -PI, PI)
		end = z
	print("%s turn lx %.2f rt %.2f %d ticks v0 %.4f v1 %.4f yaw %.3f after %.3f total %.3f peak %.3f d %.5f spin %.3f %.3f" % [
		vehicle, lx, rt, ticks, x[3], y[3], rad_to_deg(yaw), rad_to_deg(after),
		rad_to_deg(yaw + after), rad_to_deg(peak), distance(x, end), y[21], y[22]])
	if ticks == 60 and rt == 1.0:
		check_replay(end)


func stop(brake: float) -> void:
	var x := start(2.0)
	var approach := car.tick / RATE
	var y := x
	var far := 0.0
	var last := 0
	for j in 480:
		y = step(0.0, 0.0, brake)
		far = maxf(far, distance(x, y))
		if absf(y[3]) > 0.05:
			last = j + 1
	print("%s stop %.1f t %.4f v0 %.4f far %.5f final_v %.5f last_moving %.4f" % [
		vehicle, brake, approach, x[3], far, y[3], last / RATE])


func crawl(raw: float) -> void:
	var x := start()
	var y := x
	for j in 480:
		y = step(raw)
	print("%s throttle %.2f v %.6f d %.5f spin %.5f" % [vehicle, raw, y[3], distance(x, y), y[21]])


func swerve(speed: float, rt: float, lx := 1.0) -> void:
	var x := start(speed)
	var y := x
	var yaw := 0.0
	var values := []
	var first := -1
	for j in 360:
		var z := step(rt, lx)
		yaw += rad_to_deg(wrapf(heading(z) - heading(y), -PI, PI))
		y = z
		if first == -1 and absf(yaw) >= 10.0:
			first = j + 1
		if j in [59, 119, 239, 359]:
			values.append("%.3f|%.3f|%.3f" % [yaw, y[3], distance(x, y)])
		if speed == 0.0 and rt == 1.0 and j in [59, 119, 179, 218]:
			report("held%d" % (j + 1), x, y)
	print("swerve ", speed, " rt ", rt, " lx ", lx, " first10 ", first, " yaw|v|d ", values)


## Grade at the chassis plan position, not the mean of the four patch normals.
func report(tag: String, x: PackedFloat64Array, y: PackedFloat64Array) -> void:
	var up := 1.0 - 2.0 * (y[7] * y[7] + y[8] * y[8])
	var tele := car.telemetry_snapshot()
	var road: Dictionary = car.environment.road.call(y[0], y[1])
	var grade := rad_to_deg(acos(clampf(-road.normal_ned[2], -1.0, 1.0)))
	var brake: PackedFloat64Array = tele.wheel_brake_torque_n_m
	var force: PackedFloat64Array = tele.wheel_longitudinal_force_n
	print("%s n %.3f e %.3f h %.3f yaw %.2f grade %.2f up %.3f v %.4f spin %.3f %.3f %s %s brakeNm %.4f %.4f forceN %.3f %.3f" % [
		tag, y[0] - x[0], y[1] - x[1], x[2] - y[2], rad_to_deg(heading(y)), grade, up, y[3],
		y[21], y[22], str(tele.wheel_in_contact), tele.damage.stage, brake[0] + brake[2],
		brake[1] + brake[3], force[0] + force[2], force[1] + force[3]])


func hill(rt: float, threshold: float, brake: float, correction := 0.0) -> void:
	var x := start(0.0, "track_start")
	var y := x
	while x[2] - y[2] < threshold and car.tick < 1200:
		y = step(rt)
		if errors > 0:
			return
	if x[2] - y[2] < threshold:
		fail("rise missed")
		return
	print(vehicle, " approach ", rt, " threshold ", threshold, " ticks ", car.tick,
		" brake ", brake, " correction ", correction)
	report("request", x, y)
	for j in 480:
		y = step(0.0, 0.0, brake)
		if j in [47, 95, 239, 479]:
			report("brake%d" % (j + 1), x, y)
	var blocked := 0
	var rise := -INF
	var bump := -INF
	var droop := INF
	for j in 960:
		y = step(rt, correction if j < 120 else 0.0)
		rise = maxf(rise, x[2] - y[2])
		for k in 4:
			bump = maxf(bump, y[13 + k])
			droop = minf(droop, y[13 + k])
		if j in [47, 95, 239, 479, 959]:
			report("resume%d" % (j + 1), x, y)
	var tape := car.control_tape_snapshot()
	for j in 960:
		if tape[tape.size() - (960 - j) * 4 + 2] > 0.0:
			blocked += 1
	print("blocked ", blocked, " max_h ", rise, " bump ", bump, " droop ", droop)
	check_replay(y)
