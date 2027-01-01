## Playable ground-vehicle activity. Physics belongs exclusively to Session.
extends Node3D

## An accepted reset or state replacement has reached the activity scene.
signal activity_reset

const LANDING_SETTLE_TICKS := 120
const Wheel := preload("res://input/wheel.gd")
const Session = preload("res://sim/ground_vehicle/session.gd")
const Driver = preload("res://input/ground_vehicle_input.gd")
const Registry = preload("res://input/controller_registry.gd")
const UiInput = preload("res://ui/ui_input.gd")
const VehicleCatalog = preload("res://vehicles/ground/vehicle_catalog.gd")
const Dashboard = preload("res://vehicles/ground/ground_dashboard.gd")
const PrecisionTrail := preload("res://vehicles/ground/precision_trail.gd")
const PRECISION_MODE := 3
const CheckpointReview = preload("res://vehicles/ground/checkpoint_review.gd")
const CameraRig = preload("res://vehicles/ground/ground_camera.gd")
const CameraSettings := preload("res://render/camera/camera_settings.gd")
const CourseView = preload("res://vehicles/ground/course_view.gd")
const TrackView = preload("res://vehicles/ground/airfield_track_view.gd")
const RcGroundMaterial = preload("res://render/rc_ground_material.gd")
const SimEnvironment = preload("res://sim/environment.gd")
const FieldLoader = preload("res://data/field_loader.gd")
const FieldBuilder = preload("res://render/field.gd")
const RayTracingSession = preload("res://render/ray_tracing/flight_session.gd")
const GrassMask = preload("res://render/landscape_upgrade/scenery_grass_mask.gd")
const World = preload("res://render/world/world.gd")
const LakeReflection := preload("res://render/lake/lake_reflection.gd")
const LakeWorld = preload("res://render/lake/lake_world.gd")
const Scenery = preload("res://scenery/scenery.gd")
const CollisionSetup = preload("res://scenery/collision_setup.gd")
const VehicleDynamics := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const AirfieldTrack = preload("res://physics/ground_vehicle/airfield_track.gd")
const LightingConfig = preload("res://environment/time_of_day_config.gd")
const TimeOfDayLighting = preload("res://render/time_of_day_lighting.gd")
const SkyConfig = preload("res://environment/sky_appearance_config.gd")
const Spec = preload("res://spec.gd")
const Atmosphere = preload("res://render/atmosphere.gd")
const ShaderClock = preload("res://render/shader_clock.gd")
const Frames = preload("res://render/frames.gd")
const CarFoley := preload("res://audio/car_foley.gd")
const ContactMaterial := preload("res://audio/car_contact_material.gd")
const CarAudio = preload("res://audio/car_audio.gd")
const ElectricVoice = preload("res://audio/electric_car_voice.gd")
const NeveVoice := preload("res://vehicles/ground/neve_360_voice.gd")
const NitroAudio = preload("res://audio/nitro_engine_audio.gd")
const GroundEffects = preload("res://vehicles/ground/ground_effects.gd")
const GroundWetEffects = preload("res://vehicles/ground/ground_wet_effects.gd")
const SurfaceInteraction := preload("res://vehicles/ground/surface_interaction.gd")
const FieldDetail := preload("res://render/field_detail_preferences.gd")
const DirtGpu := preload("res://render/gpu_capability.gd")
const DIRT_LEVELS := ["off", "low", "medium", "high"]
const DamageView = preload("res://vehicles/ground/ground_damage_view.gd")
const ContactDebug = preload("res://vehicles/ground/contact_debug.gd")
const NitroExhaust = preload("res://vehicles/ground/nitro_exhaust.gd")
const LensStack = preload("res://render/lens/lens_stack.gd")
const LensSettings = preload("res://render/lens/lens_settings.gd")


## Only this detached object is visible to the writer thread. The activity publishes the verified
## temporary file on its owning thread, or removes it if the scene was cancelled during the write.
class CheckpointWriter extends RefCounted:
	var thread := Thread.new()
	var temporary := ""
	var destination := ""
	var candidate := {}
	var published := false
	var previous := ""
	var recovery := ""
	var retained := ""

	func write(snapshot: Dictionary) -> Error:
		candidate = Session.encode_checkpoint_snapshot(snapshot)
		if candidate.is_empty(): return ERR_INVALID_DATA
		var made := DirAccess.make_dir_recursive_absolute(temporary.get_base_dir())
		if made != OK: return made
		var contents := JSON.stringify(candidate, "\t", true, true).to_utf8_buffer()
		var error := write_temp(contents)
		if error != OK: return error
		var verify := FileAccess.open(temporary, FileAccess.READ)
		if verify == null: return ERR_FILE_CANT_READ
		if verify.get_length() != contents.size(): return ERR_FILE_CORRUPT
		for start in range(0, contents.size(), 64 * 1024):
			var end := mini(start + 64 * 1024, contents.size())
			if verify.get_buffer(end - start) != contents.slice(start, end): return ERR_FILE_CORRUPT
		return verify.get_error()

	func write_temp(contents: PackedByteArray) -> Error:
		var file := FileAccess.open(temporary, FileAccess.WRITE)
		if file == null: return FileAccess.get_open_error()
		file.store_buffer(contents)
		file.flush()
		return file.get_error()

	# Inspect the bytes actually replaced, after the new file is in place.
	# Parsing a long control tape must stay off the render thread. The original
	# build can discover a retained .previous file through CheckpointReview.
	func retire_backups() -> Error:
		for path: String in [previous, recovery]:
			if path.is_empty() or not FileAccess.file_exists(path): continue
			if _same_setup(path) and DirAccess.remove_absolute(path) == OK: continue
			if retained.is_empty(): retained = path
		return OK

	func _same_setup(path: String) -> bool:
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null: return false
		var parser := JSON.new()
		if parser.parse(file.get_as_text()) != OK or typeof(parser.data) != TYPE_DICTIONARY:
			return false
		var old: Dictionary = parser.data
		for key in ["format", "vehicle_id", "model_identity", "course_identity", "solver_identity"]:
			if typeof(old.get(key)) != typeof(candidate[key]) or old[key] != candidate[key]: return false
		return typeof(old.get("checkpoint_sha256")) == TYPE_STRING \
			and Session._checkpoint_hash(old) == old.checkpoint_sha256


## Adapts the scene's stopped/export-pending recording to the application exit guard.
class DepartureRecorder extends RefCounted:
	var _owner_ref: WeakRef

	var recording: bool:
		get:
			var current := _session()
			return is_instance_valid(current) and bool(current.get("recording"))
	var recording_generation: int:
		get:
			var current := _session()
			return int(current.get("recording_generation")) if is_instance_valid(current) else -1
	var note: String:
		get:
			var owner := _owner()
			if not is_instance_valid(owner):
				return ""
			var last_export: Dictionary = owner.get("_last_export")
			return str(last_export.get("error", ""))

	func _init(owner: Node) -> void:
		_owner_ref = weakref(owner)

	func _owner() -> Node:
		return _owner_ref.get_ref() as Node if _owner_ref != null else null

	func _session() -> Node:
		var owner := _owner()
		return owner.get("session") as Node if is_instance_valid(owner) else null

	func has_unsaved_recording() -> bool:
		var current := _session()
		return is_instance_valid(current) and (bool(current.get("recording")) \
			or bool(current.call("has_unexported_recording")))

	func stop(_path := "") -> Error:
		var owner := _owner()
		if not is_instance_valid(owner):
			return ERR_UNAVAILABLE
		return OK if bool(owner.call("_finish_recording")) else ERR_CANT_CREATE

	func discard_unsaved(expected_generation: int) -> bool:
		var owner := _owner()
		return is_instance_valid(owner) and bool(owner.call("_discard_departure_recording", expected_generation))


signal home_requested
var startup_error := ""
var vehicle_id := VehicleCatalog.DEFAULT_ID
## Stock paint id (data/vehicle_paints.json); "" drives the delivered paint. Render only.
var vehicle_skin := ""
## Set before entering the tree when AppRoot owns window-close and departure decisions.
var departure_managed := false
var _departure_guard_active := false
var _visual_adapter: Script
var _vehicle_entry := {}
var session: Node
var visual := {}
var dashboard: CanvasLayer
var camera: Camera3D
var camera_preferences := {}
var camera_rig = CameraRig.new()
var driver = Driver.new()
var user_args := PackedStringArray()
var scripted_controls := Callable() # deterministic test seam, sampled only on physics ticks
var controller_registry: RefCounted
var joy_axis_reader: Callable = func(id: int, axis: JoyAxis) -> float: return Input.get_joy_axis(id, axis)
var joy_button_reader: Callable = func(id: int, button: JoyButton) -> bool: return Input.is_joy_button_pressed(id, button)
var enable_audio := true
var enable_vehicle_effects := true
var _effects: Node3D
var _dirt: SurfaceInteraction
var _dirt_level := -1
var _dirt_requested := -1
var _track_root: Node3D
var _nitro_exhaust: CPUParticles3D
var _wet_effects: Node3D
var _damage_view: RefCounted
## Repair bill, as for airplanes. Off with --accident-report=off, in scripted runs and when a caller clears the flag.
const VehicleBill := preload("res://ui/vehicle_bill.gd")
var accident_reports_enabled := true
var _bill: Node
var _effects_time_s := 0.0
var enable_course_visual := true
## Production shares the aircraft field. Synthetic ramps remain an explicit research/test fixture.
var use_practice_fixture := false
var field_path: String = FieldLoader.DEFAULT_PATH
var field := {}
var lighting_config: Dictionary = LightingConfig.defaults()
var night_options := {}
var sky_config: Dictionary = SkyConfig.defaults()
## LENS-01 (docs/plans/lens-screen-effects.md): rain on the chase lens, mud and water thrown by the wheels, damage dust,
## and blood if the vehicle runs into the driver in the pilot view. Null when disabled.
var _lens: LensStack
## Camera rig mode → lens view (chase, pilot, orbit, and the fixed track overview as a tripod camera).
const LENS_VIEWS := ["chase", "pilot", "orbit", "flyby", "fpv"]
var _lighting := {}
var _environment: Environment
var _sun: DirectionalLight3D
var _field_node: Node3D
var _grass: Node3D
var _lake_ambience: AudioStreamPlayer3D
## VQ-RT: this activity's optional ray tracing (render/ray_tracing/flight_session.gd, shared by every vehicle family).
var _ray_tracing := RayTracingSession.new()
var _presentation_context := {}
var mode := 0
var _trail: PrecisionTrail
var _automatic_orbit := false
var _heading_arrow: Polygon2D
var _course := {}
var _model := {}
var _focused := true
var _foley: CarFoley
var _obstacle_proxies: Array = []
var _impact_materials := {}
var _sound: CarAudio
var _nitro_sound: NitroAudio
var checkpoint_path := "user://rcv/checkpoint.json"
var _checkpoint := {}
var _checkpoint_writer: CheckpointWriter
signal checkpoint_save_finished(saved: bool)
var _checkpoint_backup_path := ""
var _retained_checkpoint_path := ""
var _jump_time := -1.0
var _airtime := 0.0
var _best_jump := 0.0
var _landing_pending := false
var _landing_tick := 0
var _show_diagnostics := false
var _snapshot := PackedFloat64Array()
var _previous := PackedFloat64Array()
var _record_export_pending := false
var _last_export := {}
var _previous_auto_quit := true
var _owns_auto_quit := false
var _departure_recorder: DepartureRecorder
var _contact_debug: MeshInstance3D
var _render_road: Callable
var _render_surface_key := ""
var _parked_tracks_drawn := false
var _drawn_up_m := 0.0
var _audio_weight_n := 0.0
var _controller_device_id := -1
var _controller_generation := 0
var _controller_requires_selection := false
var _keyboard_neutral_gate := false
var _source_controller_registry: RefCounted
var _last_controls := {}
var _track_drive_scale := 1.0
var _shortcut_buttons := {}
var _pending_spawn_id := ""
var _run_was_driven := false
var _initial_spawn_state := PackedByteArray()
var _initial_spawn_damage := PackedByteArray()
var _initial_spawn_events: Array = []

