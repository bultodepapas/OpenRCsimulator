## FLP-05 experimental Club Lake activity. All aircraft movement comes from FlightSession.
extends Node3D

signal home_requested

const Session := preload("res://sim/floatplane_session.gd")
const Heron := preload("res://aircraft/heron_110_model.gd")
const Warmup := preload("res://render/flight_draw_warmup.gd")
const Wake := preload("res://vehicles/boat/wake_trail.gd")
const Detail := preload("res://render/scene_detail.gd")
const PropBlur := preload("res://render/propeller_blur.gd")
const EngineSound := preload("res://render/engine_sound.gd")
const Powertrain := preload("res://audio/powertrain_audio.gd")
const Keyboard := preload("res://input/keyboard.gd")
const HeldKeys := preload("res://ui/held_keys.gd")
const ControllerService := preload("res://input/controller_service.gd")
const ControllerInput := preload("res://input/airship_input.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const FieldBuilder := preload("res://render/field.gd")
const World := preload("res://render/world/world.gd")
const Landscapes := preload("res://landscapes/catalog.gd")
const Scenery := preload("res://scenery/scenery.gd")
const LakeWorld := preload("res://render/lake/lake_world.gd")
const Water := preload("res://render/lake/water_material.gd")
const Frames := preload("res://render/frames.gd")
const Bill := preload("res://vehicles/floatplane/heron_bill.gd")
const Pilot := preload("res://render/pilot_camera.gd")
const Chase := preload("res://render/camera/chase_view.gd")
const CameraCollision := preload("res://render/camera/camera_collision.gd")
const STATIONS := [
	{north = 75.0, east = 125.0, label = "South bank"},
	{north = 75.0, east = 100.0, label = "West end"},
]

var enable_world := true
## Repair bill, as for the other airplanes. Off with --accident-report=off or when a caller clears the flag.
var accident_reports_enabled := true
## Empty keeps the saved report that all airplanes share.
var accident_archive_path := ""
var _bill: Node
var controller_service: ControllerService
var has_home := true
var _focused := true
var _require_neutral := true
var _bindings := {}
var _held := {}
var _off_seen := {}
var vehicle_id := ""
var vehicle_skin := ""
var session: Session
var visual: Dictionary
var camera: Camera3D
var startup_error := ""
var variant := "g30"
var _environment: Environment
var _field: Dictionary
var _field_node: Node3D
var _obstacles: Dictionary
var _ambience: AudioStreamPlayer3D
var _engine: AudioStreamPlayer3D
var _recording: Powertrain
var _chase := Chase.new()
var _following := false
var _station := 0
var _clock := 0.0
var _water_y := 0.0
var _span: float
var _offset: Vector3
var _readout: Label
var _hint: Label
var _wakes: Array[Wake] = []
var _blur: Node3D
var _last_wet_time := -INF


func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_readout = _label(layer, Control.PRESET_TOP_LEFT)
	_hint = _label(layer, Control.PRESET_CENTER_BOTTOM)
	if vehicle_id.is_empty():
		for arg: String in OS.get_cmdline_user_args():
			if arg in ["--g30", "--n120", "--e6s"]:
				variant = arg.trim_prefix("--")
	else:
		variant = vehicle_id.get_slice("-", 2)
	session = Session.new()
	# Never let direct-flight enumeration replace the pilot selected on Home.
	session.external_controller_selection = true
	session.read_raw = Keyboard.read_airplane
	add_child(session)
	var backend := "native" # as every airplane; --physics-backend=gdscript_reference selects the reference
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--physics-backend="): backend = arg.get_slice("=", 1)
	if not session.prepare_floatplane(variant, backend):
		_fail(tr("Cannot start the Heron 110.") + " " + tr(session.pause_reason))
		return
	var loaded := FieldLoader.load_from()
	if not loaded.ok:
		_fail(", ".join(loaded.errors))
		return
	_field = loaded.field
	if not session.set_field(_field):
		_fail(session.field_update_error)
		return
	var lake := session.lake_context()
	_water_y = -float(lake.water_level_down_m)
	if enable_world:
		if not _build_world(lake):
			_fail(tr("The floatplane requires the Club lake."))
			return
		var obstacles := Landscapes.collision_world(Landscapes.DEFAULT_ID, _field)
		if not obstacles.ok or not session.set_collision_world(obstacles.world):
			_fail(tr("Cannot load the Club field obstacles.") + " " + ", ".join(obstacles.errors))
			return
		_obstacles = obstacles.world
	print("physics backend: ", JSON.stringify(session.stage_backend_status()))
	var propulsion: Dictionary = session.aircraft.model.propulsion
	visual = Heron.build_installed(session.aircraft.model.id, propulsion, vehicle_skin)
	if visual.is_empty():
		_fail(tr("Cannot prepare the Heron 110 model, controls or propeller."))
		return
	add_child(visual.root)
	if enable_world:
		_setup_audio(propulsion)
		visual.propeller = PropBlur.shaft_pivot(visual.propeller)
		_blur = PropBlur.attach(visual, null, self)
		for side in 2:
			var trail := Wake.new()
			trail.spray_enabled = Detail.level() != "low"
			add_child(trail)
			trail.configure_lake(lake)
			_wakes.append(trail)
	var origin := session.floats.origin
	_offset = Frames.ned_to_render([origin[0], origin[1], origin[2]])
	_span = session.aircraft.model.reference.b
	_chase.configure(_span)
	_set_station(0)
	if controller_service == null:
		controller_service = ControllerService.new()
		add_child(controller_service)
	controller_service.attach_session(session)
	controller_service.flight_selection_changed.connect(_bind_controls)
	_bind_controls()
	_bill = Bill.create(self, session, session.aircraft.model.id, accident_reports_enabled, accident_archive_path)
	if _bill != null:
		_bill.restart_requested.connect(_restart)
		_bill.home_requested.connect(_leave)
	_process(0.0)


func _exit_tree() -> void:
	if is_instance_valid(controller_service) and controller_service.session == session:
		controller_service.flight_selection_changed.disconnect(_bind_controls)
		controller_service.attach_session(null)


func _fail(message: String) -> void:
	startup_error = message
	_readout.text = message
	_hint.text = _exit_hint()
	set_process(false)
	session.set_physics_process(false)
	session.set_process_input(false)
	if session.sim != null:
		session.sim.set_paused(true)
	printerr(message)


## Draw the first moving surfaces while the loading cover still owns the
## camera. A partial blur exercises both the fading blades and the disc.
func prepare_drive_view(ready: Callable) -> Dictionary:
	if can_process() or not ready.is_valid() or not ready.call() or not camera.is_current() \
			or not session.sim.paused or session.sim.tick != 0:
		return {}
	var rpm := float(session.sim.aux[0])
	if _blur != null:
		_blur.prime_draw()
	_update_wakes(0.0, Vector3.RIGHT * 2.0)
	var result := await Warmup.settle_flight(self, ready)
	if is_instance_valid(_blur):
		_blur.update(rpm)
	for trail in _wakes:
		if is_instance_valid(trail):
			trail.reset_effects()
	_last_wet_time = -INF
	return result


func _build_field() -> void:
	_field_node = FieldBuilder.build(_field, {}, [])
	add_child(_field_node)


func _build_world(lake: Dictionary) -> bool:
	if not LakeWorld.club_lake_available(Scenery.options()):
		return false
	_environment = World.build(self, _field, _build_field).environment
	var mesh := _field_node.get_node_or_null("Lake/Water") as MeshInstance3D
	if mesh == null or not _field_node.has_meta("lake_context"):
		return false
	# As in the boat activity, override the private material and the plants together.
	var water := mesh.material_override as ShaderMaterial
	if water == null:
		return false
	Water._set_wave_parameters(water, lake, lake.wave_bounds)
	var plants := _field_node.get_node_or_null("Lake/LakePlants")
	if plants != null:
		var plant_script: Script = load("res://render/lake/lake_plants.gd")
		plant_script.sync_waves(plants, lake)
	_field_node.set_meta("lake_context", lake)
	_field_node.set_meta("lake_identity", lake.identity)
	_ambience = LakeWorld.ambience_player(_field_node)
	return true


func _ground_height(x: float, z: float) -> float:
	return session.render_terrain_sample(-z, x)[0]


func _clearance(from: Vector3, to: Vector3) -> float:
	return CameraCollision.free_fraction(_obstacles, from, to)


func _setup_audio(propulsion: Dictionary) -> void:
	var profile := Powertrain.profile_for(session.aircraft.model.id, propulsion)
	_recording = Powertrain.new()
	add_child(_recording)
	if not _recording.configure(profile, &"Master"):
		_recording.free()
		_recording = null
		# The distributed banks have no glow recording. Use the shared RPM oscillator.
		if session.glow_is_active():
			_engine = EngineSound.create(visual.root, session.sim, propulsion.max_rpm)
			_engine.position = visual.propeller.position


func _set_station(index: int) -> void:
	_station = index
	_following = false
	var spot: Dictionary = STATIONS[index]
	var down := -_ground_height(spot.east, -spot.north)
	if camera == null:
		camera = Pilot.create(self, {north = spot.north, east = spot.east, down = down})
	else:
		camera.set_meta("pilot_station", [spot.north, spot.east, down])


func _bind_controls() -> void:
	_held.clear()
	_off_seen.clear()
	_bindings.clear()
	_require_neutral = true
	var radio := session.radio
	if not radio.connected or not radio.profile.get("configured", false): return
	var actions := ControllerInput.ControllerActions.effective_bindings(radio.profile, {})
	for action: String in ["pause", "camera_cycle", "restart_flight"]:
		# Raw transmitters have no standard button layout.
		if not radio.is_gamepad() and not radio.profile.get("actions", {}).has(action): continue
		var binding: Dictionary = actions[action]
		if binding.get("type") in ["axis", "button"]:
			_bindings[action] = {id = radio.device_id, generation = radio.connection_generation,
					kind = radio.profile.kind, binding = binding}


func _notification(what: int) -> void:
	if camera == null: return
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_focused = false
		_require_neutral = true
		_off_seen.clear()
		session.set_process_input(false)
		session.controller_focus_lost()
		session.sim.set_paused(true)
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN]:
		_focused = true
		session.set_process_input(true)


