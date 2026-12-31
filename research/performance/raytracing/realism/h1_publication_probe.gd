## VQ-RTL-H1. Queue one diagnostic dispatch per sampled render update; download each result asynchronously.
extends "h1_material_identity_probe.gd"

const ENABLE := 8
const FAIL_UPLOAD := 16
const FAIL_BUILD := 32
const CAPACITY := 4096 # OPENRC_RT_SURFACE_CAPACITY
const SAMPLE_RAYS := 5
const RESULT_BYTES := 32
const MOTION_FRAMES := 6
const PUBLICATION_SHADER := """#version 460
#extension GL_EXT_ray_query : require
layout(local_size_x=1) in;
layout(set=0, binding=0) uniform accelerationStructureEXT scene;
layout(set=0, binding=1, std430) readonly buffer Rows { uint words[]; };
struct Sample { ivec4 hit; uvec4 identity; };
layout(set=0, binding=2, std430) writeonly buffer Results { Sample samples[]; };
layout(push_constant, std430) uniform Params { uint count; uint ticket; uint pad0; uint pad1; } pc;
void main() {
	uint ray = gl_GlobalInvocationID.x;
	rayQueryEXT q;
	rayQueryInitializeEXT(q, scene, gl_RayFlagsOpaqueEXT, 0xffu, vec3(float(ray),-0.25,2.0),
			0.0, vec3(0,0,-1), 4.0);
	while (rayQueryProceedEXT(q)) {}
	Sample s;
	s.hit = ivec4(-1,-1,-1,int(pc.ticket));
	uint end = pc.count * 12u;
	s.identity = uvec4(0u,0u,words[end],words[end+1u]);
	if (rayQueryGetIntersectionTypeEXT(q,true) == gl_RayQueryCommittedIntersectionTriangleEXT) {
		int ordinal = rayQueryGetIntersectionInstanceIdEXT(q,true);
		int geometry = rayQueryGetIntersectionGeometryIndexEXT(q,true);
		int primitive = rayQueryGetIntersectionPrimitiveIndexEXT(q,true);
		s.hit.xyz = ivec3(ordinal,primitive,rayQueryGetIntersectionInstanceCustomIndexEXT(q,true));
		if (uint(ordinal)<pc.count && geometry==0 && uint(primitive)<words[12*ordinal+3]) {
			s.identity.xy = uvec2(words[12*ordinal],words[12*ordinal+1]);
		}
	}
	samples[ray] = s;
}
"""

var _wrong_generation := false
var _moving: MeshInstance3D
var _retirable: ArrayMesh
var _requests: Array[Dictionary] = []
var _results := {}
var _output_buffers: Array[RID] = []
var _dispatch_count := 0
var _outstanding := 0
var _peak_outstanding := 0


func _initialize() -> void:
	super._initialize()
	_wrong_generation = "--wrong-generation" in OS.get_cmdline_user_args()
	_report = {"fixture": "VQ-RTL-H1 transaction", "format": 1, "captures": [], "errors": []}


