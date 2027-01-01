## E.4. First rendered shadows after a pose change or an in-process field change.
## The fixture moves the presentation only. Gear and impact physics stay at tick zero.
extends SceneTree

const STIK := "jensen-das-ugly-stik-60"
const MUSTANG := "p51d-mustang-120"


class Pass extends "res://main.gd":
	signal captured
	const Casters := preload("res://render/ray_tracing/engine_scene.gd")
	const Break := preload("res://render/crash/prop_break.gd")
	const STRIP := Vector3(0.0, 0.0, -15.0)
	var report := {"frames": {}, "errors": []}
	var folder: String
	var full: bool
	var stik: bool
	var blur: PropellerBlur
	var broken := []
	var casters: Array[MeshInstance3D]

	func _show(state: String, step: int, commands: Dictionary) -> void:
		_t = 1.5 + step / 60.0
		var toward_sun := _sun.global_basis.z.normalized()
		var pose := _visual_pose.duplicate()
		pose.pos = STRIP + toward_sun * (2.5 / toward_sun.y) + Vector3.RIGHT * (step - 2) * 0.3
		# Put the parked blades across the strip, clear of the fuselage shadow.
		_render_pose(pose, commands, PI / 2.0 if stik else 0.0)
		if stik:
			if state == "strike":
				broken = Break.break_blades(_airplane.propeller)
			elif state == "reset":
				Break.restore(broken)
			blur.update(6000.0 if state in ["blur", "strike"] else 0.0)
		else:
			_airplane._model_builder.call("set_gear", _airplane, {"up": 0.0, "transit": 0.5, "down": 1.0}[state])
		# Look down from below the aircraft so that only its ground shadow can be seen.
		_camera.look_at_from_position(STRIP + Vector3.UP * 2.0, STRIP, Vector3.FORWARD)
		_camera.fov = 70.0 if stik else 89.0
		World.update(_env, _t, _render_wind(_t), pose.pos, _camera, not _trace_carried_lights())
		_update_aircraft_lights(_t)
		_present_ambient(true)
		_cue()

	func _cue() -> void:
		_update_aircraft_shadow(_last_render_pose, lighting_config.get("mode", "legacy") != "legacy")

	func _record(key: String, state: String, settled: bool) -> void:
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var owners := {"traced": [], "raster": [], "hidden": [], "disabled": [], "transparent": []}
		var model: Node3D = _airplane.root
		var parts := []
		for item in model.find_children("*", "MeshInstance3D", true, false):
			var mesh := item as MeshInstance3D
			var path := str(model.get_path_to(mesh))
			var traced: bool = RenderingServer.call(Casters.IS_TRACED, mesh.get_instance())
			var visible_now := mesh.is_visible_in_tree()
			var owner := "disabled"
			if not visible_now:
				owner = "hidden"
			elif traced:
				owner = "traced"
			elif mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				owner = "transparent"
				for surface in mesh.mesh.get_surface_count():
					if Shadow.Projected.surface_casts(mesh, surface):
						owner = "raster"
						break
			owners[owner].append(path)
			if traced and (not visible_now or not full):
				report.errors.append(key + " unexpected trace " + path)
			if settled and visible_now and mesh in casters and owner != ("traced" if full else "raster"):
				report.errors.append(key + " missing caster " + path)
			parts.append([path, mesh.global_transform, visible_now])
		var samples := [status.get("samples"), status.get("ambient_samples"), status.get("specular_samples")]
		var confirmed: bool = full and _ray_tracing.owns_aircraft()
		var cue := (_shadow.material_override as StandardMaterial3D).albedo_color.a if _shadow.visible else 0.0
		var pose := var_to_bytes([_camera.global_transform, _camera.fov, model.global_transform,
			_sun.global_transform, _sun.light_color, _sun.light_energy, ShaderClock.last_clock, ShaderClock.last_wind]).hex_encode()
		var png := folder.path_join(key + ".png")
		var saved := not FileAccess.file_exists(png) and get_viewport().get_texture().get_image().save_png(png) == OK
		report.frames[key] = {"state": state, "draw": Engine.get_frames_drawn(), "pose": pose,
			"parts": Marshalls.raw_to_base64(var_to_bytes(parts)).sha256_text(), "owners": owners,
			"root": str(model.global_transform), "sun": str(_sun.global_basis.z), "clock": ShaderClock.last_clock,
			"active": status.active, "tlas": status.tlas_instances, "pending": status.pending_builds,
			"samples": samples, "confirmed": confirmed, "cue": cue, "sha256": FileAccess.get_sha256(png) if saved else ""}
		if not saved or session.sim.tick != 0 or _t != ShaderClock.last_clock or (confirmed and cue > 0.0):
			report.errors.append(key + " capture, clock or duplicate cue")
		if not full and status.active or full and settled and (not status.active or not confirmed \
				or status.pending_builds or samples != [16, 4, 1] or owners.traced.is_empty()):
			report.errors.append(key + " renderer")
		if stik:
			for leaf in ["propeller_blades", "propeller_stubs"]:
				var node: Node = _airplane.propeller.get_node(leaf)
				var shown := state in ["parked", "reset"] if leaf == "propeller_blades" else state == "strike"
				var path := str(model.get_path_to(node))
				if shown == (path in owners.hidden) or shown and settled and path not in owners["traced" if full else "raster"]:
					report.errors.append(key + " " + leaf)

	func _settle() -> void:
		var due: int = _ray_tracing._engine_check_due_ms if full else 0
		for draw in 900:
			_cue()
			await RenderingServer.frame_post_draw
			if draw >= 12 and (not full or (_ray_tracing._engine_check_due_ms != due and _ray_tracing.owns_aircraft() \
					and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled())):
				_cue()
				await RenderingServer.frame_post_draw
				return
		report.errors.append("Aircraft health check timed out")

	func _capture(_time: float, commands: Dictionary, output: String) -> void:
		var args := _user_args()
		full = args.rt == "full"
		stik = args.aircraft == STIK
		folder = output.get_base_dir().path_join(args.aircraft + "_" + landscape_id)
		blur = get_node_or_null("PropellerBlur") as PropellerBlur
		if not _scripted or _visual_pose.is_empty() or not Atmosphere.HighGraphics.active() or not Atmosphere.engine_shadows \
				or full != is_instance_valid(_ray_tracing) or get_viewport().size != Vector2i(1920, 1080) \
				or get_viewport().msaa_3d != Viewport.MSAA_4X or not _camera.is_current() \
				or (stik and blur == null) or (not stik and _airplane.get("gear_rig", {}).is_empty()) \
				or DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder) != OK:
			printerr("E.4 invalid scene ", args, " ", _airplane.keys())
			get_tree().quit(2)
			return
		if blur != null:
			blur.set_process(false)
			blur.update(0.0)
		_airplane.root.get_node("GroundGearMotion").set_process(false)
		report.field = field.id
		report.field_hash = FileAccess.get_sha256(field_path)
		report.aircraft = args.aircraft
		report.lighting = lighting_config
		casters = Casters.aircraft_casters(_airplane.root)
		var initial := "parked" if stik else ("up" if landscape_id == "club_field" else "down")
		_show(initial, 0 if stik else 2, commands)
		await RenderingServer.frame_post_draw
		_record("entry", initial, false)
		await _settle()
		_record("ready", initial, true)
		# Repeat the four consecutive draws with a health check at each stop.
		var states := ["parked", "blur", "strike", "reset"] if stik else ["up", "transit", "down", "up"]
		for held in [false, true]:
			for i in states.size():
				var state: String = states[i]
				_show(state, i + 1 if stik else 2, commands)
				if held:
					await _settle()
				else:
					await RenderingServer.frame_post_draw
				var key := str(i) + ("_settled" if held else "_first")
				_record(key, state, held)
				var frame: Dictionary = report.frames[key]
				if held:
					var first: Dictionary = report.frames[str(i) + "_first"]
					if first.pose != frame.pose or first.parts != frame.parts or first.sha256 != frame.sha256:
						report.errors.append(key + " first draw differs from settled pose")
				elif i > 0 and frame.draw != report.frames[str(i - 1) + "_first"].draw + 1:
					report.errors.append(key + " missed a draw")
		if not stik and (report.frames["0_first"].sha256 != report.frames["3_first"].sha256 \
				or report.frames["0_first"].sha256 == report.frames["2_first"].sha256):
			report.errors.append("Gear did not change and restore the shadow")
		captured.emit()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var path := ""
	for arg in args:
		if arg.begins_with("--out="):
			path = arg.trim_prefix("--out=")
	if path.is_empty() or FileAccess.file_exists(path) or not RenderingServer.has_method(&"openrc_rt_get_status"):
		quit(2)
		return
	var report := {"scenes": [], "release": [], "errors": [], "args": args,
		"device": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"editor": FileAccess.get_sha256(OS.get_executable_path())}
	for spec in [[STIK, "club_field"], [MUSTANG, "club_field"], [MUSTANG, "green_paradise"]]:
		var flight := Pass.new()
		var request := args.duplicate()
		request.append("--aircraft=" + spec[0])
		request.append("--landscape=" + spec[1])
		flight.set_user_args(request)
		root.add_child(flight)
		await flight.captured
		report.scenes.append(flight.report)
		report.errors.append_array(flight.report.errors)
		print("E.4 scene ", spec, " ", flight.report.errors)
		var old := weakref(flight) as WeakRef
		flight.queue_free()
		for draw in 4:
			await RenderingServer.frame_post_draw
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		report.release.append([old.get_ref() == null, status.enabled, status.active, status.tlas_instances, status.pending_builds, status.surface_table_bytes])
		if old.get_ref() != null or status.enabled or status.active or status.tlas_instances or status.pending_builds or status.surface_table_bytes:
			report.errors.append("Renderer not released after " + str(spec))
	report.ok = report.errors.is_empty()
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(report) + "\n")
		file.close()
	print("E.4 moving shadows ", report.ok, " ", report.errors)
	quit(0 if file and report.ok else 1)