var startup_checkpoint := Callable()

func _ready() -> void:
	if not startup_checkpoint.is_valid():
		prepare_activity()


func prepare_activity() -> void:
	name = "GroundVehicleActivity"
	_vehicle_entry = VehicleCatalog.entry(vehicle_id)
	if _vehicle_entry.is_empty():
		startup_error = "Unknown ground vehicle: " + vehicle_id
		set_physics_process(false)
		set_process(false)
		return
	_visual_adapter = load(_vehicle_entry.model_path) as Script
	if _visual_adapter == null:
		startup_error = "Ground vehicle visual adapter is unavailable"
		set_physics_process(false)
		set_process(false)
		return
	if vehicle_id != VehicleCatalog.DEFAULT_ID and checkpoint_path == "user://rcv/checkpoint.json":
		checkpoint_path = "user://rcv/%s-checkpoint.json" % vehicle_id
	_presentation_context = World.presentation_context()
	_initialize_driving_devices()
	_connect_controller_registry()
	if not departure_managed:
		_previous_auto_quit = get_tree().auto_accept_quit
		get_tree().auto_accept_quit = false
		_owns_auto_quit = true
	session = Session.new()
	session.name = "GroundVehicleSession"
	add_child(session)
	var prepared: bool = session.prepare_default({}, vehicle_id) if use_practice_fixture else _prepare_airfield()
	if not prepared:
		if startup_error.is_empty(): startup_error = session.load_error
		set_physics_process(false)
		set_process(false)
		return
	_model = session.model_snapshot()
	_course = session.course_snapshot()
	# The camera, wheels and track mesh sample the surface. The session owns scenery collisions.
	# The Windows extension differs from the reference terrain at some coordinates.
	var freeze := OS.get_name() != "Windows"
	_render_road = _make_render_road(_course, freeze)
	if _course.has("track") and not use_practice_fixture and enable_course_visual:
		_render_surface_key = _drive_surface_key(_course, freeze)
	if startup_checkpoint.is_valid() and not await startup_checkpoint.call("Preparing resources"):
		return
	visual = _visual_adapter.build(vehicle_skin)
	if not visual.ok:
		startup_error = visual.error
		set_physics_process(false)
		set_process(false)
		return
	add_child(visual.root)
	camera_rig.bind_front(vehicle_id, visual)
	# SA-08: a Projected shadow selection also gives the car its planar shadow, on the drawn course surface.
	preload("res://render/vehicle_shadow_cue.gd").attach(self, visual.root, _lighting,
		func(x: float, z: float) -> float: return _drawn_surface(-z, x).height_m)
	if _vehicle_entry.nitro: visual["gear_ratio"] = float(_model.powertrain.gear_ratio)
	visual["has_shell"] = visual.nodes.has("Body")
	if visual.has_shell:
		_damage_view = DamageView.new()
		if not _damage_view.prepare(visual):
			startup_error = "Vehicle damage bindings are unavailable"
			set_physics_process(false)
			set_process(false)
			return
	if enable_vehicle_effects:
		_effects = GroundEffects.new()
		_effects.regional_dirt = true
		_effects.dust_enabled = FieldDetail.vehicle_dirt != "off"
		if not _effects.prepare(visual, self):
			startup_error = "Vehicle effects bindings are unavailable"
			set_physics_process(false)
			set_process(false)
			return
		_wet_effects = GroundWetEffects.new()
		_wet_effects.tick_driven = true
		_wet_effects.quality = 0 # Allocate only the effective tier when the dashboard is ready.
		_wet_effects.audio_enabled = enable_audio
		if not _wet_effects.prepare(visual, self):
			startup_error = "Vehicle wet effects bindings are unavailable"
			set_physics_process(false)
			set_process(false)
			return
		if _vehicle_entry.nitro:
			_nitro_exhaust = NitroExhaust.new()
			_nitro_exhaust.position = visual.get("exhaust_position", Vector3(0.12, 0.1, 0.0))
			_nitro_exhaust.direction = visual.get("exhaust_direction", Vector3(1, 0.1, 0.15))
			visual.root.add_child(_nitro_exhaust)
	_contact_debug = ContactDebug.new()
	_contact_debug.visible = false
	add_child(_contact_debug)
	if not use_practice_fixture and enable_course_visual:
		Atmosphere.configure_appearance(sky_config)
		if startup_checkpoint.is_valid():
			var world := await World.build_staged(self, field, _build_airfield_staged, {}, _lighting, night_options, startup_checkpoint)
			if world.get("cancelled", false):
				return
			_environment = world.environment
			_sun = world.get("sun") as DirectionalLight3D
		else:
			var built := World.build(self, field, _build_airfield, {}, _lighting, night_options)
			_environment = built.environment
			_sun = built.get("sun") as DirectionalLight3D
		if not startup_error.is_empty():
			session.free()
			session = null
			set_physics_process(false)
			set_process(false)
			return
	else:
		ShaderClock.register()
		Atmosphere.state = {}
		var environment := WorldEnvironment.new()
		_environment = Atmosphere.environment(_lighting)
		environment.environment = _environment
		add_child(environment)
		var sun := Atmosphere.create_sun(self, _lighting)
		_sun = sun
		sun.directional_shadow_max_distance = 35.0
		# Keep the close-course cap when global shadow preferences are previewed or reverted.
		Atmosphere.ShadowSettings.set_distance_cap(sun, 35.0)
		if enable_course_visual: _track_root = CourseView.build(self, _course)
	camera = Camera3D.new()
	camera.set_meta(CameraSettings.SUN_AFTERIMAGE_META, camera_preferences.get("camera_sun_afterimage", false))
	# CAM-26: 5 cm, not 1 cm. The 24-bit depth step grows as z²/near (6 m at 1 km with 1 cm); the closest camera
	# (orbit 0.9 m from the truck, 0.12 m above the ground) never comes near 5 cm of a surface.
	camera.near = 0.05
	camera.far = Spec.CAMERA.far
	add_child(camera)
	camera.make_current()
	if is_instance_valid(_field_node) and field_path == FieldLoader.DEFAULT_PATH \
			and RenderingServer.get_current_rendering_method() == "forward_plus":
		add_to_group(FieldDetail.GRASS_HOSTS)
		refresh_runway_grass()
	_start_ray_tracing()
	dashboard = Dashboard.new()
	dashboard.vehicle_name = _vehicle_entry.name
	dashboard.nitro = _vehicle_entry.nitro
	dashboard.crawler = _vehicle_entry.get("crawler", false)
	dashboard.tracked = _vehicle_entry.get("tracked", false)
	dashboard.has_shell = visual.has_shell
	dashboard.has_lights = _effects != null
	dashboard.airfield = not use_practice_fixture
	dashboard.track_available = _course.has("track")
	for spawn: Dictionary in _course.get("spawns", []):
		if spawn.id == "lake_shore": dashboard.lake_available = true
	add_child(dashboard)
	_bill = VehicleBill.create(self, vehicle_id, _vehicle_entry.name, accident_reports_enabled)
	dashboard.configure_model(_model)
	if dashboard.tracked:
		dashboard.independent_tracks.toggled.connect(_set_independent_tracks)
		_heading_arrow = Polygon2D.new()
		_heading_arrow.name = "VehicleHeading"
		_heading_arrow.polygon = PackedVector2Array([Vector2(11, 0), Vector2(-7, 8), Vector2(-3, 0), Vector2(-7, -8)])
		_heading_arrow.color = Color("ffda59")
		var border := Line2D.new()
		border.points = _heading_arrow.polygon
		border.closed = true
		border.width = 2.0
		border.default_color = Color("1c2127")
		_heading_arrow.add_child(border)
		_heading_arrow.hide()
		dashboard.add_child(_heading_arrow)
	dashboard.action_requested.connect(handle_action)
	dashboard.controller_selected.connect(select_driving_device)
	dashboard.mode_selected.connect(_select_mode)
	dashboard.experiment_requested.connect(_experiment)
	dashboard.spawn_selected.connect(_select_spawn)
	_capture_initial_spawn()
	session.event_added.connect(_event)
	session.faulted.connect(func(reason: String):
		open_garage()
		dashboard.message("Simulation paused: " + reason, "Simulación en pausa: " + reason))
	session.tick_advanced.connect(_accepted_tick)
	session.recording_limit_reached.connect(_on_recording_limit)
	session.recording_interrupted.connect(_on_recording_interrupted)
	_snapshot = session.state_snapshot()
	_previous = _snapshot.duplicate()
	if enable_audio:
		_build_audio()
	_start_lens()
	open_garage()
	_capture_initial_controller_selection()
	_refresh_controller_ui()
	_process(0.0)
	_update_camera_status()


func _capture_initial_spawn() -> void:
	_initial_spawn_state = session.state_snapshot().to_byte_array()
	_initial_spawn_damage = session.damage_snapshot().to_byte_array()
	_initial_spawn_events = session.event_tape_snapshot()
	_run_was_driven = false


static func _make_render_road(course: Dictionary, freeze: bool) -> Callable:
	var surface_course := course.duplicate()
	surface_course.erase("scenery_walls")
	surface_course.erase("scenery_bins")
	# Keep reference sampling on Windows. Its immutable bridge geometry
	# otherwise gets rebuilt for every camera and bogie query.
	if not freeze and course.get("track", {}).has("bridge"):
		surface_course.bridge_boxes = SimEnvironment.AirfieldCourse._bridge_boxes(course.track)
	return SimEnvironment.course_road(surface_course, freeze)


func _can_choose_initial_spawn() -> bool:
	return not _run_was_driven and session.tick == 0 and session.run_valid \
		and not session.recording and not session.has_unexported_recording() and session.recording_generation == 0 \
		and session.control_tape_snapshot().is_empty() and session.recovery_actions_snapshot().is_empty() \
		and session.event_tape_snapshot() == _initial_spawn_events \
		and session.state_snapshot().to_byte_array() == _initial_spawn_state \
		and session.damage_snapshot().to_byte_array() == _initial_spawn_damage