func _run() -> void:
	await process_frame
	if not RenderingServer.has_method(&"openrc_rt_get_status"):
		_report.errors.append("Missing renderer probe")
		_finish()
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(2, 0, 9)
	camera.current = true
	for i in 3:
		_mats.append(StandardMaterial3D.new())
	_retirable = _mesh(1)
	_moving = _add_instance(_retirable, 0)
	_moving.material_override = _mats[0]
	var anchor := _add_instance(_mesh(1), 0)
	anchor.position.x = 1
	anchor.material_override = _mats[2]
	_mark(anchor, 1)
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	RenderingServer.call(&"openrc_rt_set_debug_flags", ENABLE)
	RenderingServer.call_on_render_thread(_setup_gpu)
	RenderingServer.force_sync()
	if not _report.errors.is_empty():
		_finish()
		return
	await _settle()
	_sample("initial", "ready", 0, 0, COLORS[0], ENABLE | FAIL_UPLOAD)
	_moving.position.x = 2
	_moving.material_override = _mats[1]
	_set_color(COLORS[2])
	await _settle()
	for i in 3:
		_sample("upload_%d" % i, "upload_failed", 0, 0, COLORS[0], ENABLE if i == 2 else -1)
		await process_frame
	# Inspect the first draw after the failed write, before another update can mask it.
	_sample("upload_recovered", "ready", 2, 1, COLORS[2], ENABLE | FAIL_BUILD)
	_moving.position.x = 4
	_moving.material_override = _mats[0]
	_set_color(COLORS[4])
	await _settle()
	for i in 3:
		_sample("build_%d" % i, "build_failed", 2, 1, COLORS[2], ENABLE if i == 2 else -1)
		await process_frame
	_sample("build_recovered", "ready", 4, 0, COLORS[4])
	await _capacity_boundary()

	# Each dispatch should see a different packed colour and position, including slot reuse.
	for frame in MOTION_FRAMES:
		var x := 2 if frame % 2 == 0 else 4
		var color := 0x562300 + frame
		_moving.position.x = x
		_set_color(color)
		await process_frame
		_sample("motion_%d" % frame, "ready", x, 0, color,
				ENABLE | FAIL_BUILD if frame == MOTION_FRAMES - 1 else -1)
	await process_frame
	_retirable.clear_surfaces()
	await _settle()
	for i in 3:
		_sample("retired_%d" % i, "absent", -1, -1, 0, ENABLE if i == 2 else -1)
		await process_frame
	await _settle()
	_sample("anchor_only", "ready", -1, -1, 0, ENABLE | FAIL_BUILD)
	await _settle()
	_sample("anchor_retained", "build_failed", -1, -1, 0)
	var scenario := RenderingServer.scenario_create()
	RenderingServer.call_on_render_thread(_switch_world.bind(scenario, root.get_world_3d().scenario))
	await _settle()
	_sample("world_recovered", "ready", -1, -1, 0)
	await process_frame
	anchor.hide()
	await _settle()
	_sample("empty", "empty", -1, -1, 0)
	await process_frame
	anchor.show()
	await _settle()
	_sample("repopulated", "ready", -1, -1, 0)
	# Finish recording the dispatch before disabling (and retiring) its inputs.
	await process_frame
	RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
	await _settle()
	var disabled: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	if disabled.has("material_probe_table") or disabled.has("material_probe_tlas"):
		_report.errors.append("Disabled mode still exposes material handles")
	RenderingServer.call(&"openrc_rt_set_debug_flags", ENABLE)
	await _settle()
	_sample("reenabled", "ready", -1, -1, 0)
	for frame in 120:
		await process_frame
		if _results.size() == _requests.size():
			break
	RenderingServer.force_sync()
	_check_results()
	_finish()


func _capacity_boundary() -> void:
	# Two marked instances plus one surface per batch item. Keep the filler
	# away from the five measured rays and reuse a resident BLAS.
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = _retirable
	batch.instance_count = CAPACITY - 2
	for i in batch.instance_count:
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(20 + i % 64, i / 64.0, 0)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	root.add_child(node)
	_mark(node, 2)
	# Resizing a MultiMesh or changing its material dirties its surfaces.
	# Warm the replacement first, then change only the caster membership.
	var replacement := MeshInstance3D.new()
	replacement.mesh = _retirable
	replacement.material_override = _mats[1]
	root.add_child(replacement)
	await _settle()
	_sample("at_capacity", "ready", 4, 0, COLORS[4])
	_mark(replacement, 2)
	await process_frame
	_sample("overflow", "capacity_exceeded", -1, -1, 0)
	RenderingServer.call(&"instance_set_openrc_rt_caster", _moving.get_instance(), false)
	await process_frame
	_sample("capacity_recovered", "ready", 0, 1, COLORS[2])
	replacement.free()
	node.free()
	RenderingServer.call(&"instance_set_openrc_rt_caster", _moving.get_instance(), true)


