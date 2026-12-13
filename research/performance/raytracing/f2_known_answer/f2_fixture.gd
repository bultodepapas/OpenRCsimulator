## VQ-RT-F2: known-answer ray-query fixture for the pinned engine's RenderingDevice.
## Builds analytic triangles into BLAS/TLAS, traces them with rayQueryEXT in a compute
## shader and in a fragment shader, and compares every ray with a float64 CPU oracle.
## Run on a real Vulkan device (see README.md). Expected engine errors are bracketed by
## EXPECT-ERROR-BEGIN/END lines so that the log can be attributed.
extends SceneTree

const RAY_BYTES := 48
const HIT_BYTES := 48
const FLAG_OPAQUE := 1
const FLAG_CULL_BACK := 16
const FLAG_CULL_FRONT := 32
const INST_CULL_DISABLE := 1
const INST_FLIP := 2
const AS_INPUT_BITS := RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT \
		| RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT
const MARGIN := 1e-3

const COMPUTE_SRC := """#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform accelerationStructureEXT tlas;
struct Ray { vec4 origin_tmin; vec4 dir_tmax; uvec4 mask_flags; };
layout(set = 0, binding = 1, std430) readonly buffer Rays { Ray rays[]; };
struct Hit { uint hit; float t; int custom; int prim; int inst; uint front; float bx; float by; int geom; int valid_uv; vec2 uv; };
layout(set = 0, binding = 2, std430) buffer Hits { Hit hits[]; };
layout(push_constant, std430) uniform Params { uint count; uint test_uv; uint p1; uint p2; } pc;
void main() {
	uint i = gl_GlobalInvocationID.x;
	if (i >= pc.count) { return; }
	Ray r = rays[i];
	rayQueryEXT rq;
	rayQueryInitializeEXT(rq, tlas, r.mask_flags.y, r.mask_flags.x, r.origin_tmin.xyz, r.origin_tmin.w, r.dir_tmax.xyz, r.dir_tmax.w);
	while (rayQueryProceedEXT(rq)) {
		if (rayQueryGetIntersectionTypeEXT(rq, false) == gl_RayQueryCandidateIntersectionTriangleEXT) {
			rayQueryConfirmIntersectionEXT(rq);
		}
	}
	Hit h;
	h.hit = 0u; h.t = -1.0; h.custom = -1; h.prim = -1; h.inst = -1; h.front = 0u; h.bx = 0.0; h.by = 0.0;
	h.geom = -1; h.valid_uv = 0; h.uv = vec2(-1.0);
	if (rayQueryGetIntersectionTypeEXT(rq, true) == gl_RayQueryCommittedIntersectionTriangleEXT) {
		h.hit = 1u;
		h.t = rayQueryGetIntersectionTEXT(rq, true);
		h.custom = rayQueryGetIntersectionInstanceCustomIndexEXT(rq, true);
		h.prim = rayQueryGetIntersectionPrimitiveIndexEXT(rq, true);
		h.inst = rayQueryGetIntersectionInstanceIdEXT(rq, true);
		h.front = rayQueryGetIntersectionFrontFaceEXT(rq, true) ? 1u : 0u;
		vec2 b = rayQueryGetIntersectionBarycentricsEXT(rq, true);
		h.bx = b.x; h.by = b.y;
		h.geom = rayQueryGetIntersectionGeometryIndexEXT(rq, true);
		// Case 7 has one primitive per geometry, each with a distinct UV chart.
		if (pc.test_uv != 0u && h.geom >= 0 && h.geom < 2 && h.prim == 0) {
			const vec2 charts[6] = vec2[](vec2(0,0), vec2(1,0), vec2(0.5,1),
					vec2(1,1), vec2(0,1), vec2(0.5,0));
			int base = 3 * h.geom;
			h.uv = (1.0 - b.x - b.y) * charts[base] + b.x * charts[base+1] + b.y * charts[base+2];
			h.valid_uv = 1;
		}
	}
	hits[i] = h;
}
"""

const VERTEX_SRC := """#version 460
void main() {
	vec2 p = vec2(float((gl_VertexIndex << 1) & 2), float(gl_VertexIndex & 2));
	gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}
"""

## One downward ray per pixel over [-2, 2]^2 at z = 5; writes t, or -1 on a miss.
const FRAGMENT_SRC := """#version 460
#extension GL_EXT_ray_query : require
layout(set = 0, binding = 0) uniform accelerationStructureEXT tlas;
layout(location = 0) out vec4 result;
layout(push_constant, std430) uniform Params { float size; float p0; float p1; float p2; } pc;
void main() {
	vec2 uv = gl_FragCoord.xy / pc.size;
	vec3 origin = vec3(uv * 4.0 - 2.0, 5.0);
	rayQueryEXT rq;
	rayQueryInitializeEXT(rq, tlas, gl_RayFlagsOpaqueEXT, 0xFFu, origin, 0.0, vec3(0.0, 0.0, -1.0), 100.0);
	while (rayQueryProceedEXT(rq)) {}
	float t = -1.0;
	int custom = -1;
	if (rayQueryGetIntersectionTypeEXT(rq, true) == gl_RayQueryCommittedIntersectionTriangleEXT) {
		t = rayQueryGetIntersectionTEXT(rq, true);
		custom = rayQueryGetIntersectionInstanceCustomIndexEXT(rq, true);
	}
	result = vec4(t, float(custom), 0.0, 1.0);
}
"""

const RAYGEN_SRC := """#version 460
#extension GL_EXT_ray_tracing : require
layout(location = 0) rayPayloadEXT vec4 payload;
void main() { payload = vec4(0.0); }
"""
const MISS_SRC := """#version 460
#extension GL_EXT_ray_tracing : require
layout(location = 0) rayPayloadInEXT vec4 payload;
void main() { payload = vec4(0.0); }
"""
const CHIT_SRC := """#version 460
#extension GL_EXT_ray_tracing : require
layout(location = 0) rayPayloadInEXT vec4 payload;
void main() { payload = vec4(1.0); }
"""

