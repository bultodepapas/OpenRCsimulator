## DR-16b/20/36a/37: the playable experimental FPV quad free-flight activity on the shared field. Physics belongs
## exclusively to the multirotor session (sim/multirotor/session.gd); this node samples the pilot once per 240 Hz
## tick, computes ONE interpolated pose per frame for the visual and the camera, and owns the OSD, the hold/menu
## policy, the motor sound and the opt-in flight log. Graphics settings never change physics.
extends Node3D

const Session = preload("res://sim/multirotor/session.gd")
const MultirotorLog = preload("res://sim/multirotor/flight_log.gd")
const FlightLogFormat = preload("res://sim/flight_log.gd")
const FC = preload("res://physics/multirotor/flight_controller.gd")
const PilotInput = preload("res://input/multirotor_input.gd")
const RcInput = preload("res://input/rc_input.gd")
const SurfaceWash = preload("res://render/rotor/surface_wash.gd")
const Visual = preload("res://vehicles/multirotor/multirotor_visual.gd")
const ViewController = preload("res://vehicles/multirotor/multirotor_camera.gd")
const Hud = preload("res://vehicles/multirotor/multirotor_hud.gd")
const Catalog = preload("res://vehicles/multirotor/multirotor_catalog.gd")
const FieldLoader = preload("res://data/field_loader.gd")
const FieldBuilder = preload("res://render/field.gd")
const FieldDetail := preload("res://render/field_detail_preferences.gd")
const World = preload("res://render/world/world.gd")
const RayTracingSession = preload("res://render/ray_tracing/flight_session.gd")
const LightingConfig = preload("res://environment/time_of_day_config.gd")
const TimeOfDayLighting = preload("res://render/time_of_day_lighting.gd")
const SkyAppearance = preload("res://environment/sky_appearance_config.gd")
const Atmosphere = preload("res://render/atmosphere.gd")
const Frames = preload("res://render/frames.gd")
const Spec = preload("res://spec.gd")
const CollisionSetup = preload("res://scenery/collision_setup.gd")
const LakeWorld = preload("res://render/lake/lake_world.gd")
const PeopleWatch = preload("res://render/field_people_watch.gd")
const Scenery = preload("res://scenery/scenery.gd")
const Track = preload("res://sim/race/track.gd")
const RaceDirector = preload("res://sim/race/race_director.gd")
const CourseVisual = preload("res://vehicles/multirotor/race_course_visual.gd")
const RaceRecords = preload("res://vehicles/multirotor/race_records.gd")
const LensStack = preload("res://render/lens/lens_stack.gd")
const LensSettings = preload("res://render/lens/lens_settings.gd")
const RcTrackOption = preload("res://scenery/rc_track_option.gd")
const GrassMask = preload("res://render/landscape_upgrade/scenery_grass_mask.gd")
const RB = preload("res://physics/rigid_body.gd")
const M = preload("res://physics/math3d.gd")
const ControllerService = preload("res://input/controller_service.gd")
const JetiRadio = preload("res://input/jeti_radio.gd")
const ControllerActions = preload("res://input/controller_actions.gd")
const UiInput = preload("res://ui/ui_input.gd")
const FlightIncident := preload("res://economy/flight_incident.gd")
const QuadCrashFx = preload("res://vehicles/multirotor/quad_crash_fx.gd")

const DT := 1.0 / 240.0
## CC0 quadcopter recording already shipped for the blimp's electric motors (assets/audio/powertrains/LICENSE.txt).
const MOTOR_AUDIO := "res://assets/audio/powertrains/electric_quad.wav"
## Simulation seconds the crash or depletion aftermath keeps running before the menu opens.
const AFTERMATH_S := 2.0
## DR-42: both courses stand on the club's race ground, front right of the pilot station (scenery/race_venue.gd).
## The first practice oval and tower sprint stay in data/race/tracks for their recorded flights.
const RACE_TRACK := "res://data/race/tracks/openrc-club-circuit-1.json"
## DR-28/32 courses the pilot cycles with T on this field (each is offered only on the field it was authored for).
const RACE_TRACKS := [RACE_TRACK, "res://data/race/tracks/openrc-tower-sprint-2.json"]
const OSD_PREFS := "user://multirotor_osd.cfg"
const READY_TEXT := "Ready. Cycle the arm switch OFF then ON at low throttle."
const CHANGED_TEXT := "The controller changed: restart on the pad to fly with it."
## Audit A19: the selected controller's connection changed (a matching controller arrived or left, a reused handle).
const RECONNECTED_TEXT := "The controller connection changed: the motors are disarmed. Check the controller, then arm again after resuming."
## Audit A01: the service refused the selected controller's saved profile.
const PROFILE_REFUSED_TEXT := "The saved controller profile could not be used: open Controls to repair or reselect it."
## Audit A03: what resuming does to the motors when the hold could not keep the arm switch's ON.
const RESUME_DISARMS_TEXT := "Resuming disarms the motors: arm again with the throttle low."
## Outstanding per-attempt publications in the session outbox.
const OUTBOX_TEXT := "Race results are not saved (%d pending): check the storage, then try again."
## DR-19c: prop names in the data's rotor order (multirotor_data.gd: 1 rear right, 2 front right, 3 rear left, 4 front left).
const ROTOR_NAMES := ["rear right", "front right", "rear left", "front left"]

signal home_requested

var startup_error := ""
var departure_managed := false
## AppRoot's controller registry: the device selected for the "flight" role flies the quad (none = keyboard). Without
## a registry (direct test routes) the first connected joypad is used.
var controller_registry: RefCounted
## AppRoot hook (or found on the parent AppRoot's ControllerService, see _adopt_app_controllers): device id -> the
## saved/active profile the controller service resolved for it ({} = not configured).
var controller_profile_for := Callable()
## AppRoot hook: ControllerService._confirmed_gamepad_connection(id, expected_id, expected_generation) — a selected,
## known, focused gamepad needs no fresh stick motion to become ready (as in the fixed-wing flight).
var controller_confirmation := Callable()
var vehicle_id: String = Catalog.ID
var field_path: String = FieldLoader.DEFAULT_PATH
var lighting_config: Dictionary = LightingConfig.defaults()
var night_options := {}
var sky_config: Dictionary = SkyAppearance.defaults()
var enable_audio := true
var enable_world := true
var vehicle_skin := ""
## Test seam: the frame model the visual loads (a missing path exercises the lab fixture).
var frame_model: String = Visual.MODEL_PATH
## Deterministic test seam: tick -> 9-value pilot frame (FC layout), replacing the input adapter on physics ticks.
var scripted_pilot := Callable()
## DR-23/32/36b: the local practice course flown from this activity when it belongs to the loaded field ("" = none).
var race_track: String = RACE_TRACK
## DR-19c: the crash law the next prepared flight uses: "graded" (default; most impacts bounce or damage props) or
## "strict" (every crash ends the flight). A change applies through Restart on pad, like the throttle limit.
var crash_model := "graded"
## Where finished and aborted race records are written (tests point this at an isolated folder).
var results_directory: String = Session.RESULTS_DIRECTORY

var session: Node
## Opt-in black box (F10 start/stop, F11 marker).
var flight_log: RefCounted
var visual: RefCounted
var view: RefCounted = ViewController.new()
var hud: CanvasLayer
var camera: Camera3D
var camera_preferences := {}
var input = PilotInput.new()
var field := {}
## CR-AUD-01: the field's enabled lake, resolved like the field builder resolves it and passed to every session
## preparation so the quad's terrain and water outcome match the rendered basin ({} = no lake or a refused one).
var _lake := {}
var _lighting := {}
var _environment: Environment
var _sun: DirectionalLight3D
var _field_node: Node3D
var _grass: Node3D
var _lake_ambience: AudioStreamPlayer3D
var _people_watch := PeopleWatch.new()
## VQ-RT: this activity's optional ray tracing (render/ray_tracing/flight_session.gd, shared by every vehicle family).
var _ray_tracing := RayTracingSession.new()
var _last_input := {}
var _flight_generation := 0
## Simulation time of the first accepted armed tick since the last reset; -1 before arming.
var _arm_time := -1.0
## Accepted armed ticks since the last reset: the OSD timer is armed flight time, like an FPV OSD's armed timer
## (it stops while disarmed after a landing).
var _armed_ticks := 0
var _aftermath_until := -1.0
var _terminal_text := ""
var _crash_cause := ""
## LENS-01 (docs/plans/lens-screen-effects.md): rain on the FPV lens, impact blood and grime. Null when disabled.
var _lens: LensStack
## The installed obstacle inventory, read-only: names what an "Obstacle strike" hit, for the lens only.
var _obstacle_world: Dictionary = {}
var _audio: AudioStreamPlayer3D
var _audio_level := 0.0
## DR-19d: the damaged-prop rattle layered on the motor loop (same stream, detuned), and the crash presentation.
var _rattle: AudioStreamPlayer3D
var crash_fx: Node3D
## Refresh interval (ms) of the cached control names shown by the OSD and help.
const BINDINGS_REFRESH_MS := 250
var _bindings_cache: Dictionary = {}
var _bindings_at := 0
var _bindings_generation := -1
## Shortest interval (ms) between two impact messages; prop messages come once per prop and damage step.
const IMPACT_MESSAGE_INTERVAL_MS := 1200
var _impact_message_at := -100000
var _hover_speed := 1.0
var _accumulation_owned := false
var _accumulation_before := true
var _race_option := ""
## DR-40: the pilot's race record book (race_records.gd), read once from results_directory.
var _records := {}
var _records_loaded := false
var _records_disk_revision := ""
var _book_revision := 0
var _saved_book_revision := 0
var _book_error := OK
## Only the session emits numbered publications, in order. Capture their originating course before a pad reset.
var _published_results: Array[Dictionary] = []
var _last_publication_sequence := 0
var _race_departure_dialog: ConfirmationDialog
var _departure_guard_active := false
## RC-TRACK: the club field's RC car circuit when the pilot shows it (Settings > Graphics), else {}; one decision per
## activity feeds the drawn circuit, the quad's terrain and its obstacle inventory together.
var _rc_track := {}
var _race_action := 0
var _gate_views: Array = []
## Audit: the race attempt and its unresolved-crossing count last seen by the notice (_notice_unresolved).
var _unresolved_attempt := -1
var _unresolved_seen := 0
## DR-32 race course presentation (gates, numbers, start pad); null in free flight without a course.
var course_visual: RefCounted
## Telemetry of the last accepted tick (one plant evaluation per tick, not per rendered frame); emptied by the
## session's `resetting` signal so a pad restart, prepare or restore at the same tick is never served stale values.
var _telemetry := {}
var _telemetry_tick := -1
## After a resume the drawn pose stays on the accepted frame until the next tick (no blend back to a pre-pause tick).
var _hold_pose_until_tick := -1
## Identity (RcInput.key_for) of the active device lost to an unplug, re-selected if it returns.
var _lost_device_key := ""
## Whether the keyboard flies because the pilot selected it while a controller was connected (vs. no controller).
var _keyboard_by_choice := false
## Audit A19: the registry connection generation the active device was bound with (its verifier and profile). Any
## change (identity evidence, a matching device arriving or leaving, a reused handle) re-resolves the source.
var _controller_generation := 0
## Audit A01: the controller service refused to resolve the selected device's profile (unreadable store, ambiguous
## association): it stays connected but unready; no built-in mapping replaces the refusal.
var _profile_refused := false
## The controller service in use: AppRoot's on the Home route, the scene's own on the direct route (audit A04).
var _controller_service: Node
var _owns_controller_service := false
var _direct_controllers_started := false
## The reason of the open menu, before any note on what resuming does to the motors (audit A03).
var _menu_reason := ""
var repair_report := {}
var _resume_note := ""
## DR-14d: edge state of the controller's Restart flight binding (a fresh OFF is needed after each source change).
var _restart_active := false
var _restart_off_seen := false
var _restart_generation := -1