func _switch_world(scenario: RID, original: RID) -> void:
	var before: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	RenderingServer.call(&"openrc_rt_set_engine_scene", original, true)
	var same: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var retained: bool = int(before.get("material_probe_generation", 0)) > 0 \
			and same.get("material_probe_generation") == before.get("material_probe_generation") \
			and same.get("material_probe_tlas") == before.get("material_probe_tlas") \
			and same.get("material_probe_table") == before.get("material_probe_table")
	# Inspect the interval after selecting a different world and before it can submit any geometry.
	RenderingServer.call(&"openrc_rt_set_engine_scene", scenario, true)
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var tlas: RID = status.get("material_probe_tlas", RID())
	var table: RID = status.get("material_probe_table", RID())
	var record := {"same_world_retained": retained, "engine_scene": status.get("engine_scene"), "generation": status.get("material_probe_generation", -1),
			"count": status.get("material_probe_count", -1), "has_table": table.is_valid(), "has_tlas": tlas.is_valid(),
			"flags": status.get("debug_flags", 0)}
	if status.has("rt_world_generation"):
		record.before = before.rt_world_generation
		record.same = same.rt_world_generation
		record.next = status.rt_world_generation
		record.uploads = status.material_row_uploads
		record.reuses = status.material_row_reuses
		record.visible = status.get("enabled", true)
		# A new sun alone must never reactivate the other world's TLAS.
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
		var lit: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		record.visible_after_sun = lit.get("enabled", true)
	call_deferred("_store_world_result", record)
	# The handoff preserves the selected sun. Only the new TLAS can enable tracing.
	RenderingServer.call(&"openrc_rt_set_engine_scene", original, true)
	RenderingServer.call(&"openrc_rt_set_debug_flags", ENABLE)
	RenderingServer.free_rid(scenario)


func _store_world_result(record: Dictionary) -> void:
	_report.world_reselection = record
	if record.has("next") and (record.before <= 0 or record.same != record.before or record.next != record.before + 1 \
			or record.uploads != 0 or record.reuses != 0 or record.visible or record.visible_after_sun):
		_report.errors.append("World handoff retained an active scene or stale row cache")
	if not record.same_world_retained or not record.engine_scene or record.generation != 0 or record.count != 0 or record.has_table or record.has_tlas \
			or (int(record.flags) & FAIL_BUILD) == 0:
		_report.errors.append("World reselection kept a prior pair or lost the fault selection")


func _set_color(rgb: int) -> void:
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _moving.get_instance(), Color.hex((rgb << 8) | 255))


func _setup_gpu() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_report.errors.append("Missing RenderingDevice")
		return
	var source := RDShaderSource.new()
	source.source_compute = PUBLICATION_SHADER
	var spirv := _rd.shader_compile_spirv_from_source(source, false)
	if spirv.compile_error_compute != "":
		_report.errors.append(spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv, "H1 publication")
	if _shader.is_valid():
		_pipeline = _rd.compute_pipeline_create(_shader)
	if not _pipeline.is_valid():
		_report.errors.append("Could not create publication pipeline")


func _sample(label: String, result: String, x: int, material: int, color: int, next_flags := -1) -> void:
	var ticket := _requests.size()
	_requests.append({"ticket": ticket, "label": label, "result": result, "x": x, "color": color,
			"material": _mats[material].get_rid().get_id() if material >= 0 else 0})
	RenderingServer.call_on_render_thread(_on_sample.bind(ticket, next_flags))


