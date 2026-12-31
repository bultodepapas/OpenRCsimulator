## Run the external flight test with the Linux editor and a Windows VR pack.
extends "../../app/tests/probe_vr_runtime.gd"


func _initialize() -> void:
	# The game ships only the Windows bridge. Resolve the Linux helper from
	# the test checkout without mounting or changing any game resources.
	var folder := (get_script() as Script).resource_path.get_base_dir().path_join("../../app/native/vr_exit").simplify_path()
	var config := ConfigFile.new()
	if config.load(folder.path_join("vr_exit.gdextension")) != OK:
		_fail("Missing Linux exit helper descriptor")
		return
	config.set_value("libraries", "linux.x86_64", folder.path_join("libopenrc_vr_exit.so"))
	var descriptor := "user://vr_exit.gdextension"
	if config.save(descriptor) != OK or GDExtensionManager.load_extension(descriptor) != GDExtensionManager.LOAD_STATUS_OK:
		_fail("Could not load Linux exit helper for the packed flight")
		return
	super._initialize()


## X-PERC-9.3c. Compare fixed, life-size visuals at the same angles in both
## eyes. The HMD supplies the view. The flight and its aircraft stay untouched.
func _exercise_motion(camera: Camera3D) -> bool:
	var mode := OS.get_environment("OPENRC_VR_VISIBILITY")
	if mode == "1":
		if not await _visibility(camera):
			return false
	elif mode in ["moving", "honeybee", "silhouette"]:
		if not await _moving(camera, mode):
			return false
	return await super._exercise_motion(camera)


func _visibility(camera: Camera3D) -> bool:
	const Builder := preload("res://render/airplane.gd")
	if _app.flight.aircraft_id != Builder.STIK_ID or not _session.sim.paused or _session.sim.tick != 0:
		return false
	var mount := Node3D.new()
	mount.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(mount)
	mount.global_transform = camera.global_transform
	var poses: Array[Dictionary] = []
	for elevation in [10, 1]:
		for azimuth in [-15, -5, 5, 15]:
			var built := Builder.build(Builder.STIK_ID)
			if not built.get("root") is Node3D:
				mount.free()
				return false
			var model: Node3D = built.root
			mount.add_child(model)
			var side := signi(azimuth)
			var crossing := absi(azimuth) == 15
			poses.append({azimuth = azimuth, elevation = elevation,
				heading = side * 90 if crossing else 180, bank = 0 if crossing else side * 30})
	var panel: Node3D = _app.pause_menu._panel
	panel.hide()
	var passed := await _capture_ranges(camera, mount, poses)
	mount.free()
	panel.show()
	if not passed or not _panel_aligned(camera):
		return false
	print("VR_PROBE visibility complete tick=0 poses=", JSON.stringify(poses))
	return true


func _capture_ranges(camera: Camera3D, mount: Node3D, poses: Array[Dictionary]) -> bool:
	const Frames := preload("res://render/frames.gd")
	# Bracket each set with empty views to detect drift in the background.
	for distance in [0, 50, 100, 200, -1]:
		mount.visible = distance > 0
		if mount.visible:
			for i in poses.size():
				var pose := poses[i]
				var ray := Frames.attitude_to_render(deg_to_rad(pose.azimuth), deg_to_rad(pose.elevation), 0.0)
				var attitude := Frames.attitude_to_render(deg_to_rad(pose.azimuth + pose.heading),
					0.0, deg_to_rad(pose.bank))
				var model := mount.get_child(i) as Node3D
				model.transform = Frames.root_transform(attitude, -ray.z * distance, _app.flight._cg_model)
		for frame in 3:
			await RenderingServer.frame_post_draw
		var tag := "range-%d" % distance if distance > 0 else ("before" if distance == 0 else "after")
		if not await EyeCapture.capture(camera, tag) or not _session.sim.paused or _session.sim.tick != 0 \
				or not camera.global_transform.is_equal_approx(mount.global_transform):
			return false
	return true