func _enter_tree() -> void:
	# INPUT-10: a direct launch must not depend on the fixed-wing route having disabled accumulation.
	if not _accumulation_owned:
		_accumulation_before = Input.use_accumulated_input
		_accumulation_owned = true
	Input.use_accumulated_input = false


var startup_checkpoint := Callable()

func _ready() -> void:
	if not startup_checkpoint.is_valid():
		prepare_activity()


func prepare_activity() -> void:
	name = "MultirotorActivity"
	if not Catalog.contains(vehicle_id):
		startup_error = "Unknown multirotor: " + vehicle_id
		_disable()
		return
	if not _load_field():
		_disable()
		return
	session = Session.new()
	session.name = "MultirotorSession"
	add_child(session)
	# Menu flights follow the saved preference. Direct play uses Automatic unless explicitly overridden.
	_rc_track = RcTrackOption.resolve(field, departure_managed and not _command_line_launch())
	var obstacles: Dictionary = CollisionSetup.build(field, _rc_track, _installation())
	if not obstacles.ok or not session.set_collision_world(obstacles.world):
		startup_error = "FPV quad obstacle inventory refused: " + "; ".join(obstacles.get("errors", []))
		_disable()
		return
	_obstacle_world = obstacles.world
	# The flight is prepared for the source that will fly it (its throttle policy and limit are session options).
	_adopt_app_controllers()
	if _owns_controller_service:
		_refresh_controller_ui()
	_connect_selected_controller()
	_flight_generation = input.source_generation
	if not session.prepare(field, _session_options()):
		startup_error = "FPV quad could not be prepared: " + str(session.load_error)
		_disable()
		return
	if startup_checkpoint.is_valid() and not await startup_checkpoint.call("Preparing aircraft"):
		return
	visual = Visual.new()
	if not visual.build(session.data, frame_model, true, true, vehicle_skin):
		startup_error = str(visual.error) if not str(visual.error).is_empty() else "FPV quad visual could not be built"
		_disable()
		return
	add_child(visual.root)
	# SA-08: a Projected shadow selection also gives the quad its planar shadow; parked rotors cast, spinning ones stay out (SA-19).
	preload("res://render/vehicle_shadow_cue.gd").attach(self, visual.root, _lighting, _ground_height_render,
		visual.rotors.map(func(rotor: Dictionary) -> Variant: return rotor.get("pivot")),
		vehicle_id if frame_model == Visual.MODEL_PATH and visual.complete_rotors else "")
	var derived: Variant = session.data.get("derived", {})
	_hover_speed = float(derived.get("hover_speed_rad_s", 0.0)) if typeof(derived) == TYPE_DICTIONARY else 0.0
	if not is_finite(_hover_speed) or _hover_speed <= 0.0:
		_hover_speed = sqrt(float(session.data.mass_kg) * 9.80665 / (4.0 * float(session.data.rotor_law.thrust_coefficient_n_s2)))
	if enable_world:
		Atmosphere.configure_appearance(sky_config)
		if startup_checkpoint.is_valid():
			var world := await World.build_staged(self, field, _build_field_staged, {}, _lighting, night_options, startup_checkpoint)
			if world.get("cancelled", false):
				return
			_environment = world.environment
			_sun = world.get("sun") as DirectionalLight3D
		else:
			var built := World.build(self, field, _build_field, {}, _lighting, night_options)
			_environment = built.environment
			_sun = built.get("sun") as DirectionalLight3D
	var camera_data: Dictionary = session.data.camera
	view.tilt_deg = float(camera_data.tilt_deg)
	view.hfov_deg = float(camera_data.hfov_deg)
	var pilot: Dictionary = field.pilot
	view.pilot_eye = Frames.ned_to_render([pilot.north, pilot.east, pilot.down - pilot.eye_height])
	view.sun_afterimage = camera_preferences.get("camera_sun_afterimage", false)
	camera = view.build(self, Spec.CAMERA.far)
	if is_instance_valid(_field_node) and field_path == FieldLoader.DEFAULT_PATH \
			and RenderingServer.get_current_rendering_method() == "forward_plus":
		add_to_group(FieldDetail.GRASS_HOSTS)
		refresh_runway_grass()
	_start_ray_tracing()
	get_viewport().size_changed.connect(_on_viewport_resized)
	hud = Hud.new()
	add_child(hud)
	# DR-31b: the OSD layout and units persist only on the interactive route with the player's own settings file.
	var app := get_parent()
	if app != null and app.get("has_home") == true and str(app.get("preferences_path")) == "user://settings.cfg":
		hud.set_prefs_path(OSD_PREFS)
	var identity: Dictionary = session.data.identity
	hud.set_variant(str(identity.get("variant", "")))
	var battery: Variant = session.data.get("battery")
	hud.cells = int((battery as Dictionary).get("cells", 0)) if typeof(battery) == TYPE_DICTIONARY else 0
	hud.capacity_mah = 1000.0 * float((battery as Dictionary).get("capacity_ah", 0.0)) if typeof(battery) == TYPE_DICTIONARY else 0.0
	hud.set_fixture(visual.fixture)
	hud.action_requested.connect(handle_action)
	session.crashed.connect(_on_crashed)
	session.depleted.connect(_on_depleted)
	session.race_event.connect(_on_race_event)
	# Capture the originating course before a restart can switch it. Disk I/O runs outside the finishing tick.
	session.race_result.connect(_queue_race_result)
	session.resetting.connect(_invalidate_telemetry)
	session.impact.connect(_on_impact)
	_build_gates()
	# Pay the solver fingerprint (about 70 ms of source hashing, once per process) while loading, not on F10.
	FlightLogFormat.replay_identity()
	session.faulted.connect(func(reason: String) -> void: _open_menu(tr("Simulation paused: %s") % reason))
	var none_selected: bool = _has_registry() and int(controller_registry.selected_device_id("flight")) < 0
	_keyboard_by_choice = none_selected and not Input.get_connected_joypads().is_empty()
	_flight_generation = input.source_generation
	Input.joy_connection_changed.connect(_joy_connection_changed)
	if _has_registry() and controller_registry.has_signal("selection_changed"):
		controller_registry.selection_changed.connect(_on_controller_selection_changed)
	if enable_audio:
		_build_audio()
	crash_fx = QuadCrashFx.new()
	crash_fx.name = "QuadCrashFx"
	crash_fx.enable_audio = enable_audio
	crash_fx.enable_effects = enable_world and "--crash-effects=off" not in OS.get_cmdline_user_args()
	crash_fx.ground_height = _ground_height_render
	add_child(crash_fx)
	crash_fx.warm() # about 20 ms while loading instead of a hitch on the first touch; disabled parts stay unallocated
	_start_lens()
	_open_menu(tr(READY_TEXT))
	_process(0.0)
	# Compatibility can stall on the first translucent rotor draw at arming.
	# Allow a covered draw while paused, even with fixed resolution. A minimized
	# window can suppress frame_post_draw, so bound the wait by process frames.
	if startup_checkpoint.is_valid() and enable_world and DisplayServer.get_name() != "headless" \
			and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		visual.prepare_rotor_draw(true)
		var tree := get_tree()
		await tree.process_frame
		await tree.process_frame


## Keep the fade active through the loading owner's scaled draw as well.
## Restore the parked surfaces before the owner removes the cover.
func finish_activity_preparation() -> void:
	visual.prepare_rotor_draw(false)


func _disable() -> void:
	set_physics_process(false)
	set_process(false)
	set_process_unhandled_input(false)


## Losing focus holds the flight behind the menu; resuming is explicit.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and session != null and session.prepared and hud != null:
		input.invalidate_for_focus()
		_hold(tr("Paused: the window lost focus."))


## VQ-RT: the quad's optional ray tracing, by the routes and defaults of fixed-wing flight
## (render/ray_tracing/flight_session.gd). The rotor pivots are tagged so spinning blades stay out, as for the planar
## cue (SA-19). This route takes no further command-line options: OPENRC_RT_ARGS carries the developer arguments.
## Without a world (enable_world off) there is no sun and nothing starts.
func _start_ray_tracing() -> void:
	if _sun == null or _environment == null:
		return
	_ray_tracing.start({"host": self, "interactive": departure_managed and not _command_line_launch(),
		"activity": "multirotor", "vehicle": {"root": visual.root}, "camera": camera, "sun": _sun,
		"environment": _environment, "world_root": _field_node,
		"rotors": visual.rotors.map(func(rotor: Dictionary) -> Variant: return rotor.get("pivot")),
		"sky_ambient": func() -> Vector3: return Atmosphere.sky_ambient_linear(_lighting), "label": vehicle_id})


func _exit_tree() -> void:
	_ray_tracing.retire() # VQ-RT-F4: a clean exit also closes the crash latch
	_stop_recording("left the FPV quad activity")
	if is_instance_valid(session) and not _retry_pending_saves():
		push_warning(_pending_race_message())
	if Input.joy_connection_changed.is_connected(_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_joy_connection_changed)
	if _has_registry() and controller_registry.has_signal("selection_changed") \
			and controller_registry.selection_changed.is_connected(_on_controller_selection_changed):
		controller_registry.selection_changed.disconnect(_on_controller_selection_changed)
	var viewport := get_viewport()
	if viewport != null and viewport.size_changed.is_connected(_on_viewport_resized):
		viewport.size_changed.disconnect(_on_viewport_resized)
	if _accumulation_owned:
		Input.use_accumulated_input = _accumulation_before
		_accumulation_owned = false
	if _owns_controller_service:
		UiInput.isolate_joypads() # the direct route's GUI joypad mapping leaves with its service


