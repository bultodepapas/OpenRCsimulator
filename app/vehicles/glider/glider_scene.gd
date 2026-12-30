## SG-03–06. Self-contained, keyboard-driven lessons on a flat grass field.
extends Node3D

signal home_requested

const Visual := preload("res://vehicles/glider/glider_visual.gd")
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
const FlightIncident := preload("res://economy/flight_incident.gd")
const GliderCrash := preload("glider_crash.gd")
var repair_report := {}
var _repair_summary := ""
var _assessed_impact: RefCounted
var crash_effects_enabled := true
var crash_director: GliderCrash
var aftermath_paused := false
const TowLesson := preload("tow_lesson.gd")
var tow: TowLesson
var vehicle_id := Visual.ID
var vehicle_skin := ""
var prefer_native := true
var startup_error := ""

enum Lesson { GLIDE, THROW, LIFT }
enum Release { HELD, COUNTDOWN, FLYING }

var lesson := Lesson.GLIDE
var flight: Flight
## The name telemetry and the debug tools read on every activity: whatever is flying now.
var session: Object:
	get: return tow.pair if tow != null else flight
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


func _ready() -> void:
	add_child(world)
	countdown.one_shot = true
	countdown.timeout.connect(_release)
	world.add_child(countdown)
	get_window().focus_exited.connect(_pause)
	_build_hud()
	if not _install(lesson) or not _load_plane():
		startup_error = tr("Cannot prepare glider flight.") + " " + notice
		set_process(false)
		set_process_unhandled_input(false)
		return
	camera = Camera.create(world)
	_field()
	if crash_effects_enabled and "--crash-effects=off" not in OS.get_cmdline_user_args():
		crash_director = GliderCrash.new()
		world.add_child(crash_director)
		if not crash_director.prepare_lesson(flight, plane, cg, world.get_node_or_null("Sun") as DirectionalLight3D):
			crash_director.free()
			crash_director = null
	_draw_flight()


func _process(delta: float) -> void:
	_draw_flight()
	if crash_director == null: return
	crash_director.present(delta, aftermath_paused)
	if crash_director.active:
		# A level inspection camera follows the sliding core, even after an inverted impact.
		var focus := crash_director.focus_point()
		var view := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (span / 1.8)), focus)
		Camera.aim(camera, focus, view, inspect, span)


func start_tow(breeze := false) -> bool:
	if tow != null or not flight.sim.paused or not flight.crash.is_empty() or release_state == Release.COUNTDOWN:
		return false
	if recorder.recording:
		notice = tr("Stop solo logging before switching to tow.")
		return false
	var candidate := TowLesson.new()
	notice = candidate.prepare(world, vehicle_id == "minuet_e", prefer_native, breeze)
	if not notice.is_empty():
		candidate.close()
		return false
	tow = candidate
	_draw_flight()
	return true


func _physics_process(_delta: float) -> void:
	if tow != null: tow.step(flight.read_raw)


func is_simulation_running() -> bool:
	# Solo stays paused for the entire tow lesson, including after release.
	if tow != null:
		return not tow.pair.sim.paused
	return is_instance_valid(flight) and is_instance_valid(flight.sim) and not flight.sim.paused


func _pause() -> void:
	if tow != null: tow.pause()
	_cancel_throw()
	if flight != null: flight.sim.set_paused(true)
	if crash_director != null and not flight.crash.is_empty():
		aftermath_paused = true
		crash_director.present(0.0, true)


func get_departure_recorder() -> RefCounted:
	return recorder


func begin_exit_guard() -> void:
	_pause()
	set_process_unhandled_input(false)


func end_exit_guard() -> void:
	set_process_unhandled_input(true)


func _exit_tree() -> void:
	if tow != null:
		tow.close()
		tow = null
	adapter.detach()
	if recorder != null and recorder.recording: recorder.stop()


