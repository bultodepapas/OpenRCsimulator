## B.2/B.3. Accepted Mustang flight with a fixed observation camera and a real gear command.
## Do not use --capture. It has a different gear presentation path.
extends SceneTree

const Settings := preload("res://render/shadow_settings.gd")
const Casters := preload("res://render/ray_tracing/engine_scene.gd")
const ProjectedMask := preload("res://render/projected_shadow.gd")
const LAST := 1928
const PHOTOS := [0, 4, 196, 480, 720, 964, 968, 1444, 1700, 1836, LAST]


class Flight extends "res://main.gd":
	var watching := false
	var angle := 0.0

	func sticks() -> Dictionary:
		var tick: int = session.sim.tick
		return {roll = 0.65 if tick >= 1700 else 0.0, pitch = 0.025 if tick < 740 else 0.073,
			yaw = 0.0, throttle = 0.0}

	func present() -> void:
		_flush_presentation_observers()
		_camera_dt = 4.0 * session.sim.dt()
		_t = session.sim.time()
		var pose := _pose_of(session.sim.state)
		_render_pose(pose, session.surfaces(), angle, true)
		World.update(_env, _t, _render_wind(_t), pose.pos, _camera, not _trace_carried_lights())
		_update_aircraft_lights(_t)
		_present_ambient(true)

	# Frame the aircraft and the ground before the normal (single) shadow update.
	func _update_aircraft_shadow(pose: Dictionary, snapshot_lighting: bool) -> void:
		if watching:
			var plane: Vector3 = pose.pos
			var sun := _sun.global_basis.z.normalized()
			var height := plane.y - _ground_height(plane.x, plane.z)
			var target := plane - sun * (height * 0.5 / sun.y)
			_camera.fov = 47.0
			_camera.look_at_from_position(target + Vector3(0.35, 0.32, 1.10) * (2.55 + height), target)
		super(pose, snapshot_lighting)


var _full := false
var _projected := false
var _folder := ""
var _report := {"errors": [], "frames": {}, "draws": 0, "projected_draws": 0, "peak_shift_m": 0.0}
var _states := HashingContext.new()
var _poses := HashingContext.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var path := ""
	for arg in args:
		if arg.begins_with("--out="):
			path = arg.trim_prefix("--out=")
	_full = "--rt=full" in args
	_projected = OS.get_environment("OPENRC_B23_PROJECTED") == "1"
	if path.is_empty() or FileAccess.file_exists(path) or not RenderingServer.has_method(&"openrc_rt_get_status") \
			or "--capture" in args or _full == ("--rt=off" in args) or (_projected and _full):
		quit(2)
		return
	_folder = path.get_base_dir()
	if _projected:
		Settings.apply({"shadow_technique": "projected", "shadow_aircraft_cue": "sun"})
	var flight := Flight.new()
	flight.set_user_args(args)
	flight.external_controller_selection = true
	root.add_child(flight)
	if not flight.startup_complete:
		await flight.startup_finished
	if not flight.startup_error.is_empty() or not is_instance_valid(flight._retractable_gear_motion) \
			or is_instance_valid(flight._ray_tracing) != _full or _projected == Settings.native_enabled() or not Settings.projected_enabled() \
			or root.size != Vector2i(1920, 1080) or root.msaa_3d != Viewport.MSAA_4X or root.scaling_3d_scale != 1.0:
		printerr("B.23 setup ", flight.startup_error, " ", flight._retractable_gear_motion, " ",
			flight._ray_tracing, " ", Settings.effective(), " ", root.size, " ", root.msaa_3d)
		quit(2)
		return
	_report.merge({"args": args, "full": _full, "projected": _projected, "shadow": Settings.effective(),
		"device": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"editor": FileAccess.get_sha256(OS.get_executable_path()), "backend": flight.session.stage_backend_identity(),
		"lighting": flight.lighting_config})
	await _fly(flight)
	var old := weakref(flight) as WeakRef
	flight.queue_free()
	for draw in 6:
		await RenderingServer.frame_post_draw
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	if old.get_ref() != null or status.active or status.enabled or status.tlas_instances or status.pending_builds:
		_report.errors.append("Scene retained on teardown")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	_report.complete = _report.errors.is_empty() and _report.draws == LAST / 4 + 1
	file.store_string(JSON.stringify(_report, "\t") + "\n")
	file.close()
	print("B.23 ", _report.draws, " draws, errors ", _report.errors)
	quit(0 if _report.complete else 1)