func _load_field() -> bool:
	var loaded := FieldLoader.load_from(field_path)
	if not loaded.ok:
		startup_error = "; ".join(loaded.errors)
		return false
	var checked_light := LightingConfig.validate(lighting_config)
	var checked_sky := SkyAppearance.validate(sky_config)
	if not checked_light.ok or not checked_sky.ok:
		startup_error = "; ".join(checked_light.errors) + "; ".join(checked_sky.errors)
		return false
	lighting_config = checked_light.config
	sky_config = checked_sky.config
	_lighting = TimeOfDayLighting.snapshot(lighting_config) if lighting_config.mode != "legacy" else {}
	field = loaded.field
	var lake_resolution: Dictionary = LakeWorld.resolve(field, Scenery.options())
	_lake = lake_resolution.lake if lake_resolution.ok else {}
	if not lake_resolution.ok:
		push_warning("Quad field lake refused: " + "; ".join(lake_resolution.errors))
	_race_option = _course_option(race_track)
	return true


## The visit's club installation for this flight. The session adds the selected course's gates as race solids, so the
## race ground then brings only its props.
func _installation() -> Dictionary:
	var layout: Dictionary = Scenery.options().club_pits
	if layout.has("race_venue") and not _race_option.is_empty():
		layout.race_venue = Scenery.ClubPits.RaceVenue.record(false)
	return layout


## The course path to prepare: `path` when it loads and belongs to the loaded field, else "" (plain free flight).
func _course_option(path: String) -> String:
	if path.is_empty():
		return ""
	var track: Dictionary = Track.load_file(path)
	return path if track.ok and str(track.track.field_id) == str(field.get("id", "")) else ""


## T: the next course for this field; the quad returns to the pad to fly it (a race attempt is aborted as by R).
func cycle_course() -> void:
	if session == null or not session.prepared:
		return
	var available: Array = []
	for path: String in RACE_TRACKS:
		if not _course_option(path).is_empty():
			available.append(path)
	if available.size() < 2:
		return
	var at: int = available.find(_race_option)
	race_track = available[(at + 1) % available.size()]
	_race_option = race_track
	if restart_on_pad():
		hud.flash(tr("Course: %s") % tr(str(session.course.get("track_name", ""))), 3.0)


func _build_field() -> void:
	var field_node: Node3D = FieldBuilder.build(field, _lighting, _pad_grass_exclusions(), _rc_track, true)
	_attach_field(field_node)


func _build_field_staged() -> Dictionary:
	var field_node := await FieldBuilder.build_staged(field, _lighting, _pad_grass_exclusions(), startup_checkpoint, _rc_track, true, true)
	if field_node == null:
		return {cancelled = true}
	var build_ms := float(field_node.get_meta("field_build_ms", 0.0))
	var attach_started := Time.get_ticks_usec()
	_attach_field(field_node)
	return {field_build_ms = build_ms + (Time.get_ticks_usec() - attach_started) / 1000.0}


func _attach_field(field_node: Node3D) -> void:
	var lake_error := str(field_node.get_meta("lake_error", ""))
	if not lake_error.is_empty():
		push_warning("FPV quad field lake refused: " + lake_error)
	add_child(field_node)
	_field_node = field_node
	_lake_ambience = LakeWorld.ambience_player(field_node)
	_show_venue_gates()


## The race ground draws its gates for every other vehicle; here the course visual draws the selected course, and the
## ground takes light from it.
func _show_venue_gates() -> void:
	var venue := _field_node.get_node_or_null("RaceVenue") if is_instance_valid(_field_node) else null
	if venue != null and not _race_option.is_empty():
		venue.use_gates_of(course_visual)


## True when the app was started straight into this activity from the command line (--multirotor=<id>).
static func _command_line_launch() -> bool:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--multirotor"):
			return true
	return false


## Grass stays off the race pad (painted on the open field, away from the mown rotorcraft pad): every shipped course of
## this field shares one pad, so one record covers a course change.
func _pad_grass_exclusions() -> Array:
	var records: Array = []
	for path: String in RACE_TRACKS:
		var loaded: Dictionary = Track.load_file(path)
		if not loaded.ok or str(loaded.track.field_id) != str(field.get("id", "")):
			continue
		var pad: Dictionary = loaded.track.pad
		var n := float(pad.north_m)
		var e := float(pad.east_m)
		var half := 0.5 * CourseVisual.PAD_SIZE_M + 0.15
		var key := "race-pad-%.2f-%.2f" % [float(pad.north_m), float(pad.east_m)]
		if records.any(func(record: Dictionary) -> bool: return record.id == key):
			continue
		records.append(GrassMask._record(key, "race_pad", PackedVector2Array([Vector2(n - half, e - half),
			Vector2(n + half, e - half), Vector2(n + half, e + half), Vector2(n - half, e + half)])))
	return records


## The throttle policy follows the input source and is fixed for the flight it prepares; so is the pilot's throttle
## limit (a session option: changing it takes a fresh prepare on the pad, never a change mid-flight).
func _session_options() -> Dictionary:
	var options := {data_path = Catalog.DATA_PATH, throttle_policy = _input_policy(), start = "pad",
		source_generation = input.source_generation, throttle_limit = input.throttle_limit(), race_track = _race_option,
		rc_track = _rc_track, crash_model = crash_model}
	if not _lake.is_empty():
		options.lake = _lake
	return options


## The prepared flight's throttle limit.
func _session_limit() -> float:
	return float(session.options.get("throttle_limit", 1.0))


## Whether the flight still sits untouched at its start (nothing accepted since the last prepare or pad reset).
func _at_start() -> bool:
	return int(session.sim.tick) == 0 and session.crash.is_empty()


func _input_policy() -> String:
	return str(session.options.throttle_policy) if scripted_pilot.is_valid() and session != null and session.prepared \
		else input.throttle_policy()


func _joy_connection_changed(id: int, connected: bool) -> void:
	var before: int = input.source_generation
	if _has_registry():
		# The controller service owns adoption and the "flight" selection; only a lost active device is dropped here.
		if not connected:
			if input.radio.connected and int(input.radio.device_id) == id:
				_lost_device_key = str(input.radio.device_key)
			input.on_connection_changed(id, false)
			_adopt_fallback_device.call_deferred(id)
		else:
			_adopt_returning_device.call_deferred(id)
		_sync_selected_controller.call_deferred()
	else:
		input.on_connection_changed(id, connected)
		if not connected and not input.radio.connected:
			# Another joypad still plugged in takes over (none: the keyboard).
			input.connect_first_device()
		_bind_gamepad_confirmation()
	_announce_source_change(before)


## AppRoot suspends automatic controller selection during this activity, so the quad itself re-selects the device it
## lost when it comes back, or a first device when the keyboard was only the fallback (none connected at start); a
## keyboard the pilot chose stays chosen.
func _adopt_returning_device(id: int) -> void:
	if not is_inside_tree() or not _has_registry() or int(controller_registry.selected_device_id("flight")) >= 0:
		return
	var info: Dictionary = controller_registry.device_for_id(id)
	if not bool(info.get("connected", false)):
		return
	var returning := not _lost_device_key.is_empty() and RcInput.key_for(id, info) == _lost_device_key
	if returning or not _keyboard_by_choice:
		controller_registry.select_device("flight", id)


## Audit: when the flight device is unplugged, another controller still connected takes over with ControllerService's
## automatic priority: a device with a matching saved profile, then a radio, then a known gamepad, then anything else,
## lowest connection ID first; an ambiguous Jeti identity without a matching profile is skipped. A keyboard the pilot
## chose stays chosen. The flight is held either way, and the lost device returning later finds the role taken
## (switching back mid-flight would disarm again).
func _adopt_fallback_device(lost_id: int) -> void:
	if not is_inside_tree() or not _has_registry() or _keyboard_by_choice 		or int(controller_registry.selected_device_id("flight")) >= 0 or not controller_registry.has_method("get_devices"):
		return
	var store: Variant = _controller_service.get("store") if is_instance_valid(_controller_service) else null
	var devices: Array = controller_registry.get_devices()
	var best_id := -1
	var best_priority := 100
	for info: Dictionary in devices:
		var id := int(info.get("id", -1))
		if id < 0 or id == lost_id or not bool(info.get("connected", false)):
			continue
		var matching: Dictionary = store.match_profile(info, devices) if store is Object and store.has_method("match_profile") else {}
		if bool(info.get("ambiguous", false)) and JetiRadio.has_jeti_identity_claim(info) and matching.is_empty():
			continue
		var priority := 3
		if not matching.is_empty():
			priority = 0
		elif str(info.get("kind", "")) == "radio":
			priority = 1
		elif bool(info.get("known", false)) and str(info.get("kind", "")) == "gamepad":
			priority = 2
		if priority < best_priority:
			best_priority = priority
			best_id = id
	if best_id >= 0:
		controller_registry.select_device("flight", best_id)


## A connected known gamepad is confirmed by its live connection (ControllerService through AppRoot, or the direct
## check below without a registry) instead of waiting for motion on all four axes and a centred dwell; a radio keeps
## its calibrated-profile and fresh-evidence rules.
func _bind_gamepad_confirmation() -> void:
	if not input.radio.connected:
		return
	var id := int(input.radio.device_id)
	if _has_registry():
		input.radio.confirmed_gamepad_connection = Callable()
		if controller_confirmation.is_valid():
			input.radio.confirmed_gamepad_connection = controller_confirmation.bind(id, _controller_generation)
	else:
		input.radio.confirmed_gamepad_connection = _confirmed_direct_gamepad


## The direct-route check (FlightSession._confirmed_direct_gamepad): the focused window, the same connected known pad.
func _confirmed_direct_gamepad(id: int) -> bool:
	if not is_inside_tree() or not get_window().has_focus() or not input.radio.connected:
		return false
	if id != int(input.radio.device_id) or not Input.get_connected_joypads().has(id) or not Input.is_joy_known(id):
		return false
	var info: Dictionary = Input.get_joy_info(id)
	info.merge({name = Input.get_joy_name(id), guid = Input.get_joy_guid(id), known = Input.is_joy_known(id)})
	return RcInput.key_for(id, info) == str(input.radio.device_key)


## The parent AppRoot's ControllerService supplies the profile resolver and the live gamepad confirmation when the
## launcher did not set them (AppRoot itself sets only the registry; app_root.gd stays out of this activity's
## wiring because the companion behavior manifest pins its bytes).
func _adopt_app_controllers() -> void:
	var parent := get_parent()
	var service: Variant = parent.get("controllers") if parent != null else null
	if (not service is Object or not is_instance_valid(service)) and _direct_app_route(parent):
		service = _start_direct_controllers(parent)
	if not service is Object or not is_instance_valid(service):
		return
	_controller_service = service
	if controller_registry == null and service.get("registry") is RefCounted:
		controller_registry = service.registry
	if not controller_profile_for.is_valid() and service.has_method("profile_for_device"):
		controller_profile_for = Callable(service, "profile_for_device")
	if not controller_confirmation.is_valid() and service.has_method("_confirmed_gamepad_connection"):
		controller_confirmation = Callable(service, "_confirmed_gamepad_connection")


