## Source-only technical flight. The production catalog and player profile are untouched.
extends SceneTree

const Log := preload("res://sim/flight_log.gd")
const Flight := preload("res://sim/flight_session.gd")
const Frames := preload("res://render/frames.gd")
const Camera := preload("res://render/pilot_camera.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Ground := preload("res://render/ground.gd")
const Keyboard := preload("res://input/keyboard.gd")
const Adapter := preload("res://statistics/fixed_wing_adapter.gd")
const Detector := preload("res://statistics/detector.gd")
const Thermal := preload("thermal.gd")
const TRAINER := "res://tests/fixtures/glider_trainer.json"

enum Lesson { GLIDE, THROW, LIFT }
enum Release { HELD, COUNTDOWN, FLYING }

var lesson := Lesson.GLIDE
var flight: Flight
var recorder: Log
var thermal := Thermal.new()
var countdown := Timer.new()
var release_state := Release.FLYING
var held: bool:
	get: return release_state != Release.FLYING
var notice := ""
var adapter := Adapter.new()
var detector := Detector.new()
var debrief := ""
var world := Node3D.new()
var plane: Node3D
var camera: Camera3D
var bindings := {}
var cg: Vector3
var span: float
var hud := Label.new()
var heading := Label.new()
var controls := Label.new()
var inspect := true
var smoke := false


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	smoke = "--smoke" in OS.get_cmdline_user_args()
	root.add_child(world)
	countdown.one_shot = true
	countdown.timeout.connect(_release)
	world.add_child(countdown)
	root.focus_exited.connect(_cancel_throw)
	var args := OS.get_cmdline_user_args()
	var initial := Lesson.THROW if "--hand" in args else (Lesson.LIFT if "--thermal" in args else Lesson.GLIDE)
	if ("--hand" in args and "--thermal" in args) or not _install(initial) or not _load_plane():
		printerr("Cannot prepare glider flight. Select a single lesson. ", notice)
		quit(1)
		return
	camera = Camera.create(world)
	_field()
	_build_hud()
	root.window_input.connect(_key)
	root.close_requested.connect(_finish)
	auto_accept_quit = false
	_draw_flight()
	if "--smoke-lessons" in args or (smoke and lesson != Lesson.GLIDE):
		_lesson_test()
	elif "--smoke-landing" in args:
		_landing_test()
	elif smoke:
		_smoke_test()
	else:
		process_frame.connect(_draw_flight)


## Prepare off-tree so a refused lesson never replaces a paused flight or closes its log.
func _install(next: Lesson) -> bool:
	if flight != null and not flight.sim.paused: return false
	var candidate := Flight.new()
	candidate.soft_hull_contacts = true
	candidate.crash_auto_restart = false
	candidate.read_raw = Keyboard.read_airplane
	candidate.external_controller_selection = true
	if "--native" in OS.get_cmdline_user_args():
		candidate.setup_stage_backend("native")
	if next == Lesson.THROW:
		candidate.start_choice = Flight.START_HAND_LAUNCH
	if next == Lesson.LIFT and not candidate.setup_weather(Thermal.weather()):
		notice = candidate.weather_error
		candidate.free()
		return false
	candidate.setup(TRAINER, "glider_trainer")
	if next == Lesson.LIFT and candidate.is_flyable():
		candidate.set_start_altitude(Thermal.HEIGHT_M)
		candidate.reset()
	if not candidate.is_flyable() or not candidate.start_error.is_empty():
		notice = candidate.pause_reason + " " + candidate.start_error
		candidate.free()
		return false
	candidate.sim.set_paused(true)
	if flight != null:
		if recorder.recording and recorder.stop("lesson change") != OK:
			candidate.free()
			return false
		adapter.detach()
		flight.queue_free()
	countdown.stop()
	flight = candidate
	lesson = next
	recorder = Log.new(flight)
	world.add_child(flight)
	_begin_observation()
	flight.statistics_lifecycle.connect(_begin_observation)
	adapter.attach()
	print("Glider ", Lesson.keys()[lesson], " stage ", flight.stage_backend_status())
	return true


## Keep the detector local to this scene. A committed reset starts a new observation.
func _begin_observation(_receipt: Dictionary = {}) -> void:
	countdown.stop()
	release_state = Release.HELD if lesson == Lesson.THROW else Release.FLYING
	notice = ""
	thermal.reset()
	adapter.configure(flight, "glider_trainer", _observe)
	detector.configure(adapter.profile, true)
	debrief = ""


func _observe(sample: Dictionary) -> void:
	if lesson == Lesson.LIFT: thermal.observe(sample)
	if debrief.is_empty() and sample.get("valid", false) and sample.get("incident", false):
		debrief = "CONTACT INCIDENT"
	for event: Dictionary in detector.observe(sample):
		if event.type == "started":
			debrief = ""
		elif event.type == "closed":
			var result: String = event.outcome.replace("_", " ").to_upper()
			if event.outcome == "completed" and event.flight.full_stops == 1:
				result = "CONTROLLED FULL STOP"
			debrief = "%s    ·    %.1f s airborne" % [result, event.flight.airborne_seconds]
			if event.flight.max_tas_mps >= 0.0:
				debrief += "    ·    %.1f m/s peak TAS" % event.flight.max_tas_mps


func _load_plane() -> bool:
	var folder := ProjectSettings.globalize_path("res://").path_join("../assets/aircraft/glider-trainer").simplify_path()
	var path := folder.path_join("trainer.glb")
	var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("model-geometry.json")))
	if not receipt is Dictionary or receipt.get("sha256") != FileAccess.get_sha256(path):
		return false
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path, state) != OK: return false
	plane = doc.generate_scene(state) as Node3D
	if plane == null: return false
	world.add_child(plane)
	cg = Frames.cg_in_model_frame(flight.aircraft.model.cg_le, 0.0, 0.0)
	span = receipt.span_m
	for role: String in ["aileron_right", "aileron_left", "elevator", "rudder"]:
		var control: Dictionary = receipt.controls[role]
		var pivot := plane.find_child(control.node, true, false) as Node3D
		if pivot == null or pivot.get_parent().name != control.parent: return false
		bindings[role] = {pivot = pivot, rest = pivot.basis, sign = control.app_sign}
	return true