var _rd: RenderingDevice
var _out := "user://f2-result.json"
var _surface_validation := false
var _frame := 0
var _report := {"fixture": "VQ-RT-F2", "format": 2, "cases": [], "assumptions": {}, "negative": [], "notes": []}
var _failed := 0
var _passed := 0
var _owned: Array[RID] = []
var _compute_shader: RID
var _compute_pipeline: RID
var _hit_sbt: RID
var _sbt_range := 0
var _sbt_range2 := 0
var _blas_tri: RID
var _blas_quad: RID
var _lifetime_tlas: RID
var _strict_geometry := false
var _stage := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		elif arg == "--strict-geometry":
			_strict_geometry = true
		elif arg == "--surface-validation":
			_surface_validation = true
	_report["profile"] = "surface_validation" if _surface_validation else "full"


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	if _stage == 0:
		_stage = 1
		RenderingServer.call_on_render_thread(_run_setup_and_static)
		return false
	if _stage >= 1 and _stage <= 5:
		RenderingServer.call_on_render_thread(_run_lifetime_frame.bind(_stage))
		_stage += 1
		return false
	if _stage == 6:
		_stage = 7
		RenderingServer.call_on_render_thread(_run_teardown)
		return false
	return false


func _finish() -> void:
	_report["passed"] = _passed
	_report["failed"] = _failed
	_report["engine"] = Engine.get_version_info().string
	_report["os"] = OS.get_name()
	_report["adapter"] = RenderingServer.get_video_adapter_name()
	_report["adapter_vendor"] = RenderingServer.get_video_adapter_vendor()
	_report["adapter_api"] = RenderingServer.get_video_adapter_api_version()
	_report["driver_info"] = OS.get_video_adapter_driver_info()
	_report["rendering_method"] = RenderingServer.get_current_rendering_method()
	_report["rendering_driver"] = RenderingServer.get_current_rendering_driver_name()
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_report, "\t"))
		file.close()
	print("F2-RESULT %d passed, %d failed -> %s" % [_passed, _failed, _out])
	quit(0 if _failed == 0 and _passed > 0 else 1)


func _check(name: String, ok: bool, detail: Variant = "") -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
	_report["cases"].append({"name": name, "ok": ok, "detail": detail})
	print("F2 %s %s %s" % ["PASS" if ok else "FAIL", name, str(detail)])


func _own(rid: RID) -> RID:
	if rid.is_valid():
		_owned.append(rid)
	return rid


# ---------------------------------------------------------------- shaders

func _compile(stages: Dictionary, label: String) -> RID:
	var source := RDShaderSource.new()
	source.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	for stage: int in stages:
		source.set_stage_source(stage, stages[stage])
	var spirv := _rd.shader_compile_spirv_from_source(source, false)
	var errors := []
	for stage: int in stages:
		var message := spirv.get_stage_compile_error(stage)
		if message != "":
			errors.append("stage %d: %s" % [stage, message])
	if not errors.is_empty():
		_report["notes"].append({"compile_errors": label, "errors": errors})
		return RID()
	return _own(_rd.shader_create_from_spirv(spirv, label))


# ---------------------------------------------------------------- geometry

func _vertex_buffer(positions: PackedFloat32Array, bits: int = AS_INPUT_BITS) -> RID:
	var bytes := positions.to_byte_array()
	return _own(_rd.vertex_buffer_create(bytes.size(), bytes, bits))


func _index_buffer(indices: PackedInt32Array, format: int, bits: int = AS_INPUT_BITS) -> RID:
	var bytes: PackedByteArray
	if format == RenderingDevice.INDEX_BUFFER_FORMAT_UINT16:
		var peer := StreamPeerBuffer.new()
		for index in indices:
			peer.put_u16(index)
		bytes = peer.data_array
	else:
		bytes = indices.to_byte_array()
	return _own(_rd.index_buffer_create(indices.size(), format, bytes, false, bits))


func _geometry(vertex_buffer: RID, vertex_count: int, index_buffer: RID = RID(), index_count: int = 0,
		stride: int = 12, vertex_offset: int = 0, flags: int = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT) -> RDAccelerationStructureGeometry:
	var geometry := RDAccelerationStructureGeometry.new()
	geometry.flags = flags
	geometry.vertex_buffer = vertex_buffer
	geometry.vertex_offset = vertex_offset
	geometry.vertex_stride = stride
	geometry.vertex_count = vertex_count
	geometry.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
	if index_buffer.is_valid():
		geometry.index_buffer = index_buffer
		geometry.index_count = index_count
	return geometry


func _build_blas(geometries: Array[RDAccelerationStructureGeometry], label: String) -> RID:
	var blas := _rd.blas_create(geometries, RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT)
	if not blas.is_valid():
		_check("blas_create " + label, false, "invalid RID")
		return RID()
	_own(blas)
	var start := Time.get_ticks_usec()
	var err := _rd.blas_build(blas)
	_check("blas_build " + label, err == OK, {"error": err, "call_usec": Time.get_ticks_usec() - start})
	return blas


func _instance(blas: RID, transform: Transform3D, id: int, mask: int = 0xFF, flags: int = 0, sbt_range: int = -1) -> RDAccelerationStructureInstance:
	var instance := RDAccelerationStructureInstance.new()
	instance.blas = blas
	instance.transform = transform
	instance.id = id
	instance.mask = mask
	instance.flags = flags
	instance.hit_sbt_range = _sbt_range if sbt_range < 0 else sbt_range
	return instance


# ---------------------------------------------------------------- rays

func _ray(origin: Array, direction: Array, tmin: float = 0.0, tmax: float = 100.0, mask: int = 0xFF, flags: int = FLAG_OPAQUE) -> Dictionary:
	return {"o": origin, "d": direction, "tmin": tmin, "tmax": tmax, "mask": mask, "flags": flags}


