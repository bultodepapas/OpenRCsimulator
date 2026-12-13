## P2. Present selected accepted Stik poses without running or changing physics.
## Requires the full app, pinned log fixture and research RT editor.
extends SceneTree

const Mirror := preload("l1_reflection_probe.gd")


class Film extends Mirror.LinearRegions:
	const COMPUTE := """#version 450
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0,rgba16f) uniform readonly image2D color_image;
layout(set=0,binding=1,std430) buffer Accumulation { vec4 mean[]; };
layout(push_constant,std430) uniform Params { uvec4 batch; } pc;
void main() {
	ivec2 p = ivec2(gl_GlobalInvocationID.xy);
	int index = p.y * 1920 + p.x;
	vec3 radiance = imageLoad(color_image,p).rgb;
	vec4 x = vec4(radiance,any(isnan(radiance)) || any(isinf(radiance)) ? 0.0 : 1.0);
	if (pc.batch.x != 0u) {
		vec4 previous = mean[index];
		x.rgb = previous.rgb + (x.rgb - previous.rgb) / float(pc.batch.x + 1u);
		x.a = min(x.a,previous.a);
	}
	mean[index] = x;
}
"""
	func _code() -> String:
		return COMPUTE

	func _bytes() -> int:
		return 1920*1080*16

	func _dispatch(list: int) -> void:
		rd.compute_list_dispatch(list,240,135,1)

	func _readback() -> bool:
		return coordinates.decode_u32(0)+1 == coordinates.decode_u32(4)

	func _receive(bytes: PackedByteArray, key: String) -> void:
		if bytes.size() != _bytes():
			failure = "Short HDR readback"
			return
		results[key] = bytes


