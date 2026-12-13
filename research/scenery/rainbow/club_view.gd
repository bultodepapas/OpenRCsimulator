## SC-RAINBOW R0c. Record a held native flight packet, then replay its optical
## pass over the stock Club sky, shower and tree belt at the same camera pose.
extends SceneTree

const SIZE := Vector2i(1920, 1080)
const ARGS := ["--quick-flight", "--aircraft=jensen-das-ugly-stik-60", "--start=runway",
	"--physics-backend=native", "--ambient-study=rainbow", "--sky=distant_storm",
	"--weather=calm", "--time-of-day=06:56", "--date=2026-01-21",
	"--autozoom=0", "--scene_detail=low", "--lake=off", "--landscape-upgrade=off",
	"--field-lighting=off", "--campfire=off", "--birds=off", "--soundscape=off",
	"--crash-effects=off", "--farm_tractor=off", "--look_az=330", "--look_el=3"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var output := OS.get_environment("OPENRC_RAINBOW_CLUB")
	var rendered := DisplayServer.get_name() != "headless"
	if rendered and (output.is_empty() or DirAccess.dir_exists_absolute(output) \
			or DirAccess.make_dir_recursive_absolute(output) != OK):
		printerr("Set OPENRC_RAINBOW_CLUB to a fresh capture directory.")
		quit(1)
		return
	root.size = SIZE
	if rendered:
		await _render(output)
	else:
		await _record()

func _record() -> void:
	var flight: Node = load("res://main.tscn").instantiate()
	flight.set_user_args(PackedStringArray(ARGS))
	root.add_child(flight)
	for frame in 1200:
		if flight.startup_complete or not flight.startup_error.is_empty():
			break
		await process_frame
	var effect: Node = flight.get_node_or_null("AmbientSky")
	if not flight.startup_complete or effect == null or flight.session.stage_backend_identity().get("backend") != "native":
		printerr("Club native rainbow flight unavailable: ", flight.startup_error)
		flight.free()
		quit(1)
		return
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	for _step in 12:
		flight.session.sim.step()
	flight._present_ambient(true)
	var rain: MeshInstance3D = effect._habitat.get_node_or_null("RainSpectrum")
	if effect.submitted_draws != 1 or rain == null or not rain.is_visible_in_tree():
		printerr("No admitted sunlit water: ", effect.last_failure, " incident ", effect._view[37],
			" wetness ", effect._view[38], " center ", effect._view.slice(29,32), " sun ", effect._view.slice(23,26))
		flight.free()
		quit(1)
		return
	var camera: Camera3D = flight._camera
	var sun := Vector3(effect._view[23], effect._view[24], effect._view[25])
	var theta := rad_to_deg((-sun).angle_to(rain.global_position - camera.global_position))
	var record := {arguments = ARGS, accepted_tick = flight.session.sim.tick,
		adapter = RenderingServer.get_video_adapter_name(), renderer = RenderingServer.get_current_rendering_method(),
		engine = Engine.get_version_info().string, width = root.size.x, height = root.size.y,
		preset = flight.sky_config.preset, seed = flight.sky_config.seed, center = var_to_str(rain.global_position),
		camera = var_to_str(camera.get_camera_transform()), fov = camera.fov, sun = var_to_str(sun),
		center_angle_deg = theta, incident = effect._view[37], wetness = effect._view[38]}
	var ok := theta > 40.0 and theta < 43.0
	var packet_path := OS.get_environment("OPENRC_RAINBOW_PACKET")
	if not packet_path.is_empty():
		var ticket: PackedInt64Array = effect._ticket.duplicate()
		ticket[7] += 1
		var result: Array = effect._native.evaluate(ticket, effect._view)
		var file := FileAccess.open(packet_path, FileAccess.WRITE)
		ok = ok and file != null and result.size() == 5 and result[1] == 1
		if ok:
			file.store_var({packet = result[4], camera = camera.get_camera_transform(),
				fov = camera.fov, lighting = flight._lighting, sky = flight.sky_config, record = record})
	print("Club rain opportunity ", JSON.stringify(record))
	flight.free()
	print("SC-RAINBOW Club failures=", int(not ok))
	quit(int(not ok))

## Replay the admitted optical packet in its measured World. Render the Club
## terrain and tree belt; omit aircraft, scenery population and cockpit/UI.
func _render(output: String) -> void:
	var packet_file := FileAccess.open(OS.get_environment("OPENRC_RAINBOW_PACKET"), FileAccess.READ)
	if packet_file == null:
		printerr("Set OPENRC_RAINBOW_PACKET to the headless flight packet.")
		quit(1)
		return
	var sample: Dictionary = packet_file.get_var()
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.global_transform = sample.camera
	camera.far = 21000.0
	camera.fov = sample.fov
	camera.make_current()
	var field: Dictionary = preload("res://data/field_loader.gd").load_from().field
	if not preload("res://render/atmosphere.gd").configure_appearance(sample.sky):
		printerr("Recorded sky configuration refused")
		quit(1)
		return
	var world := preload("res://render/world/world.gd").build(scene, field,
		_foreground.bind(scene, field, sample.lighting), {}, sample.lighting, {field_lighting="off", campfire=false})
	var tick_s := float(sample.record.accepted_tick) / 240.0
	preload("res://render/world/world.gd").update(world.environment, tick_s)
	var habitat := preload("res://scenery/ambient/habitat.gd").new()
	scene.add_child(habitat)
	habitat.setup(preload("res://scenery/ambient/layers.gd").PRIMARY)
	var record: Dictionary = sample.record.duplicate()
	record.adapter = RenderingServer.get_video_adapter_name()
	record.renderer = RenderingServer.get_current_rendering_method()
	record.direct_linear_rgb = [sample.packet[6], sample.packet[7], sample.packet[8]]
	record.clock_s = preload("res://render/shader_clock.gd").last_clock
	record.tonemap_exposure = world.environment.tonemap_exposure
	record.frame = "Club sky, storm bank, terrain and tree belt with the recorded native optical packet"
	var views: Array[Dictionary] = []
	for prefix in ["club", "zoom"]:
		camera.fov = float(sample.fov) if prefix == "club" else 16.0
		habitat.present(sample.packet, camera)
		views.append(await _capture_view(habitat, camera, output, prefix))
	record.views = views
	var ok := bool(views[0].ok) and bool(views[1].ok)
	var manifest := FileAccess.open(output.path_join("capture.json"), FileAccess.WRITE)
	ok = ok and manifest != null
	if manifest != null:
		manifest.store_string(JSON.stringify(record, "  ") + "\n")

	print("Club render ", JSON.stringify(record))
	scene.free()
	print("SC-RAINBOW Club failures=", int(not ok))
	quit(int(not ok))

func _capture_view(habitat: Node, camera: Camera3D, output: String, prefix: String) -> Dictionary:
	var rain := habitat.get_node("RainSpectrum") as MeshInstance3D
	var record := {fov = camera.fov}
	var ok := true
	var lit := await _frame()
	var bounds := Rect2i()
	var box := rain.get_aabb()
	for corner in 8:
		var pixel := Vector2i(camera.unproject_position(rain.to_global(box.get_endpoint(corner))))
		bounds = Rect2i(pixel, Vector2i.ONE) if corner == 0 else bounds.expand(pixel)
	bounds = bounds.grow(2).intersection(Rect2i(Vector2i.ZERO, SIZE))
	var old_shader := OS.get_environment("OPENRC_RAINBOW_BASELINE_SHADER")
	if not old_shader.is_empty():
		var original := rain.material_override as ShaderMaterial
		var baseline_mat := original.duplicate() as ShaderMaterial
		var shader := Shader.new()
		shader.code = FileAccess.get_file_as_string(old_shader)
		baseline_mat.shader = shader
		for parameter: Dictionary in shader.get_shader_uniform_list():
			var key: StringName = parameter.name
			var value: Variant = original.get_shader_parameter(key)
			if value != null:
				baseline_mat.set_shader_parameter(key, value)
		rain.material_override = baseline_mat
		var before := await _frame()
		ok = before.save_png(output.path_join(prefix + "-before.png")) == OK and ok
		rain.material_override = original
	# Keep the depth-reading draw in both frames. Mobile can round scattered
	# pixels one display code differently when the render graph changes.
	(rain.material_override as ShaderMaterial).set_shader_parameter(&"incident", 0.0)
	var control := await _frame()
	var repeat := await _frame()
	ok = ok and lit.get_size() == SIZE and control.get_size() == SIZE
	var peak := 0
	var changed := 0
	var outside := 0
	for y in SIZE.y:
		for x in SIZE.x:
			var a := lit.get_pixel(x, y)
			var b := control.get_pixel(x, y)
			var delta := maxi(absi(a.r8-b.r8), maxi(absi(a.g8-b.g8), absi(a.b8-b.b8)))
			if delta > 0:
				if bounds.has_point(Vector2i(x,y)):
					changed += 1
					peak = maxi(peak, delta)
				else:
					outside += 1
	record.projected_box = var_to_str(bounds)
	record.changed_inside = changed
	record.changed_outside = outside
	record.peak_display_delta = peak
	record.repeat_identical = control.get_data() == repeat.get_data()
	ok = ok and changed > 0 and peak > 1 and outside == 0 and record.repeat_identical
	ok = lit.save_png(output.path_join(prefix + "-lit.png")) == OK and ok
	ok = control.save_png(output.path_join(prefix + "-control.png")) == OK and ok
	record.ok = ok
	return record

func _foreground(scene: Node3D, field: Dictionary, lighting: Dictionary) -> void:
	var terrain := MeshInstance3D.new()
	terrain.mesh = preload("res://render/horizon.gd").mesh()
	var ground := preload("res://render/ground.gd").grass_material(lighting)
	preload("res://render/ground.gd").configure_surfaces(ground, field.surfaces)
	terrain.material_override = ground
	scene.add_child(terrain)
	for object: Dictionary in field.objects:
		if object.type == "treeline":
			scene.add_child(preload("res://render/treeline.gd").build(object, field.pilot))

func _frame() -> Image:
	for frame in 4:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()
