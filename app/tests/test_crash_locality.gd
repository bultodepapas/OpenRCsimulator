## CR-09: drive actual aircraft sections with graded contacts, including
## cases that have the same display class but a different breakup.
extends SceneTree

const Builder := preload("res://render/airplane.gd")
const WreckScript := preload("res://render/crash/wreck.gd")
const Severity := preload("res://render/crash/severity.gd")
const MASS_KG := 3.0
var _checks := 0
var _failures := 0
var _wreck: WreckScript


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for id: String in [Builder.STIK_ID, Builder.AVANTI_ID, "moonrunner-x99", "guaro3d-twin-porter"]:
		var plane: Node3D = Builder.build(id).root
		root.add_child(plane)
		plane.visible = false
		_wreck = WreckScript.new()
		root.add_child(_wreck)
		_wreck.set_process(false)
		_check(id + " prepares its real sections", _wreck.prepare(plane))
		match id:
			Builder.STIK_ID:
				_stik()
			Builder.AVANTI_ID, "moonrunner-x99":
				_aft_drive(id)
			"guaro3d-twin-porter":
				_twin()
		_wreck.reset()
		_wreck.free()
		plane.free()
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _hit(component: String, speed: float, point := Vector3.ZERO, slapdown := 0.0) -> Array:
	var report := Severity.estimate(MASS_KG, speed, 0.0, 90.0, "concrete", component,
		MASS_KG, 1.0, sqrt(speed * speed + 2.0 * slapdown))
	var pose := Transform3D(Basis(Vector3.UP, 0.7), Vector3(5, 2, -3))
	report.contact_point_world = pose * point
	_wreck.start(pose, Vector3.DOWN * speed, Vector3.ZERO, report)
	_wreck._process(0.5)
	var released := []
	for group: Dictionary in _wreck._groups.slice(1):
		if group.activated or group.get("carried", false):
			released.append(group.kind)
	var mass := 0.0
	for body: RigidBody3D in _wreck._bodies:
		if body.visible:
			mass += body.mass
	_check("%s at %.1f m/s conserves active mass" % [component, speed], absf(mass - MASS_KG) < 0.001)
	return released


func _stik() -> void:
	_check("gentle brush keeps the wing", _hit("left_wing_tip", 2.0).is_empty())
	var struck := _hit("left_wing_tip", 9.0)
	_check("direct impact takes only one wing and its aileron", "wing_left" in struck and "aileron_left" in struck
		and not "wing_right" in struck and not "tail_boom" in struck)
	var both := _hit("left_wing_tip", 9.0, Vector3.ZERO, 40.0)
	_check("severe direct and slapdown channels reach both roots", "wing_left" in both and "wing_right" in both
		and not "tail_boom" in both)
	var light := _hit("nose", 9.0)
	_check("lower C3 loses the tractor drive without the wings", "propeller" in light and "engine" in light
		and not "wing_left" in light and not "wing_right" in light)
	var hard := _hit("nose", 15.0)
	_check("upper C3 reaches the wing mounts", "wing_left" in hard and "wing_right" in hard and not "tail_boom" in hard)
	var severe := _hit("nose", 20.0)
	_check("a concentrated C4 nose-in can spare the tail", "wing_left" in severe and "wing_right" in severe
		and not "tail_boom" in severe and not "elevator" in severe and not "rudder" in severe)
	var destroyed := _hit("nose", 26.0)
	_check("the strongest C4 releases every section", destroyed.size() == _wreck._groups.size() - 1)
	_check("a later local hit starts clean", _hit("nose", 9.0) == light)


func _aft_drive(id: String) -> void:
	var groups: Array = _wreck.stats().fragment_groups
	_check(id + " has a tagged drive", "engine" in groups)
	if id == "moonrunner-x99":
		_check("a C2 nose strike spares the pusher prop", "propeller" in groups and _hit("nose", 5.0).is_empty())
	var nose := _hit("nose", 9.0)
	_check(id + " C3 nose releases the canopy but spares the aft drive", "canopy" in nose
		and not "engine" in nose and not "propeller" in nose)
	var belly := _hit("belly", 15.0)
	_check(id + " hard belly impact spares the tail", "wing_left" in belly and "wing_right" in belly
		and not "vertical_tail" in belly and not "horizontal_tail" in belly)


func _twin() -> void:
	for side: float in [-1.0, 1.0]:
		var released := _hit("engine", 9.0, Vector3(0.24 * side, 0.0, -0.22))
		_check("one nacelle releases with its propeller", released.count("engine") == 1 and released.count("propeller") == 1)
		for group: Dictionary in _wreck._groups.slice(1):
			if group.kind in ["engine", "propeller"]:
				_check("twin drive follows the correct side", bool(group.activated) == (Vector3(group.center).x * side > 0))


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL " + label)