## AppRoot's direct command-line route (--multirotor=): an AppRoot without Home and without its controller service.
## Launcher-provided seams (a registry or resolver set by a test) keep their own wiring.
func _direct_app_route(parent: Node) -> bool:
	return parent != null and "controllers" in parent and parent.get("has_home") == false \
		and controller_registry == null and not controller_profile_for.is_valid()


## Audit A04/A05: the direct route uses the same controller service as Home — the current saved profiles
## (user://controller_profiles.cfg, or the launcher's preferences-path variant), the same device selection,
## refusal policy and verifier — instead of the legacy calibration file and the first joypad. Automatic selection
## runs once at entry (as Home's would) and is then suspended, as AppRoot suspends it during an activity.
func _start_direct_controllers(parent: Node) -> Node:
	var service: Node = ControllerService.new()
	service.name = "DirectControllers"
	var preferences_path := str(parent.get("preferences_path"))
	if not preferences_path.is_empty() and preferences_path != "user://settings.cfg":
		service.store = ControllerService.Store.new(preferences_path + ".controllers", preferences_path + ".legacy_rc")
	service.allow_automatic_selection = func() -> bool: return not _direct_controllers_started
	add_child(service) # refresh(): enumerate devices and select flight and UI roles
	_direct_controllers_started = true
	_owns_controller_service = true
	if not service.ui_selection_changed.is_connected(_on_direct_ui_selection_changed):
		service.ui_selection_changed.connect(_on_direct_ui_selection_changed)
	return service


func _on_direct_ui_selection_changed(_id: int) -> void:
	_refresh_controller_ui()


func _has_registry() -> bool:
	return controller_registry != null and controller_registry.has_method("selected_device_id")


## The app's "flight" device with the profile the controller service resolved, or the keyboard; the first joypad
## without a registry.
func _connect_selected_controller() -> void:
	if not _has_registry():
		input.connect_first_device()
		_bind_gamepad_confirmation()
		return
	var id := int(controller_registry.selected_device_id("flight"))
	_profile_refused = false
	if id < 0:
		_controller_generation = 0
		input.use_keyboard()
		return
	_lost_device_key = ""
	var info: Dictionary = controller_registry.device_for_id(id)
	if not bool(info.get("connected", false)):
		_controller_generation = 0
		input.use_keyboard()
		return
	_controller_generation = _registry_generation(id)
	var profile: Dictionary = controller_profile_for.call(id) if controller_profile_for.is_valid() else {}
	if profile.is_empty():
		# Audit A01: RcInput must never infer its built-in pad mapping from an empty managed result: the device stays
		# connected, unconfigured and unready. For a known gamepad the healthy resolver always returns an explicit
		# default, so empty there is a refusal (unreadable store, ambiguous association, busy store) that Continue
		# retries; for a radio or unknown joystick it is the ordinary "not calibrated yet".
		_profile_refused = bool(info.get("known", false)) and str(info.get("kind", "")) == "gamepad"
		info = info.duplicate(true)
		info.known = false
	input.connect_device(id, info, profile)
	_bind_gamepad_confirmation()


## Audit A01: ask the service again for a refused known pad (repaired or no longer busy storage); a resolved profile
## becomes the source's mapping as a new source generation, before any tick flies it.
func _retry_refused_profile() -> void:
	if not controller_profile_for.is_valid() or not input.radio.connected:
		return
	var profile: Dictionary = controller_profile_for.call(int(input.radio.device_id))
	if not profile.is_empty() and input.use_profile(profile, "calibrated"):
		_profile_refused = false


func _registry_generation(id: int) -> int:
	return int(controller_registry.connection_generation(id)) if id >= 0 \
		and controller_registry.has_method("connection_generation") else 0


## Whether the active source is still the registry's current "flight" device and connection (audit A19).
func _controller_binding_current() -> bool:
	if not _has_registry():
		return true
	var id := int(controller_registry.selected_device_id("flight"))
	var current: int = int(input.radio.device_id) if input.radio.connected else -1
	return id == current and (id < 0 or _registry_generation(id) == _controller_generation)


## Follow a changed "flight" selection or connection (a hot-plug the service resolved, a matching device arriving
## or leaving, a reused handle): a new device or connection generation is a new source with a re-resolved profile
## and verifier, held behind the menu (never a silent disarm by a stale verifier, audit A19).
func _sync_selected_controller() -> void:
	if not is_inside_tree() or not _has_registry() or _controller_binding_current():
		return
	var before: int = input.source_generation
	var same_device: bool = input.radio.connected \
		and int(controller_registry.selected_device_id("flight")) == int(input.radio.device_id)
	_connect_selected_controller() # connect_device always starts a new source generation
	_announce_source_change(before, tr(RECONNECTED_TEXT) if same_device else "")


func _on_controller_selection_changed(role: String, id: int) -> void:
	if role != "flight":
		return
	# Audit: track the pilot's keyboard choice during the activity. A cleared selection while the device in use is still
	# connected is a choice (a disconnect clears it with the device already marked disconnected); a device selection
	# ends it. Fallback and returning-device adoption respect it.
	if id >= 0:
		_keyboard_by_choice = false
	elif input.radio.connected and bool(controller_registry.device_for_id(int(input.radio.device_id)).get("connected", false)):
		_keyboard_by_choice = true
	_sync_selected_controller.call_deferred()


func _announce_source_change(before: int, reason: String = "") -> void:
	if input.source_generation == before or session == null or not session.prepared:
		return
	var stale_policy: bool = _input_policy() != str(session.options.throttle_policy)
	var stale_limit: bool = absf(input.throttle_limit() - _session_limit()) > 1.0e-9
	if _at_start() and (stale_policy or stale_limit):
		# Untouched on the pad: prepare the flight for the new source at once (as Restart on pad would).
		restart_on_pad()
	if not reason.is_empty():
		_hold(reason)
	elif input.radio.connected:
		_hold(tr("Controller connected: the motors are disarmed. Cycle the arm switch after resuming."))
	else:
		_hold(tr("Controller disconnected: the motors are disarmed. Cycle the arm switch after resuming."))


## Hold the flight behind the menu for an external reason, keeping a crash or depletion message the pilot still
## needs (the menu already offers only the restart there).
func _hold(reason: String) -> void:
	if hud != null and hud.menu_visible and _terminal_state() != "":
		if session.prepared and not session.paused:
			session.pause(reason)
		return
	_open_menu(reason)


func _input(event: InputEvent) -> void:
	input.on_event(event)
	_route_restart(event)


## DR-14d: the flight controller's Restart flight binding (a pad's View/Back, an EdgeTX radio's CH9 switch) acts as R
## on its OFF-to-ON edge. A source change requires a fresh OFF first, so a switch already ON at connection or after a
## profile change never restarts the flight; other devices have no say.
func _route_restart(event: InputEvent) -> void:
	if scripted_pilot.is_valid() or session == null or not session.prepared or not input.radio.connected:
		return
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion) or event.device != int(input.radio.device_id):
		return
	if _restart_generation != input.source_generation:
		_restart_generation = input.source_generation
		_restart_active = false
		_restart_off_seen = false
	var binding: Dictionary = input.restart_binding()
	var active := false
	match str(binding.get("type", "")):
		"button":
			if not event is InputEventJoypadButton or event.button_index != int(binding.button):
				return
			active = event.pressed
		"axis":
			if not event is InputEventJoypadMotion or event.axis != int(binding.axis):
				return
			active = ControllerActions.matches_binding(binding, event, int(input.radio.device_id), _restart_active)
		_:
			return
	# While the menu (or a dialog over it, such as Controls capturing this very control) is open, the control is only
	# observed: the menu's own Restart on pad is the way back, and a press held into the menu cannot fire on closing.
	if not active:
		_restart_off_seen = true
	elif not _restart_active and _restart_off_seen and not hud.menu_visible:
		quick_restart()
	_restart_active = active


func _unhandled_input(event: InputEvent) -> void:
	if _departure_guard_active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_P, KEY_ESCAPE:
				if hud.menu_visible: handle_action("resume")
				else: _open_menu(tr("Flight paused"))
			KEY_R:
				# DR-37: straight back to flying on the pad (the menu's Restart on pad keeps the menu open).
				quick_restart()
			KEY_C:
				view.cycle_view()
				_flash_view()
			KEY_H:
				hud.toggle_help()
			KEY_BRACKETLEFT:
				if view.adjust_tilt(-1): _flash_view()
			KEY_BRACKETRIGHT:
				if view.adjust_tilt(1): _flash_view()
			KEY_MINUS:
				if view.adjust_fov(-1): _flash_view()
			KEY_EQUAL:
				if view.adjust_fov(1): _flash_view()
			KEY_T:
				cycle_course()
			KEY_G:
				request_race()
			KEY_F10:
				toggle_recording()
			KEY_F11:
				if flight_log != null and flight_log.recording:
					flight_log.mark()
					hud.flash(tr("Flight log marker"))
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed and input.pause_button() >= 0 \
			and event.button_index == input.pause_button() and input.radio.connected and input.radio.is_gamepad() \
			and event.device == input.radio.device_id:
		# Only the active gamepad's effective Pause button (Start unless the profile remaps it; never a button an
		# AUX channel owns, audit A02): a radio in USB mode reports raw button numbers (a switch on button 6 must
		# not pause the flight), and a second, unused controller has no say.
		if hud.menu_visible: handle_action("resume")
		else: _open_menu(tr("Flight paused"))


func _flash_view() -> void:
	if view.view_name() != "fpv":
		# Tilt and FOV belong to the FPV mount; the inspection views have their own lenses.
		hud.flash(tr("Camera %s") % tr(str(Hud.CAMERA_NAMES[view.view_name()])), 2.0)
		return
	hud.flash(tr("Camera %s  tilt %d°  FOV %d°") % [tr(str(Hud.CAMERA_NAMES[view.view_name()])), int(round(view.tilt_deg)),
		int(round(view.hfov_deg))], 2.0)


func _open_menu(reason: String) -> void:
	# A race start or cancel the pilot asked for belongs to that moment, never to a later resume.
	_race_action = RaceDirector.ACTION_NONE
	if _aftermath_until >= 0.0 and _terminal_state() == "crash":
		# A pause, focus loss or controller change during the crash aftermath: this menu offers no resume, so the
		# delayed crash message would never follow it.
		_aftermath_until = -1.0
		reason = _terminal_text
	if session.prepared and not session.paused:
		session.pause(reason)
		input.begin_hold()
	hud.set_throttle_limit(_session_limit(), input.throttle_limit())
	hud.set_crash_model(str(session.options.get("crash_model", "strict")), crash_model)
	if not _departure_guard_active and session.race != null and not _race_saves_complete():
		_retry_pending_saves() # audit A11: storage may have been repaired since the last terminal result
	_menu_reason = reason
	if session.crash.is_empty(): repair_report = _repair_preview()
	if not repair_report.is_empty(): _menu_reason += "\n" + FlightIncident.summary(repair_report)
	_resume_note = _resume_disarm_note()
	hud.show_menu(_menu_text(), _can_resume(), _rate_reset_needed(), _terminal_state())