func _input(event: InputEvent) -> void:
	if not _focused or _bindings.is_empty() or not session.radio.connected: return
	for action: String in _bindings:
		var edge := ControllerInput.binding_edge(event, _bindings[action], action, _held, _off_seen)
		if edge == ControllerInput.Edge.NONE: continue
		get_viewport().set_input_as_handled()
		if edge == ControllerInput.Edge.PRESS:
			match action:
				"pause": _toggle_pause()
				"camera_cycle": _cycle_camera()
				"restart_flight": _restart()
		return


func is_simulation_running() -> bool:
	return is_instance_valid(session) and is_instance_valid(session.sim) and not session.sim.paused


func _toggle_pause() -> void:
	if not session.sim.paused:
		session.sim.set_paused(true)
		return
	if session.radio.connected:
		# Poll again on the actual resume edge. A previously armed transmitter
		# can have moved since the last paused physics sample.
		if not session._poll_controller(false): return
		if _require_neutral and not session.radio.start_controls_neutral(): return
	elif not session._controller_lost:
		HeldKeys.mask(session, Keyboard.read_airplane)
	session.resume()
	if not session.sim.paused:
		_require_neutral = false


func _restart() -> void:
	session.reset()
	if _bill != null:
		_bill.restarted()
	_require_neutral = true
	if _engine != null:
		EngineSound.restart(_engine)
	if _recording != null:
		_recording.reset_observer()
	_clock = 0.0
	_last_wet_time = -INF
	for trail in _wakes: trail.reset_effects()
	visual.propeller.rotation.z = 0.0
	_set_station(_station)


