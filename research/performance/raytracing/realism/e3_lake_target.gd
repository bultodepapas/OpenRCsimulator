## E.3. Repeat the centre of the L4 sweep with a manual reflection handoff.
## Withdraw only the water ray. This does not simulate device loss.
extends SceneTree


class Sweep extends "res://main.gd":
	const BASE := 3356360
	const LIT := BASE | 32768
	const CLASSES := LIT | 16384
	const REGION := Rect2i(720, 400, 480, 280)
	const Mirror := preload("res://render/lake/lake_planar_reflection.gd")

	var _mirror: Mirror
	var _water: MeshInstance3D
	var _probe: ReflectionProbe
	var _basin: MeshInstance3D
	var _report := {"frames": [], "targets": [], "errors": []}

	func _record(label: String, flags: int, planar: bool, path: String) -> Image:
		await RenderingServer.frame_post_draw
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var material := _water.material_override as ShaderMaterial
		var enabled: Variant = material.get_shader_parameter("planar_reflection_enabled")
		var vp := _mirror.reflect_viewport
		var mask := _mirror.reflect_camera.cull_mask
		var state := LakeReflection.describe(_field_node)
		var image := get_viewport().get_texture().get_image().get_region(REGION)
		var png := path.get_base_dir().path_join(label + ".png")
		var row := {"name": label, "clock": ShaderClock.last_clock, "wind": str(ShaderClock.last_wind),
			"camera": str(_camera.global_transform), "model": str(_airplane.root.global_transform),
			"sun": str(_sun.global_transform), "lake": state, "planar_uniform": enabled,
			"update": vp.render_target_update_mode, "mirror_mask": mask, "basin": _basin.layers,
			"probe_mask": _probe.reflection_mask, "probe_cull": _probe.cull_mask,
			"flags": status.debug_flags, "active": status.active, "lit": status.lit_instances,
			"textured": status.textured_instances, "owns_aircraft": _ray_tracing.owns_aircraft()}
		_report.frames.append(row)
		if image.save_png(png) != OK:
			_report.errors.append(label + " save")
		row.sha256 = FileAccess.get_sha256(png)
		if not status.active or status.debug_flags != (flags | 2 if flags == CLASSES else flags) \
				or status.pending_builds or status.lit_instances <= 0 or status.textured_instances <= 0 \
				or status.specular_samples != 1 or status.specular_range != 100.0 or status.frame_index != 0 \
				or session.sim.tick != 0 or ShaderClock.last_clock != ShaderClock.value(_t) \
				or ShaderClock.last_wind != Vector3.ZERO or _camera.is_position_in_frustum(_visual_pose.pos):
			_report.errors.append(label + " scene")
		var layers := 1 | 8 | Mirror.MARK_RECEIVER_LAYER
		if enabled != planar or state.planar_active_at_report != planar or vp.size != Vector2i(960, 540) \
				or vp.render_target_update_mode != (SubViewport.UPDATE_ALWAYS if planar else SubViewport.UPDATE_DISABLED) \
				or _water.layers != 2 or (_camera.cull_mask & 2) == 0 or _probe.cull_mask != 8 \
				or _probe.reflection_mask != (0 if planar else 2) or (mask & 15) != 1 \
				or _basin.layers != ((layers & ~1) | Mirror.BASIN_LAYER if planar else layers):
			_report.errors.append(label + " ownership")
		if flags != CLASSES:
			for y in image.get_height():
				for x in image.get_width():
					if image.get_pixel(x, y).v <= 3.0 / 255.0:
						_report.errors.append(label + " black pixel")
						return image
		return image

	func _compare(step: int, lit: Image, fallback: Image, classes: Image) -> float:
		# L4 thresholds. Check the aircraft itself, independent of sky or field changes.
		var hits := 0
		var changed := 0
		var total_x := 0
		for y in classes.get_height():
			for x in classes.get_width():
				var pixel := classes.get_pixel(x, y)
				if pixel.r8 <= maxi(pixel.g8, pixel.b8) + 70:
					continue
				hits += 1
				total_x += x
				var delta := lit.get_pixel(x, y) - fallback.get_pixel(x, y)
				if maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b))) > 3.0 / 255.0:
					changed += 1
		var centre := float(total_x) / maxi(hits, 1)
		_report.targets.append({"step": step, "hits": hits, "changed": changed, "centre_x": centre})
		if hits == 0 or changed == 0:
			_report.errors.append("Missing reflected aircraft at step " + str(step))
		return centre

	func _capture(t: float, commands: Dictionary, path: String) -> void:
		var args := _user_args()
		var view := get_viewport()
		if not _scripted or t != 1.5 or args.get("lake_target") not in ["level", "knife_left"] \
				or not is_instance_valid(_ray_tracing) or int(args.get("rt_debug_flags", 0)) != BASE \
				or not Mirror.requested() or FileAccess.file_exists(path) or view.size != Vector2i(1920, 1080) \
				or view.msaa_3d != Viewport.MSAA_4X or view.scaling_3d_scale != 1.0:
			printerr("Expected fixed lake target, High planar and Full at native 1080p")
			get_tree().quit(2)
			return
		_report.editor = FileAccess.get_sha256(OS.get_executable_path())
		_report.arguments = OS.get_cmdline_user_args()
		_report.seed = OS.get_environment("OPENRC_CLUB_PITS_SEED")
		_water = _field_node.get_node("Lake/Water")
		_probe = _field_node.get_node("Lake/Reflection")
		_basin = _field_node.get_node("Lake/Basin")
		var surface := _probe.global_position
		surface.y = _water.global_position.y
		var target := VisualEvidence.lake_target(args.lake_target, surface)
		var previous := -1.0
		for step in [6, 7]:
			_t = t + step / 60.0
			_visual_pose = target.pose.duplicate()
			_visual_pose.pos.x += (step - 6) * 0.5
			_render_pose(_visual_pose, commands, TAU * Commands.prop_rev_per_sec(commands) * _t)
			_camera.fov = 50.0
			_camera.look_at_from_position(target.eye, target.aim, Vector3.UP)
			World.update(_env, _t, _render_wind(_t), _visual_pose.pos, _camera, not _trace_carried_lights())
			_update_aircraft_lights(_t)
			_present_ambient(true)
			if step == 6:
				for frame in 900:
					await RenderingServer.frame_post_draw
					if frame >= 60 and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
						break
					if frame == 899:
						printerr("E.3 lake scene did not settle")
						get_tree().quit(2)
						return
				_mirror = _field_node.get_node("Lake/PlanarReflection")
			_update_aircraft_shadow(_visual_pose, lighting_config.get("mode", "legacy") != "legacy")
			var prefix := str(step) + "-"
			var planar := await _record(prefix + "planar", BASE, true, path)
			_mirror.set_process(false)
			# Exercise the real failure path without moving the camera between
			# draws. Hide layer 2 during the mirror update, then restore it.
			var original_mask := _camera.cull_mask
			_camera.cull_mask &= ~_water.layers
			_mirror._process(0.0)
			_camera.cull_mask = original_mask
			RenderingServer.call(&"openrc_rt_set_debug_flags", LIT)
			var lit := await _record(prefix + "lit", LIT, false, path)
			RenderingServer.call(&"openrc_rt_set_debug_flags", BASE)
			var fallback := await _record(prefix + "probe", BASE, false, path)
			RenderingServer.call(&"openrc_rt_set_debug_flags", LIT)
			var restored := await _record(prefix + "restored", LIT, false, path)
			RenderingServer.call(&"openrc_rt_set_debug_flags", CLASSES)
			var classes := await _record(prefix + "classes", CLASSES, false, path)
			RenderingServer.call(&"openrc_rt_set_debug_flags", BASE)
			_mirror.set_process(true)
			var handback := await _record(prefix + "handback", BASE, true, path)
			if lit.get_data() != restored.get_data() or planar.get_data() != handback.get_data():
				_report.errors.append(prefix + "changed on return")
			var centre := _compare(step, lit, fallback, classes)
			if centre <= previous:
				_report.errors.append("Reflection failed to follow motion")
			previous = centre
		_report.ok = _report.errors.is_empty()
		var output := FileAccess.open(path, FileAccess.WRITE)
		if output == null:
			get_tree().quit(2)
			return
		output.store_string(JSON.stringify(_report) + "\n")
		output.close()
		print("E.3 lake target ", _report.targets, " errors ", _report.errors)
		get_tree().quit(0 if _report.ok else 2)


func _initialize() -> void:
	root.add_child.call_deferred(Sweep.new())
