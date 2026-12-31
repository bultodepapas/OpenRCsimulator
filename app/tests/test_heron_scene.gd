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
		scene.vehicle_skin = "kingfisher_27"
		scene.home_requested.connect(func() -> void: _home_count += 1)
		root.add_child(scene)
		_check(scene.startup_error.is_empty() and scene.camera != null, variant + " " + scene.startup_error)
		if scene.camera != null:
			if variant == "e6s":
				await _check_covered_start(scene)
			_check_installation(scene, variant)
			if variant == "e6s":
				_check_controls(scene)
		scene.free()
	print("Heron scene failures: ", _failures)
	quit(int(_failures > 0))


func _check_covered_start(scene: Activity) -> void:
	var sim := scene.session.sim
	var spawn: PackedFloat64Array = sim.state.duplicate()
	scene.camera.make_current()
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	scene.visual.propeller = Activity.PropBlur.shaft_pivot(scene.visual.propeller)
	scene._blur = Activity.PropBlur.attach(scene.visual, null, scene)
	for side in 2:
		var trail := Activity.Wake.new()
		scene.add_child(trail)
		trail.configure_lake(scene.session.lake_context())
		scene._wakes.append(trail)
	var seen := {moving = false}
	var cancel_after_prime := func() -> bool:
		if scene._last_wet_time == -INF:
			return true
		seen.moving = scene._blur != null and scene._blur.blur > 0.0 and scene._blur.blur < 1.0
		return false
	await scene.prepare_drive_view(cancel_after_prime)
	_check(seen.moving and scene._blur.rpm == sim.aux[0], "cancelled covered draw restores the stopped rotor")
	_check(sim.paused and sim.tick == 0 and sim.state == spawn and scene._last_wet_time == -INF,
			"covered draw preserves the launch state")
	for trail in scene._wakes:
		_check(trail._next == 0 and trail._trail != null and not trail._trail.visible, "no preview wake survives")
	scene.process_mode = Node.PROCESS_MODE_INHERIT


func _check_installation(scene: Activity, variant: String) -> void:
	var session := scene.session
	# A connected controller on a test host must not replace this keyboard flight.
	_check(scene.controller_service.select_devices(-1, -1), "select keyboard")
	var sim := session.sim
	var lake := session.lake_context()
	var spawn: PackedFloat64Array = sim.state.duplicate()
	_check(scene.variant == variant and sim.paused and sim.tick == 0 and lake.waves.is_empty(),
			variant + " paused start on calm water")
	var prop: Node3D = scene.visual.propeller
	var diameter: float = session.aircraft.model.propulsion.diameter
	_check(absf(prop.scale.x * 0.4572 - diameter) < 0.00001 and prop.scale.x == prop.scale.y, variant + " propeller")
	var model: Node3D = scene.visual.root
	_check(model.get_meta("vehicle_paint", "") == "kingfisher_27", variant + " flight paint")
	_check(model.has_node("exhaust") == (variant != "e6s"), variant + " exhaust matches power source")
	var step := model.transform * Vector3(-0.30, -0.53, 0.1193)
	var immersion := -float(lake.water_level_down_m) - step.y
	_check(immersion > 0.0 and immersion < 0.116, variant + " step between keel and deck")
	scene._setup_audio(session.aircraft.model.propulsion)
	if variant == "n120":
		_check(scene._engine != null and scene._recording == null, "glow oscillator")
		_check_wakes(scene)
	else:
		var family := "electric" if variant == "e6s" else "gasoline"
		_check(scene._recording != null and scene._recording.profile.family == family
				and scene._engine == null, variant + " installed recording")
	var original_size := root.size
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = size
		for label: Label in [scene._readout, scene._hint]:
			var rect := label.get_global_rect()
			_check(label.get_viewport_rect().encloses(rect) and rect.size.x >= label.get_combined_minimum_size().x,
					"%s HUD %s in %s" % [variant, rect, size])
	if variant == "n120":
		_check_languages(scene) # the nitro has the longest key line
	root.size = original_size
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
	_check(not sim.paused and scene.is_simulation_running(), "resume defers pipeline cache writes")
	if variant == "n120":
		_press(scene, KEY_F6)
		_check(not session.propulsion_source_running() and sim.aux[0] > 0.0 and scene._engine.volume_db <= -80.0,
				"nitro cut silences firing with shaft still spinning (%f rpm, %f dB)" % [sim.aux[0], scene._engine.volume_db])
		_press(scene, KEY_F7)
		_check(session.propulsion_source_running() and scene._engine.volume_db == 0.0, "nitro starter at idle")
	session.read_raw = func() -> Dictionary:
		return {roll = 0.0, pitch = 0.0, yaw = 1.0, throttle = 1.0, airplane_keys = true}
	session._physics_process(sim.dt())
	sim._physics_process(sim.dt())
	scene._process(sim.dt())
	_check(sim.tick == 1 and session.commands.yaw > 0.0 and session.commands.throttle > 0.0
			and session.crash.is_empty() and sim.fault_reason.is_empty(), variant + " first flight tick")
	_press(scene, KEY_SPACE)
	_check(sim.paused and not scene.is_simulation_running(), "pause permits pipeline cache writes")
	_press(scene, KEY_C)
	_press(scene, KEY_R)
	_check(sim.paused and sim.tick == 0 and sim.state == spawn and scene.camera.position.x == 100.0, "restart at selected bank")
	var before := _home_count
	_press(scene, KEY_SPACE)
	_press(scene, KEY_ESCAPE)
	_check(sim.paused and _home_count == before + 1, "Escape pauses and returns to Home")


