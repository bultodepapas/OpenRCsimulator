## VQ-01d / VQ-02 / CAM-22. Native roll plus separately identified
## prescribed range sweeps. Use one process and fresh directory per arm.
extends "res://tests/capture_field_reflections.gd"

const Finish := preload("res://aircraft/ugly_stik_finish.gd")
const Pilot := preload("res://render/pilot_camera.gd")
const Frames := preload("res://render/frames.gd")
const PATTERN := preload("res://tests/stik_panels.gdshader")
const ARMS := ["stock", "mip5", "flat", "film", "panels"]
const CROP := Rect2i(720, 300, 480, 480)
const RANGES := [5, 20, 50, 100, 200]
const STEPS := 36
var _arm := ""
var _bindings: Array[Dictionary] = []


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--arm="): _arm = arg.trim_prefix("--arm=")
	if _arm not in ARMS or not _trial.is_empty() or not High.active():
		printerr("Expected High Forward+, stock sky lighting and --arm=", ARMS)
		quit(2)
		return
	if "--live" not in OS.get_cmdline_user_args():
		await super._run()
		return
	# Use the direct-flight shell for input, restart and pause. No synthetic
	# poses or readbacks. This is independent of Home's saved preferences.
	var app: Node = load("res://app_root.tscn").instantiate()
	app.user_args = PackedStringArray(["--aircraft=jensen-das-ugly-stik-60", "--sky=fair_cumulus", "--start=airborne"])
	root.add_child(app)
	_flight = app.flight as Main
	if _flight == null:
		printerr("Stik visibility flight did not start")
		quit(2)
		return
	if not _flight.startup_complete: await _flight.startup_finished
	if not _flight.startup_error.is_empty() or _flight.session == null or not _find_film():
		printerr("Stik visibility flight failed ", _flight.startup_error)
		quit(2)
		return
	_bind_arm()
	print("VQ-01d live ", _arm, " surfaces=", _bindings.size(), " backend=", _flight.session.stage_backend_status())


func _sequence() -> void:
	_report.format = "VQ-01d"
	var rig := _flight._rig
	if _report.conditions.time_of_day \
			or rig.view != "pilot" or not rig.auto_zoom or rig.pilot_zoom != 1.0 \
			or rig.zoom_law != "constant" or rig.horizon_bias or rig.magnifier != "off":
		_report.errors.append("Expected --arm=%s, fixed day, stock sky and the default pilot rig" % str(ARMS))
		return
	_report.arm = _arm
	_report.manifest_sha256 = _flight._airplane.model_manifest_sha256
	_report.sources = {}
	for path in [get_script().resource_path, PATTERN.resource_path, "res://aircraft/ugly_stik_finish.gd",
			"res://aircraft/ugly_stik_appearance.gd", Finish.NORMAL_MAP_PATH, "res://render/pilot_camera.gd"]:
		_report.sources[path] = FileAccess.get_sha256(path)
	_report.span_m = _flight._extent.x
	_report.crop = [CROP.position.x, CROP.position.y, CROP.size.x, CROP.size.y]
	_report.fps = 24
	_report.ranges_m = RANGES
	_report.view = rig.view
	_report.zoom = rig.zoom_law
	var session := _flight.session
	session.sim.set_paused(true)
	var edit := _flight.apply_sky_config(SkyConfig.for_preset("fair_cumulus"))
	if not edit.ok or not _find_film():
		_report.errors.append("Missing sky or original wing film")
		return
	# A true stock draw before and after the whole experiment.
	await _sample("before", _flight._pose_of(session.sim.state), 24, true)
	_bind_arm()
	await _sample("installed", _flight._pose_of(session.sim.state), 24, true)
	session.sim.set_paused(false)
	session.commands.roll = 1.0
	for i in 64:
		for tick in 10:
			session.sim.inputs = session._inputs()
			if not session._session_after_input(): break
			session.sim.step()
		if session.sim.tick != (i + 1) * 10 or not session.crash.is_empty():
			_report.errors.append("Roll interrupted at frame %d" % i)
			break
		await _sample("flight_%02d" % i, _flight._pose_of(session.sim.state), 1, i % 15 == 0)
	# Use synthetic inspection poses only after the native sequence. The rig
	# still frames the measured installation. No pose enters the simulation.
	session.sim.set_paused(true)
	var checkpoint := var_to_bytes(session.checkpoint())
	for distance: int in RANGES:
		for i in STEPS:
			var pose := _sweep(distance, i)
			await _sample("arc_%03d_%02d" % [distance, i], pose, 4 if i == 0 else 1, i in [9, 27])
	for binding in _bindings:
		binding.node.set_surface_override_material(binding.index, binding.original)
		if binding.node.get_active_material(binding.index) != Finish.covering():
			_report.errors.append("Wing material did not restore")
	if checkpoint != var_to_bytes(session.checkpoint()):
		_report.errors.append("Inspection changed flight state")
	await _sample("restored", _sweep(20, 27), 20, true)