func _select_spawn(id: String) -> void:
	if _departure_guard_active or not dashboard.menu_visible or not session.paused or not dashboard.spawn_ids.has(id):
		return
	if mode == PRECISION_MODE and _trail == null:
		if id == PrecisionTrail.SPAWN:
			return
		_select_mode(0)
	if id == session.spawn_id:
		_clear_spawn_proposal()
	elif _can_choose_initial_spawn():
		if session.reset(id):
			_after_reset()
		else:
			dashboard.select_spawn(session.spawn_id)
	else:
		_pending_spawn_id = id
		dashboard.set_spawn_proposal(session.spawn_id, id)


func _clear_spawn_proposal(fresh_start := false) -> void:
	if mode == PRECISION_MODE and (session.spawn_id != PrecisionTrail.SPAWN or (_trail == null and not fresh_start)):
		_select_mode(0)
	_pending_spawn_id = ""
	if is_instance_valid(dashboard) and dashboard.is_node_ready():
		dashboard.set_spawn_proposal(session.spawn_id)


func _restart_at_spawn() -> void:
	if _pending_spawn_id.is_empty() or not dashboard.menu_visible or not session.paused:
		return
	if not _finish_recording():
		return
	if session.reset(_pending_spawn_id):
		_after_reset()
	else:
		dashboard.message(tr("Start could not be changed. Current run kept."), tr("Start could not be changed. Current run kept."))


func _update_camera_status() -> void:
	dashboard.update_camera(camera_rig.mode)


## Driving owns a local selection. Aircraft profiles and menu preferences survive
## a visit to the garage; a raw radio is never interpreted as an Xbox axis layout.
func _initialize_driving_devices() -> void:
	_source_controller_registry = controller_registry
	controller_registry = Registry.new()
	_refresh_driving_devices()
	if _source_controller_registry != null:
		_source_controller_registry.devices_changed.connect(_refresh_driving_devices)
	else:
		Input.joy_connection_changed.connect(_native_connection_changed)
	var preferred := -1
	if _source_controller_registry != null:
		preferred = _source_controller_registry.selected_device_id("flight")
	if not _is_flight_gamepad(_registry_device_for_id(preferred)):
		preferred = -1
		for record: Dictionary in controller_registry.get_devices():
			if _is_flight_gamepad(record):
				preferred = int(record.id)
				break
	controller_registry.select_device("flight", preferred)


func _native_connection_changed(id: int, connected: bool) -> void:
	if not connected:
		controller_registry.disconnect_device(id)
	_refresh_driving_devices.call_deferred()


func _refresh_driving_devices() -> void:
	var observations: Array = []
	if _source_controller_registry != null:
		for record: Dictionary in _source_controller_registry.get_devices():
			if record.get("connected", false): observations.append(record)
	else:
		for id: int in Input.get_connected_joypads():
			var record := Input.get_joy_info(id)
			record.merge({"id": id, "name": Input.get_joy_name(id), "guid": Input.get_joy_guid(id),
				"known": Input.is_joy_known(id), "kind": "gamepad" if Input.is_joy_known(id) else "joystick"}, true)
			observations.append(record)
	controller_registry.update_devices(observations)
	_refresh_controller_ui()


func select_driving_device(device: int) -> void:
	if device >= 0 and not _is_flight_gamepad(_registry_device_for_id(device)):
		return
	if controller_registry.select_device("flight", device):
		# Selecting the same item is also an explicit reconnect acknowledgement.
		apply_controller_selection(device)
	_refresh_controller_ui()


func _refresh_controller_ui() -> void:
	if dashboard == null or controller_registry == null:
		return
	var selected := _registry_selected_device_id("flight")
	dashboard.set_controllers(controller_registry.get_devices(), selected, _controller_requires_selection)
	UiInput.set_gamepad(selected if _has_flight_gamepad() else -1)
	_sync_lesson_controls()


func _sync_lesson_controls() -> void:
	if _trail != null:
		_trail.gamepad = dashboard._using_gamepad
		_trail.camera_button = dashboard.camera_binding
		_trail.independent_tracks = driver.independent_tracks()


func _set_independent_tracks(enabled: bool) -> void:
	if not session.paused or not dashboard.menu_visible:
		dashboard.independent_tracks.set_pressed_no_signal(driver.independent_tracks())
		return
	driver.set_track_limit(_model.track_steer_fraction if enabled else 0.0)
	_last_controls = {}
	dashboard.reset_track_help()
	_refresh_controller_ui()
	_sync_lesson_controls()


func _build_airfield() -> void:
	_attach_airfield(_build_airfield_field(_airfield_exclusions()))


func _build_airfield_staged() -> Dictionary:
	var field_node := await FieldBuilder.build_staged(field, _lighting, _airfield_exclusions(), startup_checkpoint,
		_course.get("track", {}), true, false, true, false, true)
	if field_node == null:
		return {cancelled = true}
	var build_ms := float(field_node.get_meta("field_build_ms", 0.0))
	var attach_started := Time.get_ticks_usec()
	_attach_airfield(field_node)
	return {field_build_ms = build_ms + (Time.get_ticks_usec() - attach_started) / 1000.0}


func _airfield_exclusions() -> Array:
	var exclusions: Array = []
	if _course.has("track"):
		var track: Dictionary = _course.track
		var access: Dictionary = track.access
		var half := float(access.width_m) * 0.5 + float(track.shoulder_m)
		var points := PackedVector2Array([
			Vector2(float(access.north_min_m) - float(track.shoulder_m), float(access.east_m) - half),
			Vector2(access.north_max_m, float(access.east_m) - half),
			Vector2(access.north_max_m, float(access.east_m) + half),
			Vector2(float(access.north_min_m) - float(track.shoulder_m), float(access.east_m) + half)])
		exclusions.append(GrassMask._record("rc-access", "dirt_track", points))
		camera_rig.track_center = Vector3(track.center_east_m, 0.0, -float(track.center_north_m))
	return exclusions


## Only the activity's validated road uses this key. Bind the sampled geometry
## directly so edits to a course cannot reuse stale heights or coverage. Flight
## uses a coarser grid and a different road callback. Paint stays per instance.
static func _drive_surface_key(course: Dictionary, freeze: bool) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(var_to_bytes([course.track, course.surface_rects, course.lake, course.wet_bounds,
		TrackView.GRID_STEP_M, TrackView.BANKED_GRID_STEP_M, freeze, VehicleDynamics.backend_identity()]))
	return "drive:" + hashing.finish().hex_encode()


func _attach_airfield(field_node: Node3D) -> void:
	var lake_error := str(field_node.get_meta("lake_error", ""))
	if not lake_error.is_empty():
		startup_error = "Lake configuration refused: " + lake_error
		field_node.free()
		return
	add_child(field_node)
	_field_node = field_node
	_lake_ambience = LakeWorld.ambience_player(field_node)
	var ground_material := RcGroundMaterial.configure_field(field_node)
	if _course.has("track"):
		var track_view := TrackView.build(_course, _render_road, ground_material,
			{track_bands = true, cache_key = _render_surface_key})
		_configure_track_lighting(track_view)
		add_child(track_view)
		_track_root = track_view
		var surface := track_view.get_node_or_null("DirtLoopSurface") as MeshInstance3D
		if surface != null and ground_material != null:
			# Shared field lighting updates must reach the shoulder material too.
			var materials: Array = field_node.get_meta("lighting_materials")
			materials.append(surface.material_override)


## Compatibility compiles a spotlight variant when a beam first overlaps a
## sign, even for unshaded text. Keep the lettering visible to the camera
## while only the board and its supports receive the vehicle lights.
func _configure_track_lighting(track_view: Node3D) -> void:
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	const SIGN_TEXT_LAYER := 1 << 15
	for label: Label3D in track_view.find_children("*", "Label3D", true, false):
		if not label.shaded:
			label.layers = SIGN_TEXT_LAYER
	for light: SpotLight3D in visual.root.find_children("*", "SpotLight3D", true, false):
		light.light_cull_mask &= ~SIGN_TEXT_LAYER


func _build_airfield_field(exclusions: Array) -> Node3D:
	return FieldBuilder.build(field, _lighting, exclusions, _course.get("track", {}), false, true, true, false, true)


func _prepare_airfield() -> bool:
	var loaded := FieldLoader.load_from(field_path)
	if not loaded.ok:
		startup_error = "; ".join(loaded.errors)
		return false
	var checked_light := LightingConfig.validate(lighting_config)
	var checked_sky := SkyConfig.validate(sky_config)
	if not checked_light.ok or not checked_sky.ok:
		startup_error = "; ".join(checked_light.errors) + "; ".join(checked_sky.errors)
		return false
	lighting_config = checked_light.config
	sky_config = checked_sky.config
	_lighting = TimeOfDayLighting.snapshot(lighting_config) if lighting_config.mode != "legacy" else {}
	field = loaded.field
	var lake := LakeWorld.resolve(field, Scenery.options())
	if not lake.ok:
		startup_error = "; ".join(lake.errors)
		return false
	camera_rig.pilot_position = Frames.ned_to_render([field.pilot.north, field.pilot.east, field.pilot.down - field.pilot.eye_height])
	# CR-AUD-14: the same obstacle inventory the aircraft collide with; a refused build keeps the course walls only.
	# The car circuit's dressing (tyre stacks) is part of that inventory on its field.
	var circuit: Dictionary = {}
	if AirfieldTrack.matches_field(field):
		var circuit_result: Dictionary = AirfieldTrack.load_default()
		circuit = circuit_result.track if bool(circuit_result.get("ok", false)) else {}
	var obstacles: Dictionary = CollisionSetup.build(field, circuit)
	if not bool(obstacles.get("ok", false)):
		push_warning("Ground vehicle scenery collision unavailable: " + "; ".join(obstacles.get("errors", [])))
	else:
		_obstacle_proxies = obstacles.world.proxies
		camera_rig.bind_obstacles(obstacles.world)
	return session.prepare_airfield(loaded, {}, lake.lake, vehicle_id,
		obstacles.get("world", {}) if bool(obstacles.get("ok", false)) else {})

func _build_audio() -> void:
	if _vehicle_entry.nitro:
		_nitro_sound = NitroAudio.create(self)
	else:
		_sound = CarAudio.new()
		_sound.voice = NeveVoice.new() if vehicle_id == "neve-360" else ElectricVoice.new()
		_sound.volume_db = -9.0
		_sound.unit_size = 4.0
		_sound.max_distance = 50.0
		add_child(_sound)
	_impact_materials = ContactMaterial.index(_obstacle_proxies)
	_obstacle_proxies = []
	_foley = CarFoley.new()
	_car_audio().add_child(_foley)
	_foley.prepare(_wet_effects != null)
	_car_audio().voice.set_surfaces(_course.get("surface_rows", []))
	_reset_audio()

func _car_audio() -> CarAudio:
	return _nitro_sound if _nitro_sound != null else _sound

func _reset_audio() -> void:
	var player := _car_audio()
	if player != null:
		# Use a fixed reference acceleration even in reduced-gravity experiments.
		_audio_weight_n = (float(_model.sprung_mass_kg) + 4.0 * float(_model.unsprung_mass_kg)) * 9.81
		player.observe(session.telemetry_snapshot(), {}, true, enable_audio)
		_foley.reset()

