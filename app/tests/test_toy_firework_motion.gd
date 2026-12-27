## Display physics on the accepted clock. No viewport, receiver or rendering dependency.
extends SceneTree

const Kit := preload("res://render/toy_fireworks.gd")
const Reference := preload("res://render/toy_firework_motion.gd")
const Policy := preload("res://render/lighting/lighting_policy.gd")
const Stik := "jensen-das-ugly-stik-60"

var checks := 0
var failures := 0
var rack := Node3D.new()
var field := Node3D.new()
var kit := Kit.new()
var results := []
var worst_gap := 0.0
var worst_time := 0.0
var worst_twist := 0.0
var native := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", message)
		failures += 1


func _run() -> void:
	root.add_child(field)
	field.add_child(rack)
	kit.setup(Stik, "both", rack, "cat")
	kit.shot_finished.connect(func(gen: int, id: int, result: String, time: float, point: Vector3) -> void:
		results.append([gen, id, result, time, point]))
	# A research build may be exercised in this isolated test without installing
	# or admitting it as the aircraft backend.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--extension="):
			var descriptor := arg.trim_prefix("--extension=")
			_check(GDExtensionManager.load_extension(descriptor) == OK, "load research library")
	if not ClassDB.class_exists(&"OpenRCNativeFireworkMotion"):
		preload("res://sim/native_stage.gd").library_status(true)
	native = ClassDB.class_exists(&"OpenRCNativeFireworkMotion")
	if "--require-native" in OS.get_cmdline_user_args():
		_check(native, "native firework motion is required")
	var old := Policy.show_vfx
	Policy.show_vfx = false
	_parity()
	_flights()
	_vertical()
	_rack_and_events()
	Policy.show_vfx = old
	kit.reset()
	kit.release(field, true, 33.0, Vector3.ZERO)
	field.free()
	_check(results.back()[2] == "exit", "Home closes airborne shots")
	print("Motion native=%s max gap %.6f m, time spread %.8f s, extra roll %.4f deg" % [
		native, worst_gap, worst_time, worst_twist])
	print("Firework motion: %d checks, %d failed" % [checks, failures])
	quit(int(failures > 0))


func _flat(_x: float, _z: float, _t: float) -> float:
	return 0.0


func _parity() -> void:
	for rocket: bool in [false, true]:
		kit.release(field, rocket, 0.0, Vector3(2, 3, -15), Vector3(-7, 0.1, 4))
		var toy := kit._active[0]
		var ref := Reference.new()
		ref.configure(toy.velocity, toy.wind, toy.boost, toy.drag, toy.burn_s)
		_check((toy.motion.get_class() == "OpenRCNativeFireworkMotion") == native, "backend actually selected")
		var discrepancy := 0.0
		for i in range(0, 5 * 240 + 1):
			var t := i / 240.0
			discrepancy = maxf(discrepancy, toy.path(t).distance_to(ref.position_at(t)))
			discrepancy = maxf(discrepancy, ref.velocity_at(t).distance_to(toy.motion.velocity_at(t)))
		_check(discrepancy < 0.00005, "every tick matches the reference within 50 microunits")
		var v: Vector3 = toy.motion.velocity_at(0.4)
		_check(v.distance_to(toy.motion.velocity_at(0.4 - 0.000001)) < 0.0001
			and v.distance_to(toy.motion.velocity_at(0.4 + 0.000001)) < 0.0001, "continuous at burnout")
		_check(rocket == (v.z < -25.0), "only rockets accelerate off the rail")
		kit.reset()


func _flights() -> void:
	rack.position.y = 30.0
	for angle: int in [0, 45, 90, 135, 180]:
		rack.rotation.z = deg_to_rad(angle)
		for wind in [-8.0, 0.0, 8.0]:
			var first_time := INF
			for hz: int in [20, 30, 60, 120, 240, 1]:
				kit.use_native = hz != 30
				var clock := 1023.75
				kit.release(field, true, clock, Vector3.FORWARD * 15, Vector3.RIGHT * wind)
				var toy := kit._active[0]
				var before := toy.body.global_basis.orthonormalized()
				var pose := kit._toys[2].global_transform
				_check(toy.body.global_transform.is_equal_approx(pose), "same release pose")
				for i in range(1, 4 * hz + 1):
					kit.present(clock + float(i) / hz, _flat, {}, false, 0.0)
					if i == 1:
						var frame := toy.body.global_basis.orthonormalized()
						var transported := Quaternion(-before.z, -frame.z) * before.y
						worst_twist = maxf(worst_twist, rad_to_deg(frame.y.angle_to(transported)))
					if not toy.body.visible:
						break
				_check(not toy.body.visible and toy.closed and results.back()[1] == toy.shot_id, "one contact")
				if is_inf(first_time):
					first_time = toy.burst_s
				worst_time = maxf(worst_time, absf(first_time - toy.burst_s))
				var surface := toy.body.global_position.y + toy.hit_offset.y - toy.hit_radius
				_check(absf(surface) < 0.0002 and toy.impact_position.y == 0.0, "support and burst agree")
				if angle == 0:
					_check(signf(toy.body.position.x) == signf(wind), "crosswind reversal")
					var lowest := INF
					for vertex in toy.body.mesh.get_faces():
						lowest = minf(lowest, (toy.body.global_transform * vertex).y)
					worst_gap = maxf(worst_gap, absf(lowest))
				var n := results.size()
				kit.reset()
				_check(results.size() == n, "no duplicate terminal event after contact")
	_check(worst_twist < 2.0, "first frame retains bank through inversion")
	_check(worst_time < 0.00002, "render rate, stall and backend independent")
	_check(worst_gap < 0.005, "level Stik mesh within 5 mm of ground")
	kit.use_native = true


func _vertical() -> void:
	rack.rotation = Vector3(PI / 2, 0, 0)
	kit.release(field, false, 0.0, Vector3.UP * 4.0 + rack.basis.y * 1.5)
	var toy := kit._active[0]
	var right := toy.body.basis.x.normalized()
	for t: float in [0.1, 0.39, 0.392, 0.45, 0.8]:
		kit.present(t, _flat, {}, false, 0.0)
		_check(toy.body.basis.is_finite() and toy.body.basis.x.normalized().dot(right) > 0.999,
			"stable right axis at a vertical reversal")
	kit.reset()


func _rack_and_events() -> void:
	rack.rotation = Vector3.ZERO
	var state := PackedFloat64Array([0, 0, -30, 15, 0, 0, 1, 0, 0, 0, 2, 0, 0])
	var before := state.duplicate()
	kit.release_from_rack(field, false, 3.0, 30.0, state, Vector3.ZERO)
	var toy := kit._active[0]
	var expected := Vector3.FORWARD * 15.0 + Vector3.DOWN * 1.5 + (Vector3.FORWARD * 2.0).cross(toy.global_position - rack.position)
	_check(toy.velocity.is_equal_approx(expected) and state == before, "rack rotation without carrier writes")
	var gen := toy.generation
	var id := toy.shot_id
	kit.reset()
	_check(results.back()[2] == "reset", "reset recorded")
	kit.release(field, false, 5.0, Vector3.ZERO)
	_check(kit._active[0].generation > gen and kit._active[0].shot_id > id, "release identity across reset")
	kit.retire()
	_check(results.back()[2] == "crash", "crash recorded")
	rack.position.y = 5000.0
	kit.release(field, true, 8.0, Vector3.ZERO)
	kit.present(29.0, _flat, {}, false, 0.0)
	_check(kit._active.is_empty() and results.back()[2] == "expired" and results.back()[3] == 28.0,
		"expiry on the flight clock")
