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
const TRAINER := "res://tests/fixtures/glider_trainer.json"

var flight := Flight.new()
var recorder := Log.new(flight)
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
var inspect := true
var smoke := false


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	smoke = "--smoke" in OS.get_cmdline_user_args()
	root.add_child(world)
	flight.soft_hull_contacts = true
	flight.crash_auto_restart = false
	if "--native" in OS.get_cmdline_user_args():
		flight.setup_stage_backend("native")
	flight.read_raw = Keyboard.read_airplane
	flight.external_controller_selection = true
	flight.setup(TRAINER, "glider_trainer")
	world.add_child(flight)
	if not flight.is_flyable() or not _load_plane():
		printerr("Cannot prepare glider flight ", flight.pause_reason, " ", flight.start_error)
		quit(1)
		return
	print("Glider stage ", flight.stage_backend_status())
	_begin_observation()
	flight.statistics_lifecycle.connect(_begin_observation)
	adapter.attach()
	camera = Camera.create(world)
	_field()
	world.add_child(hud)
	hud.position = Vector2(28, 24)
	hud.add_theme_font_size_override("font_size", 18)
	hud.add_theme_color_override("font_outline_color", Color("152734"))
	hud.add_theme_constant_override("outline_size", 5)
	flight.sim.set_paused(true)
	root.window_input.connect(_key)
	root.close_requested.connect(_finish)
	auto_accept_quit = false
	_draw_flight()
	if "--smoke-landing" in OS.get_cmdline_user_args():
		_landing_test()
	elif smoke:
		_smoke_test()
	else:
		process_frame.connect(_draw_flight)


## Keep the detector local to this scene. A committed reset starts a new observation.
func _begin_observation(_receipt: Dictionary = {}) -> void:
	adapter.configure(flight, "glider_trainer", _observe)
	detector.configure(adapter.profile, true)
	debrief = ""


func _observe(sample: Dictionary) -> void:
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
	mesh.size = Vector2(3000, 3000)
	mesh.material = Ground.grass_material()
	turf.mesh = mesh
	world.add_child(turf)


func _finish() -> void:
	adapter.detach()
	if recorder.recording: recorder.stop()
	quit()


func _key(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.physical_keycode:
		KEY_ESCAPE: _finish()
		KEY_L:
			if recorder.recording: recorder.stop()
			elif flight.is_flyable(): recorder.start()
		KEY_C: inspect = not inspect
		KEY_R:
			flight.reset()
			flight.sim.set_paused(true)
		KEY_SPACE:
			if flight.sim.paused: flight.resume()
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
	var log_status := "   REC" if recorder.recording else recorder.failure
	hud.text = "GLIDER   /   Engineering trainer     ·     %s     ·     %s%s\n%.1f m AGL     %.1f m/s TAS     %.1f s\n%s\n%s" % [
		status, stage, log_status, -s[2], flight.air_data(s).V, sim.time(),
		"Space  Play / pause     R  Reset     C  View     L  Log     Esc  Exit",
		"Arrows  Roll / pitch     A D  Rudder"]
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