func _physics_process(_delta: float) -> void:
	if not startup_error.is_empty() or session == null or not session.prepared:
		return
	var controls := _read_controls()
	if scripted_controls.is_valid():
		controls = scripted_controls.call(session.tick)
	elif not session.paused:
		# Resume must see the raw neutral state, including a held direction button.
		if driver.independent_tracks():
			driver.follow_track_mixer(controls, _snapshot[VehicleDynamics.STEER] / _model.max_steer_angle_rad, _track_drive_scale)
		Driver.apply_direction(controls, session.forward_speed_m_per_s(), _vehicle_entry.get("nitro", false))
	_last_controls = controls
	if not controls.get("armed", false) and not session.paused:
		open_garage()
		dashboard.message("Controls unavailable. Release them and check the selected device.", "Controles no disponibles. Suéltalos y revisa el dispositivo seleccionado.")
	if session.tick_once(controls):
		_update_landing_award()

func _update_landing_award() -> void:
	if not _landing_pending or session.tick < _landing_tick + LANDING_SETTLE_TICKS:
		return
	_landing_pending = false
	var state: PackedFloat64Array = session.state_snapshot()
	var upright := Frames.quat_to_render(state.slice(6, 10)).y.dot(Vector3.UP) > 0.65
	var telemetry: Dictionary = session.telemetry_snapshot()
	var supported := false
	for contact in telemetry.get("wheel_in_contact", PackedByteArray()):
		supported = supported or contact != 0
	supported = supported and not telemetry.get("airborne", true)
	var submerged := float(telemetry.get("environment", {}).get("body_submersion", 0.0)) >= 0.5
	if upright and supported and session.run_valid and not submerged:
		_best_jump = maxf(_best_jump, _airtime)
		dashboard.message("Landed! %.2f s in the air. Best %.2f s." % [_airtime, _best_jump], "¡Aterrizaje! %.2f s en el aire. Mejor %.2f s." % [_airtime, _best_jump])
	elif submerged:
		dashboard.message("Submerged landing: not scored. R recovers the truck.", "Aterrizaje sumergido: sin puntuar. R recupera el carro.")
	elif not upright:
		dashboard.message("Rollover. Try less approach speed; R recovers the truck.", "Volcamiento. Prueba con menos velocidad; R recupera el carro.")
	else:
		dashboard.message("Landing not scored: settle on the wheels in an unassisted run.", "Aterrizaje sin puntuar: apoya las ruedas en un recorrido sin asistencia.")

func _read_controls() -> Dictionary:
	var joy: Dictionary = _registry_joy_controls() if controller_registry != null else {"connected": false}
	var keys := {"accelerate": _key(KEY_W), "reverse": _key(KEY_S),
		"brake": _key(KEY_SPACE), "blocked": not _focused, "focused": _focused}
	if driver.independent_tracks():
		keys.right_forward = _key(KEY_UP)
		keys.right_reverse = _key(KEY_DOWN)
		keys.precision = _key(KEY_SHIFT)
	else:
		keys.accelerate = keys.accelerate or _key(KEY_UP)
		keys.reverse = keys.reverse or _key(KEY_DOWN)
		keys.left = _key(KEY_A) or _key(KEY_LEFT)
		keys.right = _key(KEY_D) or _key(KEY_RIGHT)
	if controller_registry != null:
		keys.blocked = keys.blocked or _controller_requires_selection or _keyboard_neutral_gate
	var controls: Dictionary = driver.sample(keys, joy)
	# Scale the keyboard axes before direction interlock and recording.
	# Keep the pedal and analogue devices at full authority.
	if _vehicle_entry.get("tracked", false) and not driver.independent_tracks() and controls.source == "keyboard" and _key(KEY_SHIFT):
		controls.steering *= 0.35
		controls.throttle *= 0.45
	if controller_registry != null and _keyboard_neutral_gate:
		_keyboard_neutral_gate = false
	return controls

func _registry_joy_controls() -> Dictionary:
	var device: int = _registry_selected_device_id("flight")
	if device < 0:
		if _controller_device_id >= 0 and not _controller_requires_selection:
			_begin_controller_loss("Controller selection cleared.", "Selección de control cancelada.")
		return {"connected": false}
	var record: Dictionary = _registry_device_for_id(device)
	if not _is_flight_gamepad(record):
		if not _controller_requires_selection or _controller_device_id != device:
			_controller_device_id = device
			_controller_generation = int(record.get("generation", 0))
			_begin_controller_loss("Select a connected, recognized gamepad for driving.", "Selecciona un mando reconocido y conectado para conducir.")
		return {"connected": false}
	var generation: int = int(record.get("generation", 0))
	if device != _controller_device_id:
		if not apply_controller_selection(device):
			return {"connected": false}
	elif generation != _controller_generation:
		if not _controller_requires_selection:
			_controller_generation = generation
			_begin_controller_loss("Controller connection changed. Select it again to continue.", "La conexión del mando cambió. Selecciónalo otra vez para continuar.")
		return {"connected": false}
	if _controller_requires_selection:
		return {"connected": false}
	return _joy_controls(device)

func _joy_controls(device: int) -> Dictionary:
	var joy := {"connected": true, "device_id": device,
		"left_x": joy_axis_reader.call(device, JOY_AXIS_LEFT_X),
		"right_trigger": joy_axis_reader.call(device, JOY_AXIS_TRIGGER_RIGHT),
		"left_trigger": joy_axis_reader.call(device, JOY_AXIS_TRIGGER_LEFT),
		"reverse": joy_button_reader.call(device, JOY_BUTTON_B)}
	if driver.independent_tracks():
		joy.left_y = joy_axis_reader.call(device, JOY_AXIS_LEFT_Y)
		joy.right_y = joy_axis_reader.call(device, JOY_AXIS_RIGHT_Y)
	return joy

func _connect_controller_registry() -> void:
	if controller_registry == null or not controller_registry.has_signal("selection_changed"):
		return
	var callback := Callable(self, "_on_controller_selection_changed")
	if not controller_registry.is_connected("selection_changed", callback):
		controller_registry.connect("selection_changed", callback)

func _capture_initial_controller_selection() -> void:
	if controller_registry == null:
		return
	var device: int = _registry_selected_device_id("flight")
	if device < 0:
		return
	var record: Dictionary = _registry_device_for_id(device)
	_controller_device_id = device
	_controller_generation = int(record.get("generation", 0))
	if not _is_flight_gamepad(record):
		_begin_controller_loss("Select a connected, recognized gamepad for driving.", "Selecciona un mando reconocido y conectado para conducir.")

func _registry_selected_device_id(role: String) -> int:
	if controller_registry == null or not controller_registry.has_method("selected_device_id"):
		return -1
	var result: Variant = controller_registry.call("selected_device_id", role)
	return int(result) if typeof(result) == TYPE_INT else -1

func _registry_device_for_id(device: int) -> Dictionary:
	if controller_registry == null or device < 0 or not controller_registry.has_method("device_for_id"):
		return {}
	var result: Variant = controller_registry.call("device_for_id", device)
	return result if typeof(result) == TYPE_DICTIONARY else {}

func _is_flight_gamepad(record: Dictionary) -> bool:
	return typeof(record.get("connected")) == TYPE_BOOL and record.connected \
		and typeof(record.get("known")) == TYPE_BOOL and record.known \
		and typeof(record.get("kind")) == TYPE_STRING and record.kind == "gamepad" and record.kind != "radio"

func _on_controller_selection_changed(role: String, device: int) -> void:
	if role != "flight":
		return
	if device >= 0:
		apply_controller_selection(device)
		return
	var prior: Dictionary = _registry_device_for_id(_controller_device_id)
	var lost_or_changed: bool = prior.is_empty() or prior.get("connected", false) != true \
		or int(prior.get("generation", 0)) != _controller_generation
	if lost_or_changed:
		_begin_controller_loss("Controller disconnected. Select a controller or keyboard to continue.", "Control desconectado. Selecciona un mando o el teclado para continuar.")
	else:
		apply_controller_selection(-1)

func apply_controller_selection(device: int) -> bool:
	if controller_registry == null or _registry_selected_device_id("flight") != device:
		return false
	_shortcut_buttons.clear()
	if device == -1:
		_controller_device_id = -1
		_controller_generation = 0
		_controller_requires_selection = false
		_keyboard_neutral_gate = true
		driver.reset()
		open_garage()
		_refresh_controller_ui()
		return true
	if device < 0:
		return false
	var record: Dictionary = _registry_device_for_id(device)
	_controller_device_id = device
	_controller_generation = int(record.get("generation", 0))
	if not _is_flight_gamepad(record):
		_begin_controller_loss("Select a connected, recognized gamepad for driving.", "Selecciona un mando reconocido y conectado para conducir.")
		return false
	_controller_requires_selection = false
	_keyboard_neutral_gate = false
	driver.reset()
	open_garage()
	_refresh_controller_ui()
	return true

func _begin_controller_loss(message_en: String, message_es: String) -> void:
	if not _controller_requires_selection:
		_shortcut_buttons.clear()
		_controller_requires_selection = true
		_keyboard_neutral_gate = false
		driver.reset()
		open_garage()
		if dashboard != null:
			dashboard.message(message_en, message_es)
		_refresh_controller_ui()

## Broad class of the device currently driving this vehicle. A lost device needs explicit reselection.
func telemetry_input_class() -> String:
	if controller_registry == null or _controller_requires_selection:
		return "unknown"
	if _registry_selected_device_id("flight") < 0:
		return "keyboard"
	return "gamepad" if _has_flight_gamepad() else "unknown"


func _has_flight_gamepad() -> bool:
	if controller_registry == null or _controller_requires_selection:
		return false
	var device: int = _registry_selected_device_id("flight")
	if device < 0:
		return false
	var record: Dictionary = _registry_device_for_id(device)
	return _is_flight_gamepad(record) and device == _controller_device_id \
		and int(record.get("generation", 0)) == _controller_generation

func _accept_controller_button(device: int) -> bool:
	if controller_registry == null:
		return false
	for role: String in ["ui", "flight"]:
		if _registry_selected_device_id(role) != device:
			continue
		var record: Dictionary = _registry_device_for_id(device)
		if record.get("connected", false) != true:
			continue
		if role == "flight" and (not _is_flight_gamepad(record) or _controller_requires_selection or not _has_flight_gamepad()):
			continue
		return true
	return false


func _accept_driving_controller_button(device: int) -> bool:
	return controller_registry != null and device == _controller_device_id \
		and not _controller_requires_selection and _registry_selected_device_id("flight") == device \
		and _has_flight_gamepad()

func _key(code: Key) -> bool:
	return Input.is_physical_key_pressed(code)

# Conservative allocation limits until real-device qualification. Never
# rewrite the saved preference when another renderer or adapter is active.
static func dirt_tier(requested: int, method: String, gpu_class: String) -> int:
	if gpu_class == "software" or (gpu_class == "integrated" and method == "gl_compatibility"):
		return mini(requested, 1)
	if method == "gl_compatibility" or gpu_class == "integrated":
		return mini(requested, 2)
	return requested