func _repair_preview() -> Dictionary:
	if not session.prepared or "--accident-report=off" in OS.get_cmdline_user_args(): return {}
	var health: PackedFloat64Array = _current_telemetry().get("rotor_health", PackedFloat64Array())
	return FlightIncident.quad(session.source_sha256, session.sim.tick, session.crash, health)


func _menu_text() -> String:
	return _menu_reason if _resume_note.is_empty() else _menu_reason + "\n" + _resume_note


## Audit A03: an armed quad whose hold cannot keep its arm level (a changed source or connection, focus loss, an arm
## switch not readable or moved during the hold) disarms on resuming; the menu says so before Continue.
func _resume_disarm_note() -> String:
	if scripted_pilot.is_valid() or session == null or not session.prepared or _terminal_state() != "":
		return ""
	if session.sim.modes[FC.MODE_MOTOR] != FC.MOTOR_ARMED:
		return ""
	if input.source_generation == _flight_generation and input.hold_keeps_arm():
		return ""
	return tr(RESUME_DISARMS_TEXT)


## "" for a flyable quad; "crash", or after pack depletion "depleted_air" (it can only fall: resuming is a
## secondary choice to watch it) or "depleted_ground".
func _terminal_state() -> String:
	if not session.crash.is_empty():
		return "crash"
	var f: Dictionary = session.frame()
	if f.modes[FC.MODE_MOTOR] != FC.MOTOR_DEPLETED:
		return ""
	var body: PackedFloat64Array = f.body
	var under: PackedFloat64Array = session.environment.ground(body[0], body[1])
	var agl := -body[2] - (under[0] if under.size() == 3 and is_finite(under[0]) else 0.0)
	return "depleted_air" if agl > 0.3 else "depleted_ground"


func _can_resume() -> bool:
	return session.crash.is_empty() and str(session.fault_reason).is_empty() \
		and _input_policy() == str(session.options.throttle_policy)


## A centred-stick throttle frozen above zero across a RECOVERY (the input source changed during the hold while the
## motors kept authority): resuming zeroes it first (FPV/02 §6). A plain hold (P, Esc) of the same source
## resumes at the frozen throttle: the centred stick or released key holds it, so there is no jump, and zeroing it
## would drop a hovering quad. Focus loss and a changed source disarm in the controller, which zeroes the accumulator.
func _rate_reset_needed() -> bool:
	return str(session.options.throttle_policy) == "rate" and float(session.sim.aux[FC.AUX_VIRTUAL_THROTTLE]) > 0.0 \
		and input.source_generation != _flight_generation


func handle_action(action: String) -> void:
	if _departure_guard_active:
		return
	match action:
		"resume":
			if not session.crash.is_empty():
				hud.flash(tr("Restart on the pad to fly again."))
				return
			if _input_policy() != str(session.options.throttle_policy):
				hud.flash(tr(CHANGED_TEXT))
				return
			if not scripted_pilot.is_valid():
				if not _controller_binding_current():
					_sync_selected_controller()
					return
				if _profile_refused:
					_retry_refused_profile()
				var sample: Dictionary = input.sample(DT, false)
				if not sample.ready:
					if _profile_refused:
						hud.flash(tr(PROFILE_REFUSED_TEXT), 5.0)
					else:
						hud.flash(tr(Hud.NOT_READY_TEXT) if input.source() != "keyboard" \
							else tr("No controller: connect or check the controller."))
					return
			if _rate_reset_needed():
				input.request_throttle_reset()
			_flight_generation = input.source_generation
			if not session.resume():
				hud.flash(str(session.pause_reason))
				return
			_hold_pose_until_tick = int(session.sim.tick)
			hud.hide_menu()
		"restart":
			restart_on_pad()
		"throttle_limit":
			cycle_throttle_limit()
		"crash_model":
			cycle_crash_model()
		"course":
			cycle_course()
		"help":
			hud.toggle_help()
		"home":
			if departure_managed:
				home_requested.emit() # AppRoot runs the same recovery decision for Home and window close.
			else:
				begin_exit_guard()
				request_activity_departure(func() -> void:
					home_requested.emit()
					get_tree().quit(), end_exit_guard)


## DR-19c: switch between graded crashes and "every crash ends the flight". Untouched on the pad it applies at once
## through a fresh prepare; after any flight it waits for Restart on pad.
func cycle_crash_model() -> void:
	crash_model = "strict" if crash_model == "graded" else "graded"
	if _at_start() and session.paused:
		restart_on_pad()
		return
	hud.set_crash_model(str(session.options.get("crash_model", "strict")), crash_model)


## Next throttle limit for the current source. Untouched on the pad it applies at once through a fresh prepare (the
## same as Restart on pad); after any flight it waits for Restart on pad, so a flight never changes mid-way.
func cycle_throttle_limit() -> void:
	var next: float = input.cycle_throttle_limit()
	if _at_start() and session.paused:
		restart_on_pad()
		return
	hud.set_throttle_limit(_session_limit(), next)


## A disarmed quad back on the pad: same configuration (a new one if the source changed the throttle policy or the
## pilot chose another throttle limit), no stale camera history, OSD timer or crash cause. Refusal keeps the flight.
func restart_on_pad() -> bool:
	# The session's `resetting` signal closes a recording on success; a refused restart keeps flight and log.
	var reconfigure: bool = _input_policy() != str(session.options.throttle_policy) \
		or absf(input.throttle_limit() - _session_limit()) > 1.0e-9 \
		or _race_option != str(session.options.get("race_track", "")) \
		or crash_model != str(session.options.get("crash_model", "strict"))
	var ok: bool = session.prepare(field, _session_options()) if reconfigure else session.reset_to_pad()
	if not ok:
		hud.flash(tr("Restart refused: %s") % str(session.load_error))
		return false
	_after_pad_reset()
	return true


## Scene state after the session returned to the pad: no recording, crash cause, OSD timer, aftermath, held pose or
## stale camera history; arm switch OFF and the menu ready to fly.
func _after_pad_reset() -> void:
	_stop_recording("restarted on the pad")
	_sync_course_visual()
	_hold_pose_until_tick = -1
	input.reset_for_restart()
	_flight_generation = input.source_generation
	_arm_time = -1.0
	_armed_ticks = 0
	_aftermath_until = -1.0
	_terminal_text = ""
	_crash_cause = ""
	view.snap()
	if crash_fx != null:
		crash_fx.reset()
	hud.reset_flight()
	_open_menu(tr(READY_TEXT))
	_process(0.0)


func _on_crashed(reason: String) -> void:
	# The quad keeps stepping after a dry impact. Keep the accepted damage
	# and receipt together before the two-second menu delay.
	repair_report = _repair_preview()
	_crash_cause = reason
	_terminal_text = tr("Crashed: %s. Press R to reset.") % tr(reason)
	_aftermath_until = float(session.sim.time()) + AFTERMATH_S
	# The OSD hint already names the cause (no duplicate flash).
	_lens_crash(reason)
	# DR-19d: the shared crash ladder (sound and debris) and a full camera jolt. Audit CR-AUD-29: the severity comes
	# from the motion into the impact (the previous accepted tick), never from the state the hard-impact transition has
	# already settled (a 19 or 28 m/s impact left about 0.05 to 0.09 m/s and a power of about 0.003).
	if crash_fx != null:
		# Interpolation can leave the displayed model several arm lengths behind.
		var position_ned: PackedFloat64Array = session.sim.state.slice(RB.POS, RB.POS + 3)
		crash_fx.crash(reason, Frames.ned_to_render(position_ned), _pre_impact_render_velocity())
	view.shake(1.0)


## LENS-01: the quad session reports a strike only as a reason. Presentation names what was hit by asking the installed
## obstacle inventory (read-only) what lies at the accepted crash position: a person draws blood, the ground grime.
func _start_lens() -> void:
	if _lens != null:
		remove_child(_lens)
		_lens.queue_free()
		_lens = null
	if camera == null or not enable_world:
		return
	var resolved: Dictionary = LensSettings.resolve({}, not scripted_pilot.is_valid())
	if not resolved.enabled:
		return
	_lens = LensStack.new()
	_lens.name = "LensStack"
	add_child(_lens)
	var pilot: Dictionary = field.pilot
	var ok := _lens.configure({
		"settings": resolved,
		"camera": camera,
		"session": session,
		"view_provider": func() -> String: return view.view_name(),
		"sky_provider": func() -> String: return str(sky_config.get("preset", "classic")),
		"field": field,
		# The quad is small: its centre is its hull for the pilot-strike sweep.
		"hull": PackedFloat64Array([0.0, 0.0, 0.0]),
		"station": PackedFloat64Array([float(pilot.north), float(pilot.east), float(pilot.down)]),
		"eye_height": float(pilot.eye_height),
		"mass_kg": float(session.data.get("mass_kg", 0.6)),
		"seed": int(sky_config.get("seed", 1)),
	})
	if not ok:
		_lens.queue_free()
		_lens = null
	else:
		_lens.person_struck.connect(func(player: bool) -> void:
			hud.flash(tr("The aircraft struck the pilot. Keep it in front of you and away from the flight line.") if player
				else tr("The aircraft struck a person. Never fly over or toward people."), 5.0))
		if not session.resetting.is_connected(_on_lens_resetting):
			session.resetting.connect(_on_lens_resetting)


func _on_lens_resetting() -> void:
	if _lens != null:
		_lens.reset()


## Settings changed during the flight: rebuild the lens from the new preference (presentation only).
func apply_lens_preferences() -> void:
	if session != null and session.prepared:
		_start_lens()


func _lens_crash(reason: String) -> void:
	if _lens == null:
		return
	var state: PackedFloat64Array = session.sim.state
	if state.size() < RB.SIZE:
		return
	var before: PackedFloat64Array = _pre_impact_state()
	var speed := Vector3(before[RB.VEL], before[RB.VEL + 1], before[RB.VEL + 2]).length()
	# Only an obstacle strike can have hit a person; a ground crash next to one is still a ground crash.
	_lens.strike_from_crash(state.slice(RB.POS, RB.POS + 3), speed,
		_obstacle_world if reason == "Obstacle strike" else {}, "quad:%d" % int(session.sim.tick))