func _fly(f: Flight) -> void:
	var session := f.session
	var sim: Node = session.sim
	f.set_process(false)
	session.set_physics_process(false)
	sim.set_physics_process(false)
	session.input_enabled = true
	session.read_raw = f.sticks
	session.set_start_altitude(1.5)
	session.reset()
	f.watching = true
	_states.start(HashingContext.HASH_SHA256)
	_poses.start(HashingContext.HASH_SHA256)
	if session.effective_rate_profile() != "full" or session.gear_state().status != "up" or not session.set_gear_down(true):
		_report.errors.append("Expected full rates and a stowed, operable gear")
		return
	await _settle(f)
	for tick in LAST + 1:
		if tick:
			session._physics_process(sim.dt())
			sim.step()
			f.angle = fposmod(f.angle + TAU * (sim.aux[0] / 60.0) * sim.dt(), TAU)
		if sim.tick != tick or sim.paused or not session.holds.is_empty() or not session.crash.is_empty() \
				or not sim.fault_reason.is_empty() or not session.prop_strike.is_empty():
			_report.errors.append("Interrupted at tick %d, got %d" % [tick, sim.tick])
			return
		_states.update(var_to_bytes([sim.inputs, sim.state, sim.aux, sim.continuous, sim.modes, sim.last_loads]))
		if tick % 4 != 0:
			continue
		f.present()
		await RenderingServer.frame_post_draw
		var rig: Dictionary = f._airplane.gear_rig
		var pivots := [rig.tail]
		for leg: Dictionary in rig.mains.values():
			pivots.append(leg.pivot)
		_poses.update(var_to_bytes([f._airplane.root.global_transform, f._camera.global_transform, f._camera.fov,
			f._sun.global_transform, f._t, f.angle, pivots[0].transform, pivots[1].transform, pivots[2].transform]))
		_report.draws += 1
		if _projected:
			_check_projection(f, pivots, tick)
		if tick in PHOTOS:
			_photo(f, str(tick), _full)
		if not _report.errors.is_empty():
			return
		if tick == 964 and (session.gear_state().status != "down" or not session.set_gear_down(false)):
			_report.errors.append("Retraction refused")
			return
	_report.states = _states.finish().hex_encode()
	_report.poses = _poses.finish().hex_encode()
	if session.gear_state().status != "up" or absf(_report.frames[str(LAST)].bank) < 40.0:
		_report.errors.append("Missing terminal bank or stow")
	if _full:
		f._ray_tracing.yield_ownership()
		await _first(f, "yield")
		f._ray_tracing.resume()
		await _first(f, "resume")
		await _settle(f)
		_photo(f, "reacquired", true)
		# Exercise the controller teardown, not a driver or BLAS fault.
		f._ray_tracing._fail("B.3 controller injection")
		await _first(f, "failure")
		await _settle(f, true)
		_photo(f, "fallback", false)


func _first(f: Flight, key: String) -> void:
	f.present()
	await RenderingServer.frame_post_draw
	_photo(f, key, false, key == "resume")


func _settle(f: Flight, failed := false) -> void:
	for draw in 300:
		f.present()
		await RenderingServer.frame_post_draw
		if draw >= 12 and (not _full or failed or (f._ray_tracing.owns_aircraft() \
				and not f._ray_tracing.engine_builds_pending() and f._ray_tracing.cues_settled())):
			return
	_report.errors.append("Unsettled tracing")


func _check_projection(f: Flight, pivots: Array, tick: int) -> void:
	var projector := f._shadow.get_node_or_null("ProjectedShadow")
	var found := 0
	if projector != null and projector.receiver.is_visible_in_tree() and projector._last_signature.size() == 3:
		var signature: Array = projector._last_signature
		var direction: Vector3 = projector._last_request[1]
		var blur := clampf(0.018 + maxf(projector._last_request[0], 0.0) * 0.0093, 0.018, 0.45)
		var tolerance: float = projector.reuse_tolerance(blur, signature[2].size.x)
		for i in projector._parts.size():
			var part: Dictionary = projector._parts[i]
			if part.node in pivots and i < projector._drawn_parts.size() and projector._drawn_part_visibility[i]:
				var shift := ProjectedMask.max_shift(part.bounds, signature[0], signature[1],
					projector.source.global_basis, direction, projector._drawn_parts[i], projector._part_pose(part))
				_report.peak_shift_m = maxf(_report.peak_shift_m, shift)
				if shift <= tolerance:
					found += 1
	if found != 3:
		_report.errors.append("Projected pivots %d at tick %d" % [found, tick])
	else:
		_report.projected_draws += 1


func _photo(f: Flight, key: String, expect_full: bool, transitioning := false) -> void:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var meshes := Casters.aircraft_casters(f._airplane.root)
	var nose := ["cowl_band", "anti_glare", "spinner"]
	var traced := 0
	var raster := []
	for mesh in meshes:
		if mesh.is_visible_in_tree():
			nose.erase(String(mesh.name))
		if RenderingServer.call(Casters.IS_TRACED, mesh.get_instance()):
			traced += 1
		elif mesh.is_visible_in_tree():
			raster.append(str(f._airplane.root.get_path_to(mesh)))
	var owns: bool = _full and f._ray_tracing.owns_aircraft()
	var cue := (f._shadow.material_override as StandardMaterial3D).albedo_color.a if f._shadow.visible else 0.0
	var path := _folder.path_join(key + ".png")
	var saved := not FileAccess.file_exists(path) and root.get_texture().get_image().save_png(path) == OK
	var samples := [status.samples, status.ambient_samples, status.specular_samples]
	_report.frames[key] = {"tick": f.session.sim.tick, "gear": f.session.gear_state(),
		"bank": rad_to_deg(asin(f._last_render_pose.basis.x.y)), "position": str(f._last_render_pose.pos),
		"active": status.active, "owns": owns, "traced": traced, "candidates": meshes.size(), "cue": cue,
		"visible_untraced": raster, "pending": status.pending_builds, "rays": samples, "sha256": FileAccess.get_sha256(path) if saved else ""}
	if not saved or not nose.is_empty() or (not _projected and cue > 0.0):
		_report.errors.append("Capture, nose casters or duplicate cue at " + key)
	if not transitioning and (owns != expect_full or status.active != expect_full):
		_report.errors.append("Wrong owner at " + key)
	if status.active:
		if samples != [16, 4, 1] or (not transitioning and (not traced or not raster.is_empty() or status.pending_builds)):
			_report.errors.append("Incomplete Full at " + key)
	elif traced:
		_report.errors.append("Stale tracing at " + key)
