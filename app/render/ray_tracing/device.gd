## VQ-RT: owner of RenderingDevice ray-tracing objects for one consumer (docs/plans/optional-ray-tracing.md §4.1).
## Every method must run on the render thread (RenderingServer.call_on_render_thread): the engine guards its
## acceleration-structure calls. Nothing here reads the scene or the simulation.
##
## The pinned engine's tlas_build refuses an instance without a hit-SBT range even for ray queries (VQ-RT-F2), so
## `setup` creates one minimal ray-tracing pipeline and a one-entry range that every instance shares.
## Geometry must come from scene_geometry.gd: blas_create accepts wrapped spans and zero counts on its own.
extends RefCounted

const AS_INPUT_BITS := RenderingDevice.BUFFER_CREATION_DEVICE_ADDRESS_BIT \
		| RenderingDevice.BUFFER_CREATION_ACCELERATION_STRUCTURE_BUILD_INPUT_READ_ONLY_BIT
## Shadow and occlusion rays treat every caster as two-sided. Godot's raster front face is clockwise while a
## ray-query front face is counter-clockwise (VQ-RT-F2), so culling by the raster convention would be wrong.
const INSTANCE_TWO_SIDED := RenderingDevice.ACCELERATION_STRUCTURE_INSTANCE_TRIANGLE_FACING_CULL_DISABLE_BIT

const _RAYGEN := """#version 460
#extension GL_EXT_ray_tracing : require
layout(location = 0) rayPayloadEXT vec4 payload;
void main() { payload = vec4(0.0); }
"""
const _MISS := """#version 460
#extension GL_EXT_ray_tracing : require
layout(location = 0) rayPayloadInEXT vec4 payload;
void main() { payload = vec4(0.0); }
"""
const _CLOSEST_HIT := """#version 460
#extension GL_EXT_ray_tracing : require
layout(location = 0) rayPayloadInEXT vec4 payload;
void main() { payload = vec4(1.0); }
"""

var rd: RenderingDevice
## Empty while healthy; otherwise the first failure, as a short English sentence.
var error := ""
var _owned: Array[RID] = []
var _hit_sbt: RID
var _sbt_range := 0
## Bytes of geometry streams uploaded and still owned (positions and indices), for the memory ledger.
var stream_bytes := 0


func ready() -> bool:
	return rd != null and error == "" and _sbt_range != 0


## True when the device can trace ray queries through this wrapper.
func setup(device: RenderingDevice) -> bool:
	rd = device
	error = ""
	if rd == null:
		return _fail("no RenderingDevice")
	if not rd.has_feature(RenderingDevice.SUPPORTS_RAY_QUERY):
		return _fail("ray queries are not supported")
	if not rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE):
		return _fail("the ray-tracing pipeline needed for the hit-SBT workaround is not supported")
	var shader := compile({RenderingDevice.SHADER_STAGE_RAYGEN: _RAYGEN, RenderingDevice.SHADER_STAGE_MISS: _MISS,
		RenderingDevice.SHADER_STAGE_CLOSEST_HIT: _CLOSEST_HIT}, "openrc_rt_minimal_pipeline")
	if not shader.is_valid():
		return false
	var stage := RDPipelineShader.new()
	stage.shader = shader
	var group := RDHitGroup.new()
	group.closest_hit_shader = stage
	var pipeline := _own(rd.raytracing_pipeline_create([stage], [stage], [group], 1))
	if not pipeline.is_valid():
		return _fail("the minimal ray-tracing pipeline could not be created")
	_hit_sbt = _own(rd.hit_sbt_create(pipeline, 4))
	if not _hit_sbt.is_valid():
		return _fail("the hit shader binding table could not be created")
	_sbt_range = rd.hit_sbt_range_alloc(_hit_sbt, 1)
	if _sbt_range == 0 or rd.hit_sbt_range_update(_hit_sbt, _sbt_range, 0, PackedInt32Array([0])) != OK:
		_sbt_range = 0
		return _fail("the hit shader binding table range could not be filled")
	return true