func _cycle_camera() -> void:
	_following = not _following
	_chase.reset()


func _leave() -> void:
	if vehicle_id.is_empty():
		get_tree().quit()
		return
	if session.sim != null:
		session.sim.set_paused(true)
	get_viewport().set_input_as_handled()
	home_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not _focused or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if key == KEY_ESCAPE:
		_leave()
		return
	if camera == null:
		return
	match key:
		KEY_SPACE:
			_toggle_pause()
		KEY_R:
			_restart()
		KEY_C:
			_cycle_camera()
		KEY_P:
			_set_station((_station + 1) % STATIONS.size())
		KEY_F6, KEY_F7:
			if session.glow_is_active() and not session.sim.paused and session.crash.is_empty():
				if key == KEY_F6:
					session.glow_cut()
				elif session.propulsion_throttle() <= 0.05:
					session.glow_start()


func _process(delta: float) -> void:
	var sim := session.sim
	var alpha := 1.0 if sim.paused else Engine.get_physics_interpolation_fraction()
	var state: PackedFloat64Array = sim.interpolated(alpha)
	var clock := maxf(0.0, sim.time() - (1.0 - alpha) * sim.dt())
	var pos := Frames.ned_to_render([state[0], state[1], state[2]])
	var body := Frames.quat_to_render(state.slice(6, 10))
	var velocity := body * Frames.ned_to_render([state[3], state[4], state[5]])
	visual.root.transform = Transform3D(body, pos + body * _offset)
	Heron.set_surfaces(visual, session.surface_angles_deg())
	Heron.set_flaps(visual, session.flap_angle_deg())
	var rpm: float = sim.aux[0]
	visual.propeller.rotation.z = fposmod(visual.propeller.rotation.z
		+ visual.propeller_spin_sign * TAU * rpm * maxf(0.0, clock - _clock) / 60.0, TAU)
	if _blur != null: _blur.update(rpm)
	if clock > _clock and not _wakes.is_empty(): _update_wakes(clock, velocity)
	_clock = clock
	if _following:
		var pose := _chase.update(pos, body, delta, sim.paused, _ground_height, velocity, _clearance)
		camera.transform = Transform3D(pose.basis, pose.position)
		Pilot.set_fov_if_changed(camera, pose.fov)
	else:
		Pilot.aim(camera, pos, visual.root.transform, false, _span)
	if _environment != null:
		World.update(_environment, clock, Vector3.ZERO, pos, camera)
	if _ambience != null:
		_ambience.stream_paused = sim.paused
	if _recording != null:
		_recording.update_sound({rpm = rpm, running = session.propulsion_source_running(),
			throttle = session.propulsion_throttle(), source = visual.propeller.global_position,
			listener = camera.global_position, paused = sim.paused}, delta, 0.0 if sim.paused else 1.0)
	if _engine != null:
		# A cut or stalled glow engine can still have a windmilling prop.
		_engine.stream_paused = sim.paused
		_engine.volume_db = 0.0 if session.propulsion_source_running() else -80.0
		if not sim.paused:
			EngineSound.update(_engine, 0.0, rpm, session.aircraft.model.propulsion.max_rpm)
	if _bill != null:
		_bill.update(pos.y - _water_y <= Session.TwinFloats.RADIUS)
	_update_hud(velocity.length(), pos.y - _water_y, rpm)


