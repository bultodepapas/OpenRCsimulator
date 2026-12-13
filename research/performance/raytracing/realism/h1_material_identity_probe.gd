## VQ-RTL-H1. Trace an engine-built TLAS and compare its published rows with scene material RIDs.
## Each cell contains two disjoint triangles or empty space. The two rays hit their interiors.
extends SceneTree

const COLUMNS := 9
const BANDS := 5
const RAYS := COLUMNS * BANDS * 2
const HIT_BYTES := 64
const COLORS := [0x234567, 0x765432, 0x3981db, 0x3981db, 0xe3a521]
const COMPUTE := """#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x=1) in;
layout(set=0, binding=0) uniform accelerationStructureEXT scene;
struct Row { uvec4 material; uvec4 instance; uvec4 parameters; };
layout(set=0, binding=1, std430) readonly buffer Materials { Row rows[]; };
struct Hit { ivec4 address; uvec4 material; uvec4 instance; uvec4 parameters; };
layout(set=0, binding=2, std430) writeonly buffer Results { Hit hits[]; };
layout(push_constant, std430) uniform Params { uint count; uint columns; uint p0; uint p1; } pc;
void main() {
	uint i = gl_GlobalInvocationID.x;
	uint cell = i / 2u;
	vec3 origin = vec3(float(cell % pc.columns), 2.0*float(cell / pc.columns) + ((i%2u==0u) ? -0.25 : 0.25), 2.0);
	rayQueryEXT q;
	rayQueryInitializeEXT(q, scene, gl_RayFlagsOpaqueEXT, 0xffu, origin, 0.0, vec3(0,0,-1), 4.0);
	while (rayQueryProceedEXT(q)) {}
	Hit hit;
	hit.address = ivec4(-1);
	hit.material = uvec4(0u);
	hit.instance = uvec4(0u);
	hit.parameters = uvec4(0u);
	if (rayQueryGetIntersectionTypeEXT(q,true) == gl_RayQueryCommittedIntersectionTriangleEXT) {
		int ordinal = rayQueryGetIntersectionInstanceIdEXT(q,true);
		int geometry = rayQueryGetIntersectionGeometryIndexEXT(q,true);
		int primitive = rayQueryGetIntersectionPrimitiveIndexEXT(q,true);
		hit.address = ivec4(ordinal,geometry,primitive,rayQueryGetIntersectionInstanceCustomIndexEXT(q,true));
		if (uint(ordinal)<pc.count && geometry==0) {
			Row row = rows[ordinal];
			if (uint(primitive)<row.material.w) {
				hit.material = row.material;
				hit.instance = row.instance;
				hit.parameters = row.parameters;
			}
		}
	}
	hits[i] = hit;
}
"""

var _out := "user://h1-material-identity.json"
var _mutate := false
var _mats: Array[StandardMaterial3D] = []
var _shared: ArrayMesh
var _pair: Array[MeshInstance3D] = []
var _expected: Array = [[], [], [], [], []]
# Bind each scene object to its first raw lifetime key and reject reuse after deletion.
var _owner_serials := {}
var _seen_serials := {}
var _revisions := {}
var _batch: MultiMesh
var _script_tlas: RID
var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _hits: RID
var _report := {"fixture": "VQ-RTL-H1", "format": 2, "captures": [], "errors": []}
var _last_generation := 0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg == "--swap-expected-materials":
			_mutate = true
	_run.call_deferred()


func _mesh(count: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for s in count:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var vertices := PackedVector3Array()
		for y: float in [-0.25, 0.25]:
			vertices.append_array(PackedVector3Array([Vector3(s - 0.3, y - 0.16, 0),
					Vector3(s, y + 0.16, 0), Vector3(s + 0.3, y - 0.16, 0)]))
		arrays[Mesh.ARRAY_VERTEX] = vertices
		if s % 2 == 1:
			arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 3, 4, 5])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(s, _mats[s % 2])
	return mesh


func _add_instance(mesh: ArrayMesh, band: int) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position.y = band * 2.0
	root.add_child(instance)
	_mark(instance, band)
	return instance


func _add_pair(band: int, first: int, second: int) -> MeshInstance3D:
	var instance := _add_instance(_shared, band)
	instance.set_surface_override_material(0, _mats[first])
	instance.set_surface_override_material(1, _mats[second])
	_expected[band] = [first, second]
	if band == 1:
		instance.material_override = _mats[4]
		_expected[band] = [4, 4]
	return instance


