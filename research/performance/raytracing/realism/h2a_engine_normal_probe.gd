## VQ-RTL-H2a. Trace the engine TLAS and consume the renderer's own per-BLAS edge buffer.
extends "h1_material_identity_probe.gd"

const NORMAL_FLAGS := 8 | 64
const TOTAL_RAYS := 5
const WIDTH := 1.9
const HEIGHT := 0.7
const TRACE := """#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x=1) in;
layout(set=0,binding=0) uniform accelerationStructureEXT scene;
layout(set=0,binding=1,std430) readonly buffer MaterialTable { uint words[]; };
struct Edges { vec4 a; vec4 b; };
layout(set=0,binding=2,std430) readonly buffer Surface { Edges edges[]; };
layout(set=0,binding=5,std430) readonly buffer SecondSurface { Edges second_edges[]; };
layout(set=0,binding=3,std430) readonly buffer Inputs { vec4 origins[]; };
struct Hit { ivec4 address; vec4 face; uvec4 identity; vec4 secondary; };
layout(set=0,binding=4,std430) writeonly buffer Results { Hit hits[]; };
layout(push_constant,std430) uniform Params { uint rows; uint wrong_winding; uint pad0; uint pad1; } pc;
int trace_short(vec3 start, vec3 direction, out float distance) {
	rayQueryEXT query;
	rayQueryInitializeEXT(query,scene,gl_RayFlagsOpaqueEXT,0xffu,start,0.0,direction,0.02);
	while (rayQueryProceedEXT(query)) {}
	distance = -1.0;
	if (rayQueryGetIntersectionTypeEXT(query,true) == gl_RayQueryCommittedIntersectionTriangleEXT) {
		distance = rayQueryGetIntersectionTEXT(query,true);
		return rayQueryGetIntersectionInstanceIdEXT(query,true);
	}
	return -1;
}

void main() {
	uint i=gl_GlobalInvocationID.x;
	rayQueryEXT q;
	rayQueryInitializeEXT(q,scene,gl_RayFlagsOpaqueEXT,0xffu,origins[i].xyz,0.0,vec3(0,0,-1),4.0);
	while (rayQueryProceedEXT(q)) {}
	Hit h;
	h.address=ivec4(-1);
	h.face=vec4(0);
	h.secondary=vec4(-1);
	h.identity=uvec4(0u,0u,words[12u*pc.rows],words[12u*pc.rows+1u]);
	if (rayQueryGetIntersectionTypeEXT(q,true)==gl_RayQueryCommittedIntersectionTriangleEXT) {
		int inst=rayQueryGetIntersectionInstanceIdEXT(q,true);
		int geom=rayQueryGetIntersectionGeometryIndexEXT(q,true);
		int prim=rayQueryGetIntersectionPrimitiveIndexEXT(q,true);
		h.address=ivec4(inst,geom,prim,rayQueryGetIntersectionInstanceCustomIndexEXT(q,true));
		if (uint(inst)<pc.rows && geom==0 && uint(prim)<words[12*inst+3] && uint(prim)<uint(inst == 0 ? edges.length() : second_edges.length())) {
			h.identity.xy=uvec2(words[12*inst],words[12*inst+1]);
			mat3 to_world=mat3(rayQueryGetIntersectionObjectToWorldEXT(q,true));
			Edges e = inst == 0 ? edges[prim] : second_edges[prim];
			vec3 a=to_world*e.a.xyz;
			vec3 b=to_world*e.b.xyz;
			vec3 n=normalize(pc.wrong_winding==0u ? cross(a,b) : cross(b,a));
			float t = rayQueryGetIntersectionTEXT(q,true);
			h.face=vec4(n,t);
			vec3 p = origins[i].xyz + vec3(0,0,-t);
			vec3 outward = n.z < 0.0 ? -n : n;
			float bias = 8.0 * 1.1920928955078125e-7 * max(1.0,max(max(abs(p.x),abs(p.y)),abs(p.z)));
			vec3 start = p + bias * outward;
			float ignored, back;
			int away_id = trace_short(start,outward,ignored);
			int back_id = trace_short(start,-outward,back);
			h.secondary = vec4(float(away_id),float(back_id),back,bias);
		}
	}
	hits[i]=h;
}
"""