## Compiles GLSL stages into one shader. Returns an invalid RID and sets `error` on failure.
func compile(stages: Dictionary, label: String) -> RID:
	var source := RDShaderSource.new()
	source.language = RenderingDevice.SHADER_LANGUAGE_GLSL
	for stage: int in stages:
		source.set_stage_source(stage, stages[stage])
	var spirv := rd.shader_compile_spirv_from_source(source, false)
	for stage: int in stages:
		var message := spirv.get_stage_compile_error(stage)
		if message != "":
			_fail("%s stage %d: %s" % [label, stage, message])
			return RID()
	var shader := _own(rd.shader_create_from_spirv(spirv, label))
	if not shader.is_valid():
		_fail("%s: shader creation failed" % label)
	return shader


func compute_pipeline(shader: RID) -> RID:
	return _own(rd.compute_pipeline_create(shader))


## One BLAS from a geometry accepted by scene_geometry.gd. Builds it immediately.
func create_blas(geometry: Dictionary) -> RID:
	if not bool(geometry.get("ok", false)) or int(geometry.get("triangles", 0)) <= 0:
		_fail("geometry was not validated")
		return RID()
	var positions: PackedByteArray = geometry.positions
	var vertex_buffer := _own(rd.vertex_buffer_create(positions.size(), positions, AS_INPUT_BITS))
	if not vertex_buffer.is_valid():
		_fail("vertex stream upload failed")
		return RID()
	var description := RDAccelerationStructureGeometry.new()
	description.flags = RenderingDevice.ACCELERATION_STRUCTURE_GEOMETRY_OPAQUE_BIT
	description.vertex_buffer = vertex_buffer
	description.vertex_offset = 0
	description.vertex_stride = 12
	description.vertex_count = int(geometry.vertex_count)
	description.vertex_format = RenderingDevice.DATA_FORMAT_R32G32B32_SFLOAT
	var bytes := positions.size()
	var index_count := int(geometry.index_count)
	if index_count > 0:
		var indices: PackedByteArray = geometry.indices
		var index_buffer := _own(rd.index_buffer_create(index_count, RenderingDevice.INDEX_BUFFER_FORMAT_UINT32, indices, false, AS_INPUT_BITS))
		if not index_buffer.is_valid():
			_fail("index stream upload failed")
			return RID()
		description.index_buffer = index_buffer
		description.index_count = index_count
		bytes += indices.size()
	var blas := _own(rd.blas_create([description], RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT))
	if not blas.is_valid():
		_fail("BLAS creation failed")
		return RID()
	if rd.blas_build(blas) != OK:
		_fail("BLAS build failed")
		return RID()
	stream_bytes += bytes
	return blas


func create_tlas(capacity: int) -> RID:
	var tlas := _own(rd.tlas_create(maxi(1, capacity), RenderingDevice.ACCELERATION_STRUCTURE_PREFER_FAST_TRACE_BIT))
	if not tlas.is_valid():
		_fail("TLAS creation failed")
	return tlas


## `instances`: [{blas: RID, transform: Transform3D, id: int, mask: int, flags: int}]; id, mask and flags are optional.
## An empty list is legal and makes every ray miss.
func build_tlas(tlas: RID, instances: Array) -> bool:
	var list: Array[RDAccelerationStructureInstance] = []
	for entry: Dictionary in instances:
		var instance := RDAccelerationStructureInstance.new()
		instance.blas = entry.blas
		instance.transform = entry.get("transform", Transform3D.IDENTITY)
		instance.id = int(entry.get("id", 0))
		instance.mask = int(entry.get("mask", 0x01))
		instance.flags = int(entry.get("flags", INSTANCE_TWO_SIDED))
		instance.hit_sbt_range = _sbt_range
		list.append(instance)
	if rd.tlas_build(tlas, list) != OK:
		return _fail("TLAS build failed")
	return true


func tlas_uniform(tlas: RID, binding: int) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE
	uniform.binding = binding
	uniform.add_id(tlas)
	return uniform


## Frees one owned object now. The caller guarantees no submitted frame still uses it.
func free_owned(rid: RID) -> void:
	var index := _owned.find(rid)
	if index >= 0:
		_owned.remove_at(index)
	if rd != null and rid.is_valid():
		rd.free_rid(rid)


## Frees everything this wrapper created, newest first.
func release() -> void:
	if rd != null:
		_owned.reverse()
		for rid in _owned:
			if rid.is_valid():
				rd.free_rid(rid)
	_owned.clear()
	_hit_sbt = RID()
	_sbt_range = 0
	stream_bytes = 0


func _own(rid: RID) -> RID:
	if rid.is_valid():
		_owned.append(rid)
	return rid


func _fail(message: String) -> bool:
	if error == "":
		error = message
	return false
