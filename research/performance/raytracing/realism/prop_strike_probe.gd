## VQ-RT-E4. Switch the real Stik's propeller presentation while the simulation is held.
extends SceneTree


class Strike extends "res://main.gd":
	const Casters := preload("res://render/ray_tracing/engine_scene.gd")
	const Break := preload("res://render/crash/prop_break.gd")

	func _owner(mesh: MeshInstance3D) -> String:
		var traced: bool = RenderingServer.call(Casters.IS_TRACED, mesh.get_instance())
		if not mesh.is_visible_in_tree():
			return "stale" if traced else "hidden"
		if traced:
			return "integrated"
		return "missing" if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else "raster"

	func _capture(t: float, c: Dictionary, out: String) -> void:
		var blur := get_node_or_null("PropellerBlur") as PropellerBlur
		if not _scripted or _visual_pose.is_empty() or not is_instance_valid(_ray_tracing) or blur == null \
				or _user_args().get("aircraft") != "jensen-das-ugly-stik-60" or get_viewport().size != Vector2i(1920, 1080) \
				or get_viewport().msaa_3d != Viewport.MSAA_4X or out.is_empty() or FileAccess.file_exists(out):
			printerr("Expected a scripted Stik with Full, 4x MSAA and a fresh output")
			get_tree().quit(2)
			return
		var rotor: Node3D = _airplane.propeller
		var blades := rotor.get_node("propeller_blades") as MeshInstance3D
		var stubs := rotor.get_node("propeller_stubs") as MeshInstance3D
		blur.set_process(false)
		blur.update(0.0)
		_t = t
		var pose := _visual_pose.duplicate()
		_render_pose(pose, c, 0.0)
		var centre := rotor.global_position
		_camera.look_at_from_position(centre + rotor.global_basis.orthonormalized() * Vector3(0.55, 0.32, -0.9), centre)
		_camera.fov = 35.0
		World.update(_env, t, _render_wind(t), pose.pos, _camera, not _trace_carried_lights())
		_update_aircraft_lights(t)
		_present_ambient(true)
		for draw in 900:
			await RenderingServer.frame_post_draw
			if draw > 60 and _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending():
				break
		var report := {"step": "E.4", "frames": {}, "ok": true}
		var records := []
		for state in ["parked", "blur", "strike", "reset"]:
			if state == "strike":
				records = Break.break_blades(rotor)
			elif state == "reset":
				Break.restore(records)
			blur.update(6000.0 if state in ["blur", "strike"] else 0.0)
			var check_due: int = _ray_tracing._engine_check_due_ms
			for sample in ["first", "settled"]:
				# This coroutine resumes after drawing. Sample the very next draw before waiting for a build.
				await RenderingServer.frame_post_draw
				if sample == "settled":
					# The aircraft sample is refreshed on the slow health check. Field cues
					# alone say nothing about whether the aircraft has confirmed again.
					for draw in 180:
						if _ray_tracing._engine_check_due_ms != check_due \
								and _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
							break
						await RenderingServer.frame_post_draw
				var status := _ray_tracing_status()
				var owners := [_owner(blades), _owner(stubs)]
				var expected := ["hidden", "hidden"]
				if state != "blur":
					expected[1 if state == "strike" else 0] = "integrated"
				var matched: bool = owners == expected and (sample == "first" \
					or (not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled()))
				if not matched and sample == "first":
					matched = owners.map(func(x: String) -> String: return "integrated" if x == "raster" else x) == expected
				var key: String = state + "_" + sample
				var png := out.get_base_dir().path_join(key + ".png")
				var saved := not FileAccess.file_exists(png) and get_viewport().get_texture().get_image().save_png(png) == OK
				var confirmed: bool = status.get("owns_aircraft", false)
				var settled: bool = confirmed and _ray_tracing._engine_check_due_ms != check_due
				if not (saved and matched and status.get("engine_owns_casters") and (sample == "first" or settled)) or session.sim.tick != 0:
					report.ok = false
				report.frames[key] = {"blades": owners[0], "stubs": owners[1], "sha256": FileAccess.get_sha256(png) if saved else "",
					"confirmed": confirmed, "ownership": status.engine_ownership, "tick": session.sim.tick}
		var file := FileAccess.open(out, FileAccess.WRITE)
		if file:
			file.store_string(JSON.stringify(report, "  ") + "\n")
			file.close()
		print("E.4 prop strike ", report.ok)
		get_tree().quit(0 if file and report.ok else 1)


func _initialize() -> void:
	root.add_child.call_deferred(Strike.new())