var _origins := PackedFloat32Array()
var _answers: Array[Dictionary] = []


func _initialize() -> void:
	super._initialize()
	_report = {"fixture": "VQ-RTL-H2a engine", "format": 1, "captures": [], "errors": []}
	_mutate = "--wrong-winding" in OS.get_cmdline_user_args()


func _surface(compressed: bool, rise: float, wide_indices := false) -> ArrayMesh:
	# Two indexed planes share an edge. Switch vertex order when testing non-indexed input.
	var corners := PackedVector3Array([Vector3(-1.2+WIDTH,-0.3+HEIGHT,0.11+rise),
			Vector3(-1.2,-0.3+HEIGHT,0.11), Vector3(-1.2+WIDTH,-0.3,0.11), Vector3(-1.2,-0.3,0.11)])
	var indices := PackedInt32Array([3,2,1,2,0,1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var vertices := PackedVector3Array()
	if compressed:
		# Prepend an off-axis triangle. The final measured index is the low half of an odd last word.
		vertices = corners.duplicate()
		vertices.append_array(PackedVector3Array([Vector3(0,1,0.11), Vector3(0.3,1,0.11), Vector3(0,1.4,0.11)]))
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([4,5,6]) + indices
	elif wide_indices:
		vertices = corners.duplicate()
		vertices.resize(65537)
		vertices[65536] = corners[0]
		indices[4] = 65536
		arrays[Mesh.ARRAY_INDEX] = indices
	else:
		for k in indices:
			vertices.append(corners[k])
	arrays[Mesh.ARRAY_VERTEX] = vertices
	# Deliberately flat shading normals. A shading-normal lookup fails on the tilted plane.
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	for i in vertices.size():
		normals.append(Vector3(0,0,1))
		tangents.append_array(PackedFloat32Array([1,0,0,1]))
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if compressed else 0)
	return mesh


func _run() -> void:
	await process_frame
	if not RenderingServer.has_method(&"openrc_rt_get_status"):
		_report.errors.append("Missing ray-query renderer")
		_finish()
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(2,0,14)
	camera.current = true
	for i in 2:
		_mats.append(StandardMaterial3D.new())
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	RenderingServer.call(&"openrc_rt_set_debug_flags", NORMAL_FLAGS)
	RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	RenderingServer.call_on_render_thread(_setup_gpu)
	RenderingServer.force_sync()
	if not _report.errors.is_empty():
		_finish()
		return
	for mode: String in ["unindexed_float", "indexed_unorm16", "mixed"]:
		var compressed := mode == "indexed_unorm16"
		var rise := 0.59 if compressed else 0.38
		var wide_indices := mode == "mixed"
		var mesh := _surface(compressed, rise, wide_indices)
		if mesh.get_surface_count() != 1:
			_report.errors.append("Could not create test mesh")
			break
		var format := mesh.surface_get_format(0)
		if bool(format & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != compressed or bool(format & Mesh.ARRAY_FORMAT_INDEX) != (compressed or wide_indices):
			_report.errors.append("Unexpected Godot surface layout")
			break
		var transforms: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D(
				Basis(Vector3.UP, 0.19) * Basis.from_scale(Vector3(-1.4,1.6,0.7)), Vector3(6.0,0.2,-0.5))]
		var second_mesh := _surface(true, 0.83) if mode == "mixed" else mesh
		var rises := [rise, 0.83 if mode == "mixed" else rise]
		var objects: Array[MeshInstance3D] = []
		for i in 2:
			var instance := MeshInstance3D.new()
			instance.mesh = mesh if i == 0 else second_mesh
			instance.material_override = _mats[i]
			instance.transform = transforms[i]
			root.add_child(instance)
			_mark(instance,i)
			objects.append(instance)
		_set_answers(transforms,rises,[int(compressed), int(compressed or mode == "mixed")])

		await _settle()
		var sample := _capture_normals(mode,format)
		if sample.get("shared") != (mode != "mixed"):
			_report.errors.append("%s unexpected sharing between edge buffers" % mode)
		if mode == "indexed_unorm16":
			await _mirrored_seam(objects[1], rise, format)
		if mode == "unindexed_float" and sample.has("edge_rid"):
			# Edit one position on the same mesh RID. Only triangle 1 uses this unindexed corner.
			var new_rise := 0.74
			var height_bytes := PackedByteArray()
			height_bytes.resize(4)
			height_bytes.encode_float(0,0.11 + new_rise)
			mesh.surface_update_vertex_region(0,4 * 12 + 8,height_bytes)
			_set_answers(transforms,[new_rise,new_rise],[0,0])
			await _settle()
			var edited := _capture_normals("edited_float",format)
			if edited.get("edge_rid") == sample.edge_rid or edited.generation <= sample.generation:
				_report.errors.append("In-place mesh edit retained the old edge buffer or generation")
			# Rebuild the BLAS with edge tracing off. Copy its inputs in a later frame.
			RenderingServer.call(&"openrc_rt_set_debug_flags", 8)
			var delayed_rise := 0.46
			height_bytes.encode_float(0,0.11 + delayed_rise)
			mesh.surface_update_vertex_region(0,4 * 12 + 8,height_bytes)
			_set_answers(transforms,[delayed_rise,delayed_rise],[0,0])
			await _settle()
			RenderingServer.call_on_render_thread(_inspect_edges_off)
			RenderingServer.force_sync()
			RenderingServer.call(&"openrc_rt_set_debug_flags", NORMAL_FLAGS)
			await _settle()
			var delayed := _capture_normals("delayed_float",format)
			if delayed.get("edge_rid") == edited.get("edge_rid") or delayed.generation <= edited.generation:
				_report.errors.append("Re-enabled edges did not publish a fresh stream")
		if mode == "mixed":
			RenderingServer.call(&"openrc_rt_set_debug_flags", NORMAL_FLAGS | 16)
			await _settle()
			RenderingServer.call_on_render_thread(_inspect_rollback)
			RenderingServer.force_sync()
		for object in objects:
			object.queue_free()
		await _settle()
	_finish()


func _mirrored_seam(right: MeshInstance3D, rise: float, format: int) -> void:
	# Join the two high edges. Avoid rays exactly on the tie between instances.
	const INSET_M := 0.001
	var seam := WIDTH - 1.2
	right.transform = Transform3D(Basis.FLIP_X, Vector3(2.0 * seam, 0, 0))
	_origins.clear()
	_answers.clear()
	for side in 2:
		var sign_x := 1.0 if side == 0 else -1.0
		# Reflecting X reverses winding. Derive each signed normal directly
		# from the two slopes, independently of the renderer's edge stream.
		var normal := Vector3(-rise / WIDTH, -sign_x * rise / HEIGHT, sign_x).normalized()
		for fraction: float in [0.25, 0.75]:
			var z := 0.11 + rise * (fraction - INSET_M / WIDTH)
			_origins.append_array(PackedFloat32Array([seam - sign_x * INSET_M, -0.3 + HEIGHT * fraction, z + 1.0, 0.0]))
			_answers.append({"material": "%016x" % _mats[side].get_rid().get_id(), "custom": COLORS[side],
					"primitive": 2, "normal": normal})
	_origins.append_array(PackedFloat32Array([-8.0, 0.0, 1.0, 0.0]))
	await _settle()
	var sample := _capture_normals("mirrored_seam", format)
	sample.inset_m = INSET_M
	if not sample.get("shared", false):
		_report.errors.append("Expected both sides of the seam to use the same edge buffer")


func _set_answers(transforms: Array[Transform3D], rises: Array, first_primitive: Array) -> void:
	_origins.clear()
	_answers.clear()
	for i in transforms.size():
		var rise: float = rises[i]
		for primitive in 2:
			var xy := 1.0/3.0 if primitive == 0 else 2.0/3.0
			var z := 0.11 if primitive == 0 else 0.11 + rise/3.0
			var p := transforms[i] * Vector3(-1.2+WIDTH*xy,-0.3+HEIGHT*xy,z)
			_origins.append_array(PackedFloat32Array([p.x,p.y,p.z+1.0,0.0]))
			var n := Vector3(0,0,1) if primitive == 0 else Vector3(-rise/WIDTH,-rise/HEIGHT,1)
			n = (transforms[i].basis.inverse().transposed()*n).normalized() * signf(transforms[i].basis.determinant())
			_answers.append({"material": "%016x" % _mats[i].get_rid().get_id(), "custom": COLORS[i],
					"primitive": primitive + int(first_primitive[i]), "normal": n})
	_origins.append_array(PackedFloat32Array([-8.0,0.0,1.0,0.0]))


func _capture_normals(mode: String, format: int) -> Dictionary:
	var sample := _read_gpu()
	var data: PackedByteArray = sample.get("bytes",PackedByteArray())
	sample.erase("bytes")
	sample.mode = mode
	sample.format_bits = format
	sample.hits = []
	_report.captures.append(sample)
	if data.size() != 64 * TOTAL_RAYS:
		_report.errors.append("%s missing GPU results: %s" % [sample.mode,sample.get("error","")])
		return sample
	_check_hits(data,sample)
	return sample


func _setup_gpu() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_report.errors.append("Missing RenderingDevice")
		return
	var source := RDShaderSource.new()
	source.source_compute = TRACE
	var spirv := _rd.shader_compile_spirv_from_source(source,false)
	if spirv.compile_error_compute != "":
		_report.errors.append(spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv,"H2a renderer face normals")
	if _shader.is_valid():
		_pipeline = _rd.compute_pipeline_create(_shader)
	_hits = _rd.storage_buffer_create(64 * TOTAL_RAYS)
	if not _pipeline.is_valid() or not _hits.is_valid():
		_report.errors.append("Cannot initialize GPU query")


func _dispatch(result: Dictionary) -> void:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var edges: Array = status.get("material_probe_edges", [])
	var tlas: RID = status.get("material_probe_tlas", RID())
	var table: RID = status.get("material_probe_table", RID())
	result.generation = int(status.get("material_probe_generation",0))
	result.attempt = int(status.get("material_probe_attempt",0))
	result.count = int(status.get("material_probe_count",0))
	result.edge_handles = edges.size()
	result.edge_bytes = int(status.get("material_probe_edge_bytes", 0))
	result.shared = edges.size() == 2 and edges[0] == edges[1]
	if edges.size() != 2 or not tlas.is_valid() or not table.is_valid() or result.count != 2 \
			or result.generation <= 0 or result.generation != result.attempt:
		result.error = "Expected two current TLAS rows with edge streams"
		return
	var edge: RID = edges[0]
	result.edge_rid = "%016x" % edge.get_id()
	var second: RID = edges[1]
	if not edge.is_valid() or not second.is_valid():
		result.error = "Missing edge stream"
		return
	var origins := _rd.storage_buffer_create(_origins.size()*4,_origins.to_byte_array())
	if not origins.is_valid():
		result.error = "Cannot allocate ray origins"
		return
	var bindings: Array[RDUniform] = [
			_uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE,0,tlas),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,1,table),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,2,edge),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,3,origins),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,4,_hits),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER,5,second)]
	var set_id := _rd.uniform_set_create(bindings,_shader,0)
	if set_id.is_valid():
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list,_pipeline)
		_rd.compute_list_bind_uniform_set(list,set_id,0)
		_rd.compute_list_set_push_constant(list,PackedInt32Array([2,int(_mutate),0,0]).to_byte_array(),16)
		_rd.compute_list_dispatch(list,TOTAL_RAYS,1,1)
		_rd.compute_list_end()
		result.bytes = _rd.buffer_get_data(_hits)
		_rd.free_rid(set_id)
	_rd.free_rid(origins)


