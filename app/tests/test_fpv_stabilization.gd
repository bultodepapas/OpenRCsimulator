## CAM-FPV-04b: known world orientations and three independent servo stops.
extends SceneTree

const Servo := preload("res://render/camera/fpv_stabilization.gd")
const Controls := preload("res://render/camera/fpv_mount_controls.gd")
const Gimbal := preload("res://render/camera/fpv_gimbal.gd")
const DT := 1.0 / 240.0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL stabilized FPV ", label)


func _deg_error(a: Basis, b: Basis) -> float:
	return rad_to_deg(a.get_rotation_quaternion().angle_to(b.get_rotation_quaternion()))


func _turn(lock: bool, render_hz: int) -> Array[Basis]:
	var servo := Servo.new(lock)
	var aim := Gimbal.new(Vector2(12, 8))
	var records: Array[Basis] = []
	var accepted := 0
	for frame in range(1, render_hz + 1):
		var clock := float(frame * 240) / float(render_hz)
		while accepted < floori(clock):
			accepted += 1
			var yaw := deg_to_rad(45.0 * clampf(float(accepted - 1) / 120.0, 0.0, 1.0))
			var base := Basis(Vector3.DOWN, yaw)
			servo.accept(accepted, accepted * DT, DT, base.get_rotation_quaternion(), Basis.IDENTITY, aim)
			records.append(base * servo.orientation(1.0))
		servo.orientation(clock - floor(clock))
	return records


func _settle_and_saturate() -> void:
	var aim := Gimbal.new(Vector2(12, 8))
	var servo := Servo.new(false)
	var head := Basis(Vector3.DOWN, 0.65)
	var body := head * Basis(Vector3.RIGHT, 0.16) * Basis(Vector3.FORWARD, -0.47)
	var mount := Basis(Vector3.RIGHT, deg_to_rad(40))
	var q := body.get_rotation_quaternion()
	var first := Vector3.ZERO
	for tick in range(1, 241):
		servo.accept(tick, tick * DT, DT, q, mount, aim)
		if tick == 1:
			first = servo.status().achieved_deg
	_check(first.abs().x <= 100.01 * DT and first.abs().y <= 85.01 * DT and first.abs().z <= 120.01 * DT,
		"each joint uses its own angular-speed bound on the first accepted tick")
	_check(_deg_error(body * mount * servo.orientation(1), head) < 0.1 and float(servo.status().error_deg) < 0.1,
		"a banked, pitched craft with an uptilted camera achieves world level at its own heading")
	aim.aim_by(Vector2(8, -4))
	aim.seal_input_after(240)
	for tick in range(241, 337):
		servo.accept(tick, tick * DT, DT, q, mount, aim)
	var manual := head * Basis(Vector3.DOWN, deg_to_rad(8)) * Basis(Vector3.RIGHT, deg_to_rad(-4))
	_check(_deg_error(body * mount * servo.orientation(1), manual) < 0.1, "manual offsets are relative to the stabilized heading")
	aim.recenter()
	aim.seal_input_after(336)
	var inverted := Basis(Vector3.FORWARD, PI)
	for tick in range(337, 697):
		servo.accept(tick, tick * DT, DT, inverted.get_rotation_quaternion(), Basis.IDENTITY, aim)
	var status := servo.status()
	_check(absf(absf(status.achieved_deg.z) - 55.0) < 0.01 and status.limited.z == 1
		and absf(float(status.error_deg) - 125.0) < 0.1, "inversion reaches the physical roll stop and reports 125 degrees of residual bank")


func _cuts_and_invalid() -> void:
	var aim := Gimbal.new(Vector2(12, 8))
	var servo := Servo.new(false)
	var vertical := Basis(Vector3.RIGHT, PI / 2).get_rotation_quaternion()
	servo.accept(1, DT, DT, vertical, Basis.IDENTITY, aim)
	_check(not is_finite(servo.status().heading_rad), "a vertical initial nose has no fabricated heading")
	aim.aim_by(Vector2(12, 0))
	aim.seal_input_after(1)
	_check(not servo.accept(2, 2 * DT, DT, Quaternion(0, 0, 0, 0), Basis.IDENTITY, aim)
		and aim.status().achieved_deg == Vector2.ZERO, "an invalid accepted attitude cannot consume pending input")
	servo.accept(2, 2 * DT, DT, Quaternion.IDENTITY, Basis.IDENTITY, aim)
	_check(is_zero_approx(servo.status().heading_rad) and aim.status().achieved_deg.x > 0, "a measured zero heading admits the queued input")
	servo.accept(3, 3 * DT, DT, vertical, Basis.IDENTITY, aim)
	_check(is_zero_approx(servo.status().heading_rad) and not servo.status().heading_observed, "at vertical the established heading stays frozen")
	servo.hold()
	var before := servo.orientation(1)
	_check(servo.orientation(0) == before, "hold collapses the draw bracket without rotating the joints")
	_check(not servo.accept(3, 3 * DT, DT, Quaternion.IDENTITY, Basis.IDENTITY, aim) and servo.orientation(1) == before,
		"repeated accepted ticks cannot reapply motion")
	servo.accept(8, 8 * DT, DT, Quaternion.IDENTITY, Basis.IDENTITY, aim)
	_check(servo.orientation(1) == before and not is_finite(servo.status().heading_rad), "gap invalidates the heading and holds the attained endpoints")
	var two := Controls.new(Vector2(12, 8))
	two.set_onboard(true)
	two.configure({camera_vehicle_gimbal_mode = "stabilized_lock"})
	_check(two.mode == "manual" and two.joints == null, "a two-axis installation never acquires the three-axis preset")


func _run() -> void:
	var follow := _turn(false, 30)
	var lock := _turn(true, 30)
	_check(follow == _turn(false, 60) and follow == _turn(false, 144) and lock == _turn(true, 60) and lock == _turn(true, 144),
		"identical accepted turns have identical optical brackets at 30/60/144 draw Hz")
	_check(_deg_error(follow.back(), Basis(Vector3.DOWN, PI / 4)) < 0.1 and _deg_error(lock.back(), Basis.IDENTITY) < 0.1,
		"forty-five degree vehicle turn separates yaw-follow from world-yaw lock")
	_settle_and_saturate()
	_cuts_and_invalid()
	print("FPV stabilization: %d failed" % _failed)
	quit(1 if _failed else 0)