## Render-only. A raised float leaves no new trail. Previously deposited
## foam lives for a bounded time after lift-off, frozen on pause.
func _update_wakes(clock: float, velocity: Vector3) -> void:
	# Depositing may rebase the shader timestamps. Publish the new clock
	# once, after both trails have accepted this frame's contact.
	_deposit_wakes(clock, velocity)
	if is_finite(_last_wet_time):
		for trail in _wakes: trail.advance_trail(clock)
		if clock - _last_wet_time >= Wake.LIFETIME_S: _last_wet_time = -INF


func _deposit_wakes(clock: float, velocity: Vector3) -> void:
	var pose: Transform3D = visual.root.transform
	if pose.origin.y - _water_y > Session.TwinFloats.RADIUS: return
	var heading := -pose.basis.z
	heading.y = 0
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < 0.12 or heading.length_squared() < 0.01: return
	for i in 2:
		var side := session.floats.half_track * (2 * i - 1)
		var deepest := Vector3(0, _water_y, 0)
		for section: Array in Session.HeronGeometry.FLOAT_SECTIONS:
			var point := pose * Vector3(side, -section[2], -section[0])
			if point.y < deepest.y: deepest = point
		if deepest.y >= _water_y: continue
		var wet := clampf((_water_y - deepest.y) / 0.018, 0.0, 1.0)
		deepest.y = _water_y
		_wakes[i].deposit(deepest, heading.normalized(), speed, 0.0, clock,
				Color(wet, wet, clampf(-velocity.y / 1.5, 0.0, 1.0)))
		_last_wet_time = clock


