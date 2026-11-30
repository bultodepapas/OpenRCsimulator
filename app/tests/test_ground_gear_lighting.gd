extends SceneTree
## Exercise the real ground-gear observer and NightKit update without a physics flight.

const GroundGear := preload("res://render/ground_gear.gd")
const Lights := preload("res://render/world/aircraft_lights.gd")

class TestSimulation extends Node:
	signal stepped(tick, time, state, loads, inputs, aux)
	var tick := 0

class TestSession extends Node:
	var sim := TestSimulation.new()
	var aircraft := {"ok": true, "model": {"landing_gear": {}}}
	var retractable := false
	var extension := 0.0

	func wheel_count() -> int:
		return 0

	func gear_is_retractable() -> bool:
		return retractable

	func gear_state() -> Dictionary:
		return {"extension": extension}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var session := TestSession.new()
	root.add_child(session)
	session.add_child(session.sim)
	var aircraft := Node3D.new()
	root.add_child(aircraft)
	var host := Node3D.new()
	host.name = "MovingHost"
	aircraft.add_child(host)
	var kit := Node3D.new()
	kit.name = "NightKit"
	kit.set_meta("dynamic", true)
	aircraft.add_child(kit)
	var nav := Node3D.new()
	nav.name = "nav_left"
	nav.set_meta("follow", NodePath("MovingHost"))
	nav.set_meta("follow_transform", true)
	nav.set_meta("follow_transform_offset", Transform3D.IDENTITY)
	kit.add_child(nav)
	var lamp := Node3D.new()
	lamp.name = "landing_lamp"
	lamp.set_meta("gear_gated", true)
	kit.add_child(lamp)
	_check("fixture binds the real light groups", Lights.bind_groups(kit, {"navigation": [nav], "landing": [lamp]}))
	Lights.set_mode(kit, "all")
	var observer := GroundGear.attach({"root": aircraft}, session)
	observer.set_process(false)

	host.transform = Transform3D(Basis.from_euler(Vector3(0.2, 0.4, -0.1)), Vector3(1, 2, 3))
	observer._process(0.0)
	_check("a valid gearless aircraft follows the moving host", nav.transform.is_equal_approx(host.transform))
	_check("a gearless aircraft keeps gear-gated lamps closed", not lamp.visible and not bool(lamp.get_meta("gate_open", true)))
	host.position.x += 0.7
	observer._process(0.0)
	_check("a held simulation tick still follows a changed displayed pose", nav.transform.is_equal_approx(host.transform) and session.sim.tick == 0)

	var old_nav := nav.transform
	host.position.z += 1.0
	lamp.set_meta("gate_open", true)
	lamp.visible = true
	session.aircraft["ok"] = false
	observer._process(0.0)
	_check("invalid aircraft leave host and gate untouched", nav.transform.is_equal_approx(old_nav)
		and bool(lamp.get_meta("gate_open", false)) and lamp.visible)

	session.aircraft["ok"] = true
	session.aircraft.model.landing_gear = {"contacts": ["legacy"]}
	session.retractable = true
	session.extension = 0.4
	observer._process(0.0)
	_check("zero-wheel retractable gear remains gated in transit", not lamp.visible and nav.transform.is_equal_approx(host.transform))
	session.extension = 1.0
	observer._process(0.0)
	_check("zero-wheel retractable gear opens its gate only when locked down", lamp.visible and bool(lamp.get_meta("gate_open", false)))
	session.retractable = false
	session.extension = 0.0
	observer._process(0.0)
	_check("a zero-wheel legacy fixed-gear aircraft retains a down gate", lamp.visible)
	session.aircraft.model.landing_gear = {}
	observer._process(0.0)
	_check("removing known gear closes the gate again", not lamp.visible)

	aircraft.free()
	session.free()
	print("Ground gear lighting: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	print(("ok   " if ok else "FAIL ") + label)
	if not ok:
		_failures += 1