func _add_batch() -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _shared
	# With all items visible this batch alone fills the 4,096-row limit.
	batch.instance_count = 2048
	batch.visible_instance_count = 2
	for i in range(2, batch.instance_count):
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(100 + i, 0, 0)))
	_batch = batch
	for i in 2:
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0, (i + 2) * 2, 0)))
		_expected[i + 2] = [0, 1]
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	root.add_child(instance)
	_mark(instance, 2)


func _mark(instance: GeometryInstance3D, band: int) -> void:
	var color := Color.hex((COLORS[band] << 8) | 255)
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", instance.get_instance(), color)
	RenderingServer.call(&"instance_set_openrc_rt_caster", instance.get_instance(), true)


func _run() -> void:
	await process_frame
	if not RenderingServer.has_method(&"openrc_rt_get_status"):
		_report.errors.append("Missing ray-query renderer")
		_finish()
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(4, 4, 16)
	camera.current = true
	for i in 5:
		_mats.append(StandardMaterial3D.new()) # Same base colour, distinct material resources.
	for i in 2:
		var image := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
		image.fill(Color.RED if i == 0 else Color.BLUE)
		_mats[i + 2].albedo_texture = ImageTexture.create_from_image(image)
	if _mats[2].albedo_texture.get_rid() == _mats[3].albedo_texture.get_rid() \
			or not _mats[2].albedo_texture.get_rid().is_valid() or not _mats[3].albedo_texture.get_rid().is_valid():
		_report.errors.append("Expected two distinct, live albedo textures")
		_finish()
		return
	_shared = _mesh(2)
	_pair.append(_add_pair(0, 2, 3))
	_pair.append(_add_pair(1, 3, 2))
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	RenderingServer.call(&"openrc_rt_set_debug_flags", 8)
	RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	RenderingServer.call_on_render_thread(_setup_gpu)
	RenderingServer.force_sync()
	if not _report.errors.is_empty():
		_finish()
		return
	await _settle()
	var initial := _capture("initial")
	if initial.size() != RAYS:
		_finish()
		return
	_pair[0].set_surface_override_material(0, _mats[3])
	_pair[0].set_surface_override_material(1, _mats[2])
	_expected[0] = [3, 2]
	await _settle()
	var swapped := _capture("swapped")
	if swapped.size() != RAYS:
		_finish()
		return

	var first_texture := _mats[2].albedo_texture
	_mats[2].albedo_texture = _mats[3].albedo_texture
	_mats[3].albedo_texture = first_texture
	await _settle()
	var textured := _capture("texture_swapped")
	if textured.size() != RAYS:
		_finish()
		return

	# Remove the first measured pair so that the survivor has to move in a compact table.
	var band := 0 if textured[0] < textured[COLUMNS * 2] else 1
	var survivor_ray := (1 - band) * COLUMNS * 2
	_pair[band].queue_free()
	_expected[band] = []
	await _settle()
	var deleted := _capture("deleted")
	if deleted.size() != RAYS:
		_finish()
		return
	if deleted[survivor_ray] == textured[survivor_ray]:
		_report.errors.append("Surviving hit did not change TLAS ordinal")
	_owner_serials.erase(band)
	_pair[band] = _add_pair(band, 3, 2)
	_add_batch()
	await _settle()
	_capture("reinserted_and_batch")

	# The eight-BLAS budget must roll back all nine surfaces, then admit the whole mesh.
	_add_instance(_mesh(COLUMNS), 4)
	var saw_pending := false
	var saw_complete := false
	for frame in 12:
		await process_frame
		var shot := _read_gpu()
		if int(shot.get("pending_builds", 0)) > 0:
			saw_pending = true
			if int(shot.instances_partial) == 0:
				_report.errors.append("Pending build did not mark a partial instance")
			_verify("partial_%d" % frame, shot)
		elif int(shot.get("count", 0)) == 8 + COLUMNS:
			_expected[4] = [0, 1, 0, 1, 0, 1, 0, 1, 0]
			_verify("recovered", shot)
			saw_complete = true
			break
	if not saw_pending or not saw_complete:
		_report.errors.append("Expected a pending generation followed by recovery")

	_batch.visible_instance_count = _batch.instance_count
	await _settle()
	var overflow := _read_gpu()
	_report.overflow = overflow
	if overflow.count != 0 or overflow.generation != 0 or overflow.tlas_instances != 4109 \
			or overflow.get("error", "") != "No published TLAS/material pair" \
			or overflow.has_tlas or overflow.has_table:
		_report.errors.append("Overflow exposed a partial table or stale generation")
	_batch.visible_instance_count = 2
	await _settle()
	_capture("after_overflow")

	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	RenderingServer.call_on_render_thread(_publish_script_scene)
	RenderingServer.force_sync()
	await _settle()
	RenderingServer.call_on_render_thread(_inspect_script_scene)
	RenderingServer.force_sync()
	_finish()


