## VQ-RT-F3: runtime known-answer self-test, reduced from the F2 fixture (docs/plans/optional-ray-tracing.md §4.6).
## One quad, four instances and ten rays with fixed expected results: a hit and a miss, a rotated and non-uniformly
## scaled instance, a masked-out instance, a flipped instance under both culling modes, and a ray limit.
## It catches a device that cannot trace at all or traces grossly wrong. It cannot show that a driver is correct
## for real scenes. Run on the render thread; it takes a few milliseconds and frees everything it creates.
extends RefCounted

const Device := preload("res://render/ray_tracing/device.gd")
const SceneGeometry := preload("res://render/ray_tracing/scene_geometry.gd")

const _FLAG_OPAQUE := 1
const _FLAG_CULL_BACK := 16
const _FLAG_CULL_FRONT := 32
const _T_TOLERANCE := 1.0e-3

const _COMPUTE := """#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x = 16, local_size_y = 1, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform accelerationStructureEXT tlas;
struct Ray { vec4 origin_tmin; vec4 dir_tmax; uvec4 mask_flags; };
layout(set = 0, binding = 1, std430) readonly buffer Rays { Ray rays[]; };
struct Hit { uint hit; float t; int id; uint pad; };
layout(set = 0, binding = 2, std430) buffer Hits { Hit hits[]; };
layout(push_constant, std430) uniform Params { uint count; uint p0; uint p1; uint p2; } pc;
void main() {
	uint i = gl_GlobalInvocationID.x;
	if (i >= pc.count) { return; }
	Ray r = rays[i];
	rayQueryEXT rq;
	rayQueryInitializeEXT(rq, tlas, r.mask_flags.y, r.mask_flags.x, r.origin_tmin.xyz, r.origin_tmin.w, r.dir_tmax.xyz, r.dir_tmax.w);
	while (rayQueryProceedEXT(rq)) {}
	Hit h;
	h.hit = 0u; h.t = -1.0; h.id = -1; h.pad = 0u;
	if (rayQueryGetIntersectionTypeEXT(rq, true) == gl_RayQueryCommittedIntersectionTriangleEXT) {
		h.hit = 1u;
		h.t = rayQueryGetIntersectionTEXT(rq, true);
		h.id = rayQueryGetIntersectionInstanceCustomIndexEXT(rq, true);
	}
	hits[i] = h;
}
"""


## The quad spans [-1, 1]^2 in the XY plane, counter-clockwise seen from +Z. Every ray starts at z = 10 and points
## to -Z. Each row: [x, y, mask, flags, t_max, expected hit, expected t, expected instance id].
static func cases() -> Array:
	return [
		[0.0, 0.0, 0x01, _FLAG_OPAQUE, 100.0, true, 10.0, 1], # identity instance
		[1.5, 0.0, 0x01, _FLAG_OPAQUE, 100.0, false, -1.0, -1], # between two instances
		[5.5, 0.3, 0x01, _FLAG_OPAQUE, 100.0, true, 9.0, 2], # scaled (0.5, 2, 1), rotated 90 degrees about Z, at z = 1
		[5.5, 0.8, 0x01, _FLAG_OPAQUE, 100.0, false, -1.0, -1], # outside it only if the scale and rotation were applied
		[-4.0, 0.0, 0x01, _FLAG_OPAQUE, 100.0, false, -1.0, -1], # instance mask 0x02 is masked out
		[-4.0, 0.0, 0x03, _FLAG_OPAQUE, 100.0, true, 8.0, 3], # and visible to a ray that includes its bit
		[0.0, 4.0, 0x01, _FLAG_OPAQUE | _FLAG_CULL_BACK, 100.0, false, -1.0, -1], # flipped instance is a back face
		[0.0, 4.0, 0x01, _FLAG_OPAQUE | _FLAG_CULL_FRONT, 100.0, true, 7.0, 4],
		[0.0, 0.0, 0x01, _FLAG_OPAQUE | _FLAG_CULL_BACK, 100.0, true, 10.0, 1], # unflipped instance is a front face
		[0.0, 0.0, 0x01, _FLAG_OPAQUE, 5.0, false, -1.0, -1], # ray limit before the surface
	]


## Returns {passed: bool, reason: String, mismatches: Array, usec: int}. `reason` is empty on success.
static func run(rd: RenderingDevice) -> Dictionary:
	var start := Time.get_ticks_usec()
	var device := Device.new()
	var result := _run(rd, device)
	device.release()
	result["usec"] = Time.get_ticks_usec() - start
	return result


