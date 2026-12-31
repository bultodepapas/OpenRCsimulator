## Run the external flight test with the Linux or Windows editor and a Windows VR pack.
extends "../../app/tests/probe_vr_runtime.gd"


var _check_pass_flight := false
var _visible_in_flight := false


func _initialize() -> void:
	# An editor running with --main-pack is outside the kit directory.
	var folder := (get_script() as Script).resource_path.get_base_dir().path_join("../../app/native/vr_exit").simplify_path()
	var config := ConfigFile.new()
	if OS.get_name() == "Windows":
		const Bridge := preload("res://app_state/vr_exit.gd")
		var library := OS.get_environment("OPENRC_VR_PROBE_BRIDGE")
		var pin := Bridge.DIRECTORY + "openrc_vr_exit.dll.sha256"
		if not Bridge.matches_pin(library, FileAccess.get_file_as_string(pin)) or config.load(Bridge.DESCRIPTOR) != OK:
			_fail("Missing or mismatched Windows exit helper")
			return
		config.set_value("libraries", "windows.x86_64", library)
	else:
		if config.load(folder.path_join("vr_exit.gdextension")) != OK:
			_fail("Missing Linux exit helper descriptor")
			return
		config.set_value("libraries", "linux.x86_64", folder.path_join("libopenrc_vr_exit.so"))
	var descriptor := "user://vr_exit.gdextension"
	if config.save(descriptor) != OK or GDExtensionManager.load_extension(descriptor) != GDExtensionManager.LOAD_STATUS_OK:
		_fail("Could not load exit helper for the packed flight")
		return
	super._initialize()


## X-PERC-9.3c. Compare fixed, life-size visuals at the same angles in both
## eyes. The HMD supplies the view. The flight and its aircraft stay untouched.
func _exercise_motion(camera: Camera3D) -> bool:
	var mode := OS.get_environment("OPENRC_VR_VISIBILITY")
	if mode == "1":
		if not await _visibility(camera):
			return false
	elif mode in ["spotter-pass", "spotter-timing"]:
		if not await _spotter_pass(camera, mode == "spotter-timing"):
			return false
	elif mode == "spotter":
		if not await _spotter(camera):
			return false
	elif mode in ["moving", "honeybee", "silhouette"]:
		if not await _moving(camera, mode):
			return false
	if not await super._exercise_motion(camera):
		return false
	if mode == "spotter-pass":
		_app.pause_menu._spotter_button.pressed.emit()
		if _app.flight._vr_spotter == null or _app.flight._vr_spotter.shown:
			return false
		_check_pass_flight = true
	return true


func _stepped(tick: int, t: float, state: PackedFloat64Array, loads: PackedFloat64Array,
		inputs: PackedFloat64Array, aux: PackedFloat64Array) -> void:
	super._stepped(tick, t, state, loads, inputs, aux)
	if not _check_pass_flight or tick % 60 != 0:
		return
	var spotter: Node = _app.flight._vr_spotter
	var live := tick < FlightCard.TICKS
	if spotter == null:
		_fail("Packaged spotting screen was removed during flight")
		return
	# The live aircraft can also cross the screen during the scripted takeoff.
	var expected := live and not bool(spotter._occluded)
	if spotter.shown != expected or spotter.screen.is_visible_in_tree() != expected \
			or (spotter._viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED) != expected:
		_fail("Packaged spotting screen did not follow flight and pause")
		return
	if live:
		_visible_in_flight = _visible_in_flight or spotter.shown
		print("VR_PROBE pass flight tick=", tick, " shown=", spotter.shown)
	elif not _visible_in_flight:
		_fail("Packaged spotting screen never appeared in flight")
	else:
		print("VR_PROBE pass flight suspended tick=", tick)