func _on_sample(ticket: int, next_flags: int) -> void:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var tlas: RID = status.get("material_probe_tlas", RID())
	var table: RID = status.get("material_probe_table", RID())
	var shot := {"ticket": ticket, "tlas_instances": int(status.get("tlas_instances", -1)),
			"attempt": int(status.get("material_probe_attempt", -1)),
			"generation": int(status.get("material_probe_generation", -1)), "count": int(status.get("material_probe_count", -1)),
			"result": str(status.get("material_probe_result", "unknown")),
			"has_tlas": tlas.is_valid(), "has_table": table.is_valid(), "debug_flags": int(status.get("debug_flags", 0))}
	if status.has("rt_world_generation"):
		shot.world = status.rt_world_generation
		shot.uploads = status.material_row_uploads
		shot.reuses = status.material_row_reuses
		shot.saved = status.material_row_bytes_saved
		shot.reuse_enabled = status.material_row_reuse
	if next_flags >= 0:
		RenderingServer.call(&"openrc_rt_set_debug_flags", next_flags)
	if shot.attempt < 0 or shot.result == "unknown":
		shot.error = "Renderer does not advertise transactional publication"
		call_deferred("_deliver", shot, PackedByteArray())
		return
	if not tlas.is_valid() or not table.is_valid() or shot.count <= 0 or shot.count > CAPACITY:
		call_deferred("_deliver", shot, PackedByteArray())
		return
	var output := _rd.storage_buffer_create(SAMPLE_RAYS * RESULT_BYTES)
	if not output.is_valid():
		shot.error = "Result allocation failed"
		call_deferred("_deliver", shot, PackedByteArray())
		return
	_output_buffers.append(output)
	var bindings: Array[RDUniform] = [_uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 0, tlas),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, table),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, output)]
	var uniform_set := _rd.uniform_set_create(bindings, _shader, 0)
	if not uniform_set.is_valid():
		shot.error = "Could not bind published pair"
		call_deferred("_deliver", shot, PackedByteArray())
		return
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, uniform_set, 0)
	_rd.compute_list_set_push_constant(list, PackedInt32Array([shot.count, ticket, 0, 0]).to_byte_array(), 16)
	_rd.compute_list_dispatch(list, SAMPLE_RAYS, 1, 1)
	_rd.compute_list_end()
	_dispatch_count += 1
	_outstanding += 1
	_peak_outstanding = maxi(_peak_outstanding, _outstanding)
	var err := _rd.buffer_get_data_async(output, _downloaded.bind(shot, _dispatch_count))
	_rd.free_rid(uniform_set)
	if err != OK:
		_outstanding -= 1
		shot.error = "Async readback failed (%d)" % err
		call_deferred("_deliver", shot, PackedByteArray())


func _downloaded(data: PackedByteArray, shot: Dictionary, submitted: int) -> void:
	_outstanding -= 1
	shot.later_dispatches_at_callback = _dispatch_count - submitted
	call_deferred("_deliver", shot, data)


func _deliver(shot: Dictionary, bytes: PackedByteArray) -> void:
	if _results.has(shot.ticket):
		_report.errors.append("Duplicate callback for ticket %d" % shot.ticket)
	shot.samples = []
	if bytes.size() == SAMPLE_RAYS * RESULT_BYTES:
		for ray in SAMPLE_RAYS:
			var o := ray * RESULT_BYTES
			shot.samples.append({"ray": ray, "ordinal": bytes.decode_s32(o), "primitive": bytes.decode_s32(o + 4),
					"custom": bytes.decode_s32(o + 8), "ticket": bytes.decode_s32(o + 12),
					"material": "%016x" % bytes.decode_u64(o + 16), "generation": bytes.decode_u64(o + 24)})
	elif not bytes.is_empty():
		shot.error = "Wrong async payload length"
	_results[shot.ticket] = shot