static func _run(rd: RenderingDevice, device: RefCounted) -> Dictionary:
	if not device.setup(rd):
		return _failed(device.error)
	var geometry := SceneGeometry.from_arrays(
		PackedVector3Array([Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)]),
		PackedInt32Array([0, 1, 2, 0, 2, 3]))
	var blas: RID = device.create_blas(geometry)
	if not blas.is_valid():
		return _failed(device.error)
	var turned := Basis(Vector3(0, 0, 1), PI * 0.5) * Basis.from_scale(Vector3(0.5, 2.0, 1.0))
	var instances := [
		{"blas": blas, "transform": Transform3D.IDENTITY, "id": 1, "mask": 0xFF, "flags": 0},
		{"blas": blas, "transform": Transform3D(turned, Vector3(4, 0, 1)), "id": 2, "mask": 0xFF, "flags": 0},
		{"blas": blas, "transform": Transform3D(Basis.IDENTITY, Vector3(-4, 0, 2)), "id": 3, "mask": 0x02, "flags": 0},
		{"blas": blas, "transform": Transform3D(Basis.IDENTITY, Vector3(0, 4, 3)), "id": 4, "mask": 0xFF,
			"flags": RenderingDevice.ACCELERATION_STRUCTURE_INSTANCE_TRIANGLE_FLIP_FACING_BIT},
	]
	var tlas: RID = device.create_tlas(instances.size())
	if not tlas.is_valid() or not device.build_tlas(tlas, instances):
		return _failed(device.error)
	var shader: RID = device.compile({RenderingDevice.SHADER_STAGE_COMPUTE: _COMPUTE}, "openrc_rt_self_test")
	if not shader.is_valid():
		return _failed(device.error)
	var pipeline: RID = device.compute_pipeline(shader)
	if not pipeline.is_valid():
		return _failed("the self-test compute pipeline could not be created")

	var rows := cases()
	var rays := StreamPeerBuffer.new()
	for row: Array in rows:
		rays.put_float(row[0])
		rays.put_float(row[1])
		rays.put_float(10.0)
		rays.put_float(0.0)
		rays.put_float(0.0)
		rays.put_float(0.0)
		rays.put_float(-1.0)
		rays.put_float(row[4])
		rays.put_u32(row[2])
		rays.put_u32(row[3])
		rays.put_u32(0)
		rays.put_u32(0)
	var ray_buffer := rd.storage_buffer_create(rays.data_array.size(), rays.data_array)
	var hit_bytes := PackedByteArray()
	hit_bytes.resize(rows.size() * 16)
	var hit_buffer := rd.storage_buffer_create(hit_bytes.size(), hit_bytes)
	var u_rays := RDUniform.new()
	u_rays.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u_rays.binding = 1
	u_rays.add_id(ray_buffer)
	var u_hits := RDUniform.new()
	u_hits.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u_hits.binding = 2
	u_hits.add_id(hit_buffer)
	var uniform_set := rd.uniform_set_create([device.tlas_uniform(tlas, 0), u_rays, u_hits], shader, 0)
	var result := _failed("the self-test uniform set could not be created")
	if uniform_set.is_valid():
		var push := StreamPeerBuffer.new()
		push.put_u32(rows.size())
		push.put_u32(0)
		push.put_u32(0)
		push.put_u32(0)
		var list := rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list, pipeline)
		rd.compute_list_bind_uniform_set(list, uniform_set, 0)
		rd.compute_list_set_push_constant(list, push.data_array, 16)
		rd.compute_list_dispatch(list, 1, 1, 1)
		rd.compute_list_end()
		result = compare(rows, rd.buffer_get_data(hit_buffer))
		rd.free_rid(uniform_set)
	rd.free_rid(ray_buffer)
	rd.free_rid(hit_buffer)
	return result


## Pure: compares a result buffer (16 bytes per ray: hit, t, id, padding) with the expected rows.
static func compare(rows: Array, data: PackedByteArray) -> Dictionary:
	if data.size() < rows.size() * 16:
		return _failed("the self-test returned %d bytes for %d rays" % [data.size(), rows.size()])
	var peer := StreamPeerBuffer.new()
	peer.data_array = data
	var mismatches := []
	for index in rows.size():
		var row: Array = rows[index]
		var hit := peer.get_u32() == 1
		var t := peer.get_float()
		var id := peer.get_32()
		peer.get_u32()
		var same: bool = hit == bool(row[5])
		if same and hit:
			same = id == int(row[7]) and absf(t - float(row[6])) <= _T_TOLERANCE * maxf(1.0, absf(float(row[6])))
		if not same:
			mismatches.append({"ray": index, "hit": hit, "t": t, "id": id})
	if mismatches.is_empty():
		return {"passed": true, "reason": "", "mismatches": []}
	return {"passed": false, "reason": "%d of %d self-test rays returned a wrong result" % [mismatches.size(), rows.size()],
		"mismatches": mismatches}


static func _failed(reason: String) -> Dictionary:
	return {"passed": false, "reason": reason if reason != "" else "self-test failed", "mismatches": []}