func _update_hud(speed: float, height: float, rpm: float) -> void:
	var view: String = tr("Chase") if _following else tr(STATIONS[_station].label)
	_readout.text = tr("HERON 110  /  %s     ·     Club Lake     ·     %s\n%.1f m/s     %.1f m above lake     %d%% throttle     %d rpm") % [
		variant.to_upper(), view, speed, height, roundi(session.propulsion_throttle() * 100.0), roundi(rpm)]
	if session.sim.paused:
		_readout.text += "\n" + (tr(session.pause_reason) if not session.pause_reason.is_empty() else tr("Paused"))
		if session.radio.connected and (not session.radio.armed or (_require_neutral and not session.radio.start_controls_neutral())):
			_readout.text += "   " + tr("Lower throttle and center sticks")
	var action := tr("Space  Fly") if session.sim.paused else tr("Space  Pause")
	if not session.crash.is_empty():
		action = tr("Flight ended")
	elif session._controller_lost:
		action = tr("Check Controls on Home") if has_home else tr("Reconnect and relaunch")
	_hint.text = "      ".join([action, tr("C  Camera      P  Pilot      R  Restart"), _exit_hint()])
	if session.glow_is_active() and session.crash.is_empty():
		_hint.text += "      " + tr("F6  Cut      F7  Start at idle")
	if session.sim.paused and session.crash.is_empty() and not session.radio.connected and not session._controller_lost:
		_hint.text += "\n" + tr("W/S  Throttle      A/D  Rudder      ←/→  Roll      ↓  Nose up      ↑  Nose down")


func _exit_hint() -> String:
	return tr("Esc  Exit") if vehicle_id.is_empty() or not has_home else tr("Esc  Home")


func _label(layer: CanvasLayer, anchor: int) -> Label:
	var label := Label.new()
	layer.add_child(label)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if anchor == Control.PRESET_CENTER_BOTTOM else HORIZONTAL_ALIGNMENT_LEFT
	label.add_theme_font_size_override("font_size", 18)
	var background := StyleBoxFlat.new()
	background.bg_color = Color("0c2332dd")
	background.set_corner_radius_all(8)
	background.set_content_margin_all(12)
	label.add_theme_stylebox_override("normal", background)
	label.set_anchors_and_offsets_preset(anchor)
	if anchor == Control.PRESET_CENTER_BOTTOM:
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		label.grow_vertical = Control.GROW_DIRECTION_BEGIN
		label.position.y -= 20.0
	else:
		label.position = Vector2(20.0, 20.0)
	return label
