## VQ-RTL-V1d. Frozen world, scripted Stik, first-draw pilot view.
## Supply --capture --scripted --visual_pose=level --visual_distance=14
## --visual_elevation=5 --autozoom=0 --out=<fresh directory>/pass.json.
extends SceneTree


class TopView extends CompositorEffect:
	# One 23.4375 mm cell per vertical ray. Measure the current TLAS
	# independently of the camera, the shadow map and screen history.
	const SOURCE := """
#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x=8,local_size_y=8) in;
layout(set=0,binding=0) uniform accelerationStructureEXT scene;
layout(set=0,binding=1,std430) writeonly buffer Hits { uint ids[]; };
layout(push_constant,std430) uniform Params { vec4 centre; } pc;
void main() {
	uvec2 p = gl_GlobalInvocationID.xy;
	vec2 offset = (vec2(p)+0.5-vec2(256,64))*(12.0/512.0);
	vec3 o = pc.centre.xyz + vec3(offset.x,1.25,offset.y);
	rayQueryEXT q;
	rayQueryInitializeEXT(q,scene,gl_RayFlagsOpaqueEXT,uint(pc.centre.w),o,0.001,vec3(0,-1,0),2.5);
	while (rayQueryProceedEXT(q)) {}
	ids[p.y*512u+p.x] = rayQueryGetIntersectionTypeEXT(q,true)==gl_RayQueryCommittedIntersectionNoneEXT ?
			0u : 1u+uint(rayQueryGetIntersectionInstanceIdEXT(q,true));
}
"""
	var rd: RenderingDevice
	var shader: RID
	var pipeline: RID
	var output: RID
	var centre: PackedByteArray
	var request := ""
	var frames := {}
	var failure := ""

	func _init() -> void:
		effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_OPAQUE

	func prepare(point: Vector3, mask := 0x01) -> void:
		centre = PackedFloat32Array([point.x,point.y,point.z,float(mask)]).to_byte_array()
		rd = RenderingServer.get_rendering_device()
		var src := RDShaderSource.new()
		src.source_compute = SOURCE
		var spirv := rd.shader_compile_spirv_from_source(src,false)
		if not spirv.compile_error_compute.is_empty():
			failure = spirv.compile_error_compute
			return
		shader = rd.shader_create_from_spirv(spirv,"V1d aircraft scan")
		if shader.is_valid():
			pipeline = rd.compute_pipeline_create(shader)
		output = rd.storage_buffer_create(512*128*4)
		if not pipeline.is_valid() or not output.is_valid():
			failure = "Cannot allocate V1d scan"

	func arm(key: String) -> void:
		if not request.is_empty():
			failure = "Unconsumed request"
		request = key

	func _render_callback(_type: int, data: RenderData) -> void:
		if request.is_empty() or not failure.is_empty():
			return
		var key := request
		request = ""
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var tlas: RID = status.get("material_probe_tlas",RID())
		var generation := int(status.get("material_probe_generation",0))
		var count := int(status.get("material_probe_count",0))
		var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
		if not tlas.is_valid() or generation <= 0 or generation != status.get("material_probe_attempt") \
				or count <= 0 or status.get("pending_builds") != 0 or buffers == null \
				or buffers.get_internal_size() != Vector2i(1920,1080):
			failure = "Missing current 1080p scene at " + key
			return
		var scene := RDUniform.new()
		scene.uniform_type = RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE
		scene.binding = 0
		scene.add_id(tlas)
		var hits := RDUniform.new()
		hits.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		hits.binding = 1
		hits.add_id(output)
		var bindings := rd.uniform_set_create([scene,hits],shader,0)
		if not bindings.is_valid():
			failure = "Cannot bind current TLAS"
			return
		var list := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list,pipeline)
		rd.compute_list_bind_uniform_set(list,bindings,0)
		rd.compute_list_set_push_constant(list,centre,centre.size())
		rd.compute_list_dispatch(list,64,16,1)
		rd.compute_list_end()
		rd.free_rid(bindings)
		if rd.buffer_get_data_async(output,_receive.bind(key,generation,count)) != OK:
			failure = "Readback failed"

	func _receive(bytes: PackedByteArray,key: String,generation: int,count: int) -> void:
		if bytes.size() != 512*128*4:
			failure = "Truncated scan"
			return
		frames[key] = {"generation":generation,"instances":count,"ids":bytes}

	func release() -> void:
		for rid: RID in [output,pipeline,shader]:
			if rid.is_valid():
				rd.free_rid(rid)