func _field() -> void:
	# The engineering contact fixture is a flat grass plane. Avoid scenery without collision data.
	var sky := WorldEnvironment.new()
	sky.environment = Atmosphere.environment()
	world.add_child(sky)
	Atmosphere.create_sun(world).shadow_enabled = true
	var turf := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(12000, 12000)
	mesh.material = Ground.grass_material()
	turf.mesh = mesh
	world.add_child(turf)


func _build_hud() -> void:
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color("102336e8")
	strip.set_corner_radius_all(9)
	strip.border_color = Color("60dad4")
	strip.border_width_left = 4
	strip.set_content_margin_all(16.0)
	var telemetry := PanelContainer.new()
	world.add_child(telemetry)
	telemetry.add_theme_stylebox_override("panel", strip)
	telemetry.position = Vector2(24, 24)
	telemetry.grow_horizontal = Control.GROW_DIRECTION_END
	var rows := VBoxContainer.new()
	telemetry.add_child(rows)
	rows.add_child(heading)
	rows.add_child(hud)
	heading.add_theme_color_override("font_color", Color("82ede2"))
	heading.add_theme_font_size_override("font_size", 16)
	hud.add_theme_font_size_override("font_size", 19)
	hud.add_theme_constant_override("line_spacing", 1)
	var help := PanelContainer.new()
	world.add_child(help)
	help.add_theme_stylebox_override("panel", strip)
	help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help.offset_left = 24
	help.offset_bottom = -24
	controls.add_theme_font_size_override("font_size", 16)
	controls.add_theme_color_override("font_color", Color("edf6ff"))
	help.add_child(controls)


func _finish() -> void:
	adapter.detach()
	if recorder.recording: recorder.stop()
	quit()


func _ready_to_throw() -> bool:
	var sticks: Dictionary = flight.read_raw.call()
	return flight.can_resume() and flight.sim.tick == 0 and flight.sim.paused \
		and sticks.roll == 0.0 and sticks.pitch == 0.0 and sticks.yaw == 0.0


func _cancel_throw() -> void:
	if release_state != Release.COUNTDOWN: return
	countdown.stop()
	release_state = Release.HELD


func _release() -> void:
	if release_state != Release.COUNTDOWN: return
	_cancel_throw()
	if not _ready_to_throw():
		notice = "Release cancelled. Center the controls and retry."
		return
	if recorder.start() != OK: return
	flight.resume()
	if flight.sim.paused:
		recorder.stop("release refused")
		return
	release_state = Release.FLYING
	notice = ""
	recorder.mark(Flight.Scenarios.TRAINER_THROW)


