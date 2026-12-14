## H4b. Move the Stik across the 800 m sector boundary, then leave and return.
extends SceneTree

const PassProbe := preload("res://tests/capture_rt_pass.gd")


# Membership alone cannot establish that a remote hit can be shaded.
# Read the edge bindings for the same publication as the vertical rays.
class TerrainScan extends PassProbe.TopView:
	var bindings := {}

	func _render_callback(kind: int, data: RenderData) -> void:
		if request.is_empty() or not failure.is_empty():
			return
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var streams: Array = status.get("material_probe_edges",[])
		if streams.size() != status.material_probe_count:
			failure = "Missing edge publication"
			return
		var ready := PackedByteArray([0])
		for rid: RID in streams:
			ready.append(int(rid.is_valid()))
		bindings[request] = {"ready":ready,"bytes":status.material_probe_edge_bytes,
				"generation":status.material_probe_generation,"lit":status.lit_reflection_only}
		super._render_callback(kind,data)


class Crossing extends "res://main.gd":
	func _capture(t: float, c: Dictionary, out: String) -> void:
		if not _scripted or _visual_pose.is_empty() or not is_instance_valid(_ray_tracing) or out.is_empty() \
				or FileAccess.file_exists(out) or OS.get_environment("OPENRC_RT_TERRAIN") != "clipmap":
			get_tree().quit(2)
			return
		var active := OS.get_environment("OPENRC_RT_HORIZON") == "on"
		var report := {"step":"VQ-RTL-H4b","sectors":active,"frames":{}}
		var moving := OS.get_environment("OPENRC_RT_FLY_SEAM") == "1"
		var scan := TerrainScan.new() if moving else PassProbe.TopView.new()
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
		var path_x := [0,795,799,800,801,805,0,800]
		if moving:
			path_x = range(500,811) + range(809,499,-1)
			report.moving = true
			report.pending = []
		for x: int in path_x:
			var key := str(frame)
			var pose := _visual_pose.duplicate()
			pose.pos = Vector3(x,3.5,0)
			pose.basis = Frames.attitude_to_render(PI*0.5,0.0,deg_to_rad(35.0))
			_render_pose(pose,c,0.0)
			_camera.look_at_from_position(pose.pos + Vector3(-4,1.5,3),pose.pos,Vector3.UP)
			World.update(_env,t,_render_wind(t),pose.pos,_camera,not _trace_carried_lights())
			_update_aircraft_lights(t)
			_present_ambient(true)
			if moving and frame != 0:
				if x >= 700:
					RenderingServer.call_on_render_thread(scan.arm.bind(key))
				await RenderingServer.frame_post_draw
				if _ray_tracing.engine_builds_pending():
					report.pending.append(frame)
				if not scan.failure.is_empty():
					break
				var row := {"x":x,"image":""}
				if x in [700,795,799,800,801,805,810]:
					var first := get_viewport().get_texture().get_image()
					var target := out.get_base_dir().path_join(key+".png")
					if first.save_png(target) != OK:
						scan.failure = "Cannot save moving pose"
						break
					row.image = FileAccess.get_sha256(target)
				report.frames[key] = row
				frame += 1
				continue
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
			if initial <= 0 or missing != (0 if active and not moving and x > 0 else initial):
				scan.failure = "Unexpected mask "+key
				break
			frame += 1
		if moving and scan.failure.is_empty():
			# Retire async readbacks without inserting any held poses on the path.
			for draw in 32:
				await RenderingServer.frame_post_draw
				RenderingServer.force_sync()
				if scan.frames.size() == 222 or not scan.failure.is_empty():
					break
			var generation := -1
			for index in range(200,421):
				var key := str(index)
				if not scan.frames.has(key):
					scan.failure = "Missing moving scan " + key
					break
				var data: Dictionary = scan.frames[key]
				var binding: Dictionary = (scan as TerrainScan).bindings[key]
				var grid := (data.ids as PackedByteArray).to_int32_array()
				var missing := grid.count(0)
				var unbacked := 0
				for id: int in grid:
					if id > 0 and binding.ready[id] == 0:
						unbacked += 1
				report.frames[key].merge({"generation":data.generation,"instances":data.instances,"missing":missing,
						"unbacked":unbacked,"lit_reflection_only":binding.lit,"edge_bytes":binding.bytes})
				if data.generation != binding.generation or (generation > 0 and data.generation != generation + 1) \
						or missing != (0 if active else initial):
					scan.failure = "Uncovered or stale terrain " + key
					break
				generation = data.generation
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
		get_tree().quit(0 if frame == path_x.size() and scan.failure.is_empty() else 1)


func _initialize() -> void:
	root.add_child.call_deferred(Crossing.new())