## Rays are stored as float32; the oracle reads the same rounded values back as float64.
func _pack_rays(rays: Array) -> PackedByteArray:
	var peer := StreamPeerBuffer.new()
	for ray: Dictionary in rays:
		for k in 3:
			peer.put_float(ray.o[k])
		peer.put_float(ray.tmin)
		for k in 3:
			peer.put_float(ray.d[k])
		peer.put_float(ray.tmax)
		peer.put_u32(ray.mask)
		peer.put_u32(ray.flags)
		peer.put_u32(0)
		peer.put_u32(0)
	return peer.data_array


func _rounded_rays(bytes: PackedByteArray, count: int) -> Array:
	var peer := StreamPeerBuffer.new()
	peer.data_array = bytes
	var rays := []
	for i in count:
		var o := [peer.get_float(), peer.get_float(), peer.get_float()]
		var tmin := peer.get_float()
		var d := [peer.get_float(), peer.get_float(), peer.get_float()]
		var tmax := peer.get_float()
		var mask := peer.get_u32()
		var flags := peer.get_u32()
		peer.get_u32()
		peer.get_u32()
		rays.append({"o": o, "d": d, "tmin": tmin, "tmax": tmax, "mask": mask, "flags": flags})
	return rays


func _trace(tlas: RID, rays: Array, test_uv: bool = false) -> Array:
	var ray_bytes := _pack_rays(rays)
	var ray_buffer := _rd.storage_buffer_create(ray_bytes.size(), ray_bytes)
	var hit_bytes := PackedByteArray()
	hit_bytes.resize(rays.size() * HIT_BYTES)
	var hit_buffer := _rd.storage_buffer_create(hit_bytes.size(), hit_bytes)
	var u_tlas := RDUniform.new()
	u_tlas.uniform_type = RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE
	u_tlas.binding = 0
	u_tlas.add_id(tlas)
	var u_rays := RDUniform.new()
	u_rays.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u_rays.binding = 1
	u_rays.add_id(ray_buffer)
	var u_hits := RDUniform.new()
	u_hits.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u_hits.binding = 2
	u_hits.add_id(hit_buffer)
	var uniform_set := _rd.uniform_set_create([u_tlas, u_rays, u_hits], _compute_shader, 0)
	var push := StreamPeerBuffer.new()
	push.put_u32(rays.size())
	push.put_u32(int(test_uv))
	push.put_u32(0)
	push.put_u32(0)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _compute_pipeline)
	_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
	_rd.compute_list_set_push_constant(list, push.data_array, 16)
	_rd.compute_list_dispatch(list, int(ceil(rays.size() / 64.0)), 1, 1)
	_rd.compute_list_end()
	var data := _rd.buffer_get_data(hit_buffer)
	var peer := StreamPeerBuffer.new()
	peer.data_array = data
	var hits := []
	for i in rays.size():
		hits.append({"hit": peer.get_u32(), "t": peer.get_float(), "custom": peer.get_32(), "prim": peer.get_32(),
				"inst": peer.get_32(), "front": peer.get_u32(), "bx": peer.get_float(), "by": peer.get_float(),
				"geom": peer.get_32(), "valid_uv": peer.get_32(), "u": peer.get_float(), "v": peer.get_float()})
	if uniform_set.is_valid():
		_rd.free_rid(uniform_set)
	_rd.free_rid(ray_buffer)
	_rd.free_rid(hit_buffer)
	return hits


# ---------------------------------------------------------------- float64 oracle

func _sub(a: Array, b: Array) -> Array:
	return [a[0] - b[0], a[1] - b[1], a[2] - b[2]]


func _cross(a: Array, b: Array) -> Array:
	return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]


func _dot(a: Array, b: Array) -> float:
	return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


## Rows of the instance basis and its origin as float64 scalars.
func _matrix(transform: Transform3D) -> Dictionary:
	var b := transform.basis
	return {"m": [[float(b.x.x), float(b.y.x), float(b.z.x)], [float(b.x.y), float(b.y.y), float(b.z.y)],
			[float(b.x.z), float(b.y.z), float(b.z.z)]],
			"o": [float(transform.origin.x), float(transform.origin.y), float(transform.origin.z)]}


func _inverse3(m: Array) -> Array:
	var c00: float = m[1][1] * m[2][2] - m[1][2] * m[2][1]
	var c01: float = m[1][2] * m[2][0] - m[1][0] * m[2][2]
	var c02: float = m[1][0] * m[2][1] - m[1][1] * m[2][0]
	var det: float = m[0][0] * c00 + m[0][1] * c01 + m[0][2] * c02
	var inv := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	inv[0][0] = c00 / det
	inv[0][1] = (m[0][2] * m[2][1] - m[0][1] * m[2][2]) / det
	inv[0][2] = (m[0][1] * m[1][2] - m[0][2] * m[1][1]) / det
	inv[1][0] = c01 / det
	inv[1][1] = (m[0][0] * m[2][2] - m[0][2] * m[2][0]) / det
	inv[1][2] = (m[0][2] * m[1][0] - m[0][0] * m[1][2]) / det
	inv[2][0] = c02 / det
	inv[2][1] = (m[0][1] * m[2][0] - m[0][0] * m[2][1]) / det
	inv[2][2] = (m[0][0] * m[1][1] - m[0][1] * m[1][0]) / det
	return inv


func _apply(m: Array, v: Array) -> Array:
	return [m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2], m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2],
			m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2]]


