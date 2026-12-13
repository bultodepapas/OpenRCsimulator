## VQ-RTL-L6a. Four-pass half-size gather, evaluated against inline rays.
extends "l2_diffuse_probe.gd"


class Spatial extends LitReflectionFixture.LinearRegions:
	const HEIGHT_ROWS := 32
	const WIDTH := 1920
	const GRID_BYTES := 960 * 540 * 80
	var grid: RID
	var sampler: RID

	func _init() -> void:
		super()
		effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_OPAQUE
		access_resolved_depth = true
		needs_normal_roughness = true

	func _source() -> String:
		return FileAccess.get_file_as_string("res://realism/l6a_spatial.glslinc")

	func _extend(_items: Array[RDUniform], _buffers: RenderSceneBuffersRD) -> void:
		pass

	func _before_trace(_list: int, _params: PackedByteArray) -> void:
		pass

	func _extra_params() -> PackedByteArray:
		return PackedByteArray()

	func prepare() -> void:
		rd = RenderingServer.get_rendering_device()
		var source := RDShaderSource.new()
		source.source_compute = _source()
		var spirv := rd.shader_compile_spirv_from_source(source, false)
		if not spirv.compile_error_compute.is_empty():
			failure = spirv.compile_error_compute
			return
		shader = rd.shader_create_from_spirv(spirv, "L6a spatial")
		if shader.is_valid():
			pipeline = rd.compute_pipeline_create(shader)
		grid = rd.storage_buffer_create(GRID_BYTES)
		output = rd.storage_buffer_create(WIDTH * HEIGHT_ROWS * 64)
		sampler = rd.sampler_create(RDSamplerState.new())
		if not pipeline.is_valid() or not grid.is_valid() or not output.is_valid() or not sampler.is_valid():
			failure = "Cannot allocate spatial pipeline"

	func _uniform(kind: RenderingDevice.UniformType, slot: int, rid: RID) -> RDUniform:
		var item := RDUniform.new()
		item.uniform_type = kind
		item.binding = slot
		if kind == RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE:
			item.add_id(sampler)
		item.add_id(rid)
		return item

	func _render_callback(_type: int, data: RenderData) -> void:
		if request.is_empty() or not failure.is_empty():
			return
		var key := request
		request = ""
		var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
		if buffers == null or buffers.get_view_count() != 1 or buffers.get_internal_size() != Vector2i(WIDTH,1080):
			failure = "Requires one 1920x1080 opaque render"
			return
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var tlas: RID = status.get("material_probe_tlas", RID())
		var generation := int(status.get("material_probe_generation", 0))
		if not tlas.is_valid() or generation <= 0 or generation != status.get("material_probe_attempt") \
				or status.get("material_probe_count") != 2:
			failure = "Missing current caster pair"
			return
		if not buffers.has_texture(&"forward_clustered", &"normal_roughness_msaa"):
			failure = "Missing unaveraged normal/roughness"
			return
		var depth := buffers.get_depth_layer(0,true)
		var normal := buffers.get_texture_slice(&"forward_clustered",&"normal_roughness_msaa",0,0,1,1)
		for rid: RID in [depth,normal]:
			if not rid.is_valid() or rd.texture_get_format(rid).samples != RenderingDevice.TEXTURE_SAMPLES_4:
				failure = "Requires 4x MSAA guides"
				return
		var uniforms: Array[RDUniform] = [
				_uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE,0,tlas),
				_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,1,depth),
				_uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,2,normal),
				_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,3,grid),
				_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,4,output),
				_uniform(RenderingDevice.UNIFORM_TYPE_IMAGE,5,buffers.get_color_layer(0))]
		_extend(uniforms,buffers)
		if not failure.is_empty():
			return
		var bindings := rd.uniform_set_create(uniforms,shader,0)
		if not bindings.is_valid():
			failure = "Missing bindings"
			return
		var list := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list,pipeline)
		rd.compute_list_bind_uniform_set(list,bindings,0)
		for stage in 4:
			var params := coordinates.duplicate()
			params.append_array(PackedInt32Array([stage,524,HEIGHT_ROWS,-17 if key == "thin" else 17]).to_byte_array())
			params.append_array(_extra_params())
			rd.compute_list_set_push_constant(list,params,params.size())
			if stage == 0:
				_before_trace(list,params)
			if stage < 3:
				rd.compute_list_dispatch(list,120,68,1)
				rd.compute_list_add_barrier(list)
			else:
				rd.compute_list_dispatch(list,240,135,1)
		rd.compute_list_end()
		rd.free_rid(bindings)
		if rd.buffer_get_data_async(output,_receive.bind(key)) != OK:
			failure = "Cannot read strip"

	func _receive(bytes: PackedByteArray, key: String) -> void:
		if bytes.size() != WIDTH * HEIGHT_ROWS * 64:
			failure = "Truncated spatial readback"
			return
		results[key] = bytes.to_float32_array()

	func release() -> void:
		for rid: RID in [grid,sampler]:
			if rid.is_valid():
				rd.free_rid(rid)
		super.release()