## Prepare off-tree so a refused lesson never replaces a paused flight or closes its log.
func _install(next: Lesson) -> bool:
	if flight != null and not flight.sim.paused: return false
	var candidate := Flight.new()
	candidate.soft_hull_contacts = true
	candidate.crash_auto_restart = false
	candidate.read_raw = Keyboard.read_airplane
	candidate.external_controller_selection = true
	if prefer_native:
		candidate.setup_stage_backend("native")
	if next == Lesson.THROW:
		candidate.start_choice = Flight.START_HAND_LAUNCH
	if next == Lesson.LIFT and not candidate.setup_weather(Thermal.weather()):
		notice = candidate.weather_error
		candidate.free()
		return false
	candidate.setup(Visual.DATA_PATH, vehicle_id)
	if next == Lesson.LIFT and candidate.is_flyable():
		candidate.set_start_altitude(Thermal.HEIGHT_M)
		var trim := candidate.trim_at(Thermal.TRAINER_ENTRY_MPS, "glide")
		if not trim.ok:
			notice = trim.message
			candidate.free()
			return false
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
	aftermath_paused = false
	repair_report = {}
	_repair_summary = ""
	_assessed_impact = null
	if crash_director != null: crash_director.switch_lesson(flight)
	countdown.stop()
	release_state = Release.HELD if lesson == Lesson.THROW else Release.FLYING
	notice = ""
	thermal.reset()
	adapter.configure(flight, vehicle_id, _observe)
	detector.configure(adapter.profile, true)
	debrief = ""


func _observe(sample: Dictionary) -> void:
	if lesson == Lesson.LIFT: thermal.observe(sample)
	if debrief.is_empty() and sample.get("valid", false) and sample.get("incident", false):
		debrief = tr("CONTACT INCIDENT")
	for event: Dictionary in detector.observe(sample):
		if event.type == "started":
			debrief = ""
		elif event.type == "closed":
			var result := tr(String(event.outcome).replace("_", " ").to_upper())
			if event.outcome == "completed" and event.flight.full_stops == 1:
				result = tr("CONTROLLED FULL STOP")
			debrief = tr("%s    ·    %.1f s airborne") % [result, event.flight.airborne_seconds]
			if event.flight.max_tas_mps >= 0.0:
				debrief += "    ·    " + tr("%.1f m/s peak TAS") % event.flight.max_tas_mps


func _load_plane() -> bool:
	var built := Visual.build(vehicle_skin)
	if built.is_empty():
		notice = tr("Glider model or control surfaces unavailable.")
		return false
	plane = built.root
	bindings = built.bindings
	span = built.span
	world.add_child(plane)
	cg = Frames.cg_in_model_frame(flight.aircraft.model.cg_le, 0.0, 0.0)
	return true


func _field() -> void:
	# The engineering contact fixture is a flat grass plane. Avoid scenery without collision data.
	# An explicit snapshot isolates the lesson from Home's time of day.
	var daylight := Atmosphere.parameters()
	var sky := WorldEnvironment.new()
	sky.environment = Atmosphere.environment(daylight)
	world.add_child(sky)
	Atmosphere.create_sun(world, daylight)
	var turf := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(12000, 12000)
	mesh.material = Ground.grass_material(daylight)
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
		notice = tr("Release cancelled. Center the controls and retry.")
		return
	if recorder.start() != OK: return
	flight.resume()
	if flight.sim.paused:
		recorder.stop("release refused")
		return
	release_state = Release.FLYING
	notice = ""
	recorder.mark(Flight.Scenarios.TRAINER_THROW)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	if event.physical_keycode in [KEY_4, KEY_5]:
		if tow == null: start_tow(event.physical_keycode == KEY_5)
		elif tow.pair.sim.paused:
			tow.close()
			tow = null
			_draw_flight()
		if is_inside_tree(): get_viewport().set_input_as_handled()
		return
	if tow != null and event.physical_keycode != KEY_ESCAPE:
		tow.key(event.physical_keycode)
		if is_inside_tree(): get_viewport().set_input_as_handled()
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			_pause()
			home_requested.emit()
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
			if crash_director != null and not flight.crash.is_empty():
				aftermath_paused = not aftermath_paused
				crash_director.present(0.0, aftermath_paused)
			elif held:
				notice = ""
				if release_state == Release.COUNTDOWN: _cancel_throw()
				elif _ready_to_throw():
					release_state = Release.COUNTDOWN
					countdown.start(3.0)
				else: notice = tr("Center the controls before release.")
			elif flight.sim.paused: flight.resume()
			else: flight.sim.set_paused(true)
		_: return
	if is_inside_tree(): get_viewport().set_input_as_handled()


