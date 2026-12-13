## H4b. Move the Stik across the 800 m sector boundary, then leave and return.
extends SceneTree

const PassProbe := preload("res://tests/capture_rt_pass.gd")


class Crossing extends "res://main.gd":
	func _capture(t: float, c: Dictionary, out: String) -> void:
		if not _scripted or _visual_pose.is_empty() or not is_instance_valid(_ray_tracing) or out.is_empty() \
				or FileAccess.file_exists(out) or OS.get_environment("OPENRC_RT_TERRAIN") != "clipmap":
			get_tree().quit(2)
			return
		var active := OS.get_environment("OPENRC_RT_HORIZON") == "on"
		var report := {"step":"VQ-RTL-H4b","sectors":active,"frames":{}}
		var scan := PassProbe.TopView.new()
		var previous := _camera.compositor
		var stack := Compositor.new()
		stack.compositor_effects = [scan]
		if previous != null:
			stack.compositor_effects = previous.compositor_effects + stack.compositor_effects
		_camera.compositor = stack
		# The fixed scan straddles the two adjacent sector meshes and the near disc.
		RenderingServer.call_on_render_thread(scan.prepare.bind(Vector3(800,0,0),0x04))
		_t = t
		var initial := 0
		var frame := 0
		for x: int in [0,795,799,800,801,805,0,800]:
			var key := str(frame)
			var pose := _visual_pose.duplicate()
			pose.pos = Vector3(x,3.5,0)
			pose.basis = Frames.attitude_to_render(PI*0.5,0.0,deg_to_rad(35.0))
			_render_pose(pose,c,0.0)
			_camera.look_at_from_position(pose.pos + Vector3(-4,1.5,3),pose.pos,Vector3.UP)
			World.update(_env,t,_render_wind(t),pose.pos,_camera,not _trace_carried_lights())
			_update_aircraft_lights(t)
			_present_ambient(true)
			for draw in 900:
				await RenderingServer.frame_post_draw
				if draw >= 12 and _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
					break
			if not _ray_tracing.owns_aircraft() or not scan.failure.is_empty():
				scan.failure += " Unsettled RT"
				break
			RenderingServer.call_on_render_thread(scan.arm.bind(key))
			for draw in 32:
				await RenderingServer.frame_post_draw
				RenderingServer.force_sync()
				if scan.frames.has(key) or not scan.failure.is_empty():
					break
			if not scan.frames.has(key):
				scan.failure += " Missing scan "+key
				break
			var data: Dictionary = scan.frames[key]
			var ids := (data.ids as PackedByteArray).to_int32_array()
			var missing := ids.count(0)
			var image := get_viewport().get_texture().get_image()
			var path := out.get_base_dir().path_join(key+".png")
			if image.save_png(path) != OK:
				scan.failure = "Cannot save image"
				break
			report.frames[key] = {"x":x,"missing":missing,"instances":data.instances,
					"generation":data.generation,"image":FileAccess.get_sha256(path)}
			if frame == 0:
				initial = missing
			if initial <= 0 or missing != (0 if active and x > 0 else initial):
				scan.failure = "Unexpected mask "+key
				break
			frame += 1
		_camera.compositor = previous
		RenderingServer.call_on_render_thread(scan.release)
		RenderingServer.force_sync()
		report.failure = scan.failure
		var file := FileAccess.open(out,FileAccess.WRITE)
		if file == null:
			get_tree().quit(2)
			return
		file.store_string(JSON.stringify(report,"  ")+"\n")
		file.close()
		print("H4b ",report.failure)
		get_tree().quit(0 if frame == 8 and scan.failure.is_empty() else 1)


func _initialize() -> void:
	root.add_child.call_deferred(Crossing.new())
