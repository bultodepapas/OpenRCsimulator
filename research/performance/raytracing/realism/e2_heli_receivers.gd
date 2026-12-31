## E.2. Hold a disarmed HX-700 on the Club pad. Keep the optics on while
## isolating the light on the ground, then inspect the view along the boom.
extends SceneTree

const Helicopter := preload("res://helicopter_main.gd")
const TimeOfDay := Helicopter.LightingConfig
const PATHS := {"port": "nav_port/NavigationSpill", "starboard": "nav_starboard/NavigationSpill", "landing": "LandingLamp"}
var flight := Helicopter.new()
var lamps := {}
var out := ""
var tracing := false
var report := {"frames": {}, "errors": []}


func _initialize() -> void:
	var args := flight._user_args()
	out = args.get("out", "")
	var light := TimeOfDay.from_args(args)
	if OS.get_environment("OPENRC_RT_DUSK") == "1":
		var config := TimeOfDay.defaults()
		config.mode = "astronomical"
		config.local_seconds = TimeOfDay._find_crossing(config, -4.0, false)
		light = TimeOfDay.validate(config)
	if not light.ok or args.get("time-of-day") != "21:00" or args.get("start") != "ground" or args.has("capture") \
			or args.get("rt") != "full" or args.get("rt_quality") != "high" or args.get("rt_lights") not in ["on", "off"] \
			or args.get("heli-lights") != "all" or out.is_empty() or FileAccess.file_exists(out):
		flight.free()
		printerr("Expected a fresh E.2 ground run")
		quit(2)
		return
	flight.lighting_config = light.config
	tracing = args.rt_lights == "on"
	flight.startup_finished.connect(_begin, CONNECT_ONE_SHOT)
	root.add_child.call_deferred(flight)


func _begin() -> void:
	if not is_instance_valid(flight._night_kit) or not is_instance_valid(flight._ray_tracing.controller):
		printerr("Missing night kit or Full renderer")
		quit(2)
		return
	flight._capture = true
	flight.session.input_enabled = false
	flight.session.set_physics_process(false)
	flight.session.sim.set_physics_process(false)
	flight._hud_layer.visible = false
	flight._present(0.0, 1.0)
	for key: String in PATHS:
		var source := flight._night_kit.get_node_or_null(PATHS[key]) as SpotLight3D
		if not source or not source.is_visible_in_tree() or source.light_energy <= 0.0:
			printerr("Missing HX-700 light ", key)
			quit(2)
			return
		lamps[key] = source
	var controller: Node = flight._ray_tracing.controller
	report.traced = tracing
	report.lighting = flight.lighting_config
	report.elevation = flight._lighting_snapshot.solar.elevation_deg
	report.backend = flight.session.stage_backend_status().identity
	report.aircraft = flight.aircraft_id
	report.device = RenderingServer.get_video_adapter_name()
	report.renderer = RenderingServer.get_current_rendering_method()
	report.editor = FileAccess.get_sha256(OS.get_executable_path())
	if root.size != Vector2i(1920, 1080) or root.msaa_3d != Viewport.MSAA_4X or root.scaling_3d_scale != 1.0 \
			or flight.landscape_id != "club_field" or report.backend.backend != "gdscript_reference":
		report.errors.append("Expected Club 1080p 4x reference")
	_aim(Vector3(0.10, 1.70, 1.20), Vector3(0, 0.08, -0.24), 45.0)
	for i in 600:
		await RenderingServer.frame_post_draw
		if i > 60 and not controller.engine_builds_pending() and controller.cues_settled():
			report.warmup_draws = i + 1
			break
	if not report.has("warmup_draws"):
		printerr("E.2 helicopter scene did not settle within 600 draws")
		quit(2)
		return
	for mode in ["optics", "port", "starboard", "landing", "all", "repeat"]:
		await _record(mode, mode in ["all", "repeat"])
	_aim(Vector3(0, 0.57, 3.60), Vector3(0, 0.18, 0), 32.0)
	await _record("tail", true)
	await _record("tail_optics", false)
	if report.frames.all.sha256 != report.frames.repeat.sha256 or report.frames.all.ids != report.frames.repeat.ids:
		report.errors.append("Identical held draw changed")
	report.ok = report.errors.is_empty()
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.close()
	print("E.2 helicopter complete ", report.errors)
	quit(0 if report.ok else 1)


func _aim(eye: Vector3, focus: Vector3, fov: float) -> void:
	var model: Node3D = flight._airplane.root
	flight._camera.fov = fov
	flight._camera.look_at_from_position(model.to_global(eye), model.to_global(focus), Vector3.UP)


func _record(mode: String, all_on: bool) -> void:
	var expected := []
	for key: String in lamps:
		var light: SpotLight3D = lamps[key]
		light.visible = all_on or mode == key
		if light.visible and tracing:
			expected.append(key)
	for i in 12:
		await RenderingServer.frame_post_draw
	var state := flight._ray_tracing.status()
	var engine: Dictionary = state.engine_status
	var selected := {}
	var ids := PackedStringArray()
	var field_ids := PackedStringArray()
	var buffer: PackedInt64Array = engine.get("light_buffer_sources", PackedInt64Array())
	var matched := 0
	for entry: Dictionary in flight._ray_tracing.controller._lamps:
		var active := buffer.has(entry.base_id)
		matched += int(active)
		ids.append(str(entry.base_id))
		var carried := false
		for key: String in lamps:
			var light: SpotLight3D = lamps[key]
			if light.get_base().get_id() == entry.base_id:
				carried = true
				selected[key] = {"id": str(entry.base_id), "stop": entry.stop, "active": active,
					"role": entry.kind, "position": str(light.global_position), "energy": light.light_energy}
				if not active or not expected.has(key) or entry.stop <= 0.0:
					report.errors.append("Unexpected or missing native source " + mode + "/" + key)
		if not carried:
			field_ids.append(str(entry.base_id))
	# A lamp changing rank is harmless. A different field source changes the control.
	field_ids.sort()
	var pose := var_to_bytes([flight._camera.global_transform, flight._camera.fov, flight._airplane.root.global_transform,
		flight._environment.tonemap_exposure, flight.session.sim.state, flight._sun.global_transform]).hex_encode()
	var path := out.get_base_dir().path_join(mode + ".png")
	if not engine.active or not engine.engine_scene or engine.pending_builds or engine.debug_flags != 1 \
			or not state.scene_live or not state.lights.native_light_sources or engine.tlas_instances <= 0 \
			or flight.session.sim.tick != 0 or flight.session.power.armed or selected.size() != expected.size() \
			or engine.lights_matched != matched or matched != ids.size() or (not tracing and not ids.is_empty()):
		report.errors.append("Invalid draw " + mode)
	if FileAccess.file_exists(path) or root.get_texture().get_image().save_png(path) != OK:
		report.errors.append("Cannot save " + mode)
	var ref := "tail" if mode.begins_with("tail") else "optics"
	if report.frames.has(ref) and report.frames[ref].pose != pose:
		report.errors.append("Moved " + mode)
	if report.frames.has(ref) and report.frames[ref].field_ids != field_ids:
		report.errors.append("Field lights changed " + mode)
	report.frames[mode] = {"selected": selected, "ids": ids, "field_ids": field_ids,
		"matched": matched, "count": engine.tlas_instances,
		"pose": pose, "exposure": flight._environment.tonemap_exposure, "sha256": FileAccess.get_sha256(path)}