## DR-19c: a survivable impact or prop damage (graded crashes): say what happened; the flight goes on.
## DR-19d: messages once per prop and damage step (a grinding prop reports every tick) and at most one impact message
## per IMPACT_MESSAGE_INTERVAL_MS; the crash presentation paces its own sound and effects; impacts jolt the camera.
func _on_impact(event: Dictionary) -> void:
	var velocity := _render_velocity()
	match str(event.get("type", "")):
		"prop_damage":
			var rotor := int(event.get("rotor", -1))
			var where: String = tr(str(ROTOR_NAMES[rotor])) if rotor >= 0 and rotor < ROTOR_NAMES.size() else "?"
			var health := float(event.get("health", 0.0))
			if health <= 0.0:
				hud.flash(tr("Prop broken: %s") % where, 3.0)
			elif bool(event.get("first", false)):
				hud.flash(tr("Prop damaged: %s (%d%%)") % [where, int(round(100.0 * health))], 3.0)
			if crash_fx != null:
				crash_fx.prop_damage(event, velocity)
			view.shake(0.25 if health > 0.0 else 0.5)
		"impact":
			var speed := float(event.get("normal_speed_mps", 0.0))
			var now := Time.get_ticks_msec()
			if now - _impact_message_at >= IMPACT_MESSAGE_INTERVAL_MS:
				_impact_message_at = now
				if str(event.get("surface", "")) == "ground":
					hud.flash(tr("Hard landing (%.1f m/s)") % speed, 2.5)
				else:
					hud.flash(tr("Bounced off an obstacle (%.1f m/s)") % speed, 2.5)
			if crash_fx != null:
				crash_fx.impact(event, velocity)
			view.shake(clampf(speed / 12.0, 0.15, 1.0))
		"scrape":
			# DR-19f: a graze or skid: a paced scrape and a light, speed-scaled buzz of the camera; no message.
			if crash_fx != null:
				crash_fx.scrape(event, velocity)
			view.shake(clampf(float(event.get("slip_speed_mps", 0.0)) / 50.0, 0.04, 0.25))


## The accepted CG velocity in render axes (presentation).
func _render_velocity() -> Vector3:
	return _render_velocity_of(session.sim.state)


## Audit CR-AUD-29: the accepted state the crash tick started from (the kernel's `previous`, written before the tick's
## response). The crash signal fires after the plant has settled the inward normal velocity, so the settled state says
## nothing of the impact. Falls back to the current accepted state only when no previous state exists.
func _pre_impact_state() -> PackedFloat64Array:
	var before: PackedFloat64Array = session.sim.previous
	return before if before.size() >= RB.SIZE else session.sim.state


## The accepted CG velocity into the impact, in render axes (presentation).
func _pre_impact_render_velocity() -> Vector3:
	return _render_velocity_of(_pre_impact_state())


func _render_velocity_of(state: PackedFloat64Array) -> Vector3:
	if state.size() < RB.SIZE:
		return Vector3.ZERO
	var world: PackedFloat64Array = M.q_rotate(RB._att(state), M.v3(state[RB.VEL], state[RB.VEL + 1], state[RB.VEL + 2]))
	return Frames.ned_to_render(world)


## DR-19c: lying upside down on the ground, nearly still: the HUD offers turtle mode (DR-19e) or the pad restart.
func _upside_down(t: Dictionary) -> bool:
	if session == null or not session.crash.is_empty():
		return false
	var state: PackedFloat64Array = session.sim.state
	if state.size() < RB.SIZE:
		return false
	var x := state[RB.ATT + 1]
	var y := state[RB.ATT + 2]
	var body_down_z := 1.0 - 2.0 * (x * x + y * y)
	return body_down_z < -0.3 and t.altitude_agl_m < 0.5 and t.speed_mps < 1.0


func _on_depleted() -> void:
	_terminal_text = tr("The battery is depleted. Restart on the pad to fly again.")
	if _aftermath_until < 0.0:
		_aftermath_until = float(session.sim.time()) + AFTERMATH_S


func _physics_process(_delta: float) -> void:
	if session == null or not session.prepared:
		return
	var integrate: bool = not session.paused
	var sample: Dictionary
	if scripted_pilot.is_valid():
		var frame: PackedFloat64Array = scripted_pilot.call(int(session.sim.tick))
		sample = {pilot = frame, source = "script", ready = frame[FC.IN_SOURCE_READY] == 1.0, error = "",
			throttle_policy = str(session.options.throttle_policy), raw = {arm = frame[FC.IN_ARM] == 1.0},
			source_generation = _flight_generation}
	else:
		if not _controller_binding_current():
			# Audit A19: a connection change reaches the activity before its deferred sync; the stale verifier must
			# never feed an unready, disarming tick. Re-resolve and hold now.
			_sync_selected_controller()
			if not session.paused:
				return
			integrate = false # the sync held the flight: a hold sample queues no toggle or action
		sample = input.sample(DT, integrate)
	_last_input = sample
	if session.paused:
		if hud.menu_visible and _resume_note.is_empty():
			var note := _resume_disarm_note()
			if not note.is_empty():
				# Audit A03: the arm switch moved (or could no longer be read) during the hold.
				_resume_note = note
				hud.set_menu_reason(_menu_text())
		return
	if str(sample.throttle_policy) != str(session.options.throttle_policy):
		_open_menu(tr(CHANGED_TEXT))
		return
	if int(sample.source_generation) != _flight_generation:
		_open_menu(tr("Controller disconnected: the motors are disarmed. Cycle the arm switch after resuming."))
		return
	var action: int = _race_action
	_race_action = RaceDirector.ACTION_NONE
	if not session.tick_once(sample.pilot, action):
		if action == RaceDirector.ACTION_START:
			hud.flash(tr(OUTBOX_TEXT) % session.results.size() if session.results.size() >= Session.MAX_PENDING_RESULTS \
				else tr("Race start refused: return to the pad and stop"), 6.0)
		elif not session.paused:
			_open_menu(tr("The input frame was refused."))
		return
	var motor_armed: bool = session.sim.modes[FC.MODE_MOTOR] == FC.MOTOR_ARMED
	if not scripted_pilot.is_valid():
		input.note_motor_state(motor_armed) # a refused arm leaves a turtle request pending
	if motor_armed:
		if _arm_time < 0.0:
			_arm_time = float(session.sim.time())
		_armed_ticks += 1
	# Water pauses the session on the accepted tick, so its clock cannot reach a later deadline.
	if _aftermath_until >= 0.0 and (session.paused or float(session.sim.time()) >= _aftermath_until):
		_aftermath_until = -1.0
		_open_menu(_terminal_text)


func refresh_runway_grass() -> void:
	if not FieldDetail.interactive_grass:
		if is_instance_valid(_grass):
			_grass.free()
		_grass = null
	elif not is_instance_valid(_grass) and is_instance_valid(_field_node):
		var pad := Rect2()
		if _race_option in RACE_TRACKS and not session.course.is_empty():
			var origin: Dictionary = session.course.pad
			pad = Rect2(Vector2(origin.east, -origin.north), Vector2.ZERO).grow(0.5 * CourseVisual.PAD_SIZE_M + 0.15)
		_grass = load("res://render/runway_grass.gd").install_rotor(_field_node, camera, _rc_track, pad)


func _process(delta: float) -> void:
	if session == null or not session.prepared or visual == null:
		return
	var tick := int(session.sim.tick)
	var held: bool = session.paused or tick <= _hold_pose_until_tick
	var fraction := Engine.get_physics_interpolation_fraction() if not held else 1.0
	var drawn: PackedFloat64Array = session.interpolated(fraction)
	var t: Dictionary = _current_telemetry()
	var frame_dt := delta if not session.paused else 0.0
	visual.set_rotor_health(t.get("rotor_health", PackedFloat64Array()))
	visual.pose(drawn, t.get("rotor_speed_rad_s", PackedFloat64Array()), frame_dt)
	view.update(drawn, visual.fpv_mount_frd, delta, _ground_height_render)
	if crash_fx != null:
		crash_fx.update(delta, session.paused)
	if _lens != null:
		_lens.advance(delta, float(session.sim.time()), session.paused)
	if is_instance_valid(_lake_ambience):
		_lake_ambience.stream_paused = session.paused
	if not scripted_pilot.is_valid():
		_people_watch.update(_field_node, float(session.sim.time()), drawn, not session.crash.is_empty(), session.paused, delta)
	if _environment != null:
		var wind := Frames.ned_to_render(session.environment.wind_world(drawn.slice(0, 3), session.sim.time()))
		if not wind.is_finite():
			wind = Vector3.ZERO
		var wash := Vector4.ZERO
		if SurfaceWash.enabled() and session.crash.is_empty():
			var velocity: Vector3 = visual.root.basis * Vector3(drawn[4], -drawn[5], -drawn[3])
			wash = SurfaceWash.quad(visual.root.transform, session.data.rotors, t, _hover_speed,
				_wash_height, velocity - wind)
		World.update(_environment, float(session.sim.time()), wind, visual.root.position, camera, true, wash)
	if is_instance_valid(_grass):
		if session.crash.is_empty() and str(session.fault_reason).is_empty():
			_grass.present_rotor(visual.root.global_position, session.data.start.rest_height_m)
		else:
			_grass.sleep()
	visual.update_lights()
	var flight_s := float(_armed_ticks) * DT
	var raw: Variant = _last_input.get("raw", {})
	var arm_requested := bool((raw as Dictionary).get("arm", false)) if typeof(raw) == TYPE_DICTIONARY else false
	# Before the first accepted tick the controller still reports its start mode: show the pilot's selection.
	var pilot_mode: int = input.flight_mode() if not scripted_pilot.is_valid() and int(session.sim.tick) == 0 else -1
	var gate_index := _osd_gate_index(t)
	hud.update(t, {camera = view.view_name(), tilt_deg = view.tilt_deg, hfov_deg = view.hfov_deg,
		vfov_deg = camera.fov if camera != null else 90.0, aspect = view.aspect(), attitude = drawn.slice(6, 10),
		body = drawn, sticks = raw, stick_policy = str(_last_input.get("throttle_policy", "")),
		accepted = session.sim.state, tick_dt = DT, gate = _osd_gate(gate_index), gate_number = gate_index + 1,
		flight_s = flight_s, arm_requested = arm_requested, crash_reason = _crash_cause, pilot_mode = pilot_mode,
		bindings = _osd_bindings(), throttle_limit = _session_limit(), race_on_pad = _on_race_pad(), upside_down = _upside_down(t)})
	_update_gates(t.get("race", {}), delta)
	_notice_unresolved(t.get("race", {}))
	_update_audio(t, delta)


## DR-31c: the next required gate of this frame's race telemetry (not the course visual, which follows a frame
## later), or -1 outside a counting-down or running race.
func _osd_gate_index(t: Dictionary) -> int:
	var race: Variant = t.get("race", {})
	if typeof(race) != TYPE_DICTIONARY or not str((race as Dictionary).get("phase", "")) in ["COUNTDOWN", "RACING"]:
		return -1
	return int((race as Dictionary).get("next_gate", -1))