func _check_hits(data: PackedByteArray, sample: Dictionary) -> void:
	var ordinals := {}
	for i in TOTAL_RAYS:
		var o := i * 64
		var ordinal := data.decode_s32(o)
		var geom := data.decode_s32(o+4)
		var prim := data.decode_s32(o+8)
		var custom := data.decode_s32(o+12)
		var material := "%08x%08x" % [data.decode_u32(o+36), data.decode_u32(o+32)]
		var n := Vector3(data.decode_float(o+16),data.decode_float(o+20),data.decode_float(o+24))
		var t := data.decode_float(o+28)
		var away := data.decode_float(o+48)
		var back_id := data.decode_float(o+52)
		var back_distance := data.decode_float(o+56)
		var bias := data.decode_float(o+60)
		var tag := data.decode_u64(o+40)
		if tag != sample.generation:
			_report.errors.append("%s ray %d generation mismatch" % [sample.mode,i])
		if i == _answers.size():
			if ordinal != -1 or prim != -1 or geom != -1 or custom != -1 or n != Vector3.ZERO or t != 0.0 or away != -1.0 or back_id != -1.0:
				_report.errors.append("%s expected a clean miss" % sample.mode)
			continue
		var a: Dictionary = _answers[i]
		var expected_normal: Vector3 = a.normal
		var error := n.distance_to(expected_normal)
		var owner_ok: bool = ordinals.get_or_add(custom,ordinal) == ordinal
		var address_ok: bool = ordinal >= 0 and ordinal < 2 and geom == 0 and prim == a.primitive \
				and custom == a.custom and material == a.material and absf(t-1.0) < 0.00015 and owner_ok
		sample.hits.append({"ray": i, "ordinal": ordinal, "geometry": geom, "primitive": prim, "material": material,
				"custom": custom, "distance": t, "generation": tag, "normal": [n.x,n.y,n.z],
				"expected_normal": [expected_normal.x,expected_normal.y,expected_normal.z], "error": error,
				"away": away, "back_id": back_id, "back_distance_m": back_distance, "bias_m": bias})
		if away != -1.0 or back_id != float(ordinal) or bias <= 0.0 or absf(back_distance - bias) > 0.000001:
			_report.errors.append("%s ray %d secondary origin mismatch" % [sample.mode,i])
		if not address_ok:
			_report.errors.append("%s ray %d wrong hit identity" % [sample.mode,i])
		if not (error < 0.00015):
			_report.errors.append("%s ray %d wrong world-space normal" % [sample.mode,i])
	if ordinals.size() != 2 or ordinals.values()[0] == ordinals.values()[1]:
		_report.errors.append("%s expected two different TLAS ordinals" % sample.mode)


