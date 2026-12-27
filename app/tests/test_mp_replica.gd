## MP-PUB-01b. Stock placement, interpolation and reliable discontinuities without a solver.
extends SceneTree

const Replica := preload("res://render/multiplayer/replica.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const AircraftData := preload("res://physics/aircraft_data.gd")
const M3 := preload("res://physics/math3d.gd")
const Frames := preload("res://render/frames.gd")
const Builder := preload("res://render/airplane.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")

var _checks := 0
var _failures := 0


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for id: String in [Catalog.DEFAULT_ID, "extra-300-electric"]:
		var replica := Replica.new()
		var data := AircraftData.load_file(Catalog.entry(id).data)
		_check(id + " rejects unapproved model", not replica.configure("xcell-60-research", data.model.cg_le))
		_check(id + " rejects invalid offset", not replica.configure(id, PackedFloat64Array([NAN, 0, 0])))
		_check(id + " builds", replica.configure(id, data.model.cg_le))
		if not replica.view.is_empty():
			root.add_child(replica)
			_exercise(replica, id, data.model.cg_le)
		replica.free()
	print("MP_REPLICA %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _sample(epoch: int, step: int, north: float, status := "active") -> Dictionary:
	return {epoch = epoch, tick = step * 12, capture_usec = epoch * 10_000_000 + step * 50_000,
		position = PackedFloat64Array([north, 4, -7]), attitude = M3.q_from_euler(PI / 2.0, 0, 0),
		rpm = 1500.0, surfaces = {aileron_right = 8.0, aileron_left = -7.0, elevator = 3.0, rudder = -4.0},
		status = status}


func _exercise(replica: Replica, id: String, cg_le: PackedFloat64Array) -> void:
	var view: Dictionary = replica.view
	var plane: Node3D = view.root
	var datum := Builder.datum(id)
	var offset := Vector3(cg_le[1], datum.y + cg_le[2], datum.x + cg_le[0])
	_check(id + " only one visual root", replica.get_child_count() == 1 and replica.get_child(0) == plane)
	replica.identify(42)
	_check(id + " number stays upright outside aircraft transform",
		replica.pilot_label.text == "#42" and replica.pilot_label.get_parent() == replica
		and replica.pilot_label.billboard == BaseMaterial3D.BILLBOARD_ENABLED)
	for kind: String in ["CollisionObject3D", "AudioStreamPlayer3D", "Camera3D", "Light3D"]:
		_check(id + " no " + kind, plane.find_children("*", kind, true, false).is_empty())
	var start := _sample(1, 0, 10.0)
	var next := _sample(1, 1, 12.0)
	next.attitude = M3.q_from_euler(PI / 2.0, 0, PI / 2.0)
	for i in 4:
		next.attitude[i] *= -1.0
	next.surfaces.elevator = 5.0
	_check(id + " hidden until baseline", not replica.visible and not replica.push(next))
	_check(id + " initial samples", replica.baseline(start) and replica.push(next) and replica.latest_status() == "active")
	start.position[0] = 99.0
	next.surfaces.elevator = 99.0
	replica.present(10_060_000, 0.01)
	_check(id + " startup keeps first detached datum", replica.visible and (plane.transform * offset).is_equal_approx(Vector3(4, 7, -10)))
	_check(id + " east heading", (-plane.basis.z).is_equal_approx(Vector3.RIGHT))
	_check(id + " signed shaft speed", is_equal_approx(view.propeller.rotation.z, PI / 2.0 * view.get("propeller_spin_sign", 1.0)))
	replica.present(10_275_000, 0.01)
	_check(id + " datum interpolated before model offset", (plane.transform * offset).is_equal_approx(Vector3(4, 7, -11)))
	_check(id + " shortest roll across opposite quaternion signs",
		plane.basis.is_equal_approx(Frames.attitude_to_render(PI / 2.0, 0, PI / 4.0)))
	var expected := Builder.build(id)
	var degrees := {aileron_right = 8.0, aileron_left = -7.0, elevator = 4.0, rudder = -4.0}
	Builder.apply_surfaces(expected, Surfaces.hinge_rotations_from_surfaces(degrees))
	_check(id + " same stock model and paint", view.model_manifest_sha256 == expected.model_manifest_sha256
		and view.get("livery", "") == expected.get("livery", "") and not view.has("custom_skin"))
	for role: String in degrees:
		var hinge: Node3D = plane.find_child(role + "_hinge", true, false)
		var local: Node3D = expected.root.find_child(role + "_hinge", true, false)
		_check(id + " local surface parity " + role, hinge != null and local != null and hinge.transform.is_equal_approx(local.transform))
	expected.root.free()
	_check(id + " drop repeated, out-of-order and foreign epoch",
		not replica.push(_sample(1, 1, 22)) and not replica.push(start) and not replica.push(_sample(2, 0, 2)))
	var invalid := _sample(1, 2, 40)
	invalid.attitude.fill(0)
	_check(id + " drop zero attitude", not replica.push(invalid))
	invalid = _sample(1, 2, 40)
	invalid.position[0] = INF
	_check(id + " drop nonfinite position", not replica.push(invalid))
	invalid = _sample(1, 2, 40)
	invalid.surfaces.elevator = NAN
	_check(id + " drop invalid surface", not replica.push(invalid))
	replica.present(10_500_000, 0.01)
	_check(id + " holds latest without extrapolation", not replica.stale and (plane.transform * offset).is_equal_approx(Vector3(4, 7, -12)))
	replica.present(10_550_000, 0.01)
	_check(id + " stale by capture age", replica.stale and replica.visible)
	replica.present(10_800_000, 0.01)
	_check(id + " halfway through fade interval", replica.visible and is_equal_approx(replica._fade, 0.5))
	replica.present(11_050_000, 0.01)
	_check(id + " vanishes on prolonged loss", not replica.visible)
	_check(id + " one terminal correction", replica.baseline(_sample(1, 2, 13, "held")) and not replica.push(_sample(1, 3, 15))
		and not replica.baseline(_sample(1, 3, 99, "held")) and replica.latest_status() == "held")
	var frozen: Basis = view.propeller.basis
	replica.present(19_000_000, 0.01)
	_check(id + " held stays live and frozen", not replica.stale and replica.visible and replica._fade == 0.0 and frozen == view.propeller.basis
		and (plane.transform * offset).is_equal_approx(Vector3(4, 7, -13)))
	_check(id + " reset baseline and loss gap", replica.baseline(_sample(2, 0, -30)) and replica.push(_sample(2, 4, -20))
		and not replica.baseline(_sample(1, 2, 33, "crashed")))
	replica.present(20_350_000, 0.01)
	_check(id + " no sweep on reset or wide gap", (plane.transform * offset).is_equal_approx(Vector3(4, 7, 30)))
	var tie := _sample(2, 5, -19)
	tie.attitude = M3.q_from_euler(PI / 2.0, 0, PI)
	_check(id + " half turn accepted as endpoint", replica.push(tie))
	replica.present(20_475_000, 0.01)
	_check(id + " ambiguous half turn held", plane.basis.is_equal_approx(Frames.attitude_to_render(PI / 2.0, 0, 0)))
	var accepted := true
	for step in range(6, 50):
		accepted = replica.push(_sample(2, step, step)) and accepted
	_check(id + " bounded history", accepted and replica._history.size() == Replica.HISTORY_LIMIT)
	_check(id + " terminal crash", replica.baseline(_sample(2, 50, 17, "crashed")) and not replica.push(_sample(2, 51, 20)))
	replica.present(40_000_000, 0.01)
	_check(id + " crash held without motion", replica.visible and not replica.stale and (plane.transform * offset).is_equal_approx(Vector3(4, 7, -17)))
	_check(id + " isolated loss plus jitter", replica.baseline(_sample(3, 0, 0)) and replica.push(_sample(3, 3, 3)))
	replica.present(30_325_000, 0.01)
	_check(id + " valid delayed bracket despite jitter", replica.display_usec == 30_075_000
		and replica.latest_usec() == 30_150_000 and (plane.transform * offset).is_equal_approx(Vector3(4, 7, -1.5)))
	var caught_up := _sample(4, 3, 3)
	caught_up.tick = 64
	_check(id + " simulated gap", replica.baseline(_sample(4, 0, 0)) and replica.push(caught_up))
	replica.present(40_325_000, 0.01)
	_check(id + " catch-up cannot hide a half turn", replica.display_usec == 40_000_000)
	var fast := _sample(5, 3, 3)
	fast.attitude = M3.q_from_euler(PI / 2.0, 0, PI * 0.6)
	_check(id + " large observed arc", replica.baseline(_sample(5, 0, 0)) and replica.push(fast))
	replica.present(50_325_000, 0.01)
	_check(id + " holds wider gaps with large rotations", replica.display_usec == 50_000_000)
	for ending: String in ["held", "crashed"]:
		var epoch := 6 if ending == "held" else 7
		var origin := epoch * 10_000_000
		_check(id + " terminal " + ending, replica.baseline(_sample(epoch, 0, 0))
			and replica.push(_sample(epoch, 1, 2)) and replica.baseline(_sample(epoch, 2, 4, ending)))
		_check(id + " no motion after " + ending, not replica.push(_sample(epoch, 3, 6)))
		replica.present(origin + 275_000, 0.01)
		_check(id + " reliable " + ending + " preserves delayed motion",
			replica.display_usec == origin + 25_000 and (plane.transform * offset).is_equal_approx(Vector3(4, 7, -1)))
		replica.present(origin + 325_000, 0.01)
		_check(id + " move up to " + ending, replica.display_usec == origin + 75_000
			and (plane.transform * offset).is_equal_approx(Vector3(4, 7, -3)))
		replica.present(origin + 350_000, 0.01)
		var terminal := plane.transform
		replica.present(origin + 2_000_000, 0.01)
		_check(id + " freeze at " + ending, not replica.stale and replica.visible and terminal == plane.transform
			and replica.display_usec == origin + 100_000 and (terminal * offset).is_equal_approx(Vector3(4, 7, -4)))
	_check(id + " final tick repeats latest pose", replica.baseline(_sample(8, 0, 0))
		and replica.push(_sample(8, 1, 2)) and replica.baseline(_sample(8, 1, 2, "crashed")))
	replica.present(80_275_000, 0.01)
	_check(id + " no early repeated endpoint", replica.display_usec == 80_025_000)
	_check(id + " reset before impact playout", replica.baseline(_sample(9, 0, -7, "held")))
	replica.present(90_000_000, 0.01)
	_check(id + " reset drops terminal history", (plane.transform * offset).is_equal_approx(Vector3(4, 7, 7)))
	# Four 20 Hz intervals. Vary one constraint at a time.
	for epoch in range(10, 15):
		var last := _sample(epoch, 4, 4.1 if epoch == 11 else 4.0)
		last.attitude = M3.q_from_euler(PI / 2.0, 0, deg_to_rad(2.1 if epoch == 12 else 1.8))
		if epoch == 13:
			last.tick += 1
		if epoch == 14:
			last.capture_usec += 1
		_check(id + " four intervals " + str(epoch), replica.baseline(_sample(epoch, 0, 0)) and replica.push(last))
		var origin := epoch * 10_000_000
		replica.present(origin + 350_000, 0.01)
		var allowed := epoch == 10
		_check(id + " four interval guard " + str(epoch), replica.display_usec == origin + (100_000 if allowed else 0)
			and (plane.transform * offset).is_equal_approx(Vector3(4, 7, -2 if allowed else 0)))
	_live_playback(replica, id, offset)


func _live_playback(replica: Replica, id: String, offset: Vector3) -> void:
	# An old hold tells us nothing about transit time on the next resume.
	_check(id + " retained hold", replica.baseline(_sample(15, 0, 0, "held"), 159_000_000))
	for epoch in [16, 17, 18]:
		var start: int = epoch * 10_000_000
		var age := 25_001 if epoch == 17 else 25_000
		var delay := 280_000 if epoch == 17 else 250_000
		_check(id + " live selection " + str(epoch),
			replica.baseline(_sample(epoch, 0, 0), start + age) and replica.delay_usec() == delay
			and replica.push(_sample(epoch, 1, 1)) and replica.push(_sample(epoch, 2, 2)))
		replica.present(start + delay + 52_083, 0.01)
		_check(id + " live capture at center of accepted step",
			replica.display_usec == start + 50_000 and replica.target_usec == replica.display_usec
			and (replica.view.root.transform * offset).is_equal_approx(Vector3(4, 7, -1)))
		replica.present(start + delay + 77_083, 0.01)
		_check(id + " live interpolation",
			replica.display_usec == start + 75_000 and (replica.view.root.transform * offset).is_equal_approx(Vector3(4, 7, -1.5)))
		_check(id + " terminal keeps live buffer",
			replica.baseline(_sample(epoch, 2, 2, "held"), start + 500_000) and replica.delay_usec() == delay)
		replica.present(start + delay + 92_000, 0.01)
		_check(id + " terminal approaches on time", replica.display_usec == start + 91_000)
		replica.present(start + delay + 100_000, 0.01)
		_check(id + " terminal exact at deadline", replica.display_usec == start + 100_000 and not replica.stale)
