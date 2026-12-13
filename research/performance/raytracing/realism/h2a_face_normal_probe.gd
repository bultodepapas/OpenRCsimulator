## VQ-RTL-H2a. Portable primitive edge stream on a script-built TLAS.
## Uses the F2 RenderingDevice helpers with valid geometry. Run with --out=<file> [--wrong-winding].
extends "../f2_known_answer/f2_fixture.gd"

const NORMAL_SHADER := """#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x=1) in;
layout(set=0, binding=0) uniform accelerationStructureEXT scene;
layout(set=0, binding=1, std430) readonly buffer Origins { vec4 origins[]; };
struct Edges { vec4 a; vec4 b; };
layout(set=0, binding=2, std430) readonly buffer Faces { Edges faces[]; };
layout(set=0, binding=3, std430) readonly buffer Instances { uvec2 spans[]; };
struct Result { ivec4 address; vec4 face; ivec4 secondary; vec4 distances; };
layout(set=0, binding=4, std430) writeonly buffer Results { Result results[]; };

int closest(vec3 p, vec3 dir, uint mask, out float distance) {
	rayQueryEXT q;
	rayQueryInitializeEXT(q, scene, gl_RayFlagsOpaqueEXT, mask, p, 0.0, dir, 0.02);
	while (rayQueryProceedEXT(q)) {}
	distance = -1.0;
	if (rayQueryGetIntersectionTypeEXT(q, true) != gl_RayQueryCommittedIntersectionTriangleEXT) {
		return -1;
	}
	distance = rayQueryGetIntersectionTEXT(q, true);
	return rayQueryGetIntersectionInstanceIdEXT(q, true);
}

void main() {
	uint i = gl_GlobalInvocationID.x;
	vec3 origin = origins[i].xyz;
	vec3 incident = vec3(0,0,-1);
	rayQueryEXT q;
	rayQueryInitializeEXT(q, scene, gl_RayFlagsOpaqueEXT, 1u, origin, 0.0, incident, 4.0);
	while (rayQueryProceedEXT(q)) {}
	Result h;
	h.address = ivec4(-1);
	h.face = vec4(0.0);
	h.secondary = ivec4(-1);
	h.distances = vec4(-1.0);
	if (rayQueryGetIntersectionTypeEXT(q, true) == gl_RayQueryCommittedIntersectionTriangleEXT) {
		int inst = rayQueryGetIntersectionInstanceIdEXT(q, true);
		int geom = rayQueryGetIntersectionGeometryIndexEXT(q, true);
		int prim = rayQueryGetIntersectionPrimitiveIndexEXT(q, true);
		h.address = ivec4(inst,geom,prim,0);
		if (inst >= 0 && inst < spans.length() && geom == 0 && prim >= 0 &&
				uint(prim) < spans[inst].y && spans[inst].x + uint(prim) < uint(faces.length())) {
			Edges e = faces[spans[inst].x + uint(prim)];
			mat3 to_world = mat3(rayQueryGetIntersectionObjectToWorldEXT(q,true));
			vec3 n = normalize(cross(to_world * e.a.xyz, to_world * e.b.xyz));
			float t = rayQueryGetIntersectionTEXT(q, true);
			vec3 p = origin + t * incident;
			h.address.w = 1;
			h.face = vec4(n, t);
			// Face orientation follows winding, while the origin lies on the outgoing side.
			vec3 outward = dot(n, incident) > 0.0 ? -n : n;
			float magnitude = max(max(abs(p.x),abs(p.y)),abs(p.z));
			float bias = 8.0 * 1.1920928955078125e-7 * max(1.0, magnitude);
			vec3 start = p + bias * outward;
			h.secondary.x = closest(start,outward,1u,h.distances.x);
			h.secondary.y = closest(start,outward,2u,h.distances.y);
			h.secondary.z = closest(start,-outward,1u,h.distances.z);
			h.distances.w = bias;
		}
	}
	results[i] = h;
}
"""

