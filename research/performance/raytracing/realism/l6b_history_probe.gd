## L6b. Reproject diffuse irradiance on static opaque receivers after motion.
extends "l6a_spatial_probe.gd"


class History extends Spatial:
	const BYTES := WIDTH * 1080 * 16
	var stable := OS.get_environment("OPENRC_RT_DIAGONAL") == "1"
	var subpixel := OS.get_environment("OPENRC_RT_SUBPIXEL") == "1"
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
		if stable:
			source = source.replace("#define REPROJECT","#define REPROJECT\n#define STABLE_REJECTION")
		if subpixel:
			source = source.replace("#define REPROJECT","#define REPROJECT\n#define SUBPIXEL")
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

	func begin(key: String, camera_params: PackedByteArray, camera: Vector3, state: Dictionary) -> void:
		var consecutive := int(state.draw) == last_frame + 1
		last_frame = state.draw
		state.erase("draw")
		var valid := consecutive and last == state
		sequence = sequence+1 if valid else 0
		view = Vector4(camera.x,sequence,0.0 if key.begins_with("reject") else float(valid),camera.z)
		last = state
		arm(key,camera_params)

	# Produce an unrotated spatial fallback for every pixel before rotating
	# the accumulating signal. Reuse the current buffer until final resolve.
	func _before_trace(list: int, params: PackedByteArray) -> void:
		if not stable:
			return
		var fixed := params.duplicate()
		fixed.encode_float(36,0.0) # Sobol dimension at sequence zero
		fixed.encode_float(40,-1.0) # write stable spatial only
		for stage in 4:
			fixed.encode_s32(16,stage)
			rd.compute_list_set_push_constant(list,fixed,fixed.size())
			if stage < 3:
				rd.compute_list_dispatch(list,120,68,1)
			else:
				rd.compute_list_dispatch(list,240,135,1)
			rd.compute_list_add_barrier(list)
		rd.compute_list_set_push_constant(list,params,params.size())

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
	var diagonal := effect.stable
	_report.subpixel = effect.subpixel
	_report.diagonal = diagonal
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
	if diagonal:
		labels.append_array(["diagonal","reverse","shift","restore","reject1","reject2"])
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
			"diagonal", "shift":
				_camera.position += Vector3(0.5,0,0.25)*(_camera.size/1080.0)
				if key == "shift":
					detail.position.x = 0.57
			"reverse", "restore":
				_camera.position = Vector3(0,EYE_Y,0)
				if key == "restore":
					detail.position.x = -0.57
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
		RenderingServer.call_on_render_thread(effect.begin.bind(key,params,_camera.position,state.duplicate(true)))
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
	if diagonal:
		var changed := 0
		var residuals := 0
		var first: PackedFloat32Array = effect.results.reject1
		var second: PackedFloat32Array = effect.results.reject2
		for i in range(0,first.size(),16):
			changed += int(first[i+1] != second[i+1])
			residuals += int(first[i+12] != second[i+12])
		_report.checks.stable_rejection = {"ok":changed > 50000 and residuals == 0,
			"rotated_changes":changed,"residuals":residuals}
		for key: String in ["diagonal","reverse","shift","restore"]:
			var row: Dictionary = _report.captures[key]
			var sign_x := 1.0 if key in ["diagonal","shift"] else -1.0
			if effect.subpixel:
				var before: String = {"diagonal":"hold2","reverse":"diagonal","shift":"reverse","restore":"shift"}[key]
				var audit := _audit_weights(effect.results[before],effect.results[key],sign_x)
				_report.checks[key+"_weights"] = audit
			var fit := absf(row.dx-sign_x*0.5) < 0.01 and absf(row.dy-sign_x*0.25) < 0.01
			var reuse: bool = row.reused > 50000 and row.history < row.spatial if effect.subpixel else row.reused == 0
			_report.checks[key+"_motion"] = {"ok": fit and reuse and (key in ["diagonal","reverse"] or row.uncovered > 2000)}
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
		if key in ["moving","uncover","shift","restore"]:
			var prior: PackedFloat32Array = _linear.results[{"moving":"pan_back","uncover":"moving","shift":"reverse","restore":"shift"}[key]]
			if prior[i+8] - strip[i+8] > 0.10:
				uncovered += 1
				invalid += int(use)
		if use and (moving or strip[i+7] == 1):
			invalid += 1
		if not use and strip[i if _report.diagonal else i+1] != strip[i+12]:
			invalid += 1
		spatial += pow(strip[i+1]-strip[i+11],2)
		history += pow(strip[i+12]-strip[i+11],2)
	_report.captures[key] = {"uncovered":uncovered,"dynamic":dynamic,"reused":reused,"invalid":invalid,
			"dx":strip[14],"dy":strip[15],"spatial":sqrt(spatial/count),"history":sqrt(history/count)}
	var reset := key not in ["hold","pan","pan_back","moving","uncover","settle","settle2","hold2","diagonal","reverse","shift","restore"]
	_report.checks[key+"_valid"] = {"ok": invalid == 0 and (not reset or reused == 0)}


## Independent CPU reconstruction on the interior of the measured strip.
## Resolve only accepted histories. Discarded ones must match spatial exactly.
func _audit_weights(previous: PackedFloat32Array, now: PackedFloat32Array, direction: float) -> Dictionary:
	var checked := 0
	var errors := 0
	var peak := 0.0
	for y in range(1,Spatial.HEIGHT_ROWS-1):
		for x in range(1,Spatial.WIDTH-1):
			var i := (y * Spatial.WIDTH + x) * 16
			if now[i+13] <= 1:
				continue
			var dx := now[i+14]
			var dy := now[i+15]
			if not is_finite(dx) or not is_finite(dy) or absf(dx-direction*0.5) > 0.01 or absf(dy-direction*0.25) > 0.01:
				errors += 1
				continue
			var j := i + 16 * (floori(dx) + floori(dy) * Spatial.WIDTH)
			var k := j + Spatial.WIDTH * 16
			var a := lerpf(previous[j+12],previous[j+28],dx-floorf(dx))
			var b := lerpf(previous[k+12],previous[k+28],dx-floorf(dx))
			var confidence := 8.0
			for tap: int in [j,j+16,k,k+16]:
				confidence = minf(confidence,previous[tap+13]+1.0)
				# Both fixture receivers are horizontal and front-facing.
				var old_roughness := roundf(previous[tap+3]*127.0)/127.0
				if previous[tap+6] != 1 or previous[tap+7] == 1 or absf(previous[tap+8]-now[i+8]) >= 0.003 or \
						previous[tap+9] < 0.99 or now[i+9] < 0.99 or absf(old_roughness-now[i+3]) >= 0.04 or \
						absf(previous[tap+12]-now[i+1]) >= 0.20:
					errors += 1
			var expected := lerpf(lerpf(a,b,dy-floorf(dy)),now[i+1],1.0/confidence)
			var error := absf(expected-now[i+12])
			peak = maxf(peak,error)
			if now[i+13] != confidence or not is_finite(error) or error > 0.0001:
				errors += 1
			checked += 1
	return {"ok": errors == 0 and checked > 45000, "checked":checked, "errors":errors, "max_error":peak}