## Load the current display helper alongside an older pinned game pack.
## The session and menu integration are exercised by the source tests.
func _spotter(camera: Camera3D) -> bool:
	const Builder := preload("res://render/airplane.gd")
	const Frames := preload("res://render/frames.gd")
	var folder := (get_script() as Script).resource_path.get_base_dir()
	var helper: GDScript = load(folder.path_join("../../app/render/camera/vr_spotter.gd").simplify_path())
	if helper == null or not _session.sim.paused or _session.sim.tick != 0:
		return false
	var checkpoint := var_to_bytes(_session.sim.checkpoint())
	var head := camera.global_transform
	var flight: Node = _app.flight
	var station: Node3D = flight.vr_view
	var model: Node3D = Builder.build(Builder.STIK_ID).root
	model.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(model)
	model.hide()
	var panel: Node3D = _app.pause_menu._panel
	panel.hide()
	var az := deg_to_rad(9.0)
	var ray := Frames.attitude_to_render(az, deg_to_rad(2.3), 0.0)
	var target := head * (-ray.z * 100.0)
	var spotter: Node = helper.new(station.global_transform, flight._sun)
	station.add_child(spotter)
	var banks := [0, 6, 90, 174, 180, 186, 270, 354]
	var passed := true
	for enabled in [false, true]:
		spotter.update(camera, target, flight._extent.x, model, enabled)
		var prefix := "spot-on-" if enabled else "spot-off-"
		for bank: int in [-1] + banks:
			model.visible = bank >= 0
			var attitude := head.basis * Frames.attitude_to_render(az + PI / 2.0, 0.0, deg_to_rad(bank))
			model.global_transform = Frames.root_transform(attitude, target, flight._cg_model)
			for settle in 4:
				await RenderingServer.frame_post_draw
			if not await EyeCapture.capture(camera, prefix + ("empty" if bank < 0 else str(bank))) \
					or not camera.global_transform.is_equal_approx(head) or not _session.sim.paused:
				passed = false
				break
		if not passed:
			break
	spotter.free()
	model.free()
	panel.show()
	if not passed or not _panel_aligned(camera) or var_to_bytes(_session.sim.checkpoint()) != checkpoint:
		return false
	print("VR_PROBE spotter complete tick=0 banks=", JSON.stringify(banks))
	return true


## Sample the packaged screen, with the physics clock held. The turn follows
## a 25 m radius arc. The close pass deliberately crosses the screen.
func _spotter_pass(camera: Camera3D, timing: bool) -> bool:
	const Builder := preload("res://render/airplane.gd")
	var flight: Node = _app.flight
	if not flight.has_method("set_vr_spotter") or flight._vr_spotter != null \
			or not _session.sim.paused or _session.sim.tick != 0 or flight.aircraft_id != Builder.STIK_ID:
		return false
	var checkpoint := var_to_bytes(_session.sim.checkpoint())
	var head := camera.global_transform
	var model: Node3D = Builder.build(Builder.STIK_ID).root
	model.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(model)
	var panel: Node3D = _app.pause_menu._panel
	panel.hide()
	# The regular presentation loop hides this screen on pause. Yield
	# ownership of the display to the test visual only for the held poses.
	var processing := flight.is_processing()
	flight.set_process(false)
	var passed := true
	if timing:
		passed = await _time_spotter(camera, head, model)
	else:
		for enabled in [false, true]:
			if enabled:
				_app.pause_menu._spotter_button.pressed.emit()
			if (flight._vr_spotter != null) != enabled or not await _sample_pass(camera, head, model, enabled):
				passed = false
				break
	if flight._vr_spotter != null:
		_app.pause_menu._spotter_button.pressed.emit()
	flight.set_process(processing)
	model.free()
	panel.show()
	if not passed or flight._vr_spotter != null or not _panel_aligned(camera) \
			or var_to_bytes(_session.sim.checkpoint()) != checkpoint:
		return false
	print("VR_PROBE pass complete tick=0")
	return true