class Recorded extends "res://main.gd":
	const LogReader := preload("res://tools/flight_log_cli.gd")
	const BATCH := 32
	const ID := "jensen-das-ugly-stik-60"
	var _film := Film.new()
	var _batches := {}
	var _directory := ""
	var _revision := 0
	var _parts: Array[MeshInstance3D] = []

	func _dirty() -> void:
		_revision += 1

	func _watch(resource: Resource) -> void:
		if resource != null and not resource.changed.is_connected(_dirty):
			resource.changed.connect(_dirty)

	func _watch_airframe() -> void:
		for node in _airplane.root.find_children("*","MeshInstance3D",true,false):
			var part := node as MeshInstance3D
			if part.mesh == null:
				continue
			_parts.append(part)
			_watch(part.mesh)
			for surface in part.mesh.get_surface_count():
				_watch(part.get_active_material(surface))
		_watch(_env)

	func _geometry() -> int:
		var signature := []
		for part in _parts:
			if not is_instance_valid(part) or not part.is_inside_tree() or part.mesh == null:
				return -1
			signature.append([part.global_transform,part.is_visible_in_tree(),part.mesh.get_instance_id()])
			for surface in part.mesh.get_surface_count():
				var material := part.get_active_material(surface)
				signature.append(material.get_instance_id() if material != null else 0)
		return signature.hash()

	func _capture(_time: float,_commands: Dictionary,out: String) -> void:
		var log_path := OS.get_environment("OPENRC_RT_POSE_LOG")
		var checked: Dictionary = LogReader.inspect(log_path)
		if not _scripted or not is_instance_valid(_ray_tracing) or out.is_empty() or FileAccess.file_exists(out) \
				or get_viewport().msaa_3d != Viewport.MSAA_4X or _user_args().get("aircraft") != ID or not checked.get("ok",false) or not checked.get("complete",false) \
				or not str(checked.header.metadata.get("aircraft","")).begins_with(ID+" ("):
			printerr("Expected complete Stik log, fresh output and scripted RT capture")
			get_tree().quit(2)
			return
		_directory = out.get_base_dir()
		DirAccess.make_dir_recursive_absolute(_directory)
		var wanted := [checked.first_tick,checked.first_tick+120,checked.footer.final_tick]
		var rows := {}
		var file := FileAccess.open(log_path,FileAccess.READ)
		file.seek(8)
		FlightLog.read_packet(file)
		while file.get_position() < file.get_length():
			var packet := FlightLog.read_packet(file)
			if not packet.ok or packet.value.kind == "footer":
				break
			for row: Dictionary in packet.value.rows:
				if row.tick in wanted:
					rows[row.tick] = row
		file.close()
		if rows.size() != 3:
			get_tree().quit(2)
			return
		_watch_airframe()
		var previous := _camera.compositor
		var stack := Compositor.new()
		stack.compositor_effects = [_film]
		if previous != null:
			stack.compositor_effects = previous.compositor_effects + stack.compositor_effects
		_camera.compositor = stack
		RenderingServer.call_on_render_thread(_film.prepare)
		for tick: int in [wanted[0],wanted[1],wanted[2],wanted[1]]:
			if not _film.failure.is_empty():
				break
			var row: Dictionary = rows[tick]
			var label := str(tick) if not _batches.has(str(tick)+"a") else "return"
			_t = tick * float(checked.header.dt_s)
			var pose := _pose_of(row.state)
			var first := FlightSession.AUX_SERVO
			var controls := {"roll":row.aux[first],"pitch":row.aux[first+1],"yaw":row.aux[first+2],"throttle":row.sticks[3]}
			# Prop phase is unavailable in this log. Use a single fixed blade angle.
			_render_pose(pose,controls,0.0)
			World.update(_env,_t,_render_wind(_t),pose.pos,_camera,not _trace_carried_lights())
			_update_aircraft_lights(_t)
			_present_ambient(true)
			for draw in 900:
				await RenderingServer.frame_post_draw
				if _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
					break
			if not _ray_tracing.owns_aircraft() or not _ray_tracing.cues_settled():
				_film.failure = "Unsettled RT scene"
				break
			_update_aircraft_shadow(pose,lighting_config.get("mode","legacy") != "legacy")
			for draw in 20:
				await RenderingServer.frame_post_draw
			var state := _identity(tick)
			if state.geometry < 0 or _parts.is_empty() or state.flags != 3389128 or state.lit <= 0:
				_film.failure = "Expected combined RT and live geometry"
				break
			await _accumulate(label+"a",state,0)
			await _accumulate(label+"b",state,BATCH)
		_ray_tracing.capture_sample = 0
		_camera.compositor = previous
		RenderingServer.call_on_render_thread(_film.release)
		RenderingServer.force_sync()
		var report := {"step":"VQ-RTL-P2","source_log":FileAccess.get_sha256(log_path),"rows":checked.rows,
				"batches":_batches,"error":_film.failure,"samples":BATCH,"engine":Engine.get_version_info().string}
		var output := FileAccess.open(out,FileAccess.WRITE)
		if output == null:
			get_tree().quit(2)
			return
		output.store_string(JSON.stringify(report,"  ")+"\n")
		output.close()
		print("P2 poses ",_batches.size()," ",_film.failure)
		get_tree().quit(0 if _film.failure.is_empty() and _batches.size() == 8 else 1)

	func _identity(tick: int) -> Dictionary:
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		return {"flags":status.debug_flags,"instances":status.tlas_instances,"lit":status.lit_instances,
				"tick":tick,"revision":_revision,"geometry":_geometry(),"weather":_lighting.hash(),"camera":str(_camera.global_transform),"fov":_camera.fov,
				"model":str(_airplane.root.global_transform),"sun":str(Atmosphere.sun_direction(_lighting)),
				"clock":str(ShaderClock.last_clock),"exposure":World.Exposure.last}

	func _accumulate(key: String,state: Dictionary,offset: int) -> void:
		if not _film.failure.is_empty():
			return
		for index in BATCH:
			if not _ray_tracing.owns_aircraft() or _ray_tracing.engine_builds_pending() or _identity(state.tick) != state:
				_film.failure = "Scene changed during "+key
				return
			_ray_tracing.capture_sample = offset+index
			var pc := PackedInt32Array([index,BATCH,0,0]).to_byte_array()
			RenderingServer.call_on_render_thread(_film.arm.bind(key,pc))
			await RenderingServer.frame_post_draw
			if not _film.failure.is_empty():
				return
		for wait in 32:
			await RenderingServer.frame_post_draw
			RenderingServer.force_sync()
			if _film.results.has(key):
				break
		if _identity(state.tick) != state:
			_film.failure = "Scene changed at readback "+key
			return
		if not _film.results.has(key):
			_film.failure = "Missing batch "+key
			return
		var image := Image.create_from_data(1920,1080,false,Image.FORMAT_RGBAF,_film.results[key])
		_film.results.erase(key)
		var path := _directory.path_join(key+".exr")
		if image == null or image.detect_alpha() != Image.ALPHA_NONE or image.save_exr(path) != OK:
			_film.failure = "Invalid HDR film "+key
			return
		_batches[key] = state.merged({"sha256":FileAccess.get_sha256(path),"first_pattern":offset})


func _initialize() -> void:
	# Pattern zero is also the live pattern. Reject the trial before any draw.
	if not OS.get_environment("OPENRC_RT_FIELD_BUDGET").is_empty():
		printerr("P2 requires full-rate receivers. Unset OPENRC_RT_FIELD_BUDGET.")
		quit(2)
		return
	root.add_child.call_deferred(Recorded.new())