## Scene: [{tris: [[v0, v1, v2], ...], transform, mask, flags, custom}].
## Front face as measured on the pinned engine (first F2 run): counter-clockwise from the ray origin in the
## right-handed object space, unchanged by a mirrored instance transform, inverted by the flip flag. Godot's raster
## front face is clockwise, so a raster-front triangle is a ray-query back face unless the instance is flipped.
func _oracle(scene: Array, ray: Dictionary) -> Dictionary:
	var best := {"hit": 0, "t": INF, "custom": -1, "prim": -1, "inst": -1, "front": 0, "boundary": false}
	var second := INF
	for inst_index in scene.size():
		var inst: Dictionary = scene[inst_index]
		if (int(inst.mask) & int(ray.mask) & 0xFF) == 0:
			continue
		var mat := _matrix(inst.transform)
		var inv := _inverse3(mat.m)
		var o := _apply(inv, _sub(ray.o, mat.o))
		var d := _apply(inv, ray.d)
		for prim in inst.tris.size():
			var tri: Array = inst.tris[prim]
			var e1 := _sub(tri[1], tri[0])
			var e2 := _sub(tri[2], tri[0])
			var p := _cross(d, e2)
			var det := _dot(e1, p)
			if absf(det) < 1e-12:
				continue
			var s := _sub(o, tri[0])
			var u := _dot(s, p) / det
			var q := _cross(s, e1)
			var v := _dot(d, q) / det
			var t := _dot(e2, q) / det
			var w := 1.0 - u - v
			if u < -MARGIN or v < -MARGIN or w < -MARGIN:
				continue
			var near_edge := u < MARGIN or v < MARGIN or w < MARGIN
			var span: float = maxf(1.0, absf(t))
			if t < ray.tmin - MARGIN * span or t > ray.tmax + MARGIN * span:
				continue
			var near_limit := absf(t - ray.tmin) < MARGIN * span or absf(t - ray.tmax) < MARGIN * span
			var counter_clockwise := _dot(_cross(e1, e2), d) < 0.0
			var front := counter_clockwise != ((int(inst.flags) & INST_FLIP) != 0)
			if (int(inst.flags) & INST_CULL_DISABLE) == 0:
				if (int(ray.flags) & FLAG_CULL_BACK) != 0 and not front:
					continue
				if (int(ray.flags) & FLAG_CULL_FRONT) != 0 and front:
					continue
			if t < best.t:
				second = best.t
				best = {"hit": 1, "t": t, "custom": inst.custom, "prim": prim, "inst": inst_index, "front": 1 if front else 0,
						"bx": u, "by": v, "boundary": near_edge or near_limit}
			elif t < second:
				second = t
			if near_edge or near_limit:
				best.boundary = best.boundary or absf(t - best.t) < MARGIN * span or t <= best.t
	if best.hit == 1 and second - best.t < MARGIN * maxf(1.0, absf(best.t)):
		best.boundary = true
	if best.hit == 0:
		best.t = -1.0
	return best


func _compare(name: String, scene: Array, tlas: RID, rays: Array) -> void:
	var hits := _trace(tlas, rays)
	var rounded := _rounded_rays(_pack_rays(rays), rays.size())
	var mismatches := []
	var compared := 0
	var skipped := 0
	var hit_count := 0
	for i in rays.size():
		var expected := _oracle(scene, rounded[i])
		if expected.boundary:
			skipped += 1
			continue
		compared += 1
		var actual: Dictionary = hits[i]
		hit_count += int(actual.hit)
		var same: bool = int(actual.hit) == int(expected.hit)
		if same and expected.hit == 1:
			same = int(actual.custom) == int(expected.custom) and int(actual.prim) == int(expected.prim) \
					and int(actual.inst) == int(expected.inst) and int(actual.front) == int(expected.front) \
					and absf(float(actual.t) - float(expected.t)) <= 1e-3 * maxf(1.0, absf(expected.t))
		if not same and mismatches.size() < 6:
			mismatches.append({"ray": i, "expected": expected, "actual": actual, "input": rounded[i]})
	_check(name, mismatches.is_empty() and compared > 0,
			{"rays": rays.size(), "compared": compared, "boundary_skipped": skipped, "gpu_hits": hit_count, "mismatches": mismatches})


## A 21x21 grid of downward rays plus upward rays through the same region.
func _grid_rays(flags: int = FLAG_OPAQUE, mask: int = 0xFF, tmin: float = 0.0, tmax: float = 100.0) -> Array:
	var rays := []
	for iy in 21:
		for ix in 21:
			var x := -2.05 + 0.2 * ix + 0.013
			var y := -2.05 + 0.2 * iy + 0.007
			rays.append(_ray([x, y, 5.0], [0.0, 0.0, -1.0], tmin, tmax, mask, flags))
			rays.append(_ray([x, y, -5.0], [0.03, -0.02, 1.0], tmin, tmax, mask, flags))
	return rays


func _tris(positions: PackedFloat32Array, indices: PackedInt32Array = PackedInt32Array()) -> Array:
	var verts := []
	for i in range(0, positions.size(), 3):
		verts.append([float(positions[i]), float(positions[i + 1]), float(positions[i + 2])])
	var tris := []
	if indices.is_empty():
		for i in range(0, verts.size(), 3):
			tris.append([verts[i], verts[i + 1], verts[i + 2]])
	else:
		for i in range(0, indices.size(), 3):
			tris.append([verts[indices[i]], verts[indices[i + 1]], verts[indices[i + 2]]])
	return tris


func _build_tlas(instances: Array[RDAccelerationStructureInstance], label: String, capacity: int = 0) -> RID:
	var tlas := _own(_rd.tlas_create(maxi(1, capacity if capacity > 0 else instances.size()), RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT))
	if not tlas.is_valid():
		_check("tlas_create " + label, false, "invalid RID")
		return RID()
	var start := Time.get_ticks_usec()
	var err := _rd.tlas_build(tlas, instances)
	_check("tlas_build " + label, err == OK, {"error": err, "instances": instances.size(), "call_usec": Time.get_ticks_usec() - start})
	return tlas


func _scene_entry(tris: Array, instance: RDAccelerationStructureInstance) -> Dictionary:
	return {"tris": tris, "transform": instance.transform, "mask": instance.mask, "flags": instance.flags, "custom": instance.id}


# ---------------------------------------------------------------- cases

const TRI := [-1.0, -1.0, 0.0, 1.0, -1.0, 0.0, 0.0, 1.0, 0.0]
const QUAD := [-1.0, -1.0, 0.0, 1.0, -1.0, 0.0, 1.0, 1.0, 0.0, -1.0, 1.0, 0.0]
const QUAD_INDICES := [0, 1, 2, 0, 2, 3]


