extends RefCounted
## Covered draws during staged launch. Compatibility uses disposable views.
const LakeReflection := preload("res://render/lake/lake_reflection.gd")
const SunGlare := preload("res://render/landscape_upgrade/sun_glare.gd")

## The first draw can enqueue more surface pipelines. Let the real flight camera
## draw through the render queue while the loading hold still owns the session.
## Bound both the frame count and elapsed time, including on a throttled window.
static func settle_flight(candidate: Node, ready: Callable) -> Dictionary:
	var started := Time.get_ticks_usec()
	var drawn := Engine.get_frames_drawn()
	var previous := started
	var settled := 0
	var compilations := Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
	for turn in 10:
		if not is_instance_valid(candidate) or not candidate.is_inside_tree() or not ready.is_valid() or not ready.call():
			break
		await candidate.get_tree().process_frame
		var now := Time.get_ticks_usec()
		var count := Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW)
		# The first callback can still be in the frame that submitted the covered view.
		settled = settled + 1 if turn > 0 and count == compilations and now - previous < 50000 else 0
		previous = now
		compilations = count
		if (settled >= 3 and Engine.get_frames_drawn() - drawn >= 3) or now - started >= 300000:
			break
	return {draws = Engine.get_frames_drawn() - drawn, wait_usec = Time.get_ticks_usec() - started}


static func prepare(candidate: Node, ready: Callable, adaptive: bool) -> Dictionary:
	if DisplayServer.get_name() == "headless":
		return {}
	var result := {}
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		result = await _prepare(candidate, ready, adaptive)
	if is_instance_valid(candidate) and candidate.has_method("prepare_drive_view"):
		var drive: Dictionary = await candidate.prepare_drive_view(ready)
		if not drive.is_empty():
			result.draws = drive.draws
			result.wait_usec = result.get("wait_usec", 0) + drive.wait_usec
	return result


static func _prepare(candidate: Node, ready: Callable, adaptive: bool) -> Dictionary:
	if not is_instance_valid(candidate) or not candidate.is_inside_tree() or not ready.is_valid() or not ready.call():
		return {}
	var probe := candidate.get_node_or_null("Field/Lake/Reflection") as LakeReflection
	var started := Time.get_ticks_usec()
	var capture := probe.prepare_capture() if probe != null else null
	var smoke := candidate.get_node_or_null("Smoke")
	if capture == null and smoke == null and not adaptive:
		return {}
	if capture != null:
		# Queue the cube and start filtering before the horizon draws.
		# Two turns here left the first visible reflection black on UHD 630.
		var finished := await _draw(capture, ready, 4)
		if is_instance_valid(capture):
			capture.free()
		if not finished:
			return {}
	var output := candidate.get_viewport()
	var source := output.get_camera_3d()
	if source == null:
		return {}
	var viewport := SubViewport.new()
	viewport.size = Vector2i(128, 64)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.msaa_3d = output.msaa_3d
	candidate.add_child(viewport)
	var glare := candidate.get_node_or_null("SunGlare") as SunGlare
	if glare != null:
		glare.prepare_afterimage(viewport)
	var camera := Camera3D.new()
	camera.cull_mask = source.cull_mask
	camera.far = source.far
	camera.fov = 100.0
	viewport.add_child(camera)
	var origin := source.global_position
	if is_instance_valid(smoke):
		for child in smoke.get_children():
			if child is GPUParticles3D:
				# A separate pool primes the process and copy shaders without
				# consuming a live emitter's first event or advancing its seed.
				var sample := GPUParticles3D.new()
				sample.amount = 1
				sample.process_material = child.process_material
				sample.draw_pass_1 = child.draw_pass_1
				sample.draw_order = child.draw_order
				viewport.add_child(sample)
				sample.global_position = origin + Vector3.FORWARD
				sample.restart()
				break
	# Cover the horizon from the pilot's position. Scaled and native draws
	# can select different tone mapping specializations on Compatibility.
	var scales: Array[float] = [output.scaling_3d_scale]
	if adaptive and output.scaling_3d_scale == 1.0 and output.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR:
		scales.append(0.85)
	var passes := 0
	for scale: float in scales:
		if not is_instance_valid(viewport) or not ready.is_valid() or not ready.call():
			break
		viewport.scaling_3d_scale = scale
		for i in 3:
			camera.global_transform = Transform3D(Basis(Vector3.UP, i * TAU / 3.0), origin)
			if not await _draw(viewport, ready):
				break
			passes += 1
	if is_instance_valid(viewport):
		viewport.free()
	return {passes = passes, wait_usec = Time.get_ticks_usec() - started}


static func _draw(viewport: SubViewport, ready: Callable, frames := 2) -> bool:
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var tree := viewport.get_tree()
	# A minimized window may stop emitting frame_post_draw. Always bound
	# the wait and let the loading owner handle focus loss and cancellation.
	for i in frames:
		await tree.process_frame
		if not is_instance_valid(viewport) or not viewport.is_inside_tree() or not ready.is_valid() or not ready.call():
			return false
	return true