func _refresh_dirt() -> void:
	var requested := maxi(0, DIRT_LEVELS.find(FieldDetail.vehicle_dirt))
	if requested == _dirt_requested:
		return
	_dirt_requested = requested
	var level := requested
	var reason := ""
	if requested > 1 and DisplayServer.get_name() != "headless":
		var method := RenderingServer.get_current_rendering_method()
		var gpu: String = DirtGpu.lookup(RenderingServer.get_video_adapter_name()).get("class", "unknown")
		level = dirt_tier(requested, method, gpu)
		if level < requested:
			reason = "Compatibility" if method == "gl_compatibility" else RenderingServer.get_video_adapter_name()
	dashboard.show_dirt_level(DIRT_LEVELS[requested], DIRT_LEVELS[level], reason)
	if level == _dirt_level:
		return
	_dirt_level = level
	_effects.set_dust(level > 0, float(visual.get("contact_radius_m", 0.0)))
	_wet_effects.set_quality(level)
	if level == 0:
		if _dirt != null:
			_dirt.free()
			_dirt = null
	elif _dirt != null:
		_dirt.set_quality(level)
	else:
		_dirt = SurfaceInteraction.new()
		add_child(_dirt)
		_dirt.setup(visual, _model, _render_road, _field_node, _track_root, level)
		_bind_grass_tracks()
		_wet_effects.mud_landed.connect(_dirt.land)


func _accepted_tick(_tick: int, _time: float, state: PackedFloat64Array, telemetry: Dictionary) -> void:
	if _dirt != null:
		_dirt.accept(_tick, state, telemetry)
	if _wet_effects != null:
		_wet_effects.audio_enabled = enable_audio
		_wet_effects.accept_tick(Session.DT, state, telemetry, _dirt)
	if dashboard.tracked:
		_parked_tracks_drawn = false
		_track_drive_scale = telemetry.damage.drive_scale
		dashboard.track_meter.observe_pivot(_snapshot, state, telemetry, _time)
	if _trail != null:
		_trail.observe(_tick, state, telemetry, session.sim.inputs[2])
	if enable_audio:
		var player := _car_audio()
		if player != null and player.voice.capture_contact(telemetry, _audio_weight_n):
			_foley.wall_kind = ContactMaterial.resolve(state, telemetry, _model, _course, _impact_materials)
	_previous = _snapshot
	_snapshot = state
	if _vehicle_entry.get("nitro", false) and state.size() > 31:
		# Cosmetic crank phase follows accepted simulation time, including idle.
		visual["engine_phase_rad"] = fposmod(float(visual.get("engine_phase_rad", 0.0)) + state[31] * Session.DT, TAU)

## The inspection view misses resources first visible in chase. Draw the views
## on the real render target while the loading cover holds the car at tick zero.
func prepare_drive_view(ready: Callable) -> Dictionary:
	if not is_inside_tree() or can_process() or not ready.is_valid() or not ready.call() \
			or not session.paused or not dashboard.menu_visible or not camera.is_current():
		return {}
	var started := Time.get_ticks_usec()
	var drawn := Engine.get_frames_drawn()
	# Processing is disabled. Set up the field layers before the renderer
	# queues its first cube, or the first live update triggers another capture.
	var probe := get_node_or_null("Field/Lake/Reflection") as LakeReflection
	if probe != null:
		probe.sync_capture()
	var target := Frames.ned_to_render([_snapshot[0], _snapshot[1], _snapshot[2]])
	var basis := Frames.quat_to_render(_snapshot.slice(6, 10))
	_update_camera(target, basis, 0.0, false)
	var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var prime_tracks: bool = compatibility and dashboard.tracked
	var show_meter: bool = prime_tracks and not dashboard.track_meter.visible
	if show_meter:
		dashboard.track_meter.show()
	if _dirt != null:
		_dirt.tracks.prepare_maps()
	var sample: MultiMeshInstance3D = _effects.begin_surface_draw() if _effects != null else null
	var completed := await _hold_covered_view(ready)
	if show_meter and is_instance_valid(dashboard):
		dashboard.track_meter.hide()
	if sample != null:
		if is_instance_valid(sample):
			sample.free()
		if is_instance_valid(_effects):
			_effects.end_surface_draw()
	# A garage spawn change can immediately expose a different set of surfaces.
	# Draw the car in that view too, without resetting or advancing the session.
	if completed and _course.has("track"):
		for spawn: Dictionary in _course.spawns:
			var bridge: bool = prime_tracks and spawn.id == PrecisionTrail.SPAWN
			if spawn.id != "track_start" and not bridge:
				continue
			var initial: Transform3D = visual.root.transform
			var track := Frames.ned_to_render([spawn.north_m, spawn.east_m, _snapshot[2]])
			var rotation := Frames.attitude_to_render(spawn.heading_rad, 0.0, 0.0)
			# On Compatibility the first metres expose additional draw
			# variants. At the bridge a pivot exposes the entire horizon.
			var views: Array[Transform3D] = []
			if bridge:
				for i in 4:
					views.append(Transform3D(rotation.rotated(Vector3.UP, i * PI / 2.0), track))
			else:
				var offsets := [0.0, 1.0, 2.0, 4.0] if compatibility else [0.0]
				for offset: float in offsets:
					views.append(Transform3D(rotation, track - rotation.z * offset))
			for view in views:
				visual.root.transform = Frames.root_transform(view.basis, view.origin, visual.cg_offset)
				camera_rig.reset(true)
				_update_camera(view.origin, view.basis, 0.0, false)
				if bridge:
					camera.fov = 100.0
				completed = await _hold_covered_view(ready, 1)
				if not completed:
					break
			visual.root.transform = initial
			if not completed:
				break
	if not is_inside_tree():
		return {}
	camera_rig.reset()
	_update_camera(target, basis, 0.0, true)
	if completed:
		completed = await _hold_covered_view(ready)
	if not is_inside_tree():
		return {}
	# Retry deferred focus after the loading screen releases its Cancel button.
	dashboard.set_menu(true)
	if not completed:
		return {}
	return {draws = Engine.get_frames_drawn() - drawn, wait_usec = Time.get_ticks_usec() - started}


func _hold_covered_view(ready: Callable, frames := 2) -> bool:
	# A checkpoint can resume after the draw. Cross a render opportunity
	# without waiting indefinitely for a minimized window to present.
	for i in frames:
		await get_tree().process_frame
		if not is_inside_tree() or not ready.is_valid() or not ready.call():
			return false
	return true


## Only presentation follows the interpolated car onto the upper road.
## The dirt mesh stays on the lower heightfield, even under the span.
func _drawn_surface(north: float, east: float) -> Dictionary:
	var base: Dictionary = _render_road.call(north, east)
	for box: Dictionary in base.get("walls", []):
		if box.get("driveable", false) and _drawn_up_m >= box.top_up_m:
			return VehicleDynamics.deck_surface(base, box, north, east)
	return base


func _update_camera(target: Vector3, basis: Basis, delta: float, garage: bool) -> void:
	_drawn_up_m = target.y
	camera_rig.update(camera, target, basis, delta, garage,
		func(x: float, z: float) -> float: return _drawn_surface(-z, x).height_m, visual.root)
	if _heading_arrow != null:
		_heading_arrow.visible = not garage and dashboard.heading_marker.button_pressed \
			and camera_rig.mode in [1, CameraRig.OVERVIEW] and camera.is_position_in_frustum(target)
		if _heading_arrow.visible:
			var center := camera.unproject_position(target)
			var forward := camera.unproject_position(target - basis.z * 0.18) - center
			_heading_arrow.position = center + forward.normalized() * (maxf(15.0, forward.length()) + 13.0)
			_heading_arrow.rotation = forward.angle()


## Wheel pressure follows the rendered suspension, independently of the dirt option.
func refresh_runway_grass() -> void:
	if not FieldDetail.interactive_grass:
		if is_instance_valid(_grass):
			_grass.free()
		_grass = null
	elif not is_instance_valid(_grass) and is_instance_valid(_field_node):
		_grass = load("res://render/runway_grass.gd").install_drive(_field_node, camera,
			_course.get("track", {}), visual, _model.tire_radius_m)
		_bind_grass_tracks()


func _bind_grass_tracks() -> void:
	if is_instance_valid(_grass) and is_instance_valid(_dirt):
		_dirt.tracks.bind_runway_grass(_grass, _grass._material)


func _process(delta: float) -> void:
	if dashboard == null or _snapshot.size() < 31:
		return
	# Interpolation changes only the drawn pose. No callback can feed float32 render state back.
	var drawn := _snapshot.duplicate()
	var alpha := Engine.get_physics_interpolation_fraction() if not session.paused else 1.0
	for i in [0, 1, 2, 13, 14, 15, 16, 25, 26, 27, 28, 29]:
		drawn[i] = lerpf(_previous[i], _snapshot[i], alpha)
	var qa := Quaternion(Frames.quat_to_render(_previous.slice(6, 10)))
	var qb := Quaternion(Frames.quat_to_render(_snapshot.slice(6, 10)))
	var visual_cg := Vector3(float(_model.get("cg_right_from_datum_m", 0.0)),
		float(_model.cg_height_above_chassis_datum_m), -float(_model.get("cg_forward_from_datum_m", 0.0)))
	visual["cg_offset"] = visual_cg
	var basis := Basis(qa.slerp(qb, alpha))
	var target := Frames.ned_to_render([drawn[0], drawn[1], drawn[2]])
	var drawn_pose := Frames.root_transform(basis, target, visual_cg)
	var telemetry: Dictionary = session.telemetry_snapshot()
	if visual.has("track_contacts"):
		_drawn_up_m = target.y
		if not session.paused or not _parked_tracks_drawn:
			_visual_adapter.draw(visual, drawn, _model.cg_height_above_chassis_datum_m,
				_drawn_surface, drawn_pose, telemetry.wheel_in_contact)
			_parked_tracks_drawn = session.paused
	else:
		_visual_adapter.draw(visual, drawn, _model.cg_height_above_chassis_datum_m)
		visual.root.transform = drawn_pose
	if _trail != null:
		_trail.visible = not dashboard.menu_visible
	_update_camera(target, basis, delta, dashboard.menu_visible)
	if is_instance_valid(_grass):
		if dashboard.menu_visible:
			_grass.sleep()
		else:
			_grass.present_drive(target)
	World.update(_environment, 37.0 + session.time_s(), Vector3.ZERO, target, camera)
	if is_instance_valid(_lake_ambience):
		_lake_ambience.stream_paused = session.paused or not enable_audio
	telemetry.surface_id = _drawn_surface(drawn[0], drawn[1]).surface_id
	telemetry["service_stationary"] = session.nitro_service_stationary()
	if _damage_view != null:
		_damage_view.update(session.damage_visual_state(), true)
	var simulated_delta := maxf(0.0, session.time_s() - _effects_time_s)
	_effects_time_s = session.time_s()
	if _nitro_exhaust != null:
		_nitro_exhaust.observe(telemetry, session.paused, simulated_delta)
	if _effects != null:
		_refresh_dirt()
		if _dirt != null:
			_dirt.draw(simulated_delta)
		var night_weight := 1.0 - smoothstep(-4.0, 3.0, World.aircraft_sun_elevation(_lighting))
		_effects.update_render(simulated_delta, telemetry, _last_controls, _drawn_surface, session.paused, night_weight)
		if _wet_effects != null:
			_wet_effects.audio_enabled = enable_audio
			_wet_effects.update_render(simulated_delta, telemetry, session.paused, night_weight)
			if _lens != null:
				var mud := _peak(_wet_effects.get("_mud_activity"))
				var water := _peak(_wet_effects.get("_water_activity"))
				_lens.kick_up(mud, water, target, float(telemetry.get("speed_m_per_s", 0.0)), simulated_delta)
		dashboard.update_lights(_effects.headlights_enabled, _effects.auxiliary_enabled, _effects.neon_enabled)
	_contact_debug.update_snapshot(drawn, _model, telemetry, _drawn_surface)
	if _lens != null:
		_lens.advance(delta, session.time_s(), session.paused)
	dashboard.update_snapshot(telemetry, session.paused, session.time_s(), session.recording,
		_show_diagnostics or mode == 2, _snapshot, _last_controls)
	dashboard.update_input_status(_controls_ready(_last_controls), _controller_requires_selection, _focused)
	_update_bill()
	if visual.travel_outside_art:
		dashboard.message("Suspension beyond visual travel; see recorded physical state.", "Suspensión fuera del recorrido visual; consulta el estado físico grabado.")
	var player := _car_audio()
	if player != null:
		player.global_position = target
		if enable_audio and not session.paused:
			player.voice.set_wheels(_snapshot, _model)
		player.observe(telemetry, _last_controls, session.paused, enable_audio)
		if enable_audio and not session.paused:
			_foley.update_mix(player.voice, telemetry, simulated_delta)
		else:
			_foley.reset()
		player.refill()