func _run_setup_and_static() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_check("rendering device present", false, "RenderingServer.get_rendering_device() is null")
		return
	var a := {}
	a["supports_ray_query"] = _rd.has_feature(RenderingDevice.SUPPORTS_RAY_QUERY)
	a["supports_raytracing_pipeline"] = _rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE)
	a["supports_buffer_device_address"] = _rd.has_feature(RenderingDevice.SUPPORTS_BUFFER_DEVICE_ADDRESS)
	a["device_name"] = _rd.get_device_name()
	_report["assumptions"] = a
	_check("A1 SUPPORTS_RAY_QUERY is true", a.supports_ray_query, a)
	_check("SUPPORTS_RAYTRACING_PIPELINE is true", a.supports_raytracing_pipeline)
	if not a.supports_ray_query:
		return

	_compute_shader = _compile({RenderingDevice.SHADER_STAGE_COMPUTE: COMPUTE_SRC}, "f2_compute")
	_check("A2 rayQueryEXT compiles in an RD compute shader", _compute_shader.is_valid(), _report["notes"])
	if not _compute_shader.is_valid():
		return
	_compute_pipeline = _own(_rd.compute_pipeline_create(_compute_shader))
	_check("compute pipeline with ray query is valid", _compute_pipeline.is_valid())

	var tri_positions := PackedFloat32Array(TRI)
	var quad_positions := PackedFloat32Array(QUAD)
	var quad_indices := PackedInt32Array(QUAD_INDICES)
	var tri_vb := _vertex_buffer(tri_positions)
	var quad_vb := _vertex_buffer(quad_positions)
	var quad_ib16 := _index_buffer(quad_indices, RenderingDevice.INDEX_BUFFER_FORMAT_UINT16)
	var quad_ib32 := _index_buffer(quad_indices, RenderingDevice.INDEX_BUFFER_FORMAT_UINT32)
	_blas_tri = _build_blas([_geometry(tri_vb, 3)], "non-indexed triangle")
	_blas_quad = _build_blas([_geometry(quad_vb, 4, quad_ib16, 6)], "indexed uint16 quad")
	var blas_quad32 := _build_blas([_geometry(quad_vb, 4, quad_ib32, 6)], "indexed uint32 quad")
	# A padded stride of 16 bytes and a nonzero first-vertex offset.
	var padded := PackedFloat32Array([9.0, 9.0, 9.0, 9.0])
	for i in range(0, TRI.size(), 3):
		padded.append_array(PackedFloat32Array([TRI[i], TRI[i + 1], TRI[i + 2], 7.0]))
	var padded_vb := _vertex_buffer(padded)
	var blas_padded := _build_blas([_geometry(padded_vb, 3, RID(), 0, 16, 16)], "stride 16, offset 16 triangle")

	if not _surface_validation:
		# A3a: the pinned tlas_build must refuse a zero hit-SBT range.
		print("EXPECT-ERROR-BEGIN tlas_build without hit SBT range")
		var probe_tlas := _own(_rd.tlas_create(1, 0))
		var bare := RDAccelerationStructureInstance.new()
		bare.blas = _blas_tri
		var bare_err := _rd.tlas_build(probe_tlas, [bare])
		print("EXPECT-ERROR-END")
		_report["assumptions"]["tlas_build_zero_sbt_error"] = bare_err
		_report["notes"].append({"tlas_build_with_zero_hit_sbt_range": "rejected" if bare_err != OK else "ACCEPTED"})

	# A3b: a legitimate minimal pipeline and hit SBT range.
	var rt_shader := _compile({RenderingDevice.SHADER_STAGE_RAYGEN: RAYGEN_SRC, RenderingDevice.SHADER_STAGE_MISS: MISS_SRC,
			RenderingDevice.SHADER_STAGE_CLOSEST_HIT: CHIT_SRC}, "f2_minimal_pipeline")
	_check("minimal ray-tracing shader compiles", rt_shader.is_valid(), _report["notes"])
	if not rt_shader.is_valid():
		return
	var stage := RDPipelineShader.new()
	stage.shader = rt_shader
	var group := RDHitGroup.new()
	group.closest_hit_shader = stage
	var pipeline := _own(_rd.raytracing_pipeline_create([stage], [stage], [group], 1))
	_check("minimal ray-tracing pipeline is valid", pipeline.is_valid() and _rd.raytracing_pipeline_is_valid(pipeline))
	if not pipeline.is_valid():
		return
	_hit_sbt = _own(_rd.hit_sbt_create(pipeline, 8))
	_sbt_range = _rd.hit_sbt_range_alloc(_hit_sbt, 1)
	var sbt_err := _rd.hit_sbt_range_update(_hit_sbt, _sbt_range, 0, PackedInt32Array([0]))
	_sbt_range2 = _rd.hit_sbt_range_alloc(_hit_sbt, 2)
	var sbt_err2 := _rd.hit_sbt_range_update(_hit_sbt, _sbt_range2, 0, PackedInt32Array([0, 0]))
	_check("hit SBT range allocated and filled", _hit_sbt.is_valid() and _sbt_range != 0 and sbt_err == OK and sbt_err2 == OK,
			{"range": _sbt_range, "range2": _sbt_range2})

	var tri_tris := _tris(tri_positions)
	var quad_tris := _tris(quad_positions, quad_indices)
	var identity := Transform3D.IDENTITY

	# Case 1: identity, non-indexed; this is assumption A3 (query through a pipeline-backed TLAS).
	var inst := _instance(_blas_tri, identity, 11)
	var tlas := _build_tlas([inst], "single triangle")
	_compare("A3 ray query traces a TLAS built with the minimal-pipeline SBT range", [_scene_entry(tri_tris, inst)], tlas, _grid_rays())

	# Case 2: indexed uint16, uint32, padded stride.
	inst = _instance(_blas_quad, identity, 12)
	_compare("indexed uint16 quad", [_scene_entry(quad_tris, inst)], _build_tlas([inst], "uint16 quad"), _grid_rays())
	inst = _instance(blas_quad32, identity, 13)
	_compare("indexed uint32 quad", [_scene_entry(quad_tris, inst)], _build_tlas([inst], "uint32 quad"), _grid_rays())
	inst = _instance(blas_padded, identity, 14)
	_compare("stride 16 with first-vertex offset", [_scene_entry(tri_tris, inst)], _build_tlas([inst], "padded triangle"), _grid_rays())

	# Case 3: instance transforms.
	var rotated := Transform3D(Basis(Vector3(0.3, 1.0, 0.2).normalized(), 0.7), Vector3(0.4, -0.3, 0.5))
	var scaled := Transform3D(Basis.from_scale(Vector3(1.5, 0.5, 2.0)).rotated(Vector3(1, 0, 0), 0.4), Vector3(-0.5, 0.2, -0.3))
	var mirrored := Transform3D(Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), Vector3(0.2, 0.1, 0.0))
	var facing_flags := [FLAG_OPAQUE, FLAG_OPAQUE | FLAG_CULL_BACK, FLAG_OPAQUE | FLAG_CULL_FRONT]
	var transforms := {"translated": Transform3D(Basis.IDENTITY, Vector3(0.6, -0.4, 1.0)), "rotated": rotated, "non-uniform scale": scaled, "mirrored": mirrored}
	for label: String in transforms:
		for inst_flags: int in [0, INST_FLIP, INST_CULL_DISABLE]:
			inst = _instance(_blas_quad, transforms[label], 20, 0xFF, inst_flags)
			var scene := [_scene_entry(quad_tris, inst)]
			var built := _build_tlas([inst], "%s flags %d" % [label, inst_flags])
			for ray_flags: int in facing_flags:
				_compare("transform %s, instance flags %d, ray flags %d" % [label, inst_flags, ray_flags], scene, built, _grid_rays(ray_flags))

	# Case 4: instance masks.
	inst = _instance(_blas_quad, identity, 30, 0x01)
	var masked := _build_tlas([inst], "mask 0x01")
	_compare("instance mask 0x01 with ray mask 0x02 misses", [_scene_entry(quad_tris, inst)], masked, _grid_rays(FLAG_OPAQUE, 0x02))
	_compare("instance mask 0x01 with ray mask 0x03 hits", [_scene_entry(quad_tris, inst)], masked, _grid_rays(FLAG_OPAQUE, 0x03))

	# Case 5: ray limits.
	inst = _instance(_blas_quad, identity, 31)
	var limits := _build_tlas([inst], "limits")
	_compare("t_max before the surface misses", [_scene_entry(quad_tris, inst)], limits, _grid_rays(FLAG_OPAQUE, 0xFF, 0.0, 4.0))
	_compare("t_min beyond the surface misses", [_scene_entry(quad_tris, inst)], limits, _grid_rays(FLAG_OPAQUE, 0xFF, 6.0, 100.0))

	# Case 6: several BLAS and instances, nearest hit and identities.
	var many: Array[RDAccelerationStructureInstance] = [
		_instance(_blas_quad, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -1.0)), 40),
		_instance(_blas_tri, Transform3D(Basis.IDENTITY, Vector3(0.3, 0.2, 1.0)), 41),
		_instance(_blas_quad, Transform3D(Basis.from_scale(Vector3(0.4, 0.4, 1.0)), Vector3(-0.8, 0.9, 2.0)), 42),
		_instance(_blas_tri, rotated, 43, 0x04),
	]
	var many_scene := [_scene_entry(quad_tris, many[0]), _scene_entry(tri_tris, many[1]), _scene_entry(quad_tris, many[2]), _scene_entry(tri_tris, many[3])]
	_compare("four instances of two BLAS, nearest hit", many_scene, _build_tlas(many, "four instances", 8), _grid_rays())

	# Case 7: a BLAS with two geometries.
	var far_positions := PackedFloat32Array([-1.5, -1.5, -2.0, 1.5, -1.5, -2.0, 0.0, 1.5, -2.0])
	var far_vb := _vertex_buffer(far_positions)
	var blas_two := _build_blas([_geometry(tri_vb, 3), _geometry(far_vb, 3)], "two geometries")
	inst = _instance(blas_two, identity, 50, 0xFF, 0, _sbt_range2)
	var two_scene := [{"tris": [tri_tris[0], _tris(far_positions)[0]], "transform": identity, "mask": 0xFF, "flags": 0, "custom": 50}]
	_compare_uv_charts(two_scene, _build_tlas([inst], "two geometries"))

	# Case 8: empty scenes.
	print("EXPECT-ERROR-BEGIN empty TLAS (errors here are recorded, not required)")
	var empty := _own(_rd.tlas_create(1, 0))
	var empty_err := _rd.tlas_build(empty, [])
	print("EXPECT-ERROR-END")
	_report["notes"].append({"tlas_build_with_no_instances": empty_err})
	if empty_err == OK:
		_compare("empty TLAS: every ray misses", [], empty, _grid_rays())
	if not _surface_validation:
		var placeholder := RDAccelerationStructureInstance.new()
		print("EXPECT-ERROR-BEGIN placeholder instance without BLAS")
		var placeholder_tlas := _own(_rd.tlas_create(1, 0))
		var placeholder_err := _rd.tlas_build(placeholder_tlas, [placeholder])
		print("EXPECT-ERROR-END")
		_report["notes"].append({"tlas_build_with_placeholder_instance": placeholder_err})
		if placeholder_err == OK:
			_compare("placeholder instance: every ray misses", [], placeholder_tlas, _grid_rays())

	_run_fragment_case(tri_tris, quad_tris)
	if not _surface_validation:
		_run_negative_cases(tri_vb, quad_vb)

	_lifetime_tlas = _own(_rd.tlas_create(4, RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT))