const STEP_Z := 0.004 # Each receiver is paired with an identical blocker translated +4 mm in world Z.
const POSITIONS := [Vector3(1, 1, 0.83), Vector3(0, 1, 0.2), Vector3(1, 0, 0.2), Vector3(0, 0, 0.2)]
const INDICES := [3, 2, 1, 2, 0, 1]

var _wrong_winding := false


func _initialize() -> void:
	super._initialize()
	_report = {"fixture": "VQ-RTL-H2a", "format": 1, "cases": [], "notes": []}
	_wrong_winding = "--wrong-winding" in OS.get_cmdline_user_args()
	_report["wrong_winding"] = _wrong_winding


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 3:
		RenderingServer.call_on_render_thread(_run_normals)
	return false


func _run_normals() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null or not _rd.has_feature(RenderingDevice.SUPPORTS_RAY_QUERY) \
			or not _rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE) \
			or not _rd.has_feature(RenderingDevice.SUPPORTS_BUFFER_DEVICE_ADDRESS):
		_check("ray query, pipeline and device address available", false)
	else:
		_run_geometry()
	_run_teardown()


func _make_sbt() -> bool:
	var shader := _compile({RenderingDevice.SHADER_STAGE_RAYGEN: RAYGEN_SRC, RenderingDevice.SHADER_STAGE_MISS: MISS_SRC,
			RenderingDevice.SHADER_STAGE_CLOSEST_HIT: CHIT_SRC}, "h2a_sbt")
	if not shader.is_valid():
		return false
	var stage := RDPipelineShader.new()
	stage.shader = shader
	var group := RDHitGroup.new()
	group.closest_hit_shader = stage
	var pipeline := _own(_rd.raytracing_pipeline_create([stage], [stage], [group], 1))
	if not pipeline.is_valid():
		return false
	_hit_sbt = _own(_rd.hit_sbt_create(pipeline, 1))
	if not _hit_sbt.is_valid():
		return false
	_sbt_range = _rd.hit_sbt_range_alloc(_hit_sbt, 1)
	return _sbt_range != 0 and _rd.hit_sbt_range_update(_hit_sbt, _sbt_range, 0, PackedInt32Array([0])) == OK


func _make_surface(compressed: bool, edges: PackedFloat32Array) -> RID:
	var stride := 8 if compressed else 12
	var bytes := PackedByteArray()
	bytes.resize(POSITIONS.size() * stride)
	for i in POSITIONS.size():
		var p: Vector3 = POSITIONS[i]
		if compressed and i == 0:
			p.z = 0.35 # Different slope makes a lookup in the float surface's span observable.
		for axis in 3:
			if compressed:
				bytes.encode_u16(i * stride + 2 * axis, roundi(p[axis] * 65535.0))
			else:
				bytes.encode_float(i * stride + 4 * axis, p[axis])
	var verts := _own(_rd.vertex_buffer_create(bytes.size(), bytes, AS_INPUT_BITS))
	var index := _index_buffer(PackedInt32Array(INDICES), RenderingDevice.INDEX_BUFFER_FORMAT_UINT16)
	var geometry := _geometry(verts, POSITIONS.size(), index, INDICES.size(), stride)
	if compressed:
		geometry.vertex_format = RenderingDevice.DATA_FORMAT_R16G16B16A16_UNORM

	# Form the sidecar in BLAS coordinates from the same indexed bytes sent to the device.
	# UNORM expansion stops at [0,1]; the decode scale and origin already live in the TLAS transform.
	for base in range(0, INDICES.size(), 3):
		var tri := PackedVector3Array()
		for j in 3:
			var offset: int = INDICES[base + j] * stride
			var v := Vector3.ZERO
			for axis in 3:
				if compressed:
					v[axis] = bytes.decode_u16(offset + 2 * axis) / 65535.0
				else:
					v[axis] = bytes.decode_float(offset + 4 * axis)
			tri.append(v)
		var a := tri[1] - tri[0]
		var b := tri[2] - tri[0]
		if _wrong_winding:
			a = -a
		edges.append_array(PackedFloat32Array([a.x, a.y, a.z, 0.0, b.x, b.y, b.z, 0.0]))
	return _build_blas([geometry], "UNORM16" if compressed else "float32")


