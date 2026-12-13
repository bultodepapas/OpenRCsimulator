## VQ-RTL-H2b. Compare committed hits against the authored UVs and local tangent frames.
## --wrong-uv deliberately exchanges the first two interpolation weights in the oracle.
extends "h1_material_identity_probe.gd"

const ATTRIBUTE_FLAGS := 8 | 64 | 4096
const UV := [Vector2(-1.3, 0.2), Vector2(2.2, -0.5), Vector2(0.4, 1.8),
		Vector2(1.2, 1.3), Vector2(-0.3, -1.5), Vector2(0.6, 0.1)]
const EDIT := Vector2(3.5, -2.5)
const NORMAL := [Vector3(0, 0, 1), Vector3(0, 0.6, 0.8), Vector3(0.6, 0, 0.8),
		Vector3(0, 0.6, 0.8), Vector3(0.6, 0, 0.8), Vector3(0, 0, 1)]
const TANGENT := [Vector3(0.6, 0.8, 0), Vector3(1, 0, 0), Vector3(0, 1, 0),
		Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0.6, 0.8, 0)]
const HANDEDNESS := [1.0, -1.0]
const BARY := [Vector2(0.125, 0.5), Vector2(0.5, 0.125)]
const TRACE := """#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x=1) in;
layout(set=0,binding=0) uniform accelerationStructureEXT scene;
layout(set=0,binding=1,std430) readonly buffer MaterialTable { uint words[]; };
layout(set=0,binding=2,std430) readonly buffer Surface { uvec4 blocks[]; };
struct Hit { uvec4 identity; vec4 bary_uv; vec4 normal_sign; vec4 tangent; };
layout(set=0,binding=3,std430) writeonly buffer Results { Hit hits[]; };

vec3 oct_decode(vec2 p) {
	vec3 n = vec3(p, 1.0 - abs(p.x) - abs(p.y));
	float t = max(-n.z, 0.0);
	n.xy += mix(vec2(t), vec2(-t), greaterThanEqual(n.xy, vec2(0.0)));
	return normalize(n);
}

void main() {
	uint i = gl_GlobalInvocationID.x;
	vec3 origin = i == 0u ? vec3(-1.75,0,2) : vec3(1,-0.75,2);
	rayQueryEXT q;
	rayQueryInitializeEXT(q, scene, gl_RayFlagsOpaqueEXT, 0xffu, origin, 0.0, vec3(0,0,-1), 4.0);
	while (rayQueryProceedEXT(q)) {}
	Hit hit = Hit(uvec4(0xffffffffu), vec4(0), vec4(0), vec4(0));
	if (rayQueryGetIntersectionTypeEXT(q,true) == gl_RayQueryCommittedIntersectionTriangleEXT) {
		uint ordinal = uint(rayQueryGetIntersectionInstanceIdEXT(q,true));
		uint geom = uint(rayQueryGetIntersectionGeometryIndexEXT(q,true));
		uint primitive = uint(rayQueryGetIntersectionPrimitiveIndexEXT(q,true));
		uint count = words[3];
		if (ordinal == 0u && geom == 0u && count == 2u && primitive < count) {
			hit.identity = uvec4(ordinal, primitive, words[12], words[13]);
			vec2 b = rayQueryGetIntersectionBarycentricsEXT(q,true);
			vec3 weights = vec3(1.0-b.x-b.y,b.x,b.y);
			hit.bary_uv.xy = b;
			for (uint j = 0u; j < 3u; j++) {
				// All two-block geometric faces precede the three-block corner records.
				uvec4 c = blocks[2u * count + 3u * primitive + j];
				vec2 t = unpackSnorm2x16(c.w);
				hit.bary_uv.zw += weights[j] * uintBitsToFloat(c.xy);
				hit.normal_sign += weights[j] * vec4(oct_decode(unpackSnorm2x16(c.z)), sign(t.y));
				hit.tangent.xyz += weights[j] * oct_decode(vec2(t.x, abs(t.y)*2.0-1.0));
			}
		}
	}
	hits[i] = hit;
}
"""