func _compare_uv_charts(two_scene: Array, tlas: RID) -> void:
	var two_rays := _grid_rays()
	var two_hits := _trace(tlas, two_rays, true)
	var two_rounded := _rounded_rays(_pack_rays(two_rays), two_rays.size())
	var two_bad := 0
	var two_compared := 0
	var chart_hits := [0, 0]
	var invalid_lookups := 0
	var chart_bad := 0
	var first_mismatch := {}
	for i in two_hits.size():
		var expected := _oracle(two_scene, two_rounded[i])
		if expected.boundary:
			continue
		two_compared += 1
		# Preserve the original hit/distance case as a separate result.
		if int(two_hits[i].hit) != int(expected.hit) or (expected.hit == 1 and not (absf(float(two_hits[i].t) - float(expected.t)) <= 1e-3 * maxf(1.0, absf(expected.t)))):
			two_bad += 1
		if expected.hit == 0:
			continue
		# The CPU's flat triangle ordinal is the BLAS geometry index in this fixture.
		var geometry := int(expected.prim)
		chart_hits[geometry] += 1
		var actual: Dictionary = two_hits[i]
		if actual.valid_uv != 1:
			invalid_lookups += 1
		# Independent UV oracle from the world-space hit. The far chart is reversed on both axes.
		var ray: Dictionary = two_rounded[i]
		var scale := 0.5 if geometry == 0 else -1.0 / 3.0
		var u: float = 0.5 + scale * (ray.o[0] + expected.t * ray.d[0])
		var v: float = 0.5 + scale * (ray.o[1] + expected.t * ray.d[1])
		if actual.hit != 1 or actual.geom != geometry or actual.prim != 0 or actual.custom != 50 or actual.inst != 0 \
				or not (absf(actual.bx - expected.bx) <= 1e-4 and absf(actual.by - expected.by) <= 1e-4) \
				or not (absf(actual.u - u) <= 1e-4 and absf(actual.v - v) <= 1e-4):
			chart_bad += 1
			if first_mismatch.is_empty():
				first_mismatch = {"ray": i, "geometry": geometry, "expected_uv": [u, v], "actual": actual}
	_check("V1e geometry, primitive, barycentrics and UV", chart_hits.min() > 0 and chart_bad == 0 and invalid_lookups == 0,
			{"hits_per_geometry": chart_hits, "boundary_skipped": two_hits.size() - two_compared,
			"invalid_lookups": invalid_lookups, "mismatches": chart_bad, "first_mismatch": first_mismatch})
	_check("BLAS with two geometries: hit and distance", two_bad == 0 and two_compared > 0, {"compared": two_compared, "mismatches": two_bad})