func _run() -> void:
	await process_frame
	_report.step = "VQ-RTL-L6a spatial"
	_report.half_grid_bytes = Spatial.GRID_BYTES
	if not RenderingServer.has_method(&"openrc_rt_set_debug_flags"):
		_report.errors.append("Missing lane")
		_finish()
		return
	_linear = Spatial.new()
	_build_scene()
	_camera.far = 16.0
	for child in root.get_children():
		if child is MeshInstance3D and child.mesh is PlaneMesh:
			child.material_override.roughness = 0.12
	var detail := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.237,1.8)
	detail.mesh = plane
	detail.position = Vector3(-0.57,0.12,0)
	detail.rotation.y = 0.2
	detail.material_override = StandardMaterial3D.new()
	detail.material_override.roughness = 0.68
	root.add_child(detail)
	# A half-pixel receiver crossing the sky gap. Its samples must remain distinct.
	var wire := MeshInstance3D.new()
	var sliver := PlaneMesh.new()
	sliver.size = Vector2(0.5 * _camera.size / 1080.0, 1.8)
	wire.mesh = sliver
	wire.position = Vector3(0.5 * _camera.size / 1080.0, 0.12, 0)
	wire.material_override = detail.material_override
	root.add_child(wire)
	RenderingServer.call(&"openrc_rt_set_debug_flags",8)
	await _record("near",HEIGHT)
	await _record("partial",1.0)
	await _record("sky",FAR_HEIGHT)
	await _record("restore",HEIGHT)
	# A narrow secondary between adjacent tile origins, aligned to an odd pixel.
	_left.scale = Vector3(0.0025 / 3.6, 1.0, 0.5)
	_left.position.x = -0.14 + _camera.size / 1080.0
	await _record("thin",HEIGHT)
	if _report.errors.is_empty():
		_report.checks.thin = {"ok": _report.captures.thin.unguarded_errors > 0}
		_report.checks.repeat = {"ok": _linear.results.near == _linear.results.restore}
		_report.checks.denoise = {"ok": _report.captures.partial.filtered_rmse < _report.captures.partial.inline_rmse and _report.captures.partial.reference_rmse < 0.02}
		_report.checks.sky = {"ok": _report.captures.sky.filtered_rmse < 0.00001}
		_report.checks.mirror = {"ok": _report.captures.near.mirror_hits > 10000 and _report.captures.sky.mirror_hits == 0}
	_finish()


func _record(key: String, height: float) -> void:
	if not _report.errors.is_empty():
		return
	_left.position.y = height + THICKNESS * 0.5
	_right.position.y = height + THICKNESS * 0.5
	for frame in 12:
		await RenderingServer.frame_post_draw
	var params := PackedFloat32Array([_camera.near,_camera.far,EYE_Y,_camera.size])
	RenderingServer.call_on_render_thread(_linear.arm.bind(key,params.to_byte_array()))
	for frame in 32:
		await RenderingServer.frame_post_draw
		RenderingServer.force_sync()
		if _linear.results.has(key) or not _linear.failure.is_empty():
			break
	if not _linear.results.has(key):
		_report.errors.append(key + " missing data " + _linear.failure)
		return
	var strip: PackedFloat32Array = _linear.results[key]
	var raw := 0.0
	var inline_squared := 0.0
	var convergence := 0.0
	var unguarded_errors := 0
	var filtered := 0.0
	var mirror_errors := 0
	var hits := 0
	var fallback := 0
	var refined := 0
	var rough := 0
	var valid := 0
	var wire := 0
	var heights := 0
	var count := strip.size() >> 4
	for i in range(0,strip.size(),16):
		raw += pow(strip[i] - strip[i+12],2)
		inline_squared += pow(strip[i+11] - strip[i+12],2)
		convergence += pow(strip[i+4] - strip[i+12],2)
		unguarded_errors += int(absf(strip[i+13] - strip[i+5]) > 0.001)
		filtered += pow(strip[i+1] - strip[i+12],2)
		mirror_errors += int(absf(strip[i+2] - strip[i+5]) > 0.001)
		hits += int(strip[i+3] < 0.25 and strip[i+5] == 0)
		fallback += int(strip[i+7] == 1)
		refined += int(strip[i+7] == 2)
		rough += int(absf(strip[i+3]-0.68) < 0.01)
		valid += int(strip[i+6] in [1.0,2.0])
		var height_expected := 0.12 if strip[i+3] > 0.5 else 0.0
		heights += int(absf(strip[i+8]-height_expected) < 0.0001 and strip[i+9] > 0.999)
		if (i >> 4) % Spatial.WIDTH == 960:
			wire += int(strip[i+10] == 0.5 and strip[i+7] == 1.0 and strip[i+2] == 0.5)
	_report.captures[key] = {"inline_rmse": sqrt(inline_squared/count),
			"reference_rmse": sqrt(convergence/count),"unguarded_errors": unguarded_errors,
			"raw_rmse": sqrt(raw/count),"filtered_rmse": sqrt(filtered/count),
			"height_matches": heights,"wire": wire,"refined": refined,"mirror_errors": mirror_errors,"mirror_hits": hits,"rough_pixels": rough,
			"valid_pixels": valid,"fallback_pixels": fallback,"pixels": count}
	_report.checks[key + "_wire"] = {"ok": wire == Spatial.HEIGHT_ROWS and heights == count}
	_report.checks[key + "_guides"] = {"ok": valid == count and rough > 1000 and fallback > 0 and fallback < 512}
	_report.checks[key + "_specular"] = {"ok": mirror_errors == 0}