## The bill reads accepted damage only. The garage hides it and a recovery archives it.
func _update_bill() -> void:
	if _bill == null or scripted_controls.is_valid():
		return
	_bill.suspend(dashboard.menu_visible)
	_bill.observe(session.damage_snapshot().slice(0, 10), session.tick, session.time_s(),
		Vector3(_snapshot[3], _snapshot[4], _snapshot[5]).length(), Vector3(_snapshot[10], _snapshot[11], _snapshot[12]).length())


## One adapter is kept for the scene's lifetime so recovery can track its decisions.
## LENS-01: built once the camera and session exist; rebuilt when Settings change during a drive.
func _start_lens() -> void:
	if _lens != null:
		remove_child(_lens)
		_lens.queue_free()
		_lens = null
	if camera == null or session == null:
		return
	var resolved: Dictionary = LensSettings.resolve({}, enable_vehicle_effects)
	if not resolved.enabled:
		return
	_lens = LensStack.new()
	_lens.name = "LensStack"
	add_child(_lens)
	var eye: Vector3 = camera_rig.pilot_position
	# The driver stands at the rig's pilot position; a truck sweeping through that point strikes them (presentation).
	var ok := _lens.configure({
		"settings": resolved,
		"camera": camera,
		"session": session,
		"view_provider": _lens_view,
		"sky_provider": func() -> String: return str(sky_config.get("preset", "classic")),
		"field": field,
		"hull": strike_outline(_model),
		"station": PackedFloat64Array([-eye.z, eye.x, -(eye.y - 1.6)]),
		"eye_height": 1.6,
		"mass_kg": float(_model.sprung_mass_kg) + 4.0 * float(_model.unsprung_mass_kg),
		"seed": hash(vehicle_id),
	})
	if not ok:
		_lens.queue_free()
		_lens = null
		return
	_lens.person_struck.connect(func(_player: bool) -> void:
		_lens.show_message(tr("The vehicle struck the driver. Keep it away from where you stand.")))


## Points on the outside of this vehicle, about its CG: every collision sphere pushed out by its radius, and the
## front and rear of each tire. The driver strike test sweeps them.
static func strike_outline(model: Dictionary) -> PackedFloat64Array:
	var points := PackedFloat64Array()
	var centers: PackedFloat64Array = model.hull_probe_centers_frd_m
	for i: int in model.hull_probe_radii_m.size():
		var radius: float = model.hull_probe_radii_m[i]
		var x := centers[3 * i]
		var y := centers[3 * i + 1]
		points.append_array([x + radius * signf(x), y + radius * signf(y), centers[3 * i + 2]])
	var axle_down: float = model.cg_height_above_chassis_datum_m + model.wheel_center_rest_below_chassis_datum_m
	for corner in 4:
		var x: float = model.corner_x_m[corner]
		points.append_array([x + float(model.tire_radius_m) * signf(x), model.corner_y_m[corner], axle_down])
	return points


func _lens_view() -> String:
	if camera_rig.mode == CameraRig.FPV and dashboard.menu_visible:
		return "orbit"
	return str(LENS_VIEWS[clampi(camera_rig.mode, 0, LENS_VIEWS.size() - 1)])


## Settings changed during the drive: rebuild the lens from the new preference (presentation only).
func apply_lens_preferences() -> void:
	_start_lens()


## Damage and hard landings throw dirt at a nearby camera; reported events only, never the physics.
func _lens_event(event: Dictionary) -> void:
	if _lens == null:
		return
	var state: PackedFloat64Array = session.state_snapshot()
	if state.size() < 3:
		return
	var at := Frames.ned_to_render([state[0], state[1], state[2]])
	match str(event.get("type", "")):
		"damage":
			if str(event.get("stage", "")) in ["damaged", "disabled"]:
				_lens.strike_surface("obstacle", 0.8, at, 10.0, "ground-damage:%d" % int(event.get("tick", 0)))
		"landing":
			var speed := float(event.get("speed_m_per_s", 0.0))
			if speed > 4.0:
				_lens.strike_surface("ground", clampf(speed / 14.0, 0.0, 1.0), at, speed, "ground-landing:%d" % int(event.get("tick", 0)))


static func _peak(values: Variant) -> float:
	var peak := 0.0
	if values is PackedFloat32Array:
		for value: float in values:
			peak = maxf(peak, value)
	return peak


func get_departure_recorder() -> RefCounted:
	if _departure_recorder == null:
		_departure_recorder = DepartureRecorder.new(self)
	return _departure_recorder


## A cancelled departure leaves the car in the garage for an explicit, neutral resume.
func begin_exit_guard() -> void:
	_departure_guard_active = true
	if not is_instance_valid(session):
		return
	open_garage()
	session.add_pause_hold("exit_guard")


func end_exit_guard() -> void:
	_reconcile_departure_buttons()
	_departure_guard_active = false
	if is_instance_valid(session):
		session.release_pause_hold("exit_guard")
	# The host restores input synchronously; deferred focus then serves Stay from driving.
	# A committed departure may detach us first, which the dashboard helper safely ignores.
	if is_instance_valid(dashboard) and dashboard.has_method("_focus_resume"):
		dashboard.call_deferred("_focus_resume")


func _reconcile_departure_buttons() -> void:
	# An exclusive Window may consume releases without delivering _unhandled_input here.
	# Reconcile physical state so released buttons rearm and held buttons remain consumed.
	var devices := {}
	for role: String in ["ui", "flight"]:
		var device := _registry_selected_device_id(role)
		if device >= 0: devices[device] = true
	for edge: String in _shortcut_buttons:
		devices[int(edge.get_slice(":", 0))] = true
	_shortcut_buttons.clear()
	for device: int in devices:
		if not _accept_controller_button(device): continue
		for button: int in JOY_BUTTON_MAX:
			if bool(joy_button_reader.call(device, button)):
				_shortcut_buttons["%d:%d" % [device, button]] = true


func open_garage() -> void:
	if not is_instance_valid(dashboard) or not is_instance_valid(session):
		return
	session.add_pause_hold("garage")
	driver.sample({"blocked": true}, {})
	_last_controls = {}
	dashboard.set_menu(true)
	camera_rig.reset()


func _controls_ready(controls: Dictionary) -> bool:
	return controls.get("armed", false) == true and controls.get("throttle", -1.0) == 0.0 \
		and controls.get("brake", -1.0) == 0.0 and controls.get("steering", -1.0) == 0.0 \
		and controls.get("reverse", true) == false and controls.get("input_neutral", true)