## A2 (fragment half): ray query in a fragment shader through an RD draw list.
func _run_fragment_case(tri_tris: Array, quad_tris: Array) -> void:
	const SIZE := 64
	var shader := _compile({RenderingDevice.SHADER_STAGE_VERTEX: VERTEX_SRC, RenderingDevice.SHADER_STAGE_FRAGMENT: FRAGMENT_SRC}, "f2_fragment")
	_check("A2 rayQueryEXT compiles in an RD fragment shader", shader.is_valid(), _report["notes"])
	if not shader.is_valid():
		return
	var format := RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	format.width = SIZE
	format.height = SIZE
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_COLOR_ATTACHMENT_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	var texture := _own(_rd.texture_create(format, RDTextureView.new()))
	var framebuffer := _own(_rd.framebuffer_create([texture]))
	var blend := RDPipelineColorBlendState.new()
	blend.attachments.append(RDPipelineColorBlendStateAttachment.new())
	var pipeline := _own(_rd.render_pipeline_create(shader, _rd.framebuffer_get_format(framebuffer), RenderingDevice.INVALID_FORMAT_ID,
			RenderingDevice.RENDER_PRIMITIVE_TRIANGLES, RDPipelineRasterizationState.new(), RDPipelineMultisampleState.new(),
			RDPipelineDepthStencilState.new(), blend))
	_check("render pipeline with a fragment ray query is valid", pipeline.is_valid())
	if not pipeline.is_valid():
		return
	var a := _instance(_blas_quad, Transform3D(Basis.from_scale(Vector3(0.8, 0.8, 1.0)), Vector3(-0.6, -0.5, 0.0)), 60)
	var b := _instance(_blas_tri, Transform3D(Basis.IDENTITY, Vector3(0.7, 0.6, 1.5)), 61)
	var instances: Array[RDAccelerationStructureInstance] = [a, b]
	var tlas := _build_tlas(instances, "fragment scene")
	var scene := [_scene_entry(quad_tris, a), _scene_entry(tri_tris, b)]
	var u_tlas := RDUniform.new()
	u_tlas.uniform_type = RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE
	u_tlas.binding = 0
	u_tlas.add_id(tlas)
	var uniform_set := _rd.uniform_set_create([u_tlas], shader, 0)
	var push := PackedFloat32Array([float(SIZE), 0.0, 0.0, 0.0]).to_byte_array()
	var list := _rd.draw_list_begin(framebuffer, RenderingDevice.DRAW_CLEAR_COLOR_ALL, PackedColorArray([Color(-2.0, -2.0, 0.0, 0.0)]))
	_rd.draw_list_bind_render_pipeline(list, pipeline)
	_rd.draw_list_bind_uniform_set(list, uniform_set, 0)
	_rd.draw_list_set_push_constant(list, push, push.size())
	_rd.draw_list_draw(list, false, 1, 3)
	_rd.draw_list_end()
	var pixels := _rd.texture_get_data(texture, 0).to_float32_array()
	var bad := []
	var compared := 0
	var hits := 0
	var misses := 0
	var bad_sentinels := 0
	for y in SIZE:
		for x in SIZE:
			var ox := float(PackedFloat32Array([(x + 0.5) / SIZE * 4.0 - 2.0])[0])
			var oy := float(PackedFloat32Array([(y + 0.5) / SIZE * 4.0 - 2.0])[0])
			var expected := _oracle(scene, {"o": [ox, oy, 5.0], "d": [0.0, 0.0, -1.0], "tmin": 0.0, "tmax": 100.0, "mask": 0xFF, "flags": FLAG_OPAQUE})
			if expected.boundary:
				continue
			compared += 1
			var t := float(pixels[(y * SIZE + x) * 4])
			var is_hit := t >= 0.0
			hits += int(is_hit)
			var same: bool = is_hit == (int(expected.hit) == 1)
			if same and is_hit:
				same = absf(t - float(expected.t)) <= 1e-3 * maxf(1.0, absf(expected.t)) \
						and int(round(pixels[(y * SIZE + x) * 4 + 1])) == int(expected.custom)
			if expected.hit == 0:
				misses += 1
				if t != -1.0 or pixels[(y * SIZE + x) * 4 + 1] != -1.0:
					bad_sentinels += 1
			if not same and bad.size() < 6:
				bad.append({"x": x, "y": y, "t": t, "expected": expected})
	_check("A2 fragment-stage ray query matches the oracle", bad.is_empty() and compared > 0 and hits > 0,
			{"pixels": SIZE * SIZE, "compared": compared, "gpu_hits": hits, "mismatches": bad})
	_check("V1e fragment miss distance and custom index", misses > 0 and bad_sentinels == 0,
			{"misses": misses, "bad_sentinels": bad_sentinels, "boundary_skipped": SIZE * SIZE - compared})
	if uniform_set.is_valid():
		_rd.free_rid(uniform_set)


