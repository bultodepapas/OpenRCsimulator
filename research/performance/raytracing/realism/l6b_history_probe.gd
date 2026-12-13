## L6b. Reproject diffuse irradiance on static opaque receivers after motion.
extends "l6a_spatial_probe.gd"


class History extends Spatial:
	const BYTES := WIDTH * 1080 * 16
	var old: RID
	var current: RID
	var sequence := 0
	var view := Vector4.ZERO
	var last := {}
	var last_frame := -1

	func _init() -> void:
		super()
		needs_motion_vectors = true

	func _source() -> String:
		var source := super._source().replace("#version 460","#version 460\n#define REPROJECT")
		return source.replace("// L6B_FUNCTIONS",FileAccess.get_file_as_string("res://realism/l6b_history.glslinc"))

	func prepare() -> void:
		super()
		if not failure.is_empty():
			return
		old = rd.storage_buffer_create(BYTES)
		current = rd.storage_buffer_create(BYTES)
		if not old.is_valid() or not current.is_valid():
			failure = "History allocation failed"

	func _extend(items: Array[RDUniform],buffers: RenderSceneBuffersRD) -> void:
		var velocity := buffers.get_velocity_layer(0,true)
		if not velocity.is_valid() or rd.texture_get_format(velocity).samples != RenderingDevice.TEXTURE_SAMPLES_4:
			failure = "Missing current 4x MSAA motion"
			return
		items.append(_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,6,velocity))
		items.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,7,old))
		items.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,8,current))
		var swap := old
		old = current
		current = swap

	func begin(key: String, camera_params: PackedByteArray, camera_x: float, state: Dictionary) -> void:
		var consecutive := int(state.draw) == last_frame + 1
		last_frame = state.draw
		state.erase("draw")
		var valid := consecutive and last == state
		sequence = sequence+1 if valid else 0
		view = Vector4(camera_x,sequence,float(valid),state.exposure)
		last = state
		arm(key,camera_params)

	func _extra_params() -> PackedByteArray:
		return PackedFloat32Array([view.x,view.y,view.z,view.w]).to_byte_array()

	func release() -> void:
		for rid: RID in [old,current]:
			if rid.is_valid():
				rd.free_rid(rid)
		super.release()


func _run() -> void:
	await process_frame
	_report.step = "VQ-RTL-L6b post-opaque motion"
	_report.history_bytes = 2*History.BYTES
	if not RenderingServer.has_method(&"openrc_rt_set_debug_flags"):
		_report.errors.append("Missing lane")
		_finish()
		return
	var effect := History.new()
	_linear = effect
	_build_scene()
	_camera.far = 16.0
	var detail := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.237,1.8)
	detail.mesh = plane
	detail.position = Vector3(-0.57,0.12,0)
	detail.rotation.y = 0.2
	detail.material_override = StandardMaterial3D.new()
	detail.material_override.roughness = 0.68
	root.add_child(detail)
	_left.position.y = 1.02
	_right.position.y = 1.02
	RenderingServer.call(&"openrc_rt_set_debug_flags",8)
	var state := {"light": 0,"exposure": 1.0,"world": 0,"cut": 0,"mode": 0,"seek": 0,"size": 0,"instance": 0}
	var params := PackedFloat32Array([_camera.near,_camera.far,EYE_Y,_camera.size]).to_byte_array()
	var labels := ["first","hold","pan","pan_back","moving","uncover","settle","settle2","secondary",
			"light","exposure","world","cut","mode","seek","size","instance","gap","restart","hold2"]
	for frame in 16:
		await RenderingServer.frame_post_draw
	for key: String in labels:
		if not effect.failure.is_empty():
			break
		match key:
			"pan":
				_camera.position.x += _camera.size/1080.0
			"pan_back":
				_camera.position.x = 0
			"moving":
				detail.position.x = 0.57
			"uncover":
				detail.position.x = -0.57
			"secondary":
				_left.position.y += 1.0
			"exposure":
				state.exposure = 0.6
			"gap":
				await RenderingServer.frame_post_draw
			"restart":
				_left.position.y = 1.02
				state.exposure = 1.0
			_:
				if state.has(key):
					state[key] += 1
		state.draw = Engine.get_frames_drawn()
		state.left = _left.global_transform
		state.right = _right.global_transform
		RenderingServer.call_on_render_thread(effect.begin.bind(key,params,_camera.position.x,state.duplicate(true)))
		await RenderingServer.frame_post_draw
	for frame in 16:
		await RenderingServer.frame_post_draw
		RenderingServer.force_sync()
		if effect.results.size() == labels.size() or not effect.failure.is_empty():
			break
	if not effect.failure.is_empty() or effect.results.size() != labels.size():
		_report.errors.append("History readbacks %d " % effect.results.size()+effect.failure)
		_finish()
		return
	for key: String in labels:
		_analyse(key,effect.results[key])
	_report.checks.denoise = {"ok": _report.captures.pan.history < _report.captures.pan.spatial}
	_report.checks.disocclusion = {"ok": _report.captures.moving.uncovered > 2000 and _report.captures.uncover.uncovered > 2000}
	_report.checks.pan = {"ok": absf(_report.captures.pan.dx-1.0) < 0.01 and absf(_report.captures.pan_back.dx+1.0) < 0.01}
	_report.checks.moving = {"ok": _report.captures.moving.dynamic > 1000}
	_report.checks.history = {"ok": _report.captures.hold.reused > 50000 and _report.captures.pan.reused > 50000}
	_report.checks.first = {"ok": effect.results.first == effect.results.restart}
	_report.checks.restart = {"ok": effect.results.hold == effect.results.hold2}
	_finish()


func _analyse(key: String, strip: PackedFloat32Array) -> void:
	var reused := 0
	var dynamic := 0
	var uncovered := 0
	var invalid := 0
	var spatial := 0.0
	var history := 0.0
	var count := strip.size() >> 4
	for i in range(0,strip.size(),16):
		var moving := strip[i+6] == 2
		var use := strip[i+13] > 1
		reused += int(use)
		dynamic += int(moving)
		if key in ["moving","uncover"]:
			var prior: PackedFloat32Array = _linear.results.pan_back if key == "moving" else _linear.results.moving
			if prior[i+8] - strip[i+8] > 0.10:
				uncovered += 1
				invalid += int(use)
		if use and (moving or strip[i+7] == 1):
			invalid += 1
		if not use and strip[i+1] != strip[i+12]:
			invalid += 1
		spatial += pow(strip[i+1]-strip[i+11],2)
		history += pow(strip[i+12]-strip[i+11],2)
	_report.captures[key] = {"uncovered":uncovered,"dynamic":dynamic,"reused":reused,"invalid":invalid,
			"dx":strip[14],"dy":strip[15],"spatial":sqrt(spatial/count),"history":sqrt(history/count)}
	var reset := key not in ["hold","pan","pan_back","moving","uncover","settle","settle2","hold2"]
	_report.checks[key+"_valid"] = {"ok": invalid == 0 and (not reset or reused == 0)}