func _pose_glider(s: PackedFloat64Array, pos: Vector3, surfaces: Dictionary) -> void:
	plane.transform = Frames.root_transform(Frames.quat_to_render(s.slice(6, 10)), pos, cg)
	for role: String in bindings:
		var binding: Dictionary = bindings[role]
		binding.pivot.basis = binding.rest * Basis(Vector3.RIGHT, deg_to_rad(surfaces[role] * binding.sign))


func _draw_flight() -> void:
	if tow != null:
		tow.draw(self)
		return
	var sim := flight.sim
	var s: PackedFloat64Array = sim.state
	var pos := Frames.ned_to_render([s[0], s[1], s[2]])
	_pose_glider(s, pos, flight.surface_angles_deg())
	if crash_director == null or not crash_director.active:
		Camera.aim(camera, pos, plane.transform, inspect, span)
	Atmosphere.update_clouds(world.get_world_3d().environment, sim.time())
	var status := tr("PAUSED") if sim.paused else tr("FLYING")
	if not flight.soft_contacts.is_empty():
		var support := flight.hull_support_observation()
		if support.available and support.facts.intended_support:
			status = tr("BELLY CONTACT") if not sim.paused else tr("PAUSED ON BELLY")
	if not flight.crash.is_empty():
		status = tr("IMPACT")
		if _assessed_impact != flight.crash.impact:
			_assessed_impact = flight.crash.impact
			repair_report = {} if "--accident-report=off" in OS.get_cmdline_user_args() else FlightIncident.glider(flight.aircraft, flight.crash)
			_repair_summary = FlightIncident.summary(repair_report)
	if not sim.fault_reason.is_empty(): status = sim.fault_reason
	var backend := flight.stage_backend_status()
	var stage := tr("C++ stage") if backend.identity.backend == "native" else tr("Reference")
	if backend.requested == "native" and backend.identity.backend != "native":
		stage = tr("Reference (native unavailable)")
	var log_status := "   REC" if recorder.recording else ""
	var action := tr("Play / pause")
	if held:
		status = tr("HELD") if countdown.is_stopped() else tr("RELEASE IN %d") % ceili(countdown.time_left)
		action = tr("Start throw") if countdown.is_stopped() else tr("Cancel throw")
	var speed := tr("10.5 m/s throw  ·  calm") if held else "%.1f m/s TAS" % flight.air_data(s).V
	heading.text = tr("GLIDER   ·   EXPERIMENTAL    /    %s     ·     %s     ·     %s%s") % [
		[tr("Calm glide"), tr("Estimated hand release"), tr("Wide first lift")][lesson], status, stage, log_status]
	hud.text = "%.1f m AGL      %s      %.1f s" % [-s[2], speed, sim.time()]
	controls.text = tr("Space   %s       R   Reset       C   View       %s       Esc   Leave") % [
		action, tr("Auto log") if held else tr("L   Log")]
	if sim.paused:
		controls.text += "\n" + tr("Arrows   Roll / pitch       A / D   Rudder\n1   Calm glide       2   Hand launch       3   Wide first lift") + "\n" + tr("4   AI tow       5   Tow in wind")
	if lesson == Lesson.LIFT:
		hud.text += "\n" + thermal.hud(s, sim.time())
	if not notice.is_empty(): hud.text += "\n" + notice
	if not recorder.failure.is_empty(): hud.text += "\n" + recorder.failure
	if not _repair_summary.is_empty():
		hud.text += "\n" + _repair_summary
	if not debrief.is_empty():
		hud.text += "\n" + debrief
