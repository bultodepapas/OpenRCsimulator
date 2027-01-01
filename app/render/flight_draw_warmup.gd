extends RefCounted
## Covered draws during staged launch. Disposable cameras leave the pilot view alone.
const LakeReflection := preload("res://render/lake/lake_reflection.gd")
const ProfileSmoke := preload("res://render/smoke/profile_smoke.gd")
const CrashEffects := preload("res://render/crash/effects.gd")
const CrashWarmup := preload("res://render/crash/shader_warmup.gd")
const SunGlare := preload("res://render/landscape_upgrade/sun_glare.gd")

## The first draw can enqueue more surface pipelines. Let the real flight camera
## draw through the render queue while the loading hold still owns the session.
## Bound both the frame count and elapsed time, including on a throttled window.
static func settle_flight(candidate: Node, ready: Callable) -> Dictionary:
	var started := Time.get_ticks_usec()
	var first_frame := Engine.get_process_frames()
	var drawn := Engine.get_frames_drawn()
	var previous := started
	var settle_started := started
	var settled := 0
	# A 30–40 ms frame can still be waiting for first-use pipelines. Give
	# the lake a few more draws to reach steady cadence before releasing control.
	var probe := candidate.get_node_or_null("Field/Lake/Reflection") as LakeReflection if is_instance_valid(candidate) else null
	var has_reflection := probe != null and probe.is_visible_in_tree() and probe.reflection_mask != 0
	var steady_usec := _reflection_frame_budget_usec(Engine.max_fps) if has_reflection else 50000
	var max_turns := 20 if has_reflection else 10
	var budget_usec := 450000 if has_reflection else 300000
	var compilations := _pipeline_count()
	var sample: GPUParticles3D
	for turn in max_turns:
		if not is_instance_valid(candidate) or not candidate.is_inside_tree() or not ready.is_valid() or not ready.call():
			break
		if turn == 0:
			sample = _prime_exhaust(candidate)
			# Metal can block on new scenery pipelines as the pilot turns.
			# Draw the horizon while the real camera primes exhaust under cover.
			if RenderingServer.get_current_rendering_driver_name() == "metal" \
					and RenderingServer.get_current_rendering_method() == "mobile":
				await _draw_horizon(candidate, ready)
				# The disposable draws can consume the whole time budget.
				# Measure cadence after disposal, within the same frame cap.
				settle_started = Time.get_ticks_usec()
				steady_usec = _reflection_frame_budget_usec(Engine.max_fps)
				if not is_instance_valid(candidate) or not candidate.is_inside_tree() or not ready.is_valid() or not ready.call():
					break
		await candidate.get_tree().process_frame
		var now := Time.get_ticks_usec()
		var count := _pipeline_count()
		# The first callback can still be in the frame that submitted the covered view.
		settled = settled + 1 if turn > 0 and count == compilations and now - previous < steady_usec else 0
		previous = now
		compilations = count
		if settled >= 3 and Engine.get_frames_drawn() - drawn >= 3:
			break
		# Count the disposable camera's process frames against the same limit.
		if Engine.get_process_frames() - first_frame >= max_turns or now - settle_started >= budget_usec:
			break
	if is_instance_valid(sample):
		sample.free()
	return {draws = Engine.get_frames_drawn() - drawn, wait_usec = Time.get_ticks_usec() - started}


## Three 15 ms draws can still be the slow part of reflection startup.
## Allow 20% scheduling slack up to 120 FPS. Keep the uncapped 20 ms budget.
static func _reflection_frame_budget_usec(max_fps: int) -> int:
	return ceili(1200000.0 / mini(max_fps, 120)) if max_fps > 0 else 20000