func _check_results() -> void:
	var last_attempt := 0
	var last_generation := 0
	var before_disable := 0
	for request in _requests:
		var shot: Dictionary = _results.get(request.ticket, {})
		if shot.is_empty():
			_report.errors.append("No callback for %s" % request.label)
			continue
		shot.label = request.label
		var reuse := OS.get_environment("OPENRC_RT_REUSE_ROWS") == "1"
		if shot.get("reuse_enabled", false) != reuse or (reuse and not shot.has("world")):
			_report.errors.append("Missing or unexpected row reuse at " + str(request.label))
		if shot.has("world"):
			if request.label == "repopulated":
				before_disable = shot.uploads
			if request.label == "reenabled" and shot.uploads < before_disable + 2:
				_report.errors.append("Mode reactivation did not repopulate both slots")
			if not reuse and (shot.reuses != 0 or shot.saved != 0):
				_report.errors.append("Unrequested reuse")
			if request.label in ["initial", "world_recovered"]:
				if shot.uploads < 2 or (reuse and (shot.uploads != 2 or shot.reuses <= 0 or shot.saved != shot.reuses * shot.count * 48)):
					_report.errors.append("Unexpected settled uploads at " + str(request.label))
				if request.label == "world_recovered" and shot.world != _report.world_reselection.next + 1:
					_report.errors.append("Returning to a prior scenario must start fresh")
		shot.expected = {"result": request.result, "moving_x": request.x, "moving_material": "%016x" % int(request.material),
				"moving_color": request.color, "anchor_x": 1, "anchor_material": "%016x" % _mats[2].get_rid().get_id()}
		_report.captures.append(shot)
		var consecutive := str(request.label).begins_with("motion_") or str(request.label) in [
				"upload_1", "upload_2", "upload_recovered", "build_1", "build_2", "build_recovered",
				"overflow", "capacity_recovered", "retired_1", "retired_2"]
		var ok: bool = not shot.has("error") and shot.attempt > last_attempt and (not consecutive or shot.attempt == last_attempt + 1)
		last_attempt = shot.attempt
		if request.result in ["empty", "capacity_exceeded"]:
			var instances := CAPACITY + 1 if request.result == "capacity_exceeded" else 0
			ok = ok and shot.result == request.result and shot.tlas_instances == instances \
					and shot.generation == 0 and shot.count == 0 \
					and not shot.has_tlas and not shot.has_table and shot.samples.is_empty()
		elif request.result == "absent":
			ok = ok and (int(shot.debug_flags) & FAIL_BUILD) != 0 and shot.generation == 0 and shot.count == 0 \
					and not shot.has_tlas and not shot.has_table and shot.samples.is_empty()
		else:
			var ready: bool = request.result == "ready"
			var rows := 2 if request.x >= 0 else 1
			if request.label in ["at_capacity", "capacity_recovered"]:
				rows = CAPACITY
				ok = ok and shot.tlas_instances == rows
			ok = ok and shot.result == request.result and shot.has_tlas and shot.has_table and shot.samples.size() == SAMPLE_RAYS \
					and shot.count == rows and shot.generation > 0
			if ready:
				ok = ok and shot.generation == shot.attempt and shot.generation > last_generation
				last_generation = shot.generation
			else:
				ok = ok and shot.generation == last_generation
			for sample: Dictionary in shot.samples:
				var anchor: bool = sample.ray == 1
				var hit: bool = sample.ray == request.x or anchor
				var expected_material: int = _mats[2].get_rid().get_id() if anchor else request.material
				var expected_color: int = COLORS[1] if anchor else request.color
				ok = ok and sample.ticket == request.ticket and sample.generation == shot.generation + (1 if _wrong_generation else 0)
				if hit:
					ok = ok and sample.ordinal >= 0 and sample.ordinal < shot.count and sample.primitive == 0 \
							and sample.material == "%016x" % expected_material and sample.custom == expected_color
				else:
					ok = ok and sample.ordinal == -1 and sample.material == "0000000000000000"
		shot.ok = ok
		if not ok:
			_report.errors.append("%s: unexpected published generation, handles or ray payload" % request.label)
	_report.wrong_generation = _wrong_generation
	if not _report.has("world_reselection"):
		_report.errors.append("Missing world reselection status")
	_report.peak_outstanding_downloads = _peak_outstanding
	if _peak_outstanding < 2:
		_report.errors.append("No overlapping async readbacks observed")


func _finish() -> void:
	if _rd != null:
		RenderingServer.call_on_render_thread(_release_gpu)
		RenderingServer.force_sync()
	if RenderingServer.has_method(&"openrc_rt_set_engine_scene"):
		RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.rays_per_dispatch = SAMPLE_RAYS
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		_report.errors.append("Cannot write output")
	else:
		file.store_string(JSON.stringify(_report, "\t") + "\n")
		file.close()
	print("H1-PUBLICATION %d captures, %d errors" % [_report.captures.size(), _report.errors.size()])
	quit(0 if _report.errors.is_empty() else 1)


func _release_gpu() -> void:
	for buffer in _output_buffers:
		_rd.free_rid(buffer)
	super._release_gpu()