func _binding(type: RenderingDevice.UniformType, binding: int, id: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type
	u.binding = binding
	u.add_id(id)
	return u


func _storage(bytes: PackedByteArray) -> RID:
	return _own(_rd.storage_buffer_create(bytes.size(), bytes))


func _run_geometry() -> void:
	if not _make_sbt():
		_check("allocate hit SBT", false)
		return
	var shader := _compile({RenderingDevice.SHADER_STAGE_COMPUTE: NORMAL_SHADER}, "h2a_face_normals")
	if not shader.is_valid():
		_check("compile normal shader", false, _report.notes)
		return
	var pipeline := _own(_rd.compute_pipeline_create(shader))
	if not pipeline.is_valid():
		_check("create normal pipeline", false)
		return
	var edges := PackedFloat32Array()
	var flat := _make_surface(false, edges)
	var packed := _make_surface(true, edges)
	if not flat.is_valid() or not packed.is_valid() or _failed != 0:
		return

	var decode := Transform3D(Basis.from_scale(Vector3(2.0, 0.75, 1.5)), Vector3(-0.8, -0.4, -0.3))
	var mirrored := Basis(Vector3.UP, 0.18) * Basis.from_scale(Vector3(-1.3, 1.9, 0.55))
	var transforms: Array[Transform3D] = [Transform3D.IDENTITY,
			Transform3D(Basis.IDENTITY, Vector3(5, 0, 0)) * decode,
			Transform3D(mirrored, Vector3(11, 0.2, 0.4)) * decode,
			Transform3D(mirrored, Vector3(512, 0.2, 18)) * decode,
			Transform3D(Basis.from_scale(Vector3(0.003, 1, 0.0003)), Vector3(23, 0, 0)) * decode]
	var labels := ["float", "compressed", "mirrored_nonuniform", "distant_mirrored_nonuniform", "six_mm_strut"]
	var instances: Array[RDAccelerationStructureInstance] = []
	var spans := PackedInt32Array()
	var origins := PackedFloat32Array()
	var expected: Array[Dictionary] = []
	for i in transforms.size():
		var transform := transforms[i]
		var blas := flat if i == 0 else packed
		var first := instances.size()
		instances.append(_instance(blas, transform, first, 1, INST_CULL_DISABLE))
		instances.append(_instance(blas, transform.translated(Vector3(0, 0, STEP_Z)), first + 1, 2, INST_CULL_DISABLE))
		var start := 0 if i == 0 else 2
		spans.append_array(PackedInt32Array([start, 2, start, 2]))
		for prim in 2:
			# Independent planes in authored XYZ; the two meshes have different roof slopes.
			var xy := 1.0 / 3.0 if prim == 0 else 2.0 / 3.0
			var slope := 0.63 if i == 0 else 0.15
			var z := 0.2 if prim == 0 else 0.2 + slope / 3.0
			var p := transform * Vector3(xy, xy, z)
			var n := Vector3(0, 0, 1) if prim == 0 else Vector3(-slope, -slope, 1)
			n = (transform.basis.inverse().transposed() * n).normalized() * signf(transform.basis.determinant())
			origins.append_array(PackedFloat32Array([p.x, p.y, p.z + 1.0, 0.0]))
			expected.append({"label": labels[i], "inst": first, "prim": prim, "normal": n})
	origins.append_array(PackedFloat32Array([-10, -10, 1, 0]))
	var tlas := _build_tlas(instances, "five receiver and blocker pairs")
	if not tlas.is_valid() or _failed != 0:
		return
	var output := _own(_rd.storage_buffer_create((expected.size() + 1) * 64))
	var bindings: Array[RDUniform] = [
			_binding(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 0, tlas),
			_binding(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, _storage(origins.to_byte_array())),
			_binding(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, _storage(edges.to_byte_array())),
			_binding(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 3, _storage(spans.to_byte_array())),
			_binding(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 4, output)]
	var set_id := _own(_rd.uniform_set_create(bindings, shader, 0))
	if not set_id.is_valid():
		_check("bind geometry and diagnostic output", false)
		return
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, pipeline)
	_rd.compute_list_bind_uniform_set(list, set_id, 0)
	_rd.compute_list_dispatch(list, expected.size() + 1, 1, 1)
	_rd.compute_list_end()
	var data := _rd.buffer_get_data(output)
	if data.size() != (expected.size() + 1) * 64:
		_check("read all GPU results", false)
		return
	for i in expected.size():
		_verify_face(data, i * 64, expected[i])
	var miss := expected.size() * 64
	_check("miss preserves empty address and secondary sentinels", data.decode_s32(miss) == -1 \
			and data.decode_s32(miss + 12) == -1 and data.decode_s32(miss + 32) == -1)


