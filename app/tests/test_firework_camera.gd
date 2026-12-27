## The pilot opts in after launch. The temporary view never steers or pauses the vehicle.
extends SceneTree

const Rig := preload("res://render/camera/camera_rig.gd")
const Kit := preload("res://render/toy_fireworks.gd")
const Pilot := preload("res://render/pilot_camera.gd")
const AirplaneFlight := preload("res://main.gd")
const Helicopter := preload("res://helicopter_main.gd")
const Blimp := preload("res://vehicles/airship/airship_scene.gd")

var failures := 0
var checks := 0


class Rack extends RefCounted:
	var _active := []
	var now := 0.0

	func clock() -> float:
		return now

	func ground(_x: float, _z: float, _time: float) -> float:
		return 0.0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _key(flight: Node, key: Key, echo := false, shift := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = echo
	event.shift_pressed = shift
	flight._unhandled_input(event)


func _centered(camera: Camera3D, point: Vector3) -> bool:
	var axis := camera.global_position.direction_to(point)
	return camera.global_transform.is_finite() and -camera.global_basis.z.dot(axis) > 0.99999


func _run() -> void:
	_lifetime()
	await _route(AirplaneFlight.new(), "plane")
	await _route(Helicopter.new(), "helicopter")
	await _route(Blimp.new(), "blimp")
	print("Firework camera: %d checks, %d failed" % [checks, failures])
	quit(int(failures > 0))


func _lifetime() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var camera := Pilot.create(world)
	var rig := Rig.new(camera, 1.5)
	var rack := Rack.new()
	var display := Kit.Display.new()
	display.size_factor = 0.5
	display.velocity = Vector3.DOWN
	world.add_child(display)
	display.add_child(display.body)
	rack._active.append(display)
	var frame := func(obstacles: Callable) -> void:
		rig.update(Vector3(20, 2, -3), Transform3D.IDENTITY, Basis.IDENTITY, 1.0 / 60.0,
			false, Callable(), Vector3.ZERO, obstacles)
	frame.call(Callable())
	var pilot := camera.transform
	rig.fixed_pilot_eye = true
	_check(not rig.toggle_firework(rack, rack.clock), "fixed-eye sites stay fixed")
	rig.fixed_pilot_eye = false
	_check(rig.toggle_firework(rack, rack.clock), "vertical drop can be selected")
	for step in 5:
		display.body.position = Vector3(1.0, 4 - step, -2.0)
		frame.call(Callable())
		_check(_centered(camera, display.body.global_position) and camera.global_position.y >= 0.179,
			"vertical drop stays centered above ground")
	display.body.hide()
	display.impact_position = display.body.global_position
	display.confetti = MultiMeshInstance3D.new()
	display.add_child(display.confetti)
	display.burst_s = 1.0
	rack.now = 1.2
	frame.call(Callable())
	var burst_pose := camera.transform
	_check(camera.global_position.distance_to(display.impact_position) > 4.5, "camera pulls back with the expanding burst")
	for i in 60:
		frame.call(Callable())
	_check(rig.shown_view() == "firework" and camera.transform == burst_pose, "burst hold uses flight time")
	rack.now = 1.5
	frame.call(Callable())
	_check(rig.shown_view() == "pilot" and camera.transform.is_equal_approx(pilot),
		"burst returns to the pilot station")
	_check(not rig.toggle_firework(rack, rack.clock), "a spent body cannot be selected")
	display.body.show()
	rig.toggle_firework(rack, rack.clock)
	frame.call(func(_a: Vector3, _b: Vector3) -> float: return 0.0)
	_check(rig.shown_view() == "pilot", "fully blocked boom releases the view")
	rig.toggle_firework(rack, rack.clock)
	frame.call(Callable())
	display.free()
	frame.call(Callable())
	_check(rig.shown_view() == "pilot", "retiring a display releases the view")
	world.free()


func _route(flight: Node, label: String) -> void:
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	flight.firework_choice = "both"
	if flight is Blimp:
		flight.enable_world = false
		flight.enable_audio = false
	else:
		flight.external_controller_selection = true
		var args := PackedStringArray(["--start=airborne", "--soundscape=off"])
		if flight is AirplaneFlight:
			args.append_array(PackedStringArray(["--aircraft=jensen-das-ugly-stik-60", "--accident-report=off", "--crash-effects=off"]))
		flight.set_user_args(args)
	root.add_child(flight)
	if flight is Blimp:
		flight.handle_action("resume")
	else:
		while not flight.startup_complete and flight.startup_error.is_empty():
			await process_frame
		flight.session.resume()
	_key(flight, KEY_1)
	flight._process(0.0)
	var rig: Rig = flight._rig
	var kit: Kit = flight._fireworks
	var camera := rig.camera
	var pilot_pose := camera.transform
	var pilot_zoom := rig.pilot_zoom
	var pilot_near := camera.near
	var state: PackedFloat64Array = flight.session.sim.state.duplicate()
	var tick: int = flight.session.sim.tick
	_key(flight, KEY_6)
	_key(flight, KEY_X)
	_key(flight, KEY_M)
	_key(flight, KEY_6, true)
	_key(flight, KEY_6, false, true)
	flight._process(0.0)
	_check(rig.shown_view() == "pilot" and camera.transform.is_equal_approx(pilot_pose),
		label + " no automatic cut, armed follow, echo or modified key")
	_check(kit != null and kit._active.size() == 2, label + " bomb and rocket launched")
	if kit != null and kit._active.size() == 2:
		var chosen := kit._active.back() as Node3D
		_key(flight, KEY_6)
		flight._process(0.0)
		var distance := camera.global_position.distance_to(chosen.body.global_position)
		_check(rig.shown_view() == "firework" and _centered(camera, chosen.body.global_position),
			label + " latest airborne toy is centered")
		_key(flight, KEY_M)
		_key(flight, KEY_MINUS)
		flight._process(0.0)
		_check(_centered(camera, chosen.body.global_position) and camera.global_position.distance_to(chosen.body.global_position) > distance,
			label + " new shots do not steal focus and zoom moves the toy camera")
		_key(flight, KEY_6)
		flight._process(0.0)
		_check(rig.shown_view() == "pilot" and camera.transform.is_equal_approx(pilot_pose)
			and rig.pilot_zoom == pilot_zoom and camera.near == pilot_near, label + " original camera restored")
		_key(flight, KEY_2)
		_key(flight, KEY_6)
		flight._process(0.0)
		_key(flight, KEY_1)
		_check(rig.shown_view() == "pilot", label + " regular view keys take precedence")
		_check(flight.session.sim.state == state and flight.session.sim.tick == tick, label + " flight state stays unchanged")
		_key(flight, KEY_6)
		if flight is Blimp:
			flight._open_menu("Paused")
		else:
			flight.session.sim.set_paused(true)
		flight._process(0.0)
		_key(flight, KEY_6)
		_check(rig.shown_view() == "pilot", label + " pause leaves follow and blocks re-entry")
		if flight is Blimp:
			flight.handle_action("resume")
		else:
			flight.session.resume()
		_key(flight, KEY_6)
		flight._process(0.0)
		if flight is Blimp:
			flight._restart()
		else:
			flight.session.reset()
		_check(rig.shown_view() == "pilot" and kit._active.is_empty(), label + " reset leaves follow and clears the target")
	flight.free()
	await process_frame
