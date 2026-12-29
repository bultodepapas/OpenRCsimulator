## FLP-05 direct-scene controls, bank placement and accepted installation geometry.
extends SceneTree

const Scene := preload("res://vehicles/floatplane/heron.tscn")
const Activity := preload("res://vehicles/floatplane/heron.gd")
const Lake := preload("res://physics/lake_surface.gd")
var _failures := 0
var _home_count := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		print("FAIL ", message)
		_failures += 1


func _press(scene: Activity, key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	scene._unhandled_input(event)
	scene._process(1.0 / 60.0)


func _run() -> void:
	for variant: String in ["g30", "n120", "e6s"]:
		var scene := Scene.instantiate() as Activity
		scene.enable_world = false
		scene.vehicle_id = "heron-110-" + variant
		scene.home_requested.connect(func() -> void: _home_count += 1)
		root.add_child(scene)
		_check(scene.startup_error.is_empty() and scene.camera != null, variant + " " + scene.startup_error)
		if scene.camera != null:
			_check_installation(scene, variant)
		scene.free()
	print("Heron scene failures: ", _failures)
	quit(int(_failures > 0))


func _check_installation(scene: Activity, variant: String) -> void:
	var session := scene.session
	# A connected controller on a test host must not replace this keyboard flight.
	if session.radio.connected:
		session.radio.disconnect_device()
	var sim := session.sim
	var lake := session.lake_context()
	var spawn: PackedFloat64Array = sim.state.duplicate()
	_check(scene.variant == variant and sim.paused and sim.tick == 0 and lake.waves.is_empty(),
			variant + " paused start on calm water")
	var prop: Node3D = scene.visual.propeller
	var diameter: float = session.aircraft.model.propulsion.diameter
	_check(absf(prop.scale.x * 0.4572 - diameter) < 0.00001 and prop.scale.x == prop.scale.y, variant + " propeller")
	var model: Node3D = scene.visual.root
	var step := model.transform * Vector3(-0.30, -0.53, 0.1193)
	var immersion := -float(lake.water_level_down_m) - step.y
	_check(immersion > 0.0 and immersion < 0.116, variant + " step between keel and deck")
	var eye := scene.camera.position
	_check(eye.x == 125.0 and eye.z == -75.0 and eye.y > 1.0, "south bank")
	_press(scene, KEY_C)
	_check(scene.camera.position.distance_to(eye) > 5.0 and scene.camera.position.y > -lake.water_level_down_m, "chase")
	_press(scene, KEY_C)
	_check(scene.camera.position == eye, "return to same pilot")
	_press(scene, KEY_P)
	_check(scene.camera.position.x == 100.0 and scene.camera.position.z == -75.0, "change pilot")
	for spot: Dictionary in Activity.STATIONS:
		_check(not Lake.sample_terrain_validated(lake, spot.north, spot.east).covered, "pilot outside bank slope")
	_check(sim.state == spawn and sim.tick == 0 and sim.paused, "changing views preserves paused state")
	_press(scene, KEY_SPACE)
	_check(not sim.paused, "resume")
	if variant == "n120":
		_press(scene, KEY_F6)
		_check(not session.propulsion_source_running(), "nitro cut")
		_press(scene, KEY_F7)
		_check(session.propulsion_source_running(), "nitro starter at idle")
	session.read_raw = func() -> Dictionary:
		return {roll = 0.0, pitch = 0.0, yaw = 1.0, throttle = 1.0, airplane_keys = true}
	session._physics_process(sim.dt())
	sim._physics_process(sim.dt())
	scene._process(sim.dt())
	_check(sim.tick == 1 and session.commands.yaw > 0.0 and session.commands.throttle > 0.0
			and session.crash.is_empty() and sim.fault_reason.is_empty(), variant + " first flight tick")
	_press(scene, KEY_SPACE)
	_check(sim.paused, "pause")
	_press(scene, KEY_C)
	_press(scene, KEY_R)
	_check(sim.paused and sim.tick == 0 and sim.state == spawn and scene.camera.position.x == 100.0, "restart at selected bank")
	var before := _home_count
	_press(scene, KEY_SPACE)
	_press(scene, KEY_ESCAPE)
	_check(sim.paused and _home_count == before + 1, "Escape pauses and returns to Home")
