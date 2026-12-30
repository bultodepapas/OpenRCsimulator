## Club lake activities. Scene objects consume detached, accepted model observations only.
extends Node3D

const Session := preload("res://sim/boat/session.gd")
const Manta := Session.Manta
const Detail := preload("res://render/scene_detail.gd")
const Course := preload("res://sim/boat/course.gd")
const MARK := preload("res://assets/landscape/pond-plants/club_mark.glb")
const MARK_PRINT := preload("res://vehicles/boat/club_mark.gdshader")
const Visual := preload("res://vehicles/boat/visual.gd")
const Pilot := preload("res://input/airship_input.gd")
const Boat := preload("res://physics/boat/model.gd")
const Impact := Boat.Impact
const Spray := preload("res://vehicles/boat/impact_spray.gd")
const Frames := preload("res://render/frames.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const FieldBuilder := preload("res://render/field.gd")
const World := preload("res://render/world/world.gd")
const Scenery := preload("res://scenery/scenery.gd")
const Warmup := preload("res://render/flight_draw_warmup.gd")
const LakeWorld := preload("res://render/lake/lake_world.gd")
const Lake := preload("res://physics/lake_surface.gd")
const Water := preload("res://render/lake/water_material.gd")
const Lighting := preload("res://environment/time_of_day_config.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Sun := preload("res://render/time_of_day_lighting.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const BoatAudio := preload("res://audio/boat_audio.gd")

signal home_requested

var vehicle_id := Visual.ID
var energy_option := 0
var _manta := false
var _nitro := false
var vehicle_skin := ""
var startup_error := ""
var scripted_sticks := Callable()
var startup_checkpoint := Callable()
var controller_registry: RefCounted
var controller_profile_for := Callable()
var controller_confirmation := Callable()
var lighting_config := Lighting.defaults()
var night_options := {}
var sky_config := SkyConfig.defaults()
var enable_world := true
var enable_audio := true
var enable_effects := OS.get_environment("OPENRC_BOAT_EFFECTS") != "0"
var waves := false
var session: Session
var camera: Camera3D
var visual: Visual
var _pilot := Pilot.new()
var _generation := -1
var _pause_entry := {}
var _held := {}
var _off_seen := {}
var _input_error := ""
var _field: Dictionary
var _lighting: Dictionary
var _environment: Environment
var _field_node: Node3D
var _water: ShaderMaterial
var _lake_id := ""
var _paused_tick := -1
var _ambience: AudioStreamPlayer3D
var _audio: BoatAudio
var _immersion := 0.0
var _wet_speed := 0.0
var _was_clear := false
var _last_splash := -240
var _view := 1
var _burst: Spray
var _manual_view := false
var _subframe := 0
var _damage: Label
## Repair bill, as for airplanes. Off with --accident-report=off, in scripted runs and when a caller clears the flag.
const VehicleBill := preload("res://ui/vehicle_bill.gd")
const VehicleRoster := preload("res://app_state/vehicle_roster.gd")
const INCIDENT_CARD_HEIGHT := 196.0
var accident_reports_enabled := true
var _bill: Node
var _throttle := 0.0
var _steering := 0.0
var _status: Label
var _guide: Label
var _incident: CenterContainer
var _reason: Label
var _actions: Label
var _target: Label
var _marker_course: Course
var _marker_gate := -2
var _marker_insets := PackedFloat64Array()
var _buoys: Array[MeshInstance3D] = []
var _controls_ready := false
var _focused := true


func _ready() -> void:
	if not startup_checkpoint.is_valid():
		prepare_activity()


func prepare_activity() -> void:
	name = "Speedboat"
	var loaded := FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	if not loaded.ok:
		startup_error = "; ".join(loaded.errors)
		return
	_field = loaded.field
	session = Session.new()
	add_child(session)
	_manta = Manta.Design.is_manta(vehicle_id)
	_nitro = vehicle_id == Manta.Design.NITRO
	if not session.prepare(waves, true, vehicle_id, energy_option):
		startup_error = session.error
		return
	if enable_world:
		if not LakeWorld.club_lake_available(Scenery.options()):
			startup_error = tr("The speedboat requires the Club lake.")
			return
		Atmosphere.configure_appearance(sky_config)
		_lighting = Sun.snapshot(lighting_config) if lighting_config.mode != "legacy" else {}
		var built: Dictionary
		if startup_checkpoint.is_valid():
			built = await World.build_staged(self, _field, _build_staged, {}, _lighting, night_options, startup_checkpoint)
			if built.get("cancelled", false):
				return
		else:
			built = World.build(self, _field, _build_field, {}, _lighting, night_options)
		_environment = built.environment
		var water_node := _field_node.get_node_or_null("Lake/Water") as MeshInstance3D
		if water_node == null or not _field_node.has_meta("lake_context"):
			startup_error = tr("The speedboat requires the Club lake.")
			return
		_water = water_node.material_override as ShaderMaterial
		_ambience = LakeWorld.ambience_player(_field_node)
	visual = Visual.new()
	visual.vehicle_id = vehicle_id
	visual.skin = vehicle_skin
	visual.effects_enabled = enable_effects
	visual.spray_enabled = Detail.level() != "low"
	add_child(visual)
	if visual.get_child_count() == 0:
		startup_error = tr("Speedboat activity could not be loaded")
		return
	camera = Camera3D.new()
	camera.near = 0.025
	camera.far = 1800.0
	add_child(camera)
	camera.make_current()
	if enable_effects:
		_burst = Spray.new()
		add_child(_burst)
	_build_hud()
	_bill = VehicleBill.create(self, vehicle_id, VehicleRoster.entry(vehicle_id).name, accident_reports_enabled, INCIDENT_CARD_HEIGHT)
	_build_course()
	_sync_lake()
	if enable_audio:
		_audio = BoatAudio.new(self, visual, _manta, _nitro)
	if controller_registry != null:
		controller_registry.selection_changed.connect(_selection_changed)
		controller_registry.devices_changed.connect(_sync_selected_controller)
		_connect_selected(controller_registry.selected_device_id("flight"))
	else:
		_pilot.connect_first_device()
		_bind_input()
	Input.joy_connection_changed.connect(_connection_changed)
	_process(0.0)


## Draw first-use surfaces behind the loading screen with processing disabled.
## The session stays disarmed and no pilot commands or simulated ticks are consumed.
func prepare_drive_view(ready: Callable) -> Dictionary:
	if _field_node == null or can_process() or not ready.is_valid() or not ready.call() or not camera.is_current():
		return {}
	var probe := _field_node.get_node_or_null("Lake/Reflection")
	if probe != null:
		probe.sync_capture()
	visual.prime_surfaces()
	if enable_effects:
		_burst.configure(visual.position, Vector3.BACK, 6.0, Detail.level() == "low", false)
		_burst.present(0.1)
	var result := await Warmup.settle_flight(self, ready)
	if is_instance_valid(visual):
		visual.reset_effects()
		if _burst != null:
			_burst.hide()
	return result


func _build_field() -> void:
	_field_node = FieldBuilder.build(_field, _lighting, [])
	add_child(_field_node)


func _build_staged() -> Dictionary:
	_field_node = await FieldBuilder.build_staged(_field, _lighting, [], startup_checkpoint)
	if _field_node == null:
		return {cancelled = true}
	add_child(_field_node)
	return {cancelled = false, field_build_ms = float(_field_node.get_meta("field_build_ms", 0.0))}


func _sync_lake() -> void:
	_paused_tick = -1
	_subframe = 0
	_manual_view = false
	if _burst != null:
		_burst.hide()
	_marker_gate = -2
	_was_clear = false
	_last_splash = -240
	_immersion = 0.0
	_wet_speed = 0.0
	if _audio != null:
		_audio.reset()
	# Restarting the same course should not rebind the plants and water.
	if _lake_id == session.lake.identity:
		visual.reset_effects()
		return
	_lake_id = session.lake.identity
	if _water != null:
		Water._set_wave_parameters(_water, session.lake, session.lake.wave_bounds)
		# This activity owns a private water material. Keep the distant
		# flight view unchanged and retain the physical long waves on Low.
		var detail := enable_effects and Detail.level() != "low"
		var gain := 1.0 if not session.lake.waves.is_empty() else 0.28
		if detail:
			_water.set_shader_parameter("ripple_slopes", load(Visual.WATER_DETAIL))
		_water.set_shader_parameter("ripple_gain", gain if detail else 0.0)
		_water.set_shader_parameter("deep_color", Color("175058"))
		var plants := _field_node.get_node_or_null("Lake/LakePlants")
		if plants != null:
			var plant_script: Script = load("res://render/lake/lake_plants.gd")
			plant_script.sync_waves(plants, session.lake)
		_field_node.set_meta("lake_context", session.lake.duplicate(true))
		_field_node.set_meta("lake_identity", session.lake.identity)
	visual.configure_lake(session.lake)


func _selection_changed(role: String, _id: int) -> void:
	if role == "flight":
		_sync_selected_controller()


func _sync_selected_controller() -> void:
	var id: int = controller_registry.selected_device_id("flight")
	var current: int = _pilot.radio.device_id if _pilot.radio.connected else -1
	if id != current or (id >= 0 and _generation != controller_registry.connection_generation(id)):
		apply_controller_selection(id)


func apply_controller_selection(id: int) -> void:
	_connect_selected(id)
	session.set_pause(true)


func _connect_selected(id: int) -> void:
	_disarm()
	_generation = -1
	_input_error = ""
	_pause_entry.clear()
	_held.clear()
	_off_seen.clear()
	_pilot.use_keyboard()
	if controller_registry == null or id < 0:
		return
	var info: Dictionary = controller_registry.device_for_id(id)
	if not info.get("connected", false):
		return
	var profile: Dictionary = controller_profile_for.call(id) if controller_profile_for.is_valid() else {}
	if profile.is_empty():
		info = info.duplicate(true)
		info.known = false
	_pilot.connect_device(id, info, profile)
	_generation = controller_registry.connection_generation(id)
	_bind_input()


func _bind_input() -> void:
	_pause_entry.clear()
	_held.clear()
	_off_seen.clear()
	_input_error = ""
	if not _pilot.radio.connected:
		return
	var id: int = _pilot.radio.device_id
	if controller_registry == null:
		_generation = _pilot.source_generation
		_pilot.radio.confirmed_gamepad_connection = _pilot.confirmed_direct_gamepad.bind(self)
	elif controller_confirmation.is_valid():
		_pilot.radio.confirmed_gamepad_connection = controller_confirmation.bind(id, _generation)
	var binding := Pilot.pause_binding(_pilot.radio.profile)
	if not binding.is_empty():
		_pause_entry = {id = id, generation = _generation, kind = _pilot.radio.profile.get("kind", ""), binding = binding}


func _connection_changed(id: int, connected: bool) -> void:
	if controller_registry != null:
		# The registry owns selection. A new device cannot take over a ride.
		if not connected and _pilot.radio.connected and id == _pilot.radio.device_id:
			apply_controller_selection(-1)
		return
	var previous := _pilot.source_generation
	_pilot.on_connection_changed(id, connected)
	if previous != _pilot.source_generation:
		_bind_input()
		_disarm()
		session.set_pause(true)


func _disarm() -> void:
	if session != null:
		session.armed = false
	_controls_ready = false
	_throttle = 0.0
	_steering = 0.0
	_pilot.reset_throttle()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _guide != null:
		_update_guide()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		if session != null:
			_disarm()
			session.set_pause(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true


func _input(event: InputEvent) -> void:
	if visual == null or not _focused:
		return
	_pilot.on_event(event)
	if not _pause_entry.is_empty():
		var edge := Pilot.binding_edge(event, _pause_entry, "pause", _held, _off_seen)
		if edge == Pilot.Edge.PRESS:
			_toggle_pause()
		if edge != Pilot.Edge.NONE:
			get_viewport().set_input_as_handled()


func _toggle_pause() -> void:
	if not session.ended():
		session.set_pause(not session.paused)
		_disarm()


func _unhandled_input(event: InputEvent) -> void:
	if visual == null or not _focused or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE:
			_disarm()
			session.set_pause(true)
			get_viewport().set_input_as_handled()
			home_requested.emit()
			return
		KEY_SPACE:
			if session.armed:
				_disarm()
			elif _controls_ready:
				session.arm(_throttle, _steering)
		KEY_P:
			_toggle_pause()
		KEY_1, KEY_2, KEY_3:
			_view = int(event.keycode) - KEY_1
			_manual_view = session.sim.modes[0] != Impact.FREE
		KEY_4:
			_manual_view = false
		KEY_U:
			if session.right_capsize():
				_disarm()
				_sync_lake()
		KEY_F, KEY_L:
			if session.replay_run(event.keycode == KEY_L):
				_disarm()
				_sync_lake()
		KEY_R, KEY_T, KEY_N, KEY_K, KEY_S, KEY_E:
			_disarm()
			if event.keycode == KEY_K:
				if not session.select_water(not waves):
					startup_error = session.error
					return
				waves = not waves
			else:
				if not session.launch(event.keycode in [KEY_T, KEY_S, KEY_E], event.keycode != KEY_R,
						false, event.keycode == KEY_S, PackedFloat64Array(), event.keycode == KEY_E):
					startup_error = session.error
					return
			_sync_lake()
		_:
			return
	get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if visual == null or not startup_error.is_empty() or not _focused or session.paused:
		return
	if session.replaying:
		if session.slow_motion():
			_subframe = (_subframe + 1) % 4
			if _subframe != 0:
				return
		_advance(0.0, 0.0)
		return
	if scripted_sticks.is_valid():
		var sticks: PackedFloat64Array = scripted_sticks.call(session.sim.tick)
		_advance(sticks[0], sticks[1])
		return
	if _pilot.radio.connected:
		var sample := _pilot.sample(delta, true)
		_input_error = str(sample.error)
		if not sample.armed or not _input_error.is_empty():
			session.armed = false
			_controls_ready = false
			_throttle = 0.0
			_steering = 0.0
		else:
			_throttle = sample.sticks[3]
			_steering = sample.sticks[0]
			_controls_ready = _throttle <= 0.04 and absf(_steering) <= 0.1
	else:
		var power := Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
		var left := Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
		var right := Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
		_controls_ready = not power and not left and not right
		_throttle = move_toward(_throttle, float(power), delta * (1.6 if power else 5.0))
		_steering = move_toward(_steering, float(right) - float(left), delta * 3.0)
	_advance(_throttle, _steering)


func _advance(power: float, helm: float) -> void:
	if not session.tick_once(power, helm):
		return
	var sim := session.sim
	if sim.tick == sim.aux[Impact.AT]:
		_disarm()
		if sim.modes[0] != Impact.ROLL:
			_contact_effects()
	if sim.modes[0] in [Impact.BANK, Impact.RIGHTING, Impact.ROLL]:
		_immersion = 0.0
		_wet_speed = 0.0
		return
	var audible := _audio != null and enable_audio
	if not audible and not enable_effects:
		return
	var plane := Boat.water_plane(sim.state, sim.time(), session.lake)
	# Both presentation paths share one accepted water and transom sample.
	var shaft := clampf(sim.continuous[0] / 2100.0, 0.0, 1.0)
	_immersion = Manta.outboard(plane, sim.continuous[1], session.spec.diameter)[4] if _manta else Boat.prop_immersion(plane)
	_wet_speed = visual.observe(sim.state, sim.time(), shaft * shaft * _immersion, session.native, plane, sim.continuous[1])
	if audible and sim.modes[0] == Impact.FREE:
		var bottom := 0.042 if _manta else 0.034
		var keel := plane[0] + bottom * plane[3]
		if keel < -0.005:
			_was_clear = true
		elif _was_clear and keel > 0.0:
			_was_clear = false
			var closing := (sim.state[3] + bottom * sim.state[11]) * plane[1] \
					+ (sim.state[4] - bottom * sim.state[10]) * plane[2] + sim.state[5] * plane[3] - plane[7]
			if closing > 0.25 and sim.tick - _last_splash > 72:
				_last_splash = sim.tick
				_audio.landing(Frames.ned_to_render([sim.state[0], sim.state[1], sim.state[2]]),
						closing, session.slow_motion())


func _contact_effects() -> void:
	if _audio == null and _burst == null:
		return
	var sim := session.sim
	var a := sim.aux
	var n := a[Impact.NORTH]
	var e := a[Impact.EAST]
	var shore := Lake.shore_distance_validated(session.lake, n, e)
	var height := Lake.contact_height_down_validated(session.lake, PackedFloat64Array([n, e]), sim.time(), shore)
	var point := Vector3(e, -height, -n)
	var speed := a[Impact.CLOSING]
	if _burst != null:
		_burst.configure(point, Vector3(a[Impact.NE], 0, -a[Impact.NN]), speed,
				Detail.level() == "low", sim.modes[0] == Impact.BUOY)
	if _audio != null and enable_audio and speed > 0.2:
		_audio.contact(point, speed, sim.modes[0] == Impact.BUOY, session.slow_motion())


func _process(_delta: float) -> void:
	if visual == null or camera == null or not startup_error.is_empty():
		return
	var sim := session.sim
	# Pausing presents the accepted endpoint. Until the next tick the
	# interpolator would move backwards and reset the wake as if rewound.
	if session.paused:
		_paused_tick = sim.tick
	var fraction := 1.0 if sim.tick == _paused_tick else Engine.get_physics_interpolation_fraction()
	if session.slow_motion() and sim.tick != _paused_tick:
		fraction = (_subframe + fraction) * 0.25
	var state := sim.interpolated(fraction)
	var clock := maxf(0.0, sim.time() - (1.0 - fraction) * sim.dt())
	var pos := Frames.ned_to_render([state[0], state[1], state[2]])
	var basis_world := Frames.quat_to_render(state.slice(6, 10))
	visual.transform = Transform3D(basis_world, pos)
	var speed := sqrt(state[3] ** 2 + state[4] ** 2 + state[5] ** 2)
	var water_y := -float(session.lake.water_level_down_m)
	if not session.lake.waves.is_empty():
		var shore := Lake.shore_distance_validated(session.lake, state[0], state[1])
		water_y = -Lake.contact_height_down_validated(session.lake, state, clock, shore)
	var rpm := sim.continuous[0] * 60.0 / TAU
	var a := sim.aux
	var age := clock - a[Impact.AT] * sim.dt()
	if _burst != null and sim.modes[0] in [Impact.BANK, Impact.BUOY]:
		_burst.present(age, water_y)
	visual.set_damage(a[Impact.HULL], a[Impact.PROP], a[Impact.RUDDER],
			Vector3(a[Impact.SCUFF_Y], -a[Impact.SCUFF_Z], -a[Impact.SCUFF_X]))
	var motor := _power_readout()
	var audio_rpm := rpm
	if _nitro:
		audio_rpm = float(motor.rpm) if motor.running else 0.0
	visual.present(clock, sim.continuous[1] / Boat.RUDDER_TRAVEL, sim.continuous[3], rpm, audio_rpm)
	_update_camera(pos, basis_world, water_y, age)
	if _environment != null:
		World.update(_environment, clock, Vector3.ZERO, pos, camera)
	if _ambience != null:
		_ambience.stream_paused = session.paused or not enable_audio
	if _audio != null:
		var velocity := Vector3.ZERO
		if _view == 0 and sim.modes[0] == Impact.FREE:
			velocity = basis_world * Vector3(state[4], -state[5], -state[3])
		_audio.present(sim.tick, sim.dt(), session.paused or not enable_audio, session.slow_motion(),
				camera.global_position, velocity, rpm, motor, sim.continuous[1],
				_immersion, _wet_speed, absf(sim.state[4]))
	_update_hud(speed, rpm, motor)
	_update_course(clock)
	_update_bill(speed)


## A replay repeats damage that was already billed, so it adds nothing.
func _update_bill(speed: float) -> void:
	if _bill == null or session.replaying or scripted_sticks.is_valid():
		return
	var sim := session.sim
	_bill.observe(sim.aux.slice(Impact.HULL, Impact.SCUFF_X), sim.tick, sim.time(), speed,
		Vector3(sim.state[10], sim.state[11], sim.state[12]).length(), session.ended())


func _update_camera(pos: Vector3, axes: Basis, water_y: float, age: float) -> void:
	var forward := -axes.z
	match _view:
		0:
			camera.position = Vector3(125.0, 1.65, -79.0)
			camera.fov = clampf(rad_to_deg(2.0 * atan(3.0 / camera.position.distance_to(pos))), 6.0, 45.0)
			camera.look_at(pos)
		1:
			var aft := Vector3(axes.z.x, 0.0, axes.z.z).normalized()
			camera.position = pos + aft * 2.15 + Vector3.UP * 0.82
			camera.fov = 45.0
			camera.look_at(pos - aft * 0.63)
		2:
			camera.position = pos + axes.y * (0.17 if _manta else 0.125) + forward * (0.12 if _manta else 0.035)
			camera.position.y = maxf(water_y + 0.055, camera.position.y)
			camera.fov = 76.0
			camera.look_at(camera.position + forward, axes.y)
	var a := session.sim.aux
	var righting := session.sim.modes[0] == Impact.RIGHTING
	if _manual_view or (a[Impact.AT] == 0.0 and not righting):
		return
	# Ease from the selected view into a stable water-side angle. Keep
	# the horizon level even if the hull rolls through 180 degrees.
	var blend := smoothstep(0.0, 0.34, age)
	var normal := Vector3(a[Impact.NE], 0, -a[Impact.NN])
	if righting:
		blend = 1.0 - smoothstep(0.60, 1.0, age)
	if session.sim.modes[0] == Impact.ROLL or righting:
		normal = Vector3.BACK
	var eye := pos + normal * 0.94 + normal.cross(Vector3.UP) * 1.15 + Vector3.UP * 0.65
	eye.y = maxf(eye.y, water_y + 0.52)
	var shot := Transform3D(Basis.IDENTITY, eye).looking_at(pos)
	camera.transform = camera.transform.interpolate_with(shot, blend)
	camera.fov = lerpf(camera.fov, 39.0, blend)


func _build_hud() -> void:
	var overlay := CanvasLayer.new()
	add_child(overlay)
	_status = Label.new()
	_guide = Label.new()
	_target = Label.new()
	for line: Label in [_status, _guide, _target]:
		overlay.add_child(line)
		line.add_theme_color_override("font_outline_color", Color("0c202c"))
		line.add_theme_constant_override("outline_size", 6)
		line.add_theme_font_size_override("font_size", 18)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.position = Vector2(24, 20)
	_guide.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_guide.offset_top = -100
	_guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_guide.offset_left = 20
	_guide.offset_right = -20
	_guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_guide.modulate = Color("c8faff")
	_update_guide()
	_target.modulate = Color("ffe166")
	_build_incident(overlay)


func _build_incident(overlay: CanvasLayer) -> void:
	_incident = CenterContainer.new()
	overlay.add_child(_incident)
	_incident.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_incident.offset_top = -INCIDENT_CARD_HEIGHT
	_incident.offset_bottom = -16
	_incident.hide()
	var card := PanelContainer.new()
	_incident.add_child(card)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("091b29ee")
	style.set_corner_radius_all(10)
	style.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel", style)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 8)
	card.add_child(lines)
	_reason = Label.new()
	_actions = Label.new()
	_damage = Label.new()
	for line: Label in [_reason, _damage, _actions]:
		lines.add_child(line)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reason.add_theme_color_override("font_color", Color("ffcf75"))
	_reason.add_theme_font_size_override("font_size", 23)
	_actions.add_theme_font_size_override("font_size", 18)


func _incident_reason() -> String:
	var sim := session.sim
	match sim.modes[0]:
		Impact.BANK:
			return tr("Grounded")
		Impact.ROLL:
			return tr("Capsized")
		Impact.BUOY:
			if session.course == null:
				return tr("Hit a return buoy")
			return tr("Hit buoy at gate %d") % ceili(sim.aux[Impact.MARK] * 0.5)
	return ""


func _damage_text() -> String:
	var a := session.sim.aux
	return tr("Damage    Hull %d%%    Propeller %d%%    Rudder %d%%") % [
			roundi(100 * a[Impact.HULL]), roundi(100 * a[Impact.PROP]), roundi(100 * a[Impact.RUDDER])]


func _update_guide() -> void:
	_guide.text = tr("Space arms or disarms. W accelerates, A/D steer. 1/2/3 switch cameras, R retrieves, T starts a time trial, P pauses and Esc exits.") \
			+ "\n" + (tr("S  Slalom     N  Refuel     K  Calm / waves     F  Replay") if _nitro else tr("S  Slalom     N  New pack     K  Calm / waves     F  Replay")) \
			+ "     " + tr("E  Endurance (%d laps)") % Course.ENDURANCE


## Read the accepted drive state. Replay uses the recorded ignition, even
## when the input controller is disconnected or the live session disarmed.
func _power_readout() -> Dictionary:
	var sim := session.sim
	var c := sim.continuous
	if not _manta:
		return Boat.drive(c, sim.aux[0], 1.0, sim.state[3])
	var plane := Boat.water_plane(sim.state, sim.time(), session.lake)
	var hub := Manta.outboard(plane, c[1], session.spec.diameter)
	var flow := Manta.inflow(sim.state, plane, hub)
	var powered := sim.aux[Manta.IGNITION] > 0.5 and sim.modes[0] == Impact.FREE
	return Manta.Drive.sample(c, sim.aux[0], powered, hub[4], flow[0], session.spec)


func _energy_text(motor: Dictionary) -> String:
	var c := session.sim.continuous
	var text := ""
	if _nitro:
		text = "%.0f / %d mL    %.2f mL/s    %s %.0f °C" % [
			c[2] * session.spec.capacity, roundi(session.spec.capacity), motor.fuel_ml_s, tr("Engine"), motor.temp_c]
	else:
		text = "%.1f V    %.1f A    %d%%" % [motor.voltage, motor.current, roundi(c[2] * 100.0)]
		if _manta:
			text += "    %d mAh\n%s %.0f °C    ESC %.0f °C    %s %.0f °C" % [
				roundi(session.spec.capacity * 1000.0), tr("Motor"), motor.temp_c, motor.esc_c, tr("Battery"), motor.pack_c]
	if _manta and not session.depleted():
		if c[2] <= 0.1:
			text += "    " + tr("Reserve")
		elif motor.derated and (not _nitro or motor.temp_c > 115.0):
			text += "    " + tr("Power limited")
		var estimate := Manta.Drive.remaining_s(c, session.sim.time())
		if session.sim.time() >= 5.0 and estimate > 0.0 and estimate < 6000.0:
			var seconds := ceili(estimate)
			text += "    ≈ %02d:%02d" % [floori(seconds / 60.0), seconds % 60]
	return text


func _update_hud(speed: float, rpm: float, motor: Dictionary) -> void:
	var sim := session.sim
	var state := tr("Armed") if session.armed else tr("Space to arm") if _controls_ready else tr("Center controls")
	if session.paused:
		state = tr("Paused")
	if session.replaying:
		state = tr("Replay") if not session.paused else tr("Replay paused")
	if sim.modes[0] == Impact.RIGHTING:
		state = tr("Righting")
	var reason := _incident_reason()
	_incident.visible = not reason.is_empty()
	_guide.visible = not _incident.visible
	if _incident.visible:
		_reason.text = "%s    /    %.1f km/h" % [reason, sim.aux[Impact.SPEED] * 3.6]
		_damage.text = _damage_text()
		var retry := ""
		if session.course != null:
			var key := "S" if session.course.slalom else "T"
			if session.course.lap_target == Course.ENDURANCE:
				key = "E"
			retry = "%s  %s     " % [key, tr("Retry")]
		_actions.text = retry + tr("R  Retrieve     F  Replay     Esc  Home")
		_actions.text += "\n" + tr("4  Impact camera     L  Slow replay     N  Repair")
		if session.can_right():
			_actions.text += "     " + tr("U  Right boat")
		state = tr("Replay") if session.replaying else tr("Motor off")
	if session.slow_motion():
		state += "    ×0.25"
	if session.depleted():
		state = tr("Fuel depleted") if _nitro else tr("Battery depleted")
	if not _input_error.is_empty() and not session.paused:
		state = tr(_input_error)
	if not session.error.is_empty():
		state = session.error
	var source := tr("Keyboard")
	match _pilot.source():
		"gamepad": source = tr("Gamepad")
		"radio": source = tr("Radio")
	var title := ("MANTA 720 NITRO" if _nitro else "MANTA 720 ELECTRIC") if _manta else "SPRINT 460"
	var message := "%s    /    %s    /    %s    /    %s" % [title,
			tr("Waves") if waves else tr("Calm"), source, state]
	if not _incident.visible:
		if sim.aux[Impact.HULL] + sim.aux[Impact.PROP] + sim.aux[Impact.RUDDER] > 0.0:
			message += "\n" + _damage_text() + "     " + tr("N  Repair")
		message += "\n%.1f km/h     %d RPM     %s" % [
				speed * 3.6, roundi(motor.rpm if _nitro else rpm), _energy_text(motor)]
	if session.course != null:
		var c := session.course
		var result := tr("Slalom") if c.slalom else tr("Lap %d/3") % (c.laps + 1)
		if c.lap_target == Course.ENDURANCE:
			result = "%s %d/%d" % [tr("Lap"), c.laps + 1, c.lap_target]
		if c.finish_tick >= 0.0:
			result = tr("Finish")
		message += "\n%s     %05.2f s" % [tr("Invalid lap") if c.invalid else result, c.elapsed(int(sim.aux[Impact.AT]) if c.invalid else sim.tick)]
		if not session.best_seconds.is_empty():
			var key := session.result_key()
			if session.best_seconds.has(key):
				message += "     " + tr("Best %.2f s") % session.best_seconds[key]
	elif session.returned:
		message += "\n" + tr("Return complete")
	else:
		var distance := sqrt((sim.state[0] - 90.0) ** 2 + (sim.state[1] - 125.0) ** 2)
		message += "\n" + tr("Launch point  %.1f m") % distance
	_status.text = message


func _build_course() -> void:
	# The Blender jacket reaches the collision circle at local y = -0.10 m.
	var source := MARK.instantiate()
	var shape := (source.get_node("ClubMark") as MeshInstance3D).mesh
	source.free()
	for _gate: Array in Course.GATES:
		for _side in 2:
			var mark := MeshInstance3D.new()
			mark.mesh = shape
			var print_material := ShaderMaterial.new()
			print_material.shader = MARK_PRINT
			mark.material_override = print_material
			add_child(mark)
			_buoys.append(mark)
			_marker_insets.append(0.0)


func _update_course(clock: float) -> void:
	var course := session.course
	var gate_index := course.next if course != null else -1
	var changed := _marker_course != course or _marker_gate != gate_index
	_marker_course = course
	_marker_gate = gate_index
	var a := session.sim.aux
	var struck := int(a[Impact.MARK]) - 1
	for i in _buoys.size():
		if not changed and session.lake.waves.is_empty() and i != struck:
			if struck < 0:
				break
			continue
		var mark := _buoys[i]
		if changed:
			mark.visible = course != null or i < 2
		if not mark.visible:
			continue
		if changed:
			# Reset the full pose. Extracting Euler angles after a kick can
			# retain round-off in the old basis scale across retrievals.
			mark.basis = Basis.IDENTITY
			var index := i >> 1
			var row: Array = course.gates()[index] if course != null else Course.RETURN_BOX[0]
			var side := 1.0 if i % 2 else -1.0
			mark.position = Vector3(row[1] - side * row[2] * Course.HALF_WIDTH, 0.0,
					-row[0] - side * row[3] * Course.HALF_WIDTH)
			var active := course != null and index == course.next
			var mat := mark.material_override as ShaderMaterial
			mat.set_shader_parameter("jacket", Color("ffda18") if active else Color("ff4921") if i % 2 else Color.WHITE)
			mat.set_shader_parameter("gate", index + 1 if course != null else 0)
			_marker_insets[i] = Lake.shore_distance_validated(session.lake, -mark.position.z, mark.position.x)
			mark.position.y = 0.10 - float(session.lake.water_level_down_m)
		if i == struck:
			var age := maxf(0.0, clock - a[Impact.AT] * session.sim.dt())
			var shift := Impact.buoy_offset(a[Impact.KICK], age)
			var away := Vector3(-a[Impact.NE], 0, a[Impact.NN])
			mark.position = Vector3(a[Impact.EAST], 0.10 - float(session.lake.water_level_down_m),
					-a[Impact.NORTH]) + away * (Course.BUOY_RADIUS + shift)
			mark.basis = Basis(Vector3.UP.cross(away).normalized(), clampf(shift * 2.4, -0.65, 0.65))
		if not session.lake.waves.is_empty():
			var point := PackedFloat64Array([-mark.position.z, mark.position.x])
			mark.position.y = 0.10 - Lake.contact_height_down_validated(session.lake, point, clock, _marker_insets[i])
	_target.visible = course != null and not course.invalid and course.finish_tick < 0.0
	if not _target.visible:
		return
	var gate: Array = course.gates()[course.next]
	var point := Vector3(gate[1], 0.35, -gate[0])
	var size := get_viewport().get_visible_rect().size
	var screen: Vector2
	if camera.is_position_behind(point):
		screen = Vector2(0.0 if camera.to_local(point).x < 0.0 else size.x, size.y * 0.5)
	else:
		screen = camera.unproject_position(point)
	_target.text = tr("Gate %d") % (course.next + 1)
	_target.position = (screen - Vector2(32, 16)).clamp(Vector2(12, 12), size - Vector2(98, 95))