func handle_action(action: String) -> void:
	if _departure_guard_active: return
	match action:
		"menu": open_garage()
		"resume":
			if not session.paused or not _focused:
				return
			if controller_registry != null and _controller_requires_selection:
				open_garage()
				dashboard.message("Select a connected gamepad or explicitly choose keyboard controls.", "Selecciona un mando conectado o elige explícitamente los controles de teclado.")
				return
			# Recheck at the click/Start boundary: the most recent physics sample
			# may precede a new trigger or key press. tick_once only observes the
			# readiness latch while paused; no physics step can be integrated here.
			var current: Dictionary = _read_controls()
			if not _controls_ready(current):
				dashboard.message("Release all controls before continuing.", "Suelta todos los controles antes de continuar.")
				return
			if not session.tick_once(current):
				return
			session.release_pause_hold("garage")
			if session.resume():
				_clear_spawn_proposal()
				_run_was_driven = true
				dashboard.set_menu(false)
				camera_rig.reset()
				if mode == 1:
					dashboard.message("Follow the central lane. Start gently; release throttle before landing.", "Sigue el carril central. Empieza suave; suelta el acelerador antes de aterrizar.")
				else:
					dashboard.begin_drive()
			else:
				session.add_pause_hold("garage")
				dashboard.message("Release all controls before continuing.", "Suelta todos los controles antes de continuar.")
		"reset":
			if not _finish_recording(): return
			if session.reset(session.spawn_id): _after_reset()
		"restart_at_spawn": _restart_at_spawn()
		"cancel_spawn": _clear_spawn_proposal()
		"engine_start", "engine_stop", "refuel":
			if not _finish_recording(): return
			var service := action.trim_prefix("engine_")
			if session.service_nitro(service):
				_snapshot = session.state_snapshot()
				_previous = _snapshot.duplicate()
				_last_controls = {}
				_reset_audio()
				dashboard.message("Engine service complete. Release controls to continue.", "Motor atendido. Suelta los controles para continuar.")
			else:
				dashboard.message("Stop the car and engine before refuelling; fuel is needed to start.", "Detén el carro y apaga el motor antes de repostar; necesitas combustible para arrancar.")
		"clean":
			if _dirt != null: _dirt.clean()
			if _effects != null: _effects.clean_vehicle()
			if _wet_effects != null: _wet_effects.reset()
			if _lens != null: _lens.reset() # a clean truck gets a clean lens too
			dashboard.message("Vehicle cleaned.", "Carro limpio.")
		"recover":
			if session.manual_recovery():
				_after_reset(false, true)
				_run_was_driven = true
				dashboard.message("Recovered and repaired. This run is marked as assisted.", "Recuperado y reparado. Esta prueba queda marcada como asistida.")
		"camera":
			_automatic_orbit = false
			camera_rig.cycle(_course.has("track"))
			_update_camera_status()
		"track_view":
			if _course.has("track"):
				_automatic_orbit = false
				camera_rig.mode = 0 if camera_rig.mode == 3 else 3
				camera_rig.reset()
				_update_camera_status()
		"body":
			if not visual.has_shell: return
			var shown: bool = not visual.nodes.Body.visible
			for body_node: Node3D in visual.get("body_nodes", [visual.nodes.Body]):
				body_node.visible = shown
			if _effects != null: _effects.refresh_lights(_last_controls)
		"contacts":
			_show_diagnostics = not _show_diagnostics
			_contact_debug.visible = _show_diagnostics
		"sound":
			enable_audio = not enable_audio
			if enable_audio and _car_audio() == null: _build_audio()
		"lights", "aux_lights", "neon":
			if _effects != null and (action == "lights" or _vehicle_entry.get("nitro", false)):
				match action:
					"lights": _effects.headlights_enabled = not _effects.headlights_enabled
					"aux_lights": _effects.auxiliary_enabled = not _effects.auxiliary_enabled
					"neon": _effects.neon_enabled = not _effects.neon_enabled
				_effects.refresh_lights(_last_controls)
				dashboard.update_lights(_effects.headlights_enabled, _effects.auxiliary_enabled, _effects.neon_enabled)
		"record":
			if not session.recording and not session.has_unexported_recording():
				if session.start_recording():
					_record_export_pending = false
					_last_export = {}
					dashboard.record_button.text = dashboard.words("Stop and save recording", "Detener y guardar grabación")
				else:
					dashboard.message("Recording could not start. Reset the run and try again.", "No se pudo iniciar la grabación. Reinicia el recorrido e inténtalo de nuevo.")
			else:
				_save_recording()
		"save":
			if _checkpoint_writer != null: return
			dashboard.message("Saving the current run…", "Guardando el recorrido actual…")
			var saved := await _save_checkpoint()
			if not is_inside_tree(): return
			if saved:
				if dashboard.checkpoint_notice.visible:
					dashboard.show_checkpoint_inspection(CheckpointReview.inspect(session, _checkpoint, checkpoint_path))
				if _retained_checkpoint_path.is_empty():
					dashboard.message("State saved in " + checkpoint_path, "Estado guardado en " + checkpoint_path)
				else:
					var kept := ProjectSettings.localize_path(_retained_checkpoint_path)
					dashboard.message("Saved. Earlier file kept for its original build and setup at " + kept,
						"Guardado. Archivo anterior conservado para su versión y configuración originales en " + kept)
			elif not _checkpoint_backup_path.is_empty():
				dashboard.message("Save failed. Previous file kept at: " + _checkpoint_backup_path, "Falló el guardado. Archivo anterior conservado en: " + _checkpoint_backup_path)
			else:
				dashboard.message("Could not save state. Previous save kept.", "No se pudo guardar el estado. Se conservó el guardado anterior.")
		"review_checkpoint":
			if _checkpoint_writer != null: return
			dashboard.show_checkpoint_inspection(CheckpointReview.inspect(session, _checkpoint, checkpoint_path), true)
		"close_checkpoint_review": dashboard.close_checkpoint_review()
		"restore":
			if _checkpoint_writer != null: return
			# Inspect again at the action boundary; review never changes the recorder or cache.
			var info: Dictionary = CheckpointReview.inspect(session, _checkpoint, checkpoint_path)
			dashboard.show_checkpoint_inspection(info)
			if info.get("status") != "compatible": return
			if not _finish_recording(): return
			if _commit_checkpoint(info):
				var message := tr("Saved run restored from a recovery backup. Press Enter to continue.") if info.get("source") == "backup" else tr("Saved run restored. Press Enter to continue.")
				dashboard.message(message, message)
			else:
				dashboard.show_checkpoint_inspection({"status": "refused"})
		"home":
			if departure_managed:
				home_requested.emit()
			elif _finish_recording():
				request_activity_departure(home_requested.emit, func() -> void: pass)

func _restore_checkpoint_file() -> bool:
	var info: Dictionary = CheckpointReview.inspect(session, {}, checkpoint_path)
	return info.get("status") == "compatible" and _commit_checkpoint(info)


func _commit_checkpoint(info: Dictionary) -> bool:
	var candidate: Dictionary = info.get("candidate", {})
	if not session.restore_checkpoint(candidate): return false
	if info.get("source") != "memory":
		_checkpoint = candidate.duplicate(true)
		if info.get("source") == "backup":
			var path: String = info.get("path", "")
			var destination := ProjectSettings.globalize_path(checkpoint_path)
			_checkpoint_backup_path = path
			if not FileAccess.file_exists(destination) and _move_checkpoint_file(path, destination) == OK:
				_checkpoint_backup_path = ""
	_after_reset(true)
	return true


## Commit both disk and cache only after a complete, verified sibling-temp write.
## This handles reported I/O failure; it does not promise power-loss durability.
func _save_checkpoint() -> bool:
	if _checkpoint_writer != null: return false
	var snapshot: Dictionary = session.checkpoint_snapshot()
	if snapshot.is_empty(): return false
	var destination := ProjectSettings.globalize_path(checkpoint_path)
	var job := _new_checkpoint_writer()
	job.destination = destination
	job.temporary = destination + ".tmp-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if job.thread.start(job.write.bind(snapshot)) != OK: return false
	_checkpoint_writer = job
	get_tree().process_frame.connect(_poll_checkpoint_writer)
	return await checkpoint_save_finished


func _poll_checkpoint_writer() -> void:
	var job := _checkpoint_writer
	if job == null or job.thread.is_alive(): return
	var error: Error = job.thread.wait_to_finish()
	if not job.published:
		if job.destination != ProjectSettings.globalize_path(checkpoint_path):
			error = ERR_SKIP
		job.published = _publish_checkpoint(job, job.destination, error)
		if job.published and (not job.previous.is_empty() or not job.recovery.is_empty()):
			if job.thread.start(job.retire_backups) == OK: return
			# Failure to start cleanup cannot invalidate a committed save.
			job.retained = job.previous if not job.previous.is_empty() else job.recovery
	get_tree().process_frame.disconnect(_poll_checkpoint_writer)
	_checkpoint_writer = null
	_retained_checkpoint_path = job.retained
	checkpoint_save_finished.emit(job.published)


func _new_checkpoint_writer() -> CheckpointWriter:
	return CheckpointWriter.new()


func request_activity_departure(proceed: Callable, stay: Callable) -> void:
	if _checkpoint_writer != null and not await checkpoint_save_finished:
		stay.call()
		return
	proceed.call()


func _publish_checkpoint(job: CheckpointWriter, destination: String, error: Error) -> bool:
	var temporary := job.temporary
	var backup := temporary + ".previous"
	# Godot 4.7.2 on Windows deletes an existing rename destination before moving.
	# Move the old save aside first, so even a failed commit cannot destroy it.
	if error == OK and FileAccess.file_exists(destination):
		if FileAccess.file_exists(backup):
			error = ERR_ALREADY_EXISTS
		else:
			error = _move_checkpoint_file(destination, backup)
			if error == OK: job.previous = backup
	if error == OK:
		error = _move_checkpoint_file(temporary, destination)
	if error != OK:
		if not job.previous.is_empty():
			if _move_checkpoint_file(backup, destination) != OK:
				_checkpoint_backup_path = backup
		if FileAccess.file_exists(temporary): DirAccess.remove_absolute(temporary)
		return false
	job.recovery = _checkpoint_backup_path
	_checkpoint_backup_path = ""
	_checkpoint = job.candidate
	return true