## The render-space centre of gate `index` for the OSD gate guide, or null.
func _osd_gate(index: int) -> Variant:
	if course_visual == null or index < 0 or index >= course_visual.gate_frames.size():
		return null
	return (course_visual.gate_frames[index] as Dictionary).get("centre")


## The source's OSD bindings plus whether its latest sample is ready (a connected controller may not be yet).
func _osd_bindings() -> Dictionary:
	# Audit: input.bindings() builds a nested dictionary of control names; they change only through menus and device
	# changes, so the copy is refreshed four times a second (and at once on a source generation change), not per frame.
	var now := Time.get_ticks_msec()
	if _bindings_cache.is_empty() or now - _bindings_at >= BINDINGS_REFRESH_MS or _bindings_generation != input.source_generation:
		_bindings_cache = input.bindings()
		_bindings_at = now
		_bindings_generation = input.source_generation
	var bindings: Dictionary = _bindings_cache.duplicate()
	bindings.ready = bool(_last_input.get("ready", true))
	return bindings


## Session telemetry of the accepted frame. It runs one plant evaluation (loads, contact, bus), so it is computed
## once per accepted tick and reused by every frame drawn before the next one (high refresh rates, holds, menus).
func _current_telemetry() -> Dictionary:
	var tick := int(session.sim.tick)
	if tick != _telemetry_tick or _telemetry.is_empty():
		_telemetry = session.telemetry()
		_telemetry_tick = tick
	return _telemetry


func _invalidate_telemetry() -> void:
	repair_report = {}
	_telemetry = {}
	_hold_pose_until_tick = -1


func _race_phase() -> String:
	var race: Variant = _current_telemetry().get("race", {})
	return str((race as Dictionary).get("phase", "")) if typeof(race) == TYPE_DICTIONARY else ""


func _wash_height(x: float, z: float) -> float:
	return SurfaceWash.surface_height(session.environment, x, z, float(session.sim.time()))


func _ground_height_render(x: float, z: float) -> float:
	var h: PackedFloat64Array = session.environment.ground(-z, x)
	return h[0] if h.size() == 3 and is_finite(h[0]) else 0.0


func _on_viewport_resized() -> void:
	if session != null and session.prepared:
		_process(0.0)


func _build_audio() -> void:
	var stream := load(MOTOR_AUDIO) as AudioStreamWAV
	if stream == null:
		return
	var looped := stream.duplicate() as AudioStreamWAV
	looped.loop_mode = AudioStreamWAV.LOOP_FORWARD
	looped.loop_begin = 0
	looped.loop_end = int(stream.get_length() * float(stream.mix_rate))
	_audio = AudioStreamPlayer3D.new()
	_audio.name = "Motors"
	_audio.stream = looped
	_audio.unit_size = QuadCrashFx.VOICE_UNIT_SIZE_M # one distance law for motors and crash voices (§19.3)
	_audio.max_distance = QuadCrashFx.VOICE_MAX_DISTANCE_M
	_audio.volume_db = -80.0
	add_child(_audio)
	_audio.play()
	_audio.stream_paused = true
	# DR-19d: the out-of-balance rattle of damaged props: the same loop, detuned, silent while every prop is intact.
	_rattle = AudioStreamPlayer3D.new()
	_rattle.name = "MotorRattle"
	_rattle.stream = looped
	_rattle.unit_size = QuadCrashFx.VOICE_UNIT_SIZE_M
	_rattle.max_distance = QuadCrashFx.VOICE_MAX_DISTANCE_M
	_rattle.volume_db = -80.0
	add_child(_rattle)
	_rattle.play(0.37 * stream.get_length())
	_rattle.stream_paused = true


## One loop for the four motors: pitch follows the mean ACHIEVED shaft speed relative to hover; the level fades to
## silence as the rotors stop. Held flights are silent.
func _update_audio(t: Dictionary, delta: float) -> void:
	if _audio == null:
		return
	var speeds: PackedFloat64Array = t.get("rotor_speed_rad_s", PackedFloat64Array())
	var mean := 0.0
	for speed: float in speeds:
		mean += absf(speed) / maxf(float(speeds.size()), 1.0)
	var n := mean / _hover_speed
	var target := 0.0 if session.paused else clampf(n, 0.0, 1.0)
	_audio_level = move_toward(_audio_level, target, maxf(delta, 0.0) * 4.0) if delta > 0.0 else target
	_audio.global_position = visual.root.position
	var silent: bool = session.paused or _audio_level < 0.02
	_audio.stream_paused = silent
	if silent:
		if _rattle != null:
			_rattle.stream_paused = true # audit: the rattle stops with the motors
		return
	_audio.pitch_scale = clampf(n, 0.35, 2.5)
	_audio.volume_db = linear_to_db(clampf(_audio_level, 0.001, 1.0)) - 4.0
	_update_rattle(t)


## DR-19d: a damaged or broken prop makes the motors rattle: a detuned copy of the loop whose level follows the
## missing prop health of the spinning props, with a slight warble. Silent while every prop is intact. Level
## 0.5 × sqrt(missing), at most 0.8 (DR-19e §19.3): one prop chipped to 85 % sits about 12 dB under the motors, one
## broken prop about 4 dB under, and never above them.
func _update_rattle(t: Dictionary) -> void:
	if _rattle == null:
		return
	var health: PackedFloat64Array = t.get("rotor_health", PackedFloat64Array())
	var speeds: PackedFloat64Array = t.get("rotor_speed_rad_s", PackedFloat64Array())
	var missing := 0.0
	for i in mini(health.size(), speeds.size()):
		if absf(speeds[i]) > 0.3 * _hover_speed:
			missing += 1.0 - clampf(health[i], 0.0, 1.0)
	var level := minf(0.5 * sqrt(missing), 0.8) * _audio_level
	_rattle.global_position = _audio.global_position
	_rattle.stream_paused = session.paused or level < 0.02
	if _rattle.stream_paused:
		return
	var warble := 0.03 * sin(float(Time.get_ticks_msec()) * 0.031)
	_rattle.pitch_scale = clampf(_audio.pitch_scale * (1.09 + warble), 0.35, 2.8)
	_rattle.volume_db = linear_to_db(clampf(level, 0.001, 1.0)) - 2.0


## Start or stop the opt-in flight log of the current flight; a reset or reconfiguration closes it.
func toggle_recording() -> void:
	if session == null or not session.prepared:
		return
	if flight_log != null and flight_log.recording:
		flight_log.stop("pilot stopped recording")
		hud.flash(str(flight_log.note))
		return
	flight_log = MultirotorLog.new(session)
	flight_log.start({field_path = field_path})
	hud.flash(str(flight_log.note))


func _stop_recording(reason: String) -> void:
	if flight_log != null and flight_log.recording:
		flight_log.stop(reason)


## AppRoot controller hooks shared with the ground activity slot.
## AppRoot calls this after a controller profile is saved (and with the current "flight" device): the quad adopts
## the selected device, or the saved profile of the device it already flies, as a new source (motors disarmed, the
## flight held behind the menu). Nothing changes when the profile is the one in use.
func apply_controller_selection(device_id: int) -> bool:
	if session == null or not session.prepared or not _has_registry():
		return false
	var current: int = int(input.radio.device_id) if input.radio.connected else -1
	if device_id != current or not _controller_binding_current():
		_sync_selected_controller()
		return true
	if device_id < 0 or not controller_profile_for.is_valid():
		return true
	var profile: Dictionary = controller_profile_for.call(device_id)
	if profile.is_empty() or profile == input.radio.profile:
		return true
	var before: int = input.source_generation
	if not input.use_profile(profile, "calibrated"):
		return false # the quad keeps flying the profile in use; the Controls screen reports the refusal
	_profile_refused = false
	_announce_source_change(before)
	return true


## Audit A05: the menu follows the controller selected for the "ui" role. AppRoot calls this when that role
## changes during the activity; on the direct route the scene's own service does, and once at entry (AppRoot
## isolated every joypad from the GUI actions before the direct route started). A selected gamepad gets its
## effective Accept/Back/navigation buttons on that device only; anything else leaves keyboard and mouse.
func _refresh_controller_ui() -> void:
	var service: Node = _controller_service
	if service == null or not is_instance_valid(service):
		return
	var id := int(service.registry.selected_device_id("ui"))
	if id >= 0 and service.is_ui_gamepad(id):
		var profile: Dictionary = service.profile_for_device(id)
		var bindings: Dictionary = ControllerActions.clean_radio_bindings() if profile.is_empty() \
			or not bool(profile.get("configured", true)) else ControllerActions.effective_bindings(profile)
		UiInput.set_gamepad(id, bindings)
	else:
		UiInput.set_gamepad(-1)


## DR-36b: G starts a race from the pad, or cancels a countdown or a race in progress. The action is sampled with the
## next accepted tick (one pulse); the session refuses a start while its result outbox is full.
func request_race() -> void:
	if session == null or not session.prepared or session.race == null:
		return
	var phase := _race_phase()
	var racing: bool = phase in ["COUNTDOWN", "RACING"]
	if not racing and _outbox_blocks_start():
		return
	if not racing and (not _on_race_pad() or _terminal_state() != "" or phase in ["FINISHED", "ABORTED"]):
		# DR-37 one-key retry: off the pad, after a crash or an empty pack, and after any attempt (a fresh pack, so
		# attempts compare fairly), G first puts the quad back on the pad, resumes and stages the start (the countdown
		# then asks to arm).
		if quick_restart():
			_race_action = RaceDirector.ACTION_START
		return
	if session.paused:
		# On the pad behind the menu: G resumes and starts (a refused resume keeps the menu and says why).
		if racing:
			return
		handle_action("resume")
		if session.paused:
			return
	_race_action = RaceDirector.ACTION_CANCEL if racing else RaceDirector.ACTION_START


## DR-37: R and G's retry: back on the pad and flying again at once (no menu). When the flight cannot resume (a
## controller not ready, a changed throttle policy) the menu stays open with the reason, as after Restart on pad.
func quick_restart() -> bool:
	if not restart_on_pad():
		return false
	handle_action("resume")
	return not session.paused


func _on_race_event(event: Dictionary) -> void:
	match str(event.get("type", "")):
		"race_go":
			pass # the OSD's large start count shows GO for the first second of the race
		"race_refused":
			hud.flash(race_refusal_text(str(event.get("reason", ""))), 5.0)
		"race_gate":
			if course_visual != null:
				course_visual.gate_passed(int(event.get("gate", -1)))
		"race_lap":
			hud.flash("%s %d  %s" % [tr("Lap"), int(event.get("lap", 0)), Hud.format_lap(float(event.get("duration_s", 0.0)))], 3.0)