func _check_languages(scene: Activity) -> void:
	var languages: Dictionary = preload("res://i18n/languages.gd").NAMES
	var english := scene._readout.text + scene._hint.text
	root.size = Vector2i(1280, 720)
	for code: String in languages:
		TranslationServer.set_locale(code)
		scene._process(0.0)
		_check(code == "en" or not (scene._readout.text.contains("throttle") or scene._hint.text.contains("Space")
				or scene._hint.text.contains("Camera")), code + " HUD is translated: " + scene._readout.text + scene._hint.text)
		for label: Label in [scene._readout, scene._hint]:
			_check(label.get_viewport_rect().encloses(Rect2(label.position, label.get_combined_minimum_size())),
					"%s HUD %s fits 1280x720" % [code, label.get_combined_minimum_size()])
	TranslationServer.set_locale("en")
	scene._process(0.0)
	_check(scene._readout.text + scene._hint.text == english, "English HUD unchanged")


func _check_wakes(scene: Activity) -> void:
	for side in 2:
		var trail := Activity.Wake.new()
		scene.add_child(trail)
		trail.configure_lake(scene.session.lake_context())
		scene._wakes.append(trail)
	scene._update_wakes(7.9, Vector3.RIGHT * 2.0)
	scene._update_wakes(8.1, Vector3.RIGHT * 2.0)
	for trail in scene._wakes:
		_check(trail._next == 2 and is_zero_approx(float(trail._foam.get_shader_parameter("trail_seconds"))),
				"wake shader and deposits share the rebased epoch")
	var model: Node3D = scene.visual.root
	var original := model.transform
	model.position.y += 5.0
	scene._update_wakes(10.0, Vector3.RIGHT * 10.0)
	for trail in scene._wakes:
		_check(trail._next == 2 and not trail._trail.visible, "dry flight ages both wakes without emission")
	model.transform = original


func _check_controls(scene: Activity) -> void:
	var session := scene.session
	var sim := session.sim
	var service := scene.controller_service
	var devices := [{id = 13, name = "Unknown USB", guid = "heron-raw", known = false},
			{id = 17, name = "Mapped pad", guid = "heron-pad", known = true},
			{id = 19, name = "EdgeTX Radio", kind = "radio", guid = "heron-tx", known = false}]
	service.enumerate_devices = func() -> Array: return devices
	service.refresh()
	session._on_joy_connection_changed(13, true)
	_check(not session.radio.connected, "plugging in a device cannot take over the keyboard")
	var axes := {1: -1.0}
	session.read_axis = func(_id: int, axis: int) -> float: return float(axes.get(axis, 0.0))
	session.read_button = func(_id: int, _button: int) -> bool: return false
	_check(service.select_devices(17, -1), "select mapped gamepad")
	session.radio.confirmed_gamepad_connection = func(id: int) -> bool: return id == 17
	_press(scene, KEY_SPACE)
	_check(sim.paused, "held throttle blocks launch on a verified gamepad")
	axes.clear()
	var start := InputEventJoypadButton.new()
	start.device = 17
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	scene._input(start)
	scene._input(start)
	_check(not sim.paused, "one Pause edge resumes once")
	start.pressed = false
	scene._input(start)
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_Y
	button.pressed = true
	button.device = 13
	scene._input(button)
	_check(not scene._following, "unselected pad cannot switch views")
	button.device = 17
	scene._input(button)
	scene._input(button)
	_check(scene._following, "held camera button changes view only once")
	button.pressed = false
	scene._input(button)
	session.radio.set_rate_throttle_for_start(0.85)
	session._physics_process(sim.dt())
	_check(session.commands.throttle > 0.8, "gamepad supplies power")
	button.button_index = JOY_BUTTON_BACK
	button.pressed = true
	scene._input(button)
	session._physics_process(sim.dt())
	_check(sim.paused and not scene._following and session.commands.throttle == 0.0 and sim.inputs[3] == 0.0,
			"restart clears power and restores pilot view")
	_press(scene, KEY_SPACE)
	_check(not sim.paused and session.radio.throttle_position() == 0.0, "restart clears virtual throttle")
	scene._input(button)
	_check(not sim.paused, "held restart button cannot restart again")
	button.pressed = false
	scene._input(button)
	var profile := Activity.ControllerService.Profile.defaults("radio", "radio_custom")
	_check(service.apply_profile(profile, 19) and service.select_devices(19, -1), "select calibrated transmitter")
	axes[2] = -1.0
	session.radio.on_motion(19, 2, -1.0)
	_press(scene, KEY_SPACE)
	_check(not sim.paused, "fresh low throttle enables transmitter")
	axes[2] = 0.8
	session._physics_process(sim.dt())
	_check(session.commands.throttle > 0.8, "radio supplies power")
	_press(scene, KEY_R)
	session._physics_process(sim.dt())
	_press(scene, KEY_SPACE)
	_check(sim.paused and sim.inputs[3] == 0.0, "held radio throttle cannot restart the flight")
	axes[2] = -1.0
	session.radio.on_motion(19, 2, -1.0)
	_press(scene, KEY_SPACE)
	_check(not sim.paused, "radio recovers after restart")
	scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_press(scene, KEY_SPACE)
	_check(sim.paused and not session.is_processing_input(), "background controls are inactive")
	scene._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_press(scene, KEY_SPACE)
	_check(sim.paused, "focus return needs new radio evidence")
	session.radio.on_motion(19, 2, -1.0)
	axes[0] = 0.8
	_press(scene, KEY_SPACE)
	_check(sim.paused, "focus return requires centered sticks")
	axes[0] = 0.0
	_press(scene, KEY_SPACE)
	_check(not sim.paused, "explicit recovery at idle")
	devices.pop_back()
	service.refresh()
	_press(scene, KEY_SPACE)
	_check(sim.paused and session._controller_lost, "disconnect cannot silently switch to keyboard")