func _move_checkpoint_file(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(from, to)

## Stop the recording and leave it saved before a reset, repair or departure replaces it. Waits for the files.
func _finish_recording() -> bool:
	if not is_instance_valid(session):
		return false
	if _recording_save_polled():
		return _publish_recording_save(session.finish_recording_export())
	if not _stop_recording():
		return true
	return _publish_recording_save(session.export_recording(_recording_name()))


## The driver's own stop and save: the files are written on a worker while the car keeps driving.
func _save_recording() -> void:
	if _recording_save_polled() or not _stop_recording():
		return
	var started: Dictionary = session.begin_recording_export(_recording_name())
	if not started.ok:
		_publish_recording_save(started)
		return
	get_tree().process_frame.connect(_poll_recording_save)
	dashboard.message("Saving the recording…", "Guardando la grabación…")


func _poll_recording_save() -> void:
	if not session.recording_export_running():
		_publish_recording_save(session.finish_recording_export())


func _recording_save_polled() -> bool:
	return is_inside_tree() and get_tree().process_frame.is_connected(_poll_recording_save)


## Whether a stopped recording is left to export.
func _stop_recording() -> bool:
	if session.recording:
		session.stop_recording()
	_record_export_pending = session.has_unexported_recording()
	if not _record_export_pending:
		_set_record_button_idle()
	return _record_export_pending


func _recording_name() -> String:
	return "%s-%d-%d" % [vehicle_id, int(Time.get_unix_time_from_system()), Time.get_ticks_msec()]


func _publish_recording_save(result: Dictionary) -> bool:
	if _recording_save_polled():
		get_tree().process_frame.disconnect(_poll_recording_save)
	_last_export = result
	if not _last_export.ok:
		open_garage()
		if is_instance_valid(dashboard):
			dashboard.message("Recording kept in memory: " + _last_export.error, "Grabación conservada en memoria: " + _last_export.error)
		return false
	_record_export_pending = false
	_set_record_button_idle()
	if is_instance_valid(dashboard):
		var saved := str(_last_export.csv_path)
		var cleanup_warning := str(_last_export.get("cleanup_warning", ""))
		if not cleanup_warning.is_empty():
			saved += "\n" + cleanup_warning
		dashboard.message("Saved: " + saved, "Guardado: " + saved)
	return true


func _discard_departure_recording(expected_generation: int) -> bool:
	if not is_instance_valid(session) or not session.discard_recording(expected_generation):
		return false
	_record_export_pending = false
	_last_export = {}
	_set_record_button_idle()
	if is_instance_valid(dashboard):
		dashboard.message("Recording discarded.", "Grabación descartada.")
	return true


func _set_record_button_idle() -> void:
	if is_instance_valid(dashboard) and is_instance_valid(dashboard.record_button):
		dashboard.record_button.text = dashboard.words("Record telemetry", "Grabar telemetría")


func _on_recording_limit(_sample_count: int, _elapsed_seconds: float) -> void:
	_record_export_pending = true
	open_garage()
	dashboard.record_button.text = dashboard.words("Save recording", "Guardar grabación")
	dashboard.message("Recording limit reached. Your data is kept; save it to start another run.", "Límite de grabación alcanzado. Los datos se conservan; guárdalos para iniciar otra prueba.")

func _on_recording_interrupted(reason: String, _sample_count: int) -> void:
	_record_export_pending = true
	open_garage()
	dashboard.record_button.text = dashboard.words("Save interrupted recording", "Guardar grabación interrumpida")
	dashboard.message("Recording interrupted; data kept: " + reason, "Grabación interrumpida; datos conservados: " + reason)

func _after_reset(restored := false, recovered := false) -> void:
	_parked_tracks_drawn = false
	_clear_spawn_proposal(not restored and not recovered)
	_capture_initial_spawn()
	_snapshot = session.state_snapshot()
	if _vehicle_entry.get("nitro", false): visual["engine_phase_rad"] = 0.0
	_previous = _snapshot.duplicate()
	_model = session.model_snapshot()
	dashboard.configure_model(_model)
	if dashboard.tracked:
		_track_drive_scale = session.damage_visual_state().drive_scale
	if driver.independent_tracks():
		driver.set_track_limit(_model.track_steer_fraction)
	if mode == PRECISION_MODE:
		if restored or session.spawn_id != PrecisionTrail.SPAWN:
			_select_mode(0)
		elif _trail != null:
			_trail.restart(recovered)
		else:
			_start_precision()
	_reset_audio()
	_effects_time_s = session.time_s()
	if _dirt != null:
		_dirt.rebind_model(_model)
		if recovered:
			_dirt.interrupt()
		else:
			_dirt.reset()
	if _effects != null: _effects.reset()
	if _wet_effects != null: _wet_effects.reset()
	if _lens != null: _lens.reset()
	if _nitro_exhaust != null: _nitro_exhaust.restart()
	if _damage_view != null:
		_damage_view.reset()
		_damage_view.update(session.damage_visual_state())
	_jump_time = -1.0
	_landing_pending = false
	_airtime = 0.0
	if restored:
		_run_was_driven = true
		_restore_jump()
	dashboard.plot.clear_history()
	dashboard.select_spawn(session.spawn_id)
	if camera_rig.mode == CameraRig.OVERVIEW: camera_rig.mode = 0
	camera_rig.reset(true)
	_update_camera_status()
	open_garage()
	activity_reset.emit()

func _select_mode(index: int) -> void:
	if index == PRECISION_MODE and (not dashboard.tracked or not dashboard.track_available):
		return
	if mode == PRECISION_MODE and _trail == null and index != PRECISION_MODE:
		_pending_spawn_id = ""
		dashboard.set_spawn_proposal(session.spawn_id)
	if _trail != null and index != PRECISION_MODE:
		camera_rig.precision_course = false
		if _automatic_orbit:
			camera_rig.mode = 0
			camera_rig.reset()
			_update_camera_status()
			_automatic_orbit = false
		_trail.free()
		_trail = null
	mode = index
	dashboard.modes.select(dashboard.modes.get_item_index(mode))
	dashboard.lab.visible = mode == 2
	if mode == PRECISION_MODE:
		if _trail != null:
			return
		if not _can_choose_initial_spawn():
			_pending_spawn_id = PrecisionTrail.SPAWN
			dashboard.set_spawn_proposal(session.spawn_id, _pending_spawn_id)
			dashboard.message("Restart at Circuit · Bridge for a new attempt.", "Reinicia en Circuito · Puente para un nuevo intento.")
		elif session.spawn_id == PrecisionTrail.SPAWN:
			_start_precision()
		elif session.reset(PrecisionTrail.SPAWN):
			_after_reset()
		else:
			_select_mode(0)
	elif mode == 1:
		dashboard.message("Follow the central lane. Start gently; release throttle before landing.", "Sigue el carril central. Empieza suave; suelta el acelerador antes de aterrizar.")
	elif mode == 2:
		dashboard.message("Record the same route before and after changing one parameter.", "Graba la misma ruta antes y después de cambiar un parámetro.")


func _start_precision() -> void:
	_trail = PrecisionTrail.new()
	_sync_lesson_controls()
	add_child(_trail)
	_trail.hide()
	if not _trail.setup(_course, _render_road):
		_select_mode(0)
		dashboard.message("Bridge course unavailable.", "Circuito del puente no disponible.")
		return
	camera_rig.precision_course = true
	if camera_rig.mode == 0:
		_automatic_orbit = true
		camera_rig.mode = CameraRig.ORBIT
		camera_rig.reset()
		_update_camera_status()


func _experiment(knobs: Dictionary) -> void:
	if _departure_guard_active: return
	dashboard.show_lab_result()
	if not _finish_recording(): return
	if session.set_experiment(knobs):
		_after_reset()
		dashboard.show_lab_result(session._vehicle_result.get("experiment", {}))
		var message := tr("Experiment applied. Run restarted.")
		dashboard.message(message, message)
		if dashboard.checkpoint_notice.visible:
			dashboard.show_checkpoint_inspection(CheckpointReview.inspect(session, _checkpoint, checkpoint_path))
	else:
		dashboard.message(session.load_error, session.load_error)

func _event(event: Dictionary) -> void:
	_lens_event(event)
	if event.type == "damage":
		if event.stage == "disabled":
			dashboard.message("Drive damaged. Recover with R to repair.", "Propulsión averiada. Pulsa R para recuperar y reparar.")
		elif event.stage == "damaged":
			dashboard.message("Impact damage. Check the truck or recover with R.", "Daños por impacto. Revisa el carro o recupéralo con R.")
	elif event.type == "braking_distance":
		dashboard.message("Braking distance %.2f m" % event.distance_m, "Distancia de frenado %.2f m" % event.distance_m)
	else:
		_track_jump(event)


## Reuse the validated tape captured on reset. Only the last jump can still
## be live. Never replay effects or award historical landings.
func _restore_jump() -> void:
	var landing := {}
	for i in range(_initial_spawn_events.size() - 1, -1, -1):
		var event: Dictionary = _initial_spawn_events[i]
		match event.type:
			"manual_recovery":
				return
			"landing":
				landing = event
			"jump":
				_track_jump(event)
				if not landing.is_empty():
					_track_jump(landing)
				return


func _track_jump(event: Dictionary) -> void:
	if event.type == "jump":
		# A bounce starts a new flight; the previous landing is no longer settled.
		_landing_pending = false
		_jump_time = _jump_event_time(event)
	elif event.type == "landing" and _jump_time >= 0.0:
		_airtime = _jump_event_time(event) - _jump_time
		_jump_time = -1.0
		if _airtime > 0.08:
			_landing_tick = int(event.get("tick", session.tick))
			_landing_pending = session.tick < _landing_tick + LANDING_SETTLE_TICKS

## The tick is exact even for checkpoints whose JSON timestamps were rounded.
func _jump_event_time(event: Dictionary) -> float:
	return float(event.tick) * Session.DT if event.has("tick") else float(event.time_s)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not departure_managed and (dashboard == null or _finish_recording()):
			request_activity_departure(get_tree().quit, func() -> void: pass)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		_shortcut_buttons.clear()
		if dashboard != null: open_garage()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true

## VQ-RT: the vehicle's optional ray tracing, by the routes and defaults of fixed-wing flight
## (render/ray_tracing/flight_session.gd). This route takes no further command-line options: OPENRC_RT_ARGS carries
## the developer arguments. A synthetic course has no field: only the vehicle is traced there.
func _start_ray_tracing() -> void:
	_ray_tracing.start({"host": self, "interactive": departure_managed and not RayTracingSession.direct_route("--vehicle="),
		"activity": "ground_vehicle", "vehicle": {"root": visual.root}, "camera": camera, "sun": _sun,
		"environment": _environment, "world_root": _field_node,
		"sky_ambient": func() -> Vector3: return Atmosphere.sky_ambient_linear(_lighting), "label": vehicle_id})


func _exit_tree() -> void:
	if _damage_view != null:
		_damage_view.finish_pending()
	if _recording_save_polled():
		get_tree().process_frame.disconnect(_poll_recording_save)
		if is_instance_valid(session): session.finish_recording_export()
	if _checkpoint_writer != null:
		# A forced detach cancels an unpublished write or drains post-commit cleanup.
		var job := _checkpoint_writer
		get_tree().process_frame.disconnect(_poll_checkpoint_writer)
		_checkpoint_writer = null
		job.thread.wait_to_finish()
		if FileAccess.file_exists(job.temporary): DirAccess.remove_absolute(job.temporary)
		checkpoint_save_finished.emit(job.published)
	_ray_tracing.retire() # VQ-RT-F4: a clean exit also closes the crash latch
	if not _presentation_context.is_empty():
		World.restore_presentation_context(_presentation_context)
	if controller_registry != null and controller_registry.has_signal("selection_changed"):
		var callback := Callable(self, "_on_controller_selection_changed")
		if controller_registry.is_connected("selection_changed", callback):
			controller_registry.disconnect("selection_changed", callback)
	if _source_controller_registry != null and _source_controller_registry.devices_changed.is_connected(_refresh_driving_devices):
		_source_controller_registry.devices_changed.disconnect(_refresh_driving_devices)
	if Input.joy_connection_changed.is_connected(_native_connection_changed):
		Input.joy_connection_changed.disconnect(_native_connection_changed)
	UiInput.isolate_joypads()
	if _owns_auto_quit:
		get_tree().auto_accept_quit = _previous_auto_quit
		_owns_auto_quit = false

func _unhandled_input(event: InputEvent) -> void:
	if dashboard == null: return
	if event is InputEventJoypadButton and not event.pressed:
		_shortcut_buttons.erase("%d:%d" % [event.device, event.button_index])
		return
	if not _focused: return
	if _departure_guard_active and not event is InputEventJoypadButton: return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				if dashboard.menu_visible and dashboard.checkpoint_review.visible:
					dashboard.close_checkpoint_review()
				elif dashboard.menu_visible and not _pending_spawn_id.is_empty():
					_clear_spawn_proposal()
				else:
					handle_action("menu")
			KEY_ENTER:
				# Native buttons finish ui_accept on release. Do not hide their
				# garage on the unhandled press before that release arrives.
				var focused := get_viewport().gui_get_focus_owner()
				if dashboard.menu_visible and is_instance_valid(focused) \
						and focused.is_visible_in_tree() and dashboard.root_control.is_ancestor_of(focused):
					return
				handle_action("resume")
			KEY_C: handle_action("camera")
			KEY_L: handle_action("lights")
			KEY_K: handle_action("aux_lights")
			KEY_N: handle_action("neon")
			KEY_R: handle_action("recover")
			KEY_F9: handle_action("record")
			_: return
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and _accept_controller_button(event.device):
		# Remember every selected-pad press, including buttons that do nothing in the
		# garage. If it remains down through Drive, a repeated press event cannot fire
		# its driving shortcut on the other side of the menu transition.
		var edge := "%d:%d" % [event.device, event.button_index]
		if _shortcut_buttons.has(edge):
			return
		_shortcut_buttons[edge] = true
		if _departure_guard_active: return # observe edges, including a button held through Stay
		var action := ""
		if event.button_index == JOY_BUTTON_START:
			action = "resume" if dashboard.menu_visible else "menu"
		elif dashboard.menu_visible and dashboard.checkpoint_review.visible and event.is_action_pressed("ui_cancel"):
			action = "close_checkpoint_review"
		elif dashboard.menu_visible and not _pending_spawn_id.is_empty() and event.is_action_pressed("ui_cancel"):
			action = "cancel_spawn"
		elif not dashboard.menu_visible and _accept_driving_controller_button(event.device):
			if event.button_index == JOY_BUTTON_BACK: action = "reset"
			elif event.button_index == JOY_BUTTON_X: action = "camera"
			elif event.button_index == JOY_BUTTON_Y: action = "recover"
			elif event.button_index == JOY_BUTTON_LEFT_SHOULDER: action = "lights"
			elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER and _vehicle_entry.get("nitro", false): action = "aux_lights"
		if action.is_empty(): return
		handle_action(action)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_rig.drag(event.relative, dashboard.menu_visible)
	elif event is InputEventMouseButton and event.pressed:
		var notches: float = Wheel.notches(event)
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: camera_rig.zoom(pow(0.9, notches))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN: camera_rig.zoom(pow(1.1, notches))
