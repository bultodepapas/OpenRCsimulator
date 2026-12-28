## Run with run_checked.py, --headless --path app and the absolute script path.
## No scenery or renderer required. The physics span drives the pilot camera here.
extends SceneTree

const Club := preload("club_approach.gd")
const Session := preload("res://sim/flight_session.gd")
const Approach := preload("res://scenarios/runway_approach.gd")
const Landing := preload("res://scenarios/landing_attempt.gd")
const Profiles := preload("res://statistics/profiles.gd")
const Field := preload("res://data/field_loader.gd")
const Wind := preload("res://physics/wind_config.gd")
const M := preload("res://physics/math3d.gd")
const Frames := preload("res://render/frames.gd")
const Pilot := preload("res://render/pilot_camera.gd")
const Rig := preload("res://render/camera/camera_rig.gd")
const Recorder := preload("club_flight_probe.gd")
const Log := preload("res://sim/flight_log.gd")
const Controller := preload("res://render/ray_tracing/controller.gd")
const Cameras := preload("res://render/camera/camera_settings.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var backends := ["gdscript_reference"]
	if "--native" in OS.get_cmdline_user_args():
		backends.append("native")
	for backend in backends:
		var session := Session.new()
		session.input_enabled = false
		var error := _fly(session, backend)
		session.free()
		if not error.is_empty():
			printerr(backend, " Club approach: ", error)
			quit(1)
			return
	print("Club approach passed on ", backends)
	quit()


func _fly(session: Node, backend: String) -> String:
	var field: Dictionary = Field.load_from().field
	if not session.setup_stage_backend(backend):
		return session.stage_backend_error
	session.setup()
	if not session.set_field(field) or not session.setup_weather(Wind.defaults()):
		return "Field or weather rejected"
	var error := Approach.configure(session, field, true)
	if not error.is_empty():
		return error
	root.add_child(session)
	session.reset()
	if not session.is_flyable() or session.stage_backend_identity().backend != backend:
		return "Start refused or backend fallback: " + str(session.stage_backend_status())
	var sim: Node = session.sim
	var model: Dictionary = session.aircraft.model
	var profile := Profiles.resolve(model.id, model, session.contact_contract())
	var runway: Dictionary = field.surfaces.filter(func(s: Dictionary) -> bool: return s.id == field.runway)[0]
	var landing := Landing.new(runway, true)
	var camera := Pilot.create(session, field.pilot)
	var rig := Rig.new(camera, model.reference.b)
	var log := Log.new(session)
	var tape := "user://club-%d-%d.orfl" % [OS.get_process_id(), Time.get_ticks_usec()]
	if backend == "gdscript_reference" and log.start(tape) != OK:
		return log.failure
	var touchdown := -1
	var low_pitch := 0.0
	for tick in Club.TICKS + 1:
		if tick > 0:
			var controls := Club.inputs(tick)
			for i in 4:
				sim.inputs[i] = controls[i]
			sim.step()
		if sim.tick != tick or not sim.fault_reason.is_empty() or not session.crash.is_empty() or not session.prop_strike.is_empty():
			return "Flight interrupted at %d: %s %s %s" % [tick, sim.fault_reason, session.crash, session.prop_strike]
		var support := landing._wheel_support(session, profile)
		if not support.is_empty():
			if not support.on_runway:
				return "Wheel outside runway at %d" % tick
			if touchdown < 0:
				touchdown = tick
				print(backend, " first wheel ", tick, " ", support.position)
		elif touchdown >= 0:
			return "Lost ground contact at %d" % tick
		if tick % 4 != 0:
			continue
		var s: PackedFloat64Array = sim.state
		var target := Frames.ned_to_render([s[0], s[1], s[2]])
		var basis := Frames.quat_to_render(s.slice(6, 10))
		rig.update(target, Transform3D(basis, target), basis, 0.0 if tick == 0 else 4.0 * sim.dt(), false, Callable())
		if rig.view != "pilot" or not camera.is_position_in_frustum(target):
			return "Lost pilot framing at %d" % tick
		var phase: Variant = Club.MILESTONES.find_key(tick)
		if phase == null:
			continue
		var attitude := M.q_to_euler(s.slice(6, 10))
		print("%s %s %d height %.3f m, pitch %.2f°, bank %.2f°, FOV %.2f°" %
			[backend, phase, tick, -s[2], rad_to_deg(attitude[1]), rad_to_deg(attitude[2]), camera.fov])
		if phase == "bank" and absf(attitude[2]) < deg_to_rad(15.0):
			return "Bank too shallow"
		if phase == "low":
			if -s[2] > 1.0:
				return "Low pass too high"
			low_pitch = attitude[1]
		if phase == "flare" and attitude[1] <= low_pitch + deg_to_rad(1.0):
			return "No pitch rise in flare"
		if phase == "roll" and not support.get("main", false):
			return "Missing main gear support during rollout"
	if touchdown <= Club.MILESTONES.flare or touchdown >= Club.MILESTONES.roll:
		return "Expected touchdown between flare and rollout"
	if backend == "gdscript_reference":
		if log.stop() != OK:
			return log.failure
		var probe := Recorder.Flight.new()
		probe.session = session
		probe.arm = "patched_off"
		probe._ticks = Club.TICKS
		var valid := probe._load_tape(tape)
		var wrong := log.header.duplicate()
		wrong.solver_sha256 = "0".repeat(64)
		valid = valid and not probe._accept_header(wrong) and probe._rows.back().inputs == Club.inputs(Club.TICKS)
		var inspection := _check_inspection(probe, rig)
		probe.free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tape))
		if not valid:
			return "Failed to admit matching inputs or reject a changed solver"
		return inspection
	return ""