func _inspect_edges_off() -> void:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var pair: RID = status.get("material_probe_tlas", RID())
	var edges: Array = status.get("material_probe_edges", [])
	_report.edges_off = {"has_tlas": pair.is_valid(), "handles": edges.size()}
	if not pair.is_valid() or not edges.is_empty():
		_report.errors.append("Disabling edges did not preserve the H1-only publication")


func _inspect_rollback() -> void:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var edges: Array = status.get("material_probe_edges", [])
	var generation := int(status.get("material_probe_generation",0))
	var attempt := int(status.get("material_probe_attempt",0))
	var reason: String = status.get("material_probe_result","")
	_report.rollback = {"generation": generation, "attempt": attempt, "reason": reason, "edge_handles": edges.size()}
	if reason != "upload_failed" or generation <= 0 or generation >= attempt or not edges.is_empty():
		_report.errors.append("Expected retained H1 pair to withhold current-frame edge handles")


func _finish() -> void:
	if _rd != null:
		RenderingServer.call_on_render_thread(_release_gpu)
		RenderingServer.force_sync()
	if RenderingServer.has_method(&"openrc_rt_set_engine_scene"):
		RenderingServer.call(&"openrc_rt_set_debug_flags",0)
		RenderingServer.call(&"openrc_rt_set_engine_scene",root.get_world_3d().scenario,false)
	_report.wrong_winding = _mutate
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.engine = Engine.get_version_info().string
	var file := FileAccess.open(_out,FileAccess.WRITE)
	if file == null:
		_report.errors.append("Cannot write result")
	else:
		file.store_string(JSON.stringify(_report,"\t")+"\n")
		file.close()
	print("H2A-ENGINE-RESULT %d captures, %d errors -> %s" % [_report.captures.size(),_report.errors.size(),_out])
	quit(0 if _report.errors.is_empty() else 1)