func _key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.physical_keycode:
		KEY_ESCAPE: _finish()
		KEY_1: _install(Lesson.GLIDE)
		KEY_2: _install(Lesson.THROW)
		KEY_3: _install(Lesson.LIFT)
		KEY_L:
			if held: return
			if recorder.recording: recorder.stop()
			elif flight.is_flyable() and recorder.start() == OK and lesson == Lesson.LIFT:
				recorder.mark("Wide first lift v1, core and return cues enabled")
		KEY_C: inspect = not inspect
		KEY_R:
			flight.reset()
			flight.sim.set_paused(true)
		KEY_SPACE:
			if held:
				notice = ""
				if release_state == Release.COUNTDOWN: _cancel_throw()
				elif _ready_to_throw():
					release_state = Release.COUNTDOWN
					countdown.start(3.0)
				else: notice = "Center the controls before release."
			elif flight.sim.paused: flight.resume()
			else: flight.sim.set_paused(true)


func _draw_flight() -> void:
	var sim := flight.sim
	var s: PackedFloat64Array = sim.state
	var pos := Frames.ned_to_render([s[0], s[1], s[2]])
	plane.transform = Frames.root_transform(Frames.quat_to_render(s.slice(6, 10)), pos, cg)
	var surfaces := flight.surface_angles_deg()
	for role: String in bindings:
		var binding: Dictionary = bindings[role]
		binding.pivot.basis = binding.rest * Basis(Vector3.RIGHT, deg_to_rad(surfaces[role] * binding.sign))
	Camera.aim(camera, pos, plane.transform, inspect, span)
	Atmosphere.update_clouds(world.get_world_3d().environment, sim.time())
	var status := "PAUSED" if sim.paused else "FLYING"
	if not flight.soft_contacts.is_empty():
		var support := flight.hull_support_observation()
		if support.available and support.facts.intended_support:
			status = "BELLY CONTACT" if not sim.paused else "PAUSED ON BELLY"
	if not flight.crash.is_empty(): status = "IMPACT"
	if not sim.fault_reason.is_empty(): status = sim.fault_reason
	var backend := flight.stage_backend_status()
	var stage := "C++ stage" if backend.identity.backend == "native" else "Reference"
	if backend.requested == "native" and backend.identity.backend != "native":
		stage += " (native unavailable)"
	var log_status := "   REC" if recorder.recording else ""
	var action := "Play / pause"
	if held:
		status = "HELD" if countdown.is_stopped() else "RELEASE IN %d" % ceili(countdown.time_left)
		action = "Start throw" if countdown.is_stopped() else "Cancel throw"
	var speed := "10.5 m/s throw  ·  calm" if held else "%.1f m/s TAS" % flight.air_data(s).V
	heading.text = "GLIDER    /    %s     ·     %s     ·     %s%s" % [
		["Calm glide", "Estimated hand release", "Wide first lift"][lesson], status, stage, log_status]
	hud.text = "%.1f m AGL      %s      %.1f s" % [-s[2], speed, sim.time()]
	controls.text = "Space   %s       R   Reset       C   View       %s       Esc   Exit" % [
		action, "Auto log" if held else "L   Log"]
	if sim.paused:
		controls.text += "\nArrows   Roll / pitch       A / D   Rudder\n1   Calm glide       2   Hand launch       3   Wide first lift"
	if lesson == Lesson.LIFT:
		hud.text += "\n" + thermal.hud(s, sim.time())
	if not notice.is_empty(): hud.text += "\n" + notice
	if not recorder.failure.is_empty(): hud.text += "\n" + recorder.failure
	if not debrief.is_empty():
		hud.text += "\n" + debrief


func _smoke_test() -> void:
	var initial := plane.position
	var roll: Node3D = bindings.aileron_right.pivot
	var rest := roll.basis
	flight.read_raw = func() -> Dictionary: return {roll = 0.25, pitch = 0.0, yaw = 0.0, throttle = 1.0}
	flight.resume()
	for i in 12:
		flight._physics_process(flight.sim.dt())
		flight.sim.step()
	inspect = false
	_draw_flight()
	var ok: bool = not flight.sim.paused and flight.sim.inputs[3] == 0.0 and flight.sim.tick == 12 and flight.sim.fault_reason.is_empty() and plane.position != initial \
		and not rest.is_equal_approx(roll.basis) and (plane.transform * cg).distance_to(camera.position) > 30.0
	flight.reset()
	_draw_flight()
	ok = ok and flight.sim.tick == 0 and plane.position.is_equal_approx(initial) and rest.is_equal_approx(roll.basis)
	print("Glider scene smoke ", "passed" if ok else "failed")
	quit(0 if ok else 1)