func _check_inspection(probe: Recorder.Flight, rig: Rig) -> String:
	probe._rig = rig
	probe.landing_direction = "east"
	for view in ["chase", "closeup"]:
		Cameras.apply_at_start(rig, {})
		if rig.view != "pilot" or not probe._select_capture_view(view) or rig.view != view:
			return "Failed to restore the inspection camera after landing reset"
	probe.light_trial = "flat_off"
	if not probe._record_source():
		return "The lighting control must record the tape"
	probe.light_trial = "directional_off"
	var sampled := 0
	for tick in range(0, Club.TICKS + 1, 4):
		if not probe._capture_camera(tick, "") or probe._record_source():
			return "Lighting replay lost its control or camera"
		if probe._sample_tick(tick):
			sampled += 1
			if rig.view != ("closeup" if absi(tick - 2400) <= 32 else "pilot"):
				return "Wrong lighting review camera"
	if sampled != 51 or not probe._sample_tick(2744) or not probe._sample_tick(2748):
		return "Incomplete lighting review"
	probe.green_bank = true
	sampled = 0
	if not rig.set_view("closeup"):
		return "Failed to select the initial Green inspection view"
	for tick in range(0, 481, 4):
		if not probe._capture_camera(tick, "") or rig.view != ("closeup" if tick < 128 else "orbit"):
			return "Wrong Green bank camera"
		if probe._sample_tick(tick):
			sampled += 1
	if sampled != 14 or not probe._sample_tick(160) or rig.orbit.distance != 10.0:
		return "Incomplete Green bank or missing wide shot"
	probe.green_bank = false
	probe.light_trial = ""
	var model := Node3D.new()
	root.add_child(model)
	for part in ["Wing", "propeller"]:
		var mesh := MeshInstance3D.new()
		mesh.name = part
		mesh.mesh = BoxMesh.new()
		model.add_child(mesh)
	probe.arm = "aircraft"
	probe._airplane = {"root": model}
	probe._composite_candidates = Controller.EngineScene.aircraft_casters(model)
	var controller := Controller.new()
	probe._ray_tracing = controller
	controller._model = model
	Controller.Projected.collect(model, -INF, Callable(), false, controller._remember_source)
	var taken := controller._take_casting()
	var coverage := probe._coverage()
	controller._restore_casting()
	controller.free()
	model.free()
	if not taken or coverage != {"Wing": "composite_candidate", "propeller": "raster"}:
		return "Raster handoff misreported A2 eligibility: " + str(coverage)
	var field := Node3D.new()
	root.add_child(field)
	probe._field_node = field
	var grass := MeshInstance3D.new()
	grass.name = "rough"
	grass.mesh = PlaneMesh.new()
	field.add_child(grass)
	probe.landscape_id = "club_field"
	var valid := not probe._green_receiver_only()
	probe.landscape_id = "green_paradise"
	valid = valid and probe._green_receiver_only()
	field.add_child(MeshInstance3D.new())
	valid = valid and not probe._green_receiver_only()
	field.free()
	if not valid:
		return "Only an empty Green paradise grass field can skip the scenery query"
	return _check_gpu_tags(probe)


func _check_gpu_tags(probe: Recorder.Flight) -> String:
	var timing := Recorder.Flight.GPU.new()
	probe.timing = timing
	probe.light_trial = "flat_half"
	probe._rig.set_view("pilot")
	for tick in range(0, Club.TICKS + 1, 4):
		if probe._sample_tick(tick) or not probe._capture_camera(tick, "") or probe._rig.view != "pilot":
			return "Image or camera change requested during timing"
	timing._submitted.assign([0, 4])
	timing._receive(["0"], 100, [1000], [2000])
	timing._receive(["4"], 101, [2000], [3000])
	if not timing._error.is_empty() or timing._stamps.size() != 2 or timing._stamps[1].tick != 4:
		return "Rejected consecutive viewport tags"
	for row in [[["0", "4"], 100, [1000], [2000]], [["0"], 100, [1000], [2000, 3000]],
			[["0"], 100, [], [2000]], [["4"], 100, [1000], [2000]]]:
		var invalid := Recorder.Flight.GPU.new()
		invalid._submitted.assign([0, 4])
		invalid._receive(PackedStringArray(row[0]), row[1], PackedInt64Array(row[2]), PackedInt64Array(row[3]))
		if invalid._error.is_empty():
			return "Accepted malformed timestamps"
	return ""
