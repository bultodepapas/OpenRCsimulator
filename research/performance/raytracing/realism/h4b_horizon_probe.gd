## H4b. Move the Stik across the 800 m sector boundary, then leave and return.
extends SceneTree

const PassProbe := preload("res://tests/capture_rt_pass.gd")


# Membership alone cannot establish that a remote hit can be shaded.
# Read the edge bindings for the same publication as the vertical rays.
class TerrainScan extends PassProbe.TopView:
	const Contact := preload("h4b_contact.gd")
	var contact: Contact

	var inspect_bindings := true
	var bindings := {}
	var require_terrain := false
	var rejected := PackedStringArray()

	func _render_callback(kind: int, data: RenderData) -> void:
		if request.is_empty() or not failure.is_empty():
			return
		if not inspect_bindings:
			super._render_callback(kind,data)
			return
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var streams: Array = status.get("material_probe_edges",[])
		if streams.size() != status.material_probe_count:
			failure = "Missing edge publication"
			return
		var ready := PackedByteArray([0])
		for rid: RID in streams:
			ready.append(int(rid.is_valid()))
		var terrain: PackedByteArray = status.get("material_probe_terrain_ready", PackedByteArray())
		if require_terrain and (not status.get("terrain_edges", false) or terrain.size() != streams.size() \
				or status.material_probe_edge_bytes > 16 * 1024 * 1024):
			failure = "Missing current terrain spans or edge cap exceeded"
			return
		bindings[request] = {"ready":ready,"bytes":status.material_probe_edge_bytes,
				"generation":status.material_probe_generation,"lit":status.lit_reflection_only,"terrain":terrain}
		if contact != null and request in ["300","320","7"]:
			contact.capture(kind,data,status,request)
		super._render_callback(kind,data)

	# Pair async rays with the material publication from the same draw.
	func check_scan(key: String, row: Dictionary, expected_missing: int) -> bool:
		if not frames.has(key) or not bindings.has(key):
			failure = "Missing terrain scan " + key
			return false
		var data: Dictionary = frames[key]
		var binding: Dictionary = bindings[key]
		if data.generation != binding.generation or data.instances + 1 != binding.ready.size():
			failure = "Mismatched terrain publication " + key
			return false
		var grid := (data.ids as PackedByteArray).to_int32_array()
		var missing := grid.count(0)
		var unbacked := 0
		var unmapped := 0
		for id: int in grid:
			if id < 0 or id >= binding.ready.size():
				failure = "Invalid instance ID " + key
				return false
			if id > 0 and binding.ready[id] == 0:
				unbacked += 1
			if require_terrain and id > 0 and binding.terrain[id - 1] == 0:
				unmapped += 1
		row.merge({"generation":data.generation,"instances":data.instances,"missing":missing,
				"unbacked":unbacked,"lit_reflection_only":binding.lit,"edge_bytes":binding.bytes})
		if require_terrain:
			row.unmapped = unmapped
			if unbacked > 0 or unmapped > 0:
				if contact == null:
					failure = "Missing geometric span or terrain clipmap " + key
					return false
				# Keep the full comparison, then fail the report.
				rejected.append(key)
		if missing != expected_missing:
			failure = "Unexpected terrain coverage " + key
			return false
		return true


class Crossing extends "res://main.gd":
	func _capture(t: float, c: Dictionary, out: String) -> void:
		if not _scripted or _visual_pose.is_empty() or not is_instance_valid(_ray_tracing) or out.is_empty() \
				or FileAccess.file_exists(out) or OS.get_environment("OPENRC_RT_TERRAIN") != "clipmap":
			get_tree().quit(2)
			return
		var active := OS.get_environment("OPENRC_RT_HORIZON") == "on"
		var report := {"step":"VQ-RTL-H4b","sectors":active,"frames":{}}
		var moving := OS.get_environment("OPENRC_RT_FLY_SEAM") == "1"
		report.require_terrain = OS.get_environment("OPENRC_RT_TERRAIN_EDGES") == "1"
		var scan := TerrainScan.new()
		var inspect := OS.get_environment("OPENRC_RT_CONTACT") == "1"
		if (report.require_terrain or inspect) and not active:
			printerr("The terrain edge trial requires active horizon sectors")
			get_tree().quit(2)
			return
		scan.inspect_bindings = moving or report.require_terrain or inspect
		scan.require_terrain = report.require_terrain
		if inspect:
			scan.contact = TerrainScan.Contact.new()
			RenderingServer.call_on_render_thread(scan.contact.prepare.bind(Vector3(890,0,-50),0x05))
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
			if inspect and x == 800 and not report.has("footing"):
				var pixel := _camera.unproject_position(Vector3(890,0,-50))
				report.footing = {"pixel":[pixel.x,pixel.y],"candidates":TerrainScan.Contact.candidates(get_tree().root)}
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
			# Establish a settled origin once. Every subsequent fixed pose
			# gets a separate first-draw scan before any settling frames.
			var first_key := "first_" + key
			if (report.require_terrain or inspect) and not moving and frame > 0:
				RenderingServer.call_on_render_thread(scan.arm.bind(first_key))
				await RenderingServer.frame_post_draw
				RenderingServer.force_sync()
				if not scan.failure.is_empty():
					break
				if not scan.bindings.has(first_key):
					scan.failure = "Missed first draw " + first_key
					break
				var first_path := out.get_base_dir().path_join(first_key + ".png")
				if get_viewport().get_texture().get_image().save_png(first_path) != OK:
					scan.failure = "Cannot save " + first_key
					break
				report.frames[first_key] = {"x":x,"image":FileAccess.get_sha256(first_path)}
			for draw in 900:
				await RenderingServer.frame_post_draw
				if draw >= 12 and _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
					break
			if not _ray_tracing.owns_aircraft() or _ray_tracing.engine_builds_pending() or not _ray_tracing.cues_settled() or not scan.failure.is_empty():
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
			if (report.require_terrain or inspect) and not moving:
				var expected := 0 if x > 0 else 32768
				if not scan.check_scan(key, report.frames[key], expected):
					break
				if frame > 0:
					if not scan.check_scan(first_key, report.frames[first_key], expected):
						break
					var first_generation: int = report.frames[first_key].generation
					if first_generation <= report.frames[str(frame - 1)].generation or first_generation >= data.generation:
						scan.failure = "Stale teleport scan " + first_key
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
				if not scan.check_scan(key, report.frames[key], 0 if active else initial):
					break
				var current: int = report.frames[key].generation
				if generation > 0 and current != generation + 1:
					scan.failure = "Stale moving scan " + key
					break
				generation = current
		if inspect:
			RenderingServer.force_sync()
			report.contact = {}
			for key: String in (["300","320"] if moving else ["7"]):
				if scan.failure.is_empty() and scan.contact.failure.is_empty():
					report.contact[key] = scan.contact.summarize(key,report.frames[key].generation,
							report.footing.candidates,report.require_terrain)
			if not scan.contact.failure.is_empty():
				scan.failure += " " + scan.contact.failure
			RenderingServer.call_on_render_thread(scan.contact.release)
		_camera.compositor = previous
		RenderingServer.call_on_render_thread(scan.release)
		RenderingServer.force_sync()
		if not scan.rejected.is_empty():
			report.rejected = Array(scan.rejected)
			if scan.failure.is_empty():
				scan.failure = "Missing geometric span or terrain clipmap " + scan.rejected[0]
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