func _landing_test() -> void:
	flight.input_enabled = false
	flight.set_start_altitude(1.6)
	flight.reset()
	var ok: bool = adapter.profile.landing_available and adapter.profile.support_kind == "authored_hull"
	for tick in 600:
		if tick > 240: flight.sim.inputs[0] = -1.0
		flight.sim.step()
		if not debrief.is_empty(): break
	print("Banked approach ", flight.sim.tick, " ", debrief)
	ok = ok and debrief == "CONTACT INCIDENT" and flight.sim.fault_reason.is_empty()
	flight.set_start_altitude(1.4)
	flight.reset()
	ok = ok and debrief.is_empty() and detector.last_observed_tick() == 0
	var touchdown := -1
	for tick in 1650:
		flight.sim.step()
		if touchdown < 0 and not flight.soft_contacts.is_empty():
			touchdown = flight.sim.tick
			ok = ok and debrief.is_empty()
		if not debrief.is_empty(): break
	_draw_flight()
	print("Level approach contact ", touchdown, " result ", flight.sim.tick, " ", debrief)
	ok = ok and touchdown > 0 and flight.sim.tick > touchdown and flight.sim.fault_reason.is_empty() \
		and hud.text.contains("CONTROLLED FULL STOP") and not detector.continuity_lost()
	var summary := debrief
	for tick in 48: flight.sim.step()
	_draw_flight()
	ok = ok and debrief == summary and hud.text.contains(summary) and detector.flight.is_empty()
	flight.reset()
	_draw_flight()
	ok = ok and debrief.is_empty() and not hud.text.contains("CONTROLLED FULL STOP")
	print("Glider landing smoke ", "passed" if ok else "failed")
	quit(0 if ok else 1)


func _press(code: Key, repeat := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	event.echo = repeat
	_key(event)


func _lesson_test() -> void:
	_press(KEY_2)
	var release: PackedFloat64Array = flight.sim.state.duplicate()
	var ok: bool = lesson == Lesson.THROW and held and flight.sim.paused
	_press(KEY_SPACE)
	_press(KEY_SPACE, true)
	_press(KEY_L)
	ok = ok and not countdown.is_stopped() and not recorder.recording
	_press(KEY_SPACE)
	countdown.timeout.emit()
	ok = ok and countdown.is_stopped() and held and not recorder.recording and flight.sim.tick == 0
	_press(KEY_SPACE)
	root.focus_exited.emit()
	ok = ok and countdown.is_stopped() and release_state == Release.HELD
	_press(KEY_SPACE)
	flight.read_raw = func() -> Dictionary: return {roll = 1.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
	countdown.timeout.emit()
	ok = ok and held and not recorder.recording and flight.sim.tick == 0
	flight.read_raw = Keyboard.read_airplane
	_press(KEY_SPACE)
	countdown.timeout.emit()
	var path := recorder.path
	ok = ok and recorder.recording and not held and not flight.sim.paused
	_press(KEY_SPACE, true)
	countdown.timeout.emit()
	_press(KEY_3)
	ok = ok and recorder.path == path and lesson == Lesson.THROW and flight.sim.state == release
	for i in 24: flight.sim.step()
	_press(KEY_R)
	ok = ok and held and flight.sim.paused and not recorder.recording and flight.sim.state == release
	if recorder.created_file and FileAccess.file_exists(path):
		var read := preload("res://tools/flight_log_cli.gd").inspect(path)
		ok = ok and read.ok and read.header.metadata.launch_kind == Flight.Scenarios.TRAINER_THROW
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	else:
		ok = false
	print("Hand release and cancellation ", ok)
	_press(KEY_3)
	_draw_flight()
	ok = ok and lesson == Lesson.LIFT and flight.sim.paused and hud.text.contains("warming up")
	_press(KEY_SPACE)
	for i in 132: flight.sim.step()
	_draw_flight()
	ok = ok and flight.sim.tick == 132 and not hud.text.contains("warming up") and thermal.climb_mps() > 0.0
	_press(KEY_R)
	_draw_flight()
	ok = ok and flight.sim.tick == 0 and hud.text.contains("warming up")
	_press(KEY_1)
	ok = ok and lesson == Lesson.GLIDE and flight.weather_is_calm() and flight.sim.state[2] == -30.0
	print("Glider lessons smoke ", "passed" if ok else "failed")
	quit(0 if ok else 1)