## The first two running frames prime the smoke clock and then draw exhaust.
## Submit the same passes under cover using the pilot viewport's actual render targets.
static func _prime_exhaust(candidate: Node) -> GPUParticles3D:
	var smoke := candidate.get_node_or_null("Smoke") as ProfileSmoke
	if smoke == null or not candidate.has_method("_smoke_shadow") or smoke.budget_info().source_emitters == 0:
		return null
	var camera := candidate.get_viewport().get_camera_3d()
	if camera == null:
		return null
	var sample := _smoke_sample(smoke, candidate.call("_smoke_shadow"))
	if sample != null:
		camera.add_child(sample)
		sample.position = Vector3.FORWARD * 2.0
		sample.restart()
	return sample


static func _smoke_sample(smoke: ProfileSmoke, shadow: Dictionary) -> GPUParticles3D:
	for emitter: GPUParticles3D in smoke._emitters.values():
		var sample := GPUParticles3D.new()
		sample.amount = 1
		sample.process_material = emitter.process_material
		sample.draw_pass_1 = emitter.draw_pass_1
		sample.draw_order = emitter.draw_order
		sample.cast_shadow = emitter.cast_shadow
		# Use the renderer's own daylight and profile rules on an isolated pool.
		# The real pool keeps its seeds, draw passes and emission history.
		if not shadow.is_empty():
			var preview := ProfileSmoke.new()
			preview._profile = smoke._profile
			preview._emitters = {"sample": sample}
			preview._shadow = shadow
			preview._update_shadow()
			preview.free()
		return sample
	return null


static func _pipeline_count() -> float:
	return Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) \
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)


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
	if capture != null:
		# Queue the cube and start filtering before the horizon draws.
		# Two turns here left the first visible reflection black on UHD 630.
		var finished := await _draw(capture, ready, 4)
		if is_instance_valid(capture):
			capture.free()
		if not finished:
			return {}
	var glare := candidate.get_node_or_null("SunGlare") as SunGlare
	var passes := await _draw_horizon(candidate, ready, adaptive, smoke, glare)
	return {passes = passes, wait_usec = Time.get_ticks_usec() - started}


static func _draw_horizon(candidate: Node, ready: Callable, adaptive: bool = false,
		smoke: Node = null, glare: SunGlare = null) -> int:
	var output := candidate.get_viewport()
	var source := output.get_camera_3d()
	if source == null:
		return 0
	var viewport := SubViewport.new()
	viewport.size = Vector2i(128, 64)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.msaa_3d = output.msaa_3d
	# Match the pilot target. Mobile pipelines depend on the attachment format.
	viewport.use_hdr_2d = output.use_hdr_2d
	candidate.add_child(viewport)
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
	_sample_crash(candidate, viewport, origin)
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
	return passes


## Draw what a crash adds where it will be seen. After dark the fire also lights the wreck, and the first lamp on a
## material compiles one more variant of it: one small lamp covers a second set of samples and another the airplane.
static func _sample_crash(candidate: Node, viewport: SubViewport, origin: Vector3) -> void:
	var director: Variant = candidate.get(&"_crash_director")
	if director == null or director.effects == null:
		return
	var ahead := origin + Vector3.FORWARD.rotated(Vector3.UP, TAU / 3.0) * 1.5
	_add_at(viewport, CrashWarmup.field_samples(director.effects), ahead)
	if director.effects.light == null or not CrashEffects.shows(CrashEffects.fire_lamp):
		return
	ahead = origin + Vector3.FORWARD.rotated(Vector3.UP, -TAU / 3.0) * 1.5
	_add_at(viewport, CrashWarmup.field_samples(director.effects), ahead)
	var airplane: Node3D = director.context.model_bindings.root if director.context != null else null
	for at: Vector3 in [ahead] + ([airplane.global_position] if is_instance_valid(airplane) else []):
		var lamp := OmniLight3D.new()
		lamp.omni_range = 2.0
		lamp.light_energy = 0.000001
		_add_at(viewport, lamp, at)


static func _add_at(viewport: SubViewport, node: Node3D, at: Vector3) -> void:
	viewport.add_child(node)
	node.global_position = at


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