func _initialize() -> void:
	super._initialize()
	_mutate = "--wrong-uv" in OS.get_cmdline_user_args()
	_report = {"fixture": "VQ-RTL-H2b", "format": 1, "wrong_uv": _mutate, "captures": [], "errors": []}


func _panels(indexed: bool, compressed: bool) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var corners := [Vector3(-2,-1,0), Vector3(0,-1,0), Vector3(-2,1,0),
			Vector3(0,-1,0.5), Vector3(2,-1,0.5), Vector3(0,1,0.5)]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var order := [4,2,0,3,1,5] if indexed else [0,1,2,3,4,5]
	for k: int in order:
		var side := int(k >= 3)
		var t: Vector3 = TANGENT[k]
		vertices.append(corners[k])
		normals.append(NORMAL[k])
		tangents.append_array(PackedFloat32Array([t.x, t.y, t.z, HANDEDNESS[side]]))
		colors.append(Color8(19 + k, 141, 236))
		uvs.append(UV[k])
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if indexed:
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([2,4,1,3,0,5])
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
	camera.position = Vector3(0, 0, 6)
	camera.current = true
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	RenderingServer.call(&"openrc_rt_set_debug_flags", ATTRIBUTE_FLAGS)
	RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	RenderingServer.call_on_render_thread(_setup_gpu)
	RenderingServer.force_sync()
	if not _report.errors.is_empty():
		_finish()
		return
	for mode: String in ["unindexed_float", "indexed_float", "indexed_unorm16"]:
		var indexed := mode != "unindexed_float"
		var compressed := mode == "indexed_unorm16"
		var mesh := _panels(indexed, compressed)
		var format := mesh.surface_get_format(0)
		if bool(format & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != compressed or bool(format & Mesh.ARRAY_FORMAT_INDEX) != indexed:
			_report.errors.append("%s unexpected mesh format" % mode)
			break
		var panel := _add_instance(mesh, 0)
		panel.material_override = StandardMaterial3D.new()
		await _settle()
		_check_attributes(mode, false)
		if mode == "indexed_float":
			# Corner 2 is stored at vertex 1. The colour precedes its two float UVs.
			var stride := RenderingServer.mesh_surface_get_format_attribute_stride(format, 6)
			var offset := RenderingServer.mesh_surface_get_format_offset(format, 6, Mesh.ARRAY_TEX_UV)
			mesh.surface_update_attribute_region(0, stride + offset, PackedVector2Array([EDIT]).to_byte_array())
			await _settle()
			_check_attributes("edited_uv", true)
		panel.queue_free()
		await _settle()
	_finish()


func _query_source() -> String:
	return TRACE


func _extend_bindings(_bindings: Array[RDUniform]) -> void:
	pass


func _setup_gpu() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_report.errors.append("Missing RenderingDevice")
		return
	var source := RDShaderSource.new()
	source.source_compute = _query_source()
	var spirv := _rd.shader_compile_spirv_from_source(source, false)
	if not spirv.compile_error_compute.is_empty():
		_report.errors.append(spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv, "H2b renderer attributes")
	if _shader.is_valid():
		_pipeline = _rd.compute_pipeline_create(_shader)
	_hits = _rd.storage_buffer_create(2 * HIT_BYTES)
	if not _pipeline.is_valid() or not _hits.is_valid():
		_report.errors.append("Cannot initialize attribute query")


func _dispatch(result: Dictionary) -> void:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var tlas: RID = status.get("material_probe_tlas", RID())
	var table: RID = status.get("material_probe_table", RID())
	var edges: Array = status.get("material_probe_edges", [])
	result.generation = int(status.get("material_probe_generation", 0))
	result.attributes = status.get("material_probe_attributes", [])
	if not tlas.is_valid() or not table.is_valid() or status.get("material_probe_count") != 1 \
			or result.generation <= 0 or result.generation != status.get("material_probe_attempt") \
			or status.get("material_probe_edge_bytes") != 2 * 80 or edges.size() != 1 or not edges[0].is_valid() or result.attributes != [true]:
		result.error = "Expected one current H2b row with an attribute stream"
		return
	var bindings: Array[RDUniform] = [
			_uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 0, tlas),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, table),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, edges[0]),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 3, _hits)]
	_extend_bindings(bindings)
	var set_id := _rd.uniform_set_create(bindings, _shader, 0)
	if not set_id.is_valid():
		result.error = "Cannot bind H2b query"
		return
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, set_id, 0)
	_rd.compute_list_dispatch(list, 2, 1, 1)
	_rd.compute_list_end()
	result.bytes = _rd.buffer_get_data(_hits)
	_rd.free_rid(set_id)


