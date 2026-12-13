## VQ-RTL-L7. One diffuse ray per receiver with L5 secondary light and L6 reconstruction.
extends "l6a_spatial_probe.gd"


class Bounce extends Spatial:
	const PROBES := 17*4*17
	var volume: RID

	func _source() -> String:
		var base := super._source().replace("#version 460","#version 460\n#define SECOND_BOUNCE")
		var code := FileAccess.get_file_as_string("res://realism/l5a_volume.glslinc")
		var layout := "struct Probe {" + code.get_slice("// PROBE_LAYOUT_END",0).get_slice("struct Probe {",1)
		var kernel := code.get_slice("// PROBE_KERNEL_BEGIN",1).get_slice("// PROBE_KERNEL_END",0)
		var library := layout + "layout(set=0,binding=6,std430) buffer Volume { Probe probes[]; };\n" + kernel
		return base.replace("// L7_FUNCTIONS",library + FileAccess.get_file_as_string("res://realism/l7_bounce.glslinc"))

	func prepare() -> void:
		super()
		if failure.is_empty():
			volume = rd.storage_buffer_create(PROBES*208)
			if not volume.is_valid():
				failure = "Cannot allocate L5 secondary volume"

	func _extend(items: Array[RDUniform],_buffers: RenderSceneBuffersRD) -> void:
		items.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,6,volume))

	func _before_trace(list: int, params: PackedByteArray) -> void:
		var fill := params.duplicate()
		fill.encode_s32(fill.size()-16,-1)
		rd.compute_list_set_push_constant(list,fill,fill.size())
		rd.compute_list_dispatch(list,PROBES,1,1)
		rd.compute_list_add_barrier(list)
		rd.compute_list_set_push_constant(list,params,params.size())

	func release() -> void:
		if volume.is_valid():
			rd.free_rid(volume)
		super.release()


func _run() -> void:
	await process_frame
	_report.step = "VQ-RTL-L7"
	if not RenderingServer.has_method(&"openrc_rt_set_debug_flags"):
		_report.errors.append("Missing lane")
		_finish()
		return
	_linear = Bounce.new()
	_build_scene()
	_camera.far = 16.0
	_left.position = Vector3(0,1.0+THICKNESS*0.5,0)
	RenderingServer.call(&"openrc_rt_set_debug_flags",8)
	await _bounce("black",1.25,0.0)
	await _bounce("east",1.25,0.7)
	await _bounce("west",-1.25,0.7)
	await _bounce("stale",1.25,0.7,2)
	await _bounce("stale_west",-1.25,0.7,2)
	await _bounce("restore",1.25,0.7)
	if _report.errors.is_empty():
		var rows: Dictionary = _report.captures
		_report.checks.repeat = {"ok": _linear.results.east == _linear.results.restore}
		_report.checks.stale = {"ok": absf(rows.stale.raw - (0.7+0.3*rows.black.raw)) < 0.00001 and rows.stale.raw == rows.stale_west.raw and rows.stale.raw > rows.east.raw+0.1}
		_report.checks.shadow = {"ok": rows.east.contrast > 0.0 and rows.west.contrast < 0.0}
		for key in ["black","east","west"]:
			var result: Dictionary = rows[key]
			_report.checks[key] = {"ok": result.convergence < 0.02 and result.filtered_rmse < result.raw_rmse and result.filtered_rmse < 0.08 \
					and absf(result.contrast-result.target_contrast) < 0.02 \
					and (key == "black" or result.filtered_rmse < result.black_hit_rmse)}
	_finish()


func _bounce(key: String,x: float,reflectance: float,epoch := 1) -> void:
	if not _report.errors.is_empty():
		return
	_right.position = Vector3(x,-0.5-THICKNESS*0.5,0)
	for frame in 12:
		await RenderingServer.frame_post_draw
	var params := PackedFloat32Array([_camera.near,_camera.far,EYE_Y,_camera.size,
			-4.0,-0.125,-4.0,0.5,x,reflectance,0.0,0.0]).to_byte_array()
	params.append_array(PackedInt32Array([17,4,17,1,1,epoch,0,1]).to_byte_array())
	RenderingServer.call_on_render_thread(_linear.arm.bind(key,params))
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
	var left := 0.0
	var right := 0.0
	var contrast := 0.0
	var noise := 0.0
	var filtered := 0.0
	var control := 0.0
	var reference := 0.0
	var convergence := 0.0
	var count := strip.size() >> 4
	for i in range(0,strip.size(),16):
		var target := strip[i+12]
		if strip[i+6] != 1 or strip[i+7] != 0 or not is_finite(target+strip[i]+strip[i+1]):
			_report.errors.append("Unexpected receiver or radiance")
			return
		raw += strip[i]
		reference += target
		noise += pow(strip[i]-target,2)
		filtered += pow(strip[i+1]-target,2)
		control += pow(strip[i+11]-target,2)
		convergence += pow(strip[i+4]-target,2)
		if (i >> 4) % Spatial.WIDTH < Spatial.WIDTH/2:
			left += strip[i+1]
			contrast += target
		else:
			right += strip[i+1]
			contrast -= target
	_report.captures[key] = {"pixels":count,"raw":raw/count,"left":left*2/count,"right":right*2/count,
			"contrast":(left-right)*2/count,"target_contrast":contrast*2/count,
			"reference":reference/count,"raw_rmse":sqrt(noise/count),"filtered_rmse":sqrt(filtered/count),
			"black_hit_rmse":sqrt(control/count),"convergence":sqrt(convergence/count)}