func _verify_face(data: PackedByteArray, o: int, expected: Dictionary) -> void:
	var label := "%s primitive %d" % [expected.label, expected.prim]
	var inst := data.decode_s32(o)
	var geom := data.decode_s32(o + 4)
	var prim := data.decode_s32(o + 8)
	var n := Vector3(data.decode_float(o + 16), data.decode_float(o + 20), data.decode_float(o + 24))
	var t := data.decode_float(o + 28)
	var oracle: Vector3 = expected.normal
	var normal_error := n.distance_to(oracle)
	_check(label + " address and distance", inst == expected.inst and geom == 0 and prim == expected.prim \
			and data.decode_s32(o + 12) == 1 and absf(t - 1.0) < 0.0001, {"instance": inst, "geometry": geom, "primitive": prim, "t": t})
	_check(label + " geometric normal", normal_error < 0.0001, {"expected": [oracle.x,oracle.y,oracle.z],
			"gpu": [n.x,n.y,n.z], "vector_error": normal_error})
	var self_out := data.decode_s32(o + 32)
	var blocker := data.decode_s32(o + 36)
	var self_in := data.decode_s32(o + 40)
	var gap := data.decode_float(o + 52)
	var back := data.decode_float(o + 56)
	var bias := data.decode_float(o + 60)
	var expected_gap := STEP_Z * absf(oracle.z) - bias
	# Budget for rounding of world-space origin, instance transform and traversal at 512 m.
	var tolerance := 0.00008 if expected.label == "distant_mirrored_nonuniform" else 0.000015
	_check(label + " secondary origin", self_out == -1 and blocker == expected.inst + 1 and self_in == expected.inst \
			and bias > 0.0 and expected_gap > tolerance and absf(gap - expected_gap) < tolerance and absf(back - bias) < tolerance,
			{"self_out": self_out, "blocker": blocker, "self_in": self_in, "gap_m": gap, "expected_gap_m": expected_gap,
			"back_to_face_m": back, "bias_m": bias, "distance_tolerance_m": tolerance})


func _finish() -> void:
	_report.merge({"passed": _passed, "failed": _failed, "engine": Engine.get_version_info().string,
			"adapter": RenderingServer.get_video_adapter_name(), "rendering_driver": RenderingServer.get_current_rendering_driver_name()})
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		printerr("H2A-RESULT cannot write " + _out)
		quit(1)
		return
	file.store_string(JSON.stringify(_report, "\t") + "\n")
	file.close()
	print("H2A-RESULT %d passed, %d failed -> %s" % [_passed, _failed, _out])
	quit(0 if _failed == 0 and _passed > 0 else 1)