## Exclusive Windows run. No screenshot, readback or logging inside the
## sample loop. The close-pass endpoints exercise the real visibility guard.
func _time_spotter(camera: Camera3D, head: Transform3D, model: Node3D) -> bool:
	const Frames := preload("res://render/frames.gd")
	var flight: Node = _app.flight
	var results := []
	var attitude := head.basis * Frames.attitude_to_render(PI / 2, 0.0, 0.0)
	for mode: String in ["off", "visible", "hidden", "hidden", "visible", "off"]:
		var enabled := mode != "off"
		if enabled != (flight._vr_spotter != null):
			_app.pause_menu._spotter_button.pressed.emit()
		var screen: Node = flight._vr_spotter
		if enabled != (screen != null):
			return false
		var target := head * Vector3(3.2 if mode == "hidden" else -2.0, -1.45, -8.0)
		model.global_transform = Frames.root_transform(attitude, target, flight._cg_model)
		var samples := PackedInt64Array()
		var last := 0
		for frame in 120:
			if enabled:
				screen.update(camera, target, flight._extent.x, model, true)
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			if frame >= 30:
				samples.append(now - last)
			last = now
			if not _session.sim.paused or not _app._vr_pilot.menu_focused() or not camera.global_transform.is_equal_approx(head):
				return false
			if enabled and (screen.shown != (mode == "visible") or screen.screen.visible != screen.shown \
					or (screen._viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED) != screen.shown):
				return false
		results.append({
			"mode": mode, "frame_us": Array(samples),
			"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		})
	print("VR_PROBE timing ", JSON.stringify(results))
	return true


func _sample_pass(camera: Camera3D, head: Transform3D, model: Node3D, enabled: bool) -> bool:
	const Frames := preload("res://render/frames.gd")
	var flight: Node = _app.flight
	var screen: Node = flight._vr_spotter
	var prefix := "pass-on-" if enabled else "pass-off-"
	if enabled:
		var corners := []
		for sign_xy in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var edge: Vector2 = screen.screen.mesh.size * sign_xy * 0.5
			var point: Vector3 = head.affine_inverse() * (screen.screen.global_transform * Vector3(edge.x, edge.y, 0))
			corners.append([point.x, point.y, point.z])
		print("VR_PROBE pass corners=", JSON.stringify(corners))
	for i in range(-1, 35):
		var angle := deg_to_rad(5.0 * i) if i >= 0 and i <= 12 else 0.0
		var pos := Vector3(25.0 * sin(angle), 7.0, -100.0 + 25.0 * (1.0 - cos(angle)))
		var attitude := Frames.attitude_to_render(PI / 2 + angle, 0.0, deg_to_rad(30.0))
		var tag := "turn-%02d" % i
		if i < 0 or i == 34:
			tag = "before" if i < 0 else "after"
		elif i >= 13:
			pos = Vector3(-2.0 + 0.4 * (i - 13), -1.45, -8.0)
			attitude = Frames.attitude_to_render(PI / 2, 0.0, 0.0)
			tag = "low-%02d" % (i - 13)
		model.visible = i >= 0 and i < 34
		var target := head * pos
		model.global_transform = Frames.root_transform(head.basis * attitude, target, flight._cg_model)
		if enabled:
			screen.update(camera, target, flight._extent.x, model, true)
			# The close-up camera follows the target. Match its background at
			# this pose so a changing sky cannot stand in for the aircraft.
			if model.visible and screen.shown:
				model.hide()
				for settle in 4:
					await RenderingServer.frame_post_draw
				if not await EyeCapture.capture(camera, "pass-empty-" + tag):
					return false
				model.show()
		for settle in 5:
			await RenderingServer.frame_post_draw
		var shown: bool = enabled and screen.shown
		if enabled and (screen.screen.is_visible_in_tree() != shown \
				or (screen._viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED) != shown):
			return false
		var sample := {
			"tag": prefix + tag, "shown": shown, "position": [pos.x, pos.y, pos.z],
			"draws": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			"primitives": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		}
		print("VR_PROBE pass sample=", JSON.stringify(sample))
		if not await EyeCapture.capture(camera, prefix + tag) or not camera.global_transform.is_equal_approx(head) \
				or not _session.sim.paused or _session.sim.tick != 0:
			return false
	return true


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
	var right_crop := eye_crop
	# The Windows simulator has asymmetric frusta. Centre each crop on the
	# middle of the same roll without changing either camera or projection.
	if OS.get_name() == "Windows":
		var projections := XRServer.primary_interface.get_camera_projections(&"head", eye_size.aspect(), camera.near, camera.far)
		for eye in 2:
			var clip: Vector4 = projections[eye] * Vector4(tan(deg_to_rad(9.0)), tan(deg_to_rad(2.3)), -1, 1)
			var center := Vector2(1.0 + clip.x / clip.w, 1.0 - clip.y / clip.w) * Vector2(eye_size) * 0.5
			var origin := Vector2i(center.round()) - eye_crop.size / 2
			if eye == 0:
				eye_crop.position = origin
			else:
				right_crop.position = origin
		print("VR_PROBE roll right_origin=", right_crop.position)
	print("VR_PROBE roll origin=", eye_crop.position, " desktop=", pilot.get_viewport().size,
		" span=", _app.flight._extent.x)
	for warmup in 4:
		await RenderingServer.frame_post_draw
	if not await EyeCapture.capture(camera, "arc-before", eye_crop, false, right_crop):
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
			if not await EyeCapture.capture(camera, prefix + "arc-%02d" % i, eye_crop, false, right_crop):
				return false
			model.hide()
			if not camera.global_transform.is_equal_approx(head) or not _session.sim.paused or _session.sim.tick != 0:
				return false
		print("VR_PROBE roll frame=", i, " range=", target.distance_to(head.origin), " fov=", pilot.fov)
	await RenderingServer.frame_post_draw
	return await EyeCapture.capture(camera, "arc-after", eye_crop, false, right_crop)