func _settle() -> void:
	for frame in 6:
		await process_frame


func _setup_gpu() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_report.errors.append("Missing RenderingDevice")
		return
	var source := RDShaderSource.new()
	source.source_compute = COMPUTE
	var spirv := _rd.shader_compile_spirv_from_source(source, false)
	if spirv.compile_error_compute != "":
		_report.errors.append(spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv, "H1 material identity")
	if _shader.is_valid():
		_pipeline = _rd.compute_pipeline_create(_shader)
	_hits = _rd.storage_buffer_create(RAYS * HIT_BYTES)
	if not _pipeline.is_valid() or not _hits.is_valid():
		_report.errors.append("Could not allocate compute fixture")


func _uniform(type: RenderingDevice.UniformType, binding: int, id: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = type
	uniform.binding = binding
	uniform.add_id(id)
	return uniform


func _read_gpu() -> Dictionary:
	var result := {}
	RenderingServer.call_on_render_thread(_dispatch.bind(result))
	RenderingServer.force_sync()
	return result


func _dispatch(result: Dictionary) -> void:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	result.count = int(status.get("material_probe_count", 0))
	result.generation = int(status.get("material_probe_generation", 0))
	result.tlas_instances = int(status.get("tlas_instances", -1))
	result.pending_builds = int(status.get("pending_builds", -1))
	result.instances_partial = int(status.get("instances_partial", -1))
	var tlas: RID = status.get("material_probe_tlas", RID())
	var table: RID = status.get("material_probe_table", RID())
	result.has_tlas = tlas.is_valid()
	result.has_table = table.is_valid()
	if not tlas.is_valid() or not table.is_valid():
		result.error = "No published TLAS/material pair"
		return
	var bindings: Array[RDUniform] = [
		_uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 0, tlas),
		_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, table),
		_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, _hits),
	]
	var uniform_set := _rd.uniform_set_create(bindings, _shader, 0)
	if not uniform_set.is_valid():
		result.error = "Could not bind the published pair"
		return
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
	var params := PackedInt32Array([result.count, COLUMNS, 0, 0])
	_rd.compute_list_set_push_constant(list, params.to_byte_array(), 16)
	_rd.compute_list_dispatch(list, RAYS, 1, 1)
	_rd.compute_list_end()
	result.bytes = _rd.buffer_get_data(_hits)
	_rd.free_rid(uniform_set) # Borrowed renderer RIDs never escape this callback.


func _capture(label: String) -> PackedInt32Array:
	return _verify(label, _read_gpu())