func _sweep(distance: int, index: int) -> Dictionary:
	var eye := _flight._camera.global_position
	var az := deg_to_rad(3.0 + 12.0 * index / STEPS)
	var el := deg_to_rad(2.3 if distance == 100 else 10.0)
	var direction := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	return {pos = eye + direction * distance, vel = Vector3.ZERO,
		basis = Frames.attitude_to_render(az + PI / 2.0, 0.0, TAU * index / STEPS)}


func _sample(label: String, pose: Dictionary, draws: int, full: bool) -> void:
	var sim: Node = _flight.session.sim
	var clock: float = sim.time()
	_flight._render_pose(pose, _flight.session.surfaces(), TAU * clock * sim.aux[0] / 60.0)
	var camera := _flight._camera
	World.update(_flight._env, clock, _flight._render_wind(clock), pose.pos, camera)
	_flight._update_aircraft_lights(clock)
	_flight._present_ambient(true)
	await _frame(label, draws, Rect2i() if full else CROP)
	if not _report.frames.has(label): return
	var f: Dictionary = _report.frames[label]
	f.full = full
	f.aux = Array(sim.aux)
	f.model = Evidence.transform(_flight._airplane.root.global_transform)
	f.range_m = camera.global_position.distance_to(pose.pos)
	f.face_on_px = Pilot.projected_px(_flight._extent.x, f.range_m, camera.fov, SIZE.y)
	var cg := camera.unproject_position(pose.pos)
	if cg.distance_to(Vector2(SIZE) * 0.5) > 0.1 or f.magnifier:
		_report.errors.append("Pilot framing changed at " + label)
	# Check the actual posed meshes, including the moving ailerons. At 5 m a
	# vertical wing spans over 350 px even when its CG is perfectly centred.
	for binding in _bindings:
		var panel: MeshInstance3D = binding.node
		var box := panel.get_aabb()
		for corner in 8:
			var point := panel.global_transform * box.get_endpoint(corner)
			if camera.is_position_behind(point) or not Rect2(CROP).has_point(camera.unproject_position(point)):
				_report.errors.append("Wing outside inspection crop at " + label)
				return


func _find_film() -> bool:
	var model: Node3D = _flight._airplane.root
	for side in ["left", "right"]:
		var wing := model.get_node_or_null("wing_frame_" + side)
		if wing == null: return false
		for mesh: MeshInstance3D in wing.find_children("*", "MeshInstance3D", true, false):
			for index in mesh.mesh.get_surface_count():
				if mesh.get_active_material(index) != Finish.covering(): continue
				_bindings.append({node = mesh, index = index, original = mesh.get_surface_override_material(index)})
	_report.surfaces = _bindings.size()
	return _bindings.size() == 14


func _bind_arm() -> void:
	if _arm == "stock": return
	var source := Finish.covering()
	var replacement: Material
	if _arm in ["mip5", "flat"]:
		var copy := source.duplicate() as StandardMaterial3D
		if _arm == "flat":
			copy.normal_enabled = false
		else:
			# Preserve every remaining authored level, including the last 1x1.
			var image := source.albedo_texture.get_image()
			var data := image.get_data().slice(image.get_mipmap_offset(5))
			copy.albedo_texture = ImageTexture.create_from_image(Image.create_from_data(
				image.get_width() >> 5, image.get_height() >> 5, true, image.get_format(), data))
		replacement = copy
	else:
		var paint := ShaderMaterial.new()
		paint.shader = PATTERN
		paint.set_shader_parameter("artwork", source.albedo_texture)
		paint.set_shader_parameter("film", source.normal_texture)
		paint.set_shader_parameter("film_roughness", source.roughness)
		paint.set_shader_parameter("sag", source.normal_scale)
		paint.set_shader_parameter("red", Finish.RED)
		paint.set_shader_parameter("ivory", Finish.WHITE)
		paint.set_shader_parameter("ink", Color(Finish.Appearance.DATA.palette.black))
		paint.set_shader_parameter("bands", _arm == "panels")
		replacement = paint
	for binding in _bindings:
		binding.node.set_surface_override_material(binding.index, replacement)