class Flight extends "res://main.gd":
	func _capture(t: float, c: Dictionary, out: String) -> void:
		var traced := str(_user_args().get("rt","")) == "full"
		if not _scripted or _visual_pose.is_empty() or out.is_empty() or FileAccess.file_exists(out) \
				or get_viewport().size != Vector2i(1920,1080) or traced != is_instance_valid(_ray_tracing) \
				or str(_user_args().get("rt","")) not in ["off","full"]:
			printerr("Expected scripted 1080p RT flight and fresh output")
			get_tree().quit(2)
			return
		var pose := _visual_pose.duplicate()
		var centre: Vector3 = pose.pos
		_t = t
		_render_pose(pose,c,0.0)
		var locked := _camera.global_transform
		World.update(_env,t,_render_wind(t),centre,_camera,not _trace_carried_lights())
		_update_aircraft_lights(t)
		_present_ambient(true)
		var scan := TopView.new()
		var previous := _camera.compositor
		if traced:
			var compositor := Compositor.new()
			compositor.compositor_effects = [scan]
			if previous != null:
				compositor.compositor_effects = previous.compositor_effects + compositor.compositor_effects
			_camera.compositor = compositor
			RenderingServer.call_on_render_thread(scan.prepare.bind(centre))
			for draw in 900:
				await RenderingServer.frame_post_draw
				if _ray_tracing.state == _ray_tracing.State.FAILED:
					scan.failure = "RT admission failed"
					break
				if not scan.failure.is_empty():
					break
				if _ray_tracing.owns_aircraft() and not _ray_tracing.engine_builds_pending() and _ray_tracing.cues_settled():
					break
			if not _ray_tracing.owns_aircraft() or not _ray_tracing.cues_settled():
				scan.failure = "Unsettled aircraft"
		elif RenderingServer.has_method(&"openrc_rt_get_status"):
			var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
			if status.get("active",false) or status.get("tlas_instances",0) != 0:
				scan.failure = "Expected idle engine"
		for draw in 20:
			await RenderingServer.frame_post_draw
		var report := {"step":"VQ-RTL-V1d","camera":str(locked),"centre":str(centre),"fov":_camera.fov,
				"args":Array(user_args),"frames":{},"msaa":get_viewport().msaa_3d,"path":OS.get_environment("OPENRC_RT_PASS")}
		var directory := out.get_base_dir()
		DirAccess.make_dir_recursive_absolute(directory)
		# Rate 0 holds each pose. Rate 10 deliberately advances three
		# metres per draw, wider than the aircraft shadow at noon.
		for rate: int in [30,60,120,10,0]:
			if not scan.failure.is_empty():
				break
			var step := 120 / rate if rate > 0 else 1
			for index in range(-12,13,step):
				var key := "%d_%d" % [rate,index]
				var offset := index*0.25
				pose.pos = centre + Vector3.RIGHT*offset
				if OS.get_environment("OPENRC_RT_PASS") == "bank":
					pose.basis = Frames.attitude_to_render(PI*0.5,0.0,deg_to_rad(index*4.0))
				_render_pose(pose,c,0.0)
				_camera.global_transform = locked
				for settle in (8 if rate == 0 or index == -12 else 0):
					await RenderingServer.frame_post_draw
				if traced:
					RenderingServer.call_on_render_thread(scan.arm.bind(key))
				await RenderingServer.frame_post_draw
				if not scan.failure.is_empty():
					break
				var frame := ViewportColor.display_image(get_viewport().get_texture().get_image(),get_viewport().use_hdr_2d)
				var image := frame.get_region(Rect2i(512,400,896,464))
				var file := directory.path_join(key+".png")
				if image.save_png(file) != OK:
					scan.failure = "Cannot save pilot region"
					break
				report.frames[key] = {"offset_m":offset,"root":str(_airplane.root.global_transform),
						"cg_px":str(_camera.unproject_position(pose.pos)),"sha256":FileAccess.get_sha256(file)}
		if traced:
			for draw in 16:
				await RenderingServer.frame_post_draw
				RenderingServer.force_sync()
				if scan.frames.size() == report.frames.size():
					break
			_camera.compositor = previous
			RenderingServer.call_on_render_thread(scan.release)
			RenderingServer.force_sync()
			for key: String in report.frames:
				if not scan.frames.has(key):
					scan.failure = "Missing frame " + key
					break
				var row: Dictionary = scan.frames[key]
				var raw := FileAccess.open(directory.path_join(key+".bin"),FileAccess.WRITE)
				if raw == null:
					scan.failure = "Cannot save hits"
					break
				raw.store_buffer(row.ids)
				raw.close()
				row.erase("ids")
				report.frames[key].merge(row)
		report.failure = scan.failure
		report.flags = _ray_tracing.describe().get("engine_status",{}).get("debug_flags",-1) if traced else 0
		var result := FileAccess.open(out,FileAccess.WRITE)
		if result == null:
			get_tree().quit(2)
			return
		result.store_string(JSON.stringify(report,"  ")+"\n")
		result.close()
		print("V1d ",report.frames.size()," ",scan.failure)
		get_tree().quit(0 if scan.failure.is_empty() and report.frames.size() == 73 else 1)


func _initialize() -> void:
	if not OS.get_environment("OPENRC_RT_FIELD_BUDGET").is_empty():
		printerr("V1d requires a full-rate High reference. Unset OPENRC_RT_FIELD_BUDGET.")
		quit(2)
		return
	root.add_child.call_deferred(Flight.new())