func _verify(label: String, shot: Dictionary) -> PackedInt32Array:
	var bytes: PackedByteArray = shot.get("bytes", PackedByteArray())
	shot.erase("bytes")
	shot.mode = label
	shot.hits = []
	_report.captures.append(shot)
	var ordinals := PackedInt32Array()
	if bytes.size() != RAYS * HIT_BYTES:
		_report.errors.append("%s: missing GPU readback" % label)
		return ordinals
	var count := 0
	for row: Array in _expected:
		count += row.size()
	if shot.count != count or shot.count != shot.tlas_instances or shot.generation <= _last_generation:
		_report.errors.append("%s: table count or generation mismatch" % label)
	_last_generation = shot.generation
	var frame_revisions := {}
	for i in RAYS:
		@warning_ignore("integer_division")
		var band := i / (2 * COLUMNS)
		@warning_ignore("integer_division")
		var column := (i / 2) % COLUMNS
		var offset := i * HIT_BYTES
		var ordinal := bytes.decode_s32(offset)
		ordinals.append(ordinal)
		if column >= _expected[band].size():
			if ordinal != -1:
				_report.errors.append("%s ray %d: expected miss, ordinal %d" % [label, i, ordinal])
			continue
		var index: int = _expected[band][column]
		# Only mutate the expected material identity. Texture and revision oracles keep the scene assignment.
		var oracle_index := 5 - index if _mutate and index in [2, 3] else index
		var wanted := "%016x" % _mats[oracle_index].get_rid().get_id()
		var assigned := _mats[index].albedo_texture
		var wanted_texture := "%016x" % (assigned.get_rid().get_id() if assigned != null else 0)
		var material := "%08x%08x" % [bytes.decode_u32(offset + 20), bytes.decode_u32(offset + 16)]
		var geometry := bytes.decode_s32(offset + 4)
		var primitive := bytes.decode_s32(offset + 8)
		var surface := bytes.decode_u32(offset + 24)
		var primitives := bytes.decode_u32(offset + 28)
		var serial := "%08x%08x" % [bytes.decode_u32(offset + 36), bytes.decode_u32(offset + 32)]
		var owner := 2 if band == 3 else band
		if not _owner_serials.has(owner):
			if serial in _seen_serials or serial == "0000000000000000":
				_report.errors.append("%s: lifetime reused or zero for owner %d" % [label, owner])
			_owner_serials[owner] = serial
			_seen_serials[serial] = true
		var item := bytes.decode_u32(offset + 40)
		var packed := bytes.decode_u32(offset + 44)
		var custom := bytes.decode_s32(offset + 12)
		var revision := bytes.decode_u64(offset + 48)
		var texture := "%08x%08x" % [bytes.decode_u32(offset + 60), bytes.decode_u32(offset + 56)]
		var revision_ok: bool = revision > 0 and frame_revisions.get(index, revision) == revision
		frame_revisions[index] = revision
		if _revisions.has(index):
			if label == "texture_swapped" and index in [2, 3]:
				revision_ok = revision_ok and revision > int(_revisions[index])
			else:
				revision_ok = revision_ok and revision == int(_revisions[index])
		var ok: bool = ordinal >= 0 and ordinal < count and geometry == 0 and primitive == i % 2 \
				and surface == column and primitives == 2 and material == wanted \
				and _owner_serials[owner] == serial and item == (1 if band == 3 else 0) \
				and packed == COLORS[band] and custom == packed and texture == wanted_texture and revision_ok
		shot.hits.append({"ray": i, "ordinal": ordinal, "geometry": geometry, "primitive": primitive,
				"surface": surface, "primitive_count": primitives, "material": material, "expected": wanted,
				"instance": serial, "item": item, "row_color": packed, "custom": custom,
				"texture": texture, "expected_texture": wanted_texture, "revision": "%016x" % revision,
				"revision_ok": revision_ok, "ok": ok})
		if not ok:
			_report.errors.append("%s ray %d: unexpected address or material" % [label, i])
	_revisions.merge(frame_revisions, true)
	return ordinals


func _publish_script_scene() -> void:
	_script_tlas = _rd.tlas_create(1, 0)
	if not _script_tlas.is_valid() or _rd.tlas_build(_script_tlas, []) != OK:
		_report.errors.append("Could not build script-owned empty TLAS")
		return
	RenderingServer.call(&"openrc_rt_set_scene", _script_tlas, Vector3.UP, 0.0, 1, PackedVector4Array(), 0)


func _inspect_script_scene() -> void:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var probe_tlas: RID = status.get("material_probe_tlas", RID())
	var probe_table: RID = status.get("material_probe_table", RID())
	var record := {"enabled": status.get("enabled"), "engine_scene": status.get("engine_scene"),
			"debug_flags": status.get("debug_flags"), "count": status.get("material_probe_count", -1),
			"generation": status.get("material_probe_generation", -1),
			"has_probe_tlas": probe_tlas.is_valid(), "has_probe_table": probe_table.is_valid()}
	_report.script_scene = record
	if not record.enabled or record.engine_scene or (int(record.debug_flags) & 8) == 0 \
			or record.count != 0 or record.generation != 0 or record.has_probe_tlas or record.has_probe_table:
		_report.errors.append("Script-owned TLAS isolation failed")
	RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	if _script_tlas.is_valid():
		_rd.free_rid(_script_tlas)
		_script_tlas = RID()


func _release_gpu() -> void:
	for id: RID in [_hits, _pipeline, _shader]:
		if id.is_valid():
			_rd.free_rid(id)


func _finish() -> void:
	if _rd != null:
		RenderingServer.call_on_render_thread(_release_gpu)
		RenderingServer.force_sync()
	if RenderingServer.has_method(&"openrc_rt_set_engine_scene"):
		RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	_report.rays_per_capture = RAYS
	_report.mutated_expected_materials = _mutate
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.engine = Engine.get_version_info().string
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		_report.errors.append("Cannot write %s" % _out)
	else:
		file.store_string(JSON.stringify(_report, "\t") + "\n")
		file.close()
	print("H1-RESULT %d captures, %d errors -> %s" % [_report.captures.size(), _report.errors.size(), _out])
	quit(0 if _report.errors.is_empty() else 1)