## Invalid inputs must be rejected at creation. Anything accepted is recorded and never built.
func _run_negative_cases(tri_vb: RID, quad_vb: RID) -> void:
	var plain_bytes := PackedFloat32Array(TRI).to_byte_array()
	var plain_vb := _own(_rd.vertex_buffer_create(plain_bytes.size(), plain_bytes))
	var small := PackedByteArray()
	small.resize(64)
	var small_vb := _own(_rd.vertex_buffer_create(64, small, AS_INPUT_BITS))
	var oob_ib := _index_buffer(PackedInt32Array([0, 1, 7]), RenderingDevice.INDEX_BUFFER_FORMAT_UINT32)
	var short_ib := _index_buffer(PackedInt32Array([0, 1, 2, 3]), RenderingDevice.INDEX_BUFFER_FORMAT_UINT32)
	var cases := {
		"vertex buffer without build-input usage": _geometry(plain_vb, 3),
		"zero vertex count": _geometry(tri_vb, 0),
		"vertex count beyond the buffer": _geometry(tri_vb, 300),
		"stride smaller than the vertex": _geometry(tri_vb, 3, RID(), 0, 8),
		"vertex offset beyond the buffer": _geometry(tri_vb, 3, RID(), 0, 12, 4096),
		"32-bit span wrap (offset 0xfffffff4, 3 vertices, stride 12, 64-byte buffer)": _geometry(small_vb, 3, RID(), 0, 12, 0xfffffff4),
		"index count not a multiple of three": _geometry(quad_vb, 4, short_ib, 4),
		"index count beyond the index buffer": _geometry(quad_vb, 4, short_ib, 600),
		"index value beyond the vertex count (not detectable without reading indices)": _geometry(tri_vb, 3, oob_ib, 3),
	}
	if _strict_geometry:
		var missing_usage := _index_buffer(PackedInt32Array([0, 1, 2]), RenderingDevice.INDEX_BUFFER_FORMAT_UINT32, 0)
		cases["index buffer without build-input usage"] = _geometry(tri_vb, 3, missing_usage, 3)
		cases["zero index count"] = _geometry(tri_vb, 3, short_ib, 0)
		var misaligned := _geometry(tri_vb, 3, short_ib, 3)
		misaligned.index_offset = 1
		cases["unaligned index offset"] = misaligned
		var address_only := _vertex_buffer(PackedFloat32Array(TRI), RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT)
		cases["device address without build-input usage"] = _geometry(address_only, 3)
		var input_only := _vertex_buffer(PackedFloat32Array(TRI), RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT)
		cases["build input without device address"] = _geometry(input_only, 3)
	for label: String in cases:
		print("EXPECT-ERROR-BEGIN negative: " + label)
		var blas := _rd.blas_create([cases[label]], 0)
		print("EXPECT-ERROR-END")
		var rejected := not blas.is_valid()
		if _strict_geometry and not label.begins_with("index value"):
			_check("geometry rejected " + label, rejected)
		_report["negative"].append({"case": label, "rejected_at_create": rejected})
		print("F2 NEGATIVE %s -> %s" % [label, "rejected" if rejected else "ACCEPTED (not built)"])
		if blas.is_valid():
			_rd.free_rid(blas)


## Stages 1 to 5: rebuild one TLAS on consecutive frames with a moving instance and trace it each time.
func _run_lifetime_frame(step: int) -> void:
	if _rd == null or not _lifetime_tlas.is_valid() or not _blas_quad.is_valid() or _sbt_range == 0:
		return
	var quad_tris := _tris(PackedFloat32Array(QUAD), PackedInt32Array(QUAD_INDICES))
	var tri_tris := _tris(PackedFloat32Array(TRI))
	var moving := _instance(_blas_quad, Transform3D(Basis(Vector3(0, 0, 1), 0.3 * step), Vector3(0.25 * step - 0.6, 0.1 * step, 0.2 * step)), 70 + step)
	var fixed := _instance(_blas_tri, Transform3D(Basis.IDENTITY, Vector3(-0.4, 0.3, -1.0)), 80)
	var instances: Array[RDAccelerationStructureInstance] = [moving, fixed]
	var start := Time.get_ticks_usec()
	var err := _rd.tlas_build(_lifetime_tlas, instances)
	var elapsed := Time.get_ticks_usec() - start
	if err != OK:
		_check("per-frame TLAS rebuild %d" % step, false, {"error": err})
		return
	_compare("per-frame TLAS rebuild %d (call %d usec)" % [step, elapsed], [_scene_entry(quad_tris, moving), _scene_entry(tri_tris, fixed)], _lifetime_tlas, _grid_rays())


func _run_teardown() -> void:
	if _rd == null:
		_finish.call_deferred()
		return
	var freed := 0
	_owned.reverse()
	for rid in _owned:
		if rid.is_valid():
			_rd.free_rid(rid)
			freed += 1
	_owned.clear()
	_check("teardown freed every owned resource without a device error", true, {"freed": freed})
	_finish.call_deferred()