## CAM-22 inspection arc sampled at 30 Hz. Both cameras see the same stock
## model in the same paused world. Neither camera takes over the other view.
func _moving(camera: Camera3D, mode: String) -> bool:
	const Quality := preload("res://render/skin_quality.gd")
	const Builder := preload("res://render/airplane.gd")
	const Pilot := preload("res://render/pilot_camera.gd")
	if _app.flight.aircraft_id != Builder.STIK_ID or not _session.sim.paused or _session.sim.tick != 0:
		return false
	var factory := Builder.build(Builder.STIK_ID)
	var model: Node3D = factory.get("root")
	if model == null:
		return false
	var models: Array[Node3D] = [model]
	var prefixes := PackedStringArray([""])
	if mode == "silhouette":
		# Suppress one group per copy. Keep the other surfaces, camera and
		# stock covering intact so the uncovered background can be measured.
		var groups := {
			"no-wing-": ["wing_frame_left", "wing_frame_right"],
			"no-tail-": ["stab", "elevator_hinge", "fin", "ventral_fin", "rudder_hinge"],
		}
		for prefix: String in groups:
			var copy := Builder.build(Builder.STIK_ID)
			var visual: Node3D = copy.get("root")
			if visual == null or copy.model_manifest_sha256 != factory.model_manifest_sha256:
				if visual != null:
					visual.free()
				for previous in models:
					previous.free()
				return false
			models.append(visual)
			prefixes.append(prefix)
			for path: String in groups[prefix]:
				var part := visual.get_node_or_null(path) as Node3D
				if part == null or not part.visible:
					push_error("VR_PROBE unavailable silhouette part " + path)
					for previous in models:
						previous.free()
					return false
				part.hide()
		print("VR_PROBE silhouette factory manifest=", factory.model_manifest_sha256, " groups=", JSON.stringify(groups))
	elif mode == "honeybee":
		# Use the delivered paint through the production builder. Never rebind the
		# runway aircraft or allow two inspection models to draw at the same time.
		var painted := Builder.build(Builder.STIK_ID, NAN, {}, "honeybee")
		var alternate: Node3D = painted.get("root")
		if alternate == null or alternate.get_meta("vehicle_paint", "") != "honeybee" \
				or model.get_meta("vehicle_paint", "") != "" \
				or painted.model_manifest_sha256 != factory.model_manifest_sha256:
			model.free()
			if alternate != null:
				alternate.free()
			return false
		models.append(alternate)
		prefixes.append("honeybee-")
		print("VR_PROBE paint pair=factory,honeybee tier=", Quality.level(), " manifest=", factory.model_manifest_sha256)
	var checkpoint := var_to_bytes(_session.sim.checkpoint())
	var original_msaa := root.msaa_3d
	var requested := OS.get_environment("OPENRC_VR_PROBE_MSAA")
	if mode == "silhouette":
		var levels := {"2": Viewport.MSAA_2X, "4": Viewport.MSAA_4X, "8": Viewport.MSAA_8X}
		if not requested.is_empty():
			if not levels.has(requested):
				for visual in models:
					visual.free()
				return false
			root.msaa_3d = levels[requested]
		print("VR_PROBE silhouette_msaa original=", 1 << original_msaa,
			" requested=", requested if not requested.is_empty() else "default", " active=", 1 << root.msaa_3d)
	var desktop := SubViewport.new()
	desktop.size = Vector2i(1920, 1080)
	desktop.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	desktop.msaa_3d = root.msaa_3d
	root.add_child(desktop)
	var pilot := Pilot.create(desktop, _app.flight.field.pilot)
	for visual in models:
		visual.process_mode = Node.PROCESS_MODE_DISABLED
		visual.hide()
		root.add_child(visual)
	var panel: Node3D = _app.pause_menu._panel
	panel.hide()
	var passed := await _roll(camera, pilot, models, prefixes)
	for visual in models:
		visual.free()
	desktop.free()
	if root.msaa_3d != original_msaa:
		root.msaa_3d = original_msaa
		for settle in 4:
			await RenderingServer.frame_post_draw
	panel.show()
	if not passed or not _panel_aligned(camera) or var_to_bytes(_session.sim.checkpoint()) != checkpoint:
		return false
	print("VR_PROBE moving complete tick=0 frames=60")
	return true


func _roll(camera: Camera3D, pilot: Camera3D, models: Array[Node3D], prefixes: PackedStringArray) -> bool:
	const Frames := preload("res://render/frames.gd")
	const Rig := preload("res://render/camera/camera_rig.gd")
	const DesktopCrop := Rect2i(800, 444, 320, 192)
	var head := camera.global_transform
	var rig := Rig.new(pilot, _app.flight._extent.x)
	if not rig.auto_zoom or rig.zoom_law != "constant" or head.origin.distance_to(pilot.global_position) > 0.001:
		push_error("VR_PROBE inconsistent pilot stations or auto-zoom")
		return false
	var eye_size := XRServer.primary_interface.get_render_target_size()
	var eye_crop := Rect2i(roundi(eye_size.x * 0.586) - 160, roundi(eye_size.y * 0.48) - 96, 320, 192)
	print("VR_PROBE roll origin=", eye_crop.position, " desktop=", pilot.get_viewport().size,
		" span=", _app.flight._extent.x)
	for warmup in 4:
		await RenderingServer.frame_post_draw
	if not await EyeCapture.capture(camera, "arc-before", eye_crop):
		return false
	for i in 60:
		var az := deg_to_rad(3.0 + 12.0 * i / 59.0)
		var ray := Frames.attitude_to_render(az, deg_to_rad(2.3), 0.0)
		var target := head * (-ray.z * 100.0)
		var attitude := head.basis * Frames.attitude_to_render(az + PI / 2.0, 0.0, TAU * i / 60.0)
		var transform := Frames.root_transform(attitude, target, _app.flight._cg_model)
		rig.update(target, transform, attitude, 1.0 / 30.0, false, Callable())
		if pilot.unproject_position(target).distance_to(Vector2(960, 540)) > 0.1:
			push_error("VR_PROBE desktop pilot lost the aircraft")
			return false
		# Auto-zoom follows the target. Each desktop frame needs its own empty control.
		await RenderingServer.frame_post_draw
		if not await EyeCapture.capture(pilot, "empty-%02d" % i, DesktopCrop, true):
			return false
		for index in models.size():
			var model := models[index]
			var prefix := prefixes[index]
			model.global_transform = transform
			model.show()
			await RenderingServer.frame_post_draw
			if not await EyeCapture.capture(pilot, prefix + "pilot-%02d" % i, DesktopCrop, true):
				return false
			if not await EyeCapture.capture(camera, prefix + "arc-%02d" % i, eye_crop):
				return false
			model.hide()
			if not camera.global_transform.is_equal_approx(head) or not _session.sim.paused or _session.sim.tick != 0:
				return false
		print("VR_PROBE roll frame=", i, " range=", target.distance_to(head.origin), " fov=", pilot.fov)
	await RenderingServer.frame_post_draw
	return await EyeCapture.capture(camera, "arc-after", eye_crop)