func _check_attributes(mode: String, edited: bool) -> void:
	var sample := _read_gpu()
	var data: PackedByteArray = sample.get("bytes", PackedByteArray())
	sample.erase("bytes")
	sample.mode = mode
	sample.hits = []
	_report.captures.append(sample)
	if data.size() != 2 * HIT_BYTES or sample.generation <= _last_generation:
		_report.errors.append("%s invalid publication. %s" % [mode, sample.get("error", "")])
		return
	_last_generation = sample.generation
	for i in 2:
		var base := i * HIT_BYTES
		if data.decode_u32(base) != 0 or data.decode_u32(base + 4) != i or data.decode_u64(base + 8) != sample.generation:
			_report.errors.append("%s ray %d missed or reached the wrong primitive or generation" % [mode, i])
			continue
		var values := data.slice(base + 16, base + HIT_BYTES).to_float32_array()
		var b: Vector2 = BARY[i]
		var first := 1.0 - b.x - b.y
		var last: Vector2 = EDIT if edited and i == 0 else UV[3 * i + 2]
		var expected: Vector2 = UV[3 * i] * (b.x if _mutate else first) + UV[3 * i + 1] * (first if _mutate else b.x) + last * b.y
		var uv := Vector2(values[2], values[3])
		var n := Vector3(values[4], values[5], values[6])
		var t := Vector3(values[8], values[9], values[10])
		var expected_n: Vector3 = NORMAL[i * 3] * first + NORMAL[i * 3 + 1] * b.x + NORMAL[i * 3 + 2] * b.y
		var expected_t: Vector3 = TANGENT[i * 3] * first + TANGENT[i * 3 + 1] * b.x + TANGENT[i * 3 + 2] * b.y
		var errors := [Vector2(values[0], values[1]).distance_to(b), uv.distance_to(expected),
				n.distance_to(expected_n), t.distance_to(expected_t), absf(values[7] - HANDEDNESS[i])]
		sample.hits.append({"primitive": i, "barycentric": [values[0], values[1]], "uv": [uv.x, uv.y],
				"expected_uv": [expected.x, expected.y], "normal": [n.x,n.y,n.z],
				"tangent": [t.x,t.y,t.z,values[7]], "errors": errors})
		for error: float in errors:
			if not error < 0.0005:
				_report.errors.append("%s ray %d attribute mismatch" % [mode, i])
				break


func _finish() -> void:
	if _rd != null:
		RenderingServer.call_on_render_thread(_release_gpu)
		RenderingServer.force_sync()
	if RenderingServer.has_method(&"openrc_rt_set_engine_scene"):
		RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.engine = Engine.get_version_info().string
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		_report.errors.append("Cannot write result")
	else:
		file.store_string(JSON.stringify(_report, "\t") + "\n")
		file.close()
	print("H2B-RESULT %d captures, %d errors -> %s" % [_report.captures.size(), _report.errors.size(), _out])
	quit(0 if _report.errors.is_empty() else 1)