## DR-37: what a refused start or GO needs from the pilot, by the race director's reason (translated).
func race_refusal_text(reason: String) -> String:
	match reason:
		"start_refused_not_on_pad":
			return tr("Start from the pad: press G to return to it.")
		"start_refused_moving":
			return tr("Hold still on the pad, then press G.")
		"start_refused_terminal":
			return tr("Crashed: press G or R to return to the pad.")
		"go_refused_not_armed":
			return tr("False start: arm before GO (%s).") % str(input.bindings().get("arm", "E"))
		"go_refused_throttle":
			return tr("Jump start: keep the throttle low until GO.")
		"go_refused_source":
			return tr("Controller not ready at GO: check the controller, then press G.")
	return tr("Race start refused: return to the pad and stop")


func _queue_race_result(result: Dictionary) -> void:
	var sequence := int(result.sequence)
	if sequence <= _last_publication_sequence:
		return
	_last_publication_sequence = sequence
	if _published_results.is_empty():
		_flush_race_publications.call_deferred()
	_published_results.append({result = result, course = session.course})


func _flush_race_publications() -> void:
	# Home or a repaired-storage retry may have already consumed the same publications.
	if not _published_results.is_empty() and not _retry_pending_saves():
		hud.flash(_pending_race_message(), 6.0)


func _apply_race_result(result: Dictionary, raced_course: Dictionary) -> void:
	_load_records()
	# The pilot leaving an attempt (G cancel, a pad reset) is no attempt for the book; a lap already flown still counts.
	var left: bool = str(result.get("reason", "")) in ["pad_reset", "cancelled"]
	var summary: Dictionary = RaceRecords.apply(_records, raced_course, result, not left)
	_records = summary.records
	_book_revision = int(result.sequence)
	# The book owns every publication. A deferred card belongs only to the
	# terminal attempt still on screen, even after a reset on the same course.
	var current: Dictionary = _current_telemetry().get("race", {}) if session.race != null else {}
	if result.records_identity != session.records_identity() or str(result.get("reason", "")) == "pad_reset" \
			or current.get("phase") != result.phase or current.get("attempt") != result.get("attempt"):
		_push_race_info()
		return
	var card: Dictionary = result.duplicate(true)
	card.merge(summary, true)
	card.erase("records")
	card.next_medal = RaceRecords.next_medal(str((summary.entry as Dictionary).get("medal", "")), RaceRecords.targets(raced_course))
	hud.show_race_result(card)
	if hud.menu_visible:
		hud.set_menu_reason(_menu_text())
	_push_race_info()


## Drain captured publications even when departure precedes their deferred handler. Only new publications
## enter the book. All subsequent writes use the current snapshot, independently of the attempt-file outbox.
func _retry_pending_saves() -> bool:
	for publication: Dictionary in _published_results:
		_apply_race_result(publication.result, publication.course)
	_published_results.clear()
	if session != null and not session.results.is_empty():
		session.save_results(results_directory)
	if _saved_book_revision != _book_revision:
		var saved := RaceRecords.save_snapshot(_records, records_path(), _records_disk_revision)
		_book_error = saved.error
		if _book_error == OK:
			_records_disk_revision = saved.revision
			_saved_book_revision = _book_revision
	return _race_saves_complete()


func _race_saves_complete() -> bool:
	return _published_results.is_empty() and _saved_book_revision == _book_revision and (session == null or session.results.is_empty())


func _pending_race_message() -> String:
	var pending := PackedStringArray()
	if not session.results.is_empty():
		pending.append(tr(OUTBOX_TEXT) % session.results.size())
	if _book_revision != _saved_book_revision:
		pending.append(tr("Personal bests and medals could not be saved (%s).") % error_string(_book_error))
	return "\n".join(pending)


## A full outbox refuses a start (the session would): retry first; if it stays full, name the storage problem and
## the pending count instead of a generic hint.
func _outbox_blocks_start() -> bool:
	if session.race == null or session.results.size() < Session.MAX_PENDING_RESULTS:
		return false
	if _retry_pending_saves() or session.results.size() < Session.MAX_PENDING_RESULTS:
		return false
	hud.flash(tr(OUTBOX_TEXT) % session.results.size(), 6.0)
	return true


## AppRoot holds this activity throughout its exit transaction. Stay returns to the paused menu.
func begin_exit_guard() -> void:
	_departure_guard_active = true
	if is_instance_valid(hud) and not hud.menu_visible:
		_open_menu(tr("Flight paused"))


func end_exit_guard() -> void:
	_departure_guard_active = false
	if is_inside_tree() and is_instance_valid(hud) and hud.menu_visible:
		hud._focus_menu_action.call_deferred(hud.resume_button if hud.resume_button.visible and not hud.resume_button.disabled else hud.restart_button)


func request_activity_departure(proceed: Callable, stay: Callable) -> void:
	if is_instance_valid(_race_departure_dialog):
		return
	if _retry_pending_saves():
		proceed.call()
		return
	var dialog := ConfirmationDialog.new()
	_race_departure_dialog = dialog
	dialog.exclusive = true
	dialog.title = tr("Race record not saved")
	dialog.dialog_text = _pending_race_message()
	dialog.get_ok_button().text = tr("Stay")
	dialog.get_cancel_button().hide()
	dialog.add_button(tr("Retry save"), false, "retry")
	dialog.add_button(tr("Leave without saving"), true, "discard")
	var revision := _book_revision
	var pending: Array = session.results.duplicate(true)
	var answer := func(action: StringName) -> void:
		if _race_departure_dialog != dialog:
			return
		_race_departure_dialog = null
		dialog.hide()
		dialog.queue_free()
		if action == &"stay":
			stay.call()
			return
		if action == &"discard" and revision == _last_publication_sequence and pending == session.results:
			session.discard_results()
			_saved_book_revision = _book_revision
			# A later exit participant can still cancel. Reopen the committed book after a discard.
			_records_loaded = false
			_push_race_info()
		request_activity_departure(proceed, stay)
	dialog.confirmed.connect(answer.bind(&"stay"))
	dialog.canceled.connect(answer.bind(&"stay"))
	dialog.close_requested.connect(answer.bind(&"stay"))
	dialog.custom_action.connect(answer)
	add_child(dialog)
	dialog.popup_centered()
	dialog.get_ok_button().grab_focus()


## A prepared course that differs from the drawn one (a course change through a fresh prepare) is drawn anew.
func _sync_course_visual() -> void:
	var drawn: String = str(course_visual.course_identity) if course_visual != null else ""
	var prepared: String = str(session.course.get("identity", "")) if session.race != null else ""
	if drawn == prepared:
		# Crash rules can change the record key without changing a single gate.
		_push_race_info()
		return
	if course_visual != null:
		course_visual.free_nodes()
		course_visual = null
	_gate_views = []
	_show_venue_gates()
	if session.race == null:
		_refresh_course_choice()
	else:
		_build_gates()


## The pause menu's Course button: the prepared course and whether the field offers another.
func _refresh_course_choice() -> void:
	if hud == null or session == null:
		return
	var offered := 0
	for path: String in RACE_TRACKS:
		if not _course_option(path).is_empty():
			offered += 1
	hud.set_course(str(session.course.get("track_name", "")) if session.race != null else "", offered > 1)
	_push_race_info()


## DR-40: the record book lives beside the per-attempt result files.
func records_path() -> String:
	return results_directory.path_join(RaceRecords.FILE_NAME)


## Load the current revision once. Publication preserves any unreadable original under its writer lock.
func _load_records() -> void:
	if _records_loaded:
		return
	_records_loaded = true
	var loaded: Dictionary = RaceRecords.load_file(records_path())
	_records = loaded.records
	_records_disk_revision = loaded.revision
	if bool(loaded.get("recovered", false)):
		hud.flash(tr("Race records restored from the previous copy."), 6.0)
	elif not loaded.ok or int(loaded.get("dropped", 0)) > 0:
		hud.flash(tr("Race record not saved"), 6.0)


## The prepared course's best total, best lap, best medal and medal targets for the OSD and the pause menu.
func _push_race_info() -> void:
	if hud == null or session == null:
		return
	if session.race == null:
		hud.set_race_info({})
		return
	_load_records()
	var entry: Dictionary = _records.get(session.records_identity(), {})
	hud.set_race_info({best_total_s = float(entry.get("best_total_s", 0.0)), best_lap_s = float(entry.get("best_lap_s", 0.0)),
		medal = str(entry.get("medal", "")), targets = RaceRecords.targets(session.course)})


## Whether the quad sits on the course's start pad as the race director tests it (within the rules' radius and rest
## height, not crashed) - where G starts rather than returns.
func _on_race_pad() -> bool:
	if session == null or session.race == null:
		return false
	var pad: Dictionary = session.course.get("pad", {})
	var rules: Dictionary = session.race.rules
	var dn: float = session.sim.state[RB.POS] - float(pad.get("north", 0.0))
	var de: float = session.sim.state[RB.POS + 1] - float(pad.get("east", 0.0))
	return sqrt(dn * dn + de * de) <= float(rules.pad_radius_m) and session.crash.is_empty() \
		and absf(session.sim.state[RB.POS + 2] - float(pad.get("down", 0.0))) <= float(rules.pad_rest_height_m)


## The course as drawn (race_course_visual.gd): panels at the same boxes the session collides with, LED states,
## numbers, feet and the start pad.
func _build_gates() -> void:
	if session.race == null:
		return
	_refresh_course_choice()
	course_visual = CourseVisual.new()
	# Light-only course elements (neon halos, guidance) brighten as the sun sets.
	var night: float = 1.0 - smoothstep(-0.8333, 6.0, World.aircraft_sun_elevation(_lighting))
	course_visual.build(self, session.course, night)
	_gate_views = course_visual.gate_views
	_show_venue_gates()


## Audit: a crossing of the next gate the director could not resolve (oblique or under 1 m/s through the plane, or
## bounced back by an impact) scores nothing; the pilot is told once per such crossing instead of a silent miss.
func _notice_unresolved(race: Variant) -> void:
	if typeof(race) != TYPE_DICTIONARY:
		return
	var attempt := int((race as Dictionary).get("attempt", 0))
	var count := int((race as Dictionary).get("unresolved", 0))
	if attempt != _unresolved_attempt:
		_unresolved_attempt = attempt
		_unresolved_seen = count
		return
	if count > _unresolved_seen and str((race as Dictionary).get("phase", "")) == "RACING":
		hud.flash(tr("Gate not counted: fly straight through it"), 3.0)
	_unresolved_seen = count


## Highlight the next required gate (and the one after it) while a race is counting down or under way.
func _update_gates(race: Variant, delta := 0.0) -> void:
	if course_visual == null or typeof(race) != TYPE_DICTIONARY:
		return
	course_visual.set_exposure(_environment.tonemap_exposure if _environment != null else 1.0)
	course_visual.update(delta, race, session.sim.time())
	var next: int = int(race.get("next_gate", 0)) if str(race.get("phase", "")) in ["COUNTDOWN", "RACING"] else -1
	course_visual.set_next(next, int(race.get("valid_laps", 0)) if next >= 0 else 0)
