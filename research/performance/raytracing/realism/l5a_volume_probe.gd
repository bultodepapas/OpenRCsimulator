## Fixed irradiance volume. The sealed room is black and the sky is analytic.
## A separate 512-direction inline integral provides a convergence diagnostic.
extends "h1_material_identity_probe.gd"

var _points := [
	["inside", Vector3(-0.06, 1.5, 1.5), Vector3.RIGHT],
	["outside", Vector3(0.06, 1.5, 1.5), Vector3.RIGHT],
	["door", Vector3(-0.06, 1.5, 0), Vector3.RIGHT],
	["room", Vector3(-1.3, 1.5, 0), Vector3.RIGHT],
	["upper", Vector3(1.5, 1.5, 0), Vector3.UP],
	["beyond", Vector3(2.5, 1.5, 0), Vector3.UP],
]
const COUNT := 75
const STRIDE := 13 * 16

var _first := Vector3(-2, 0.5, -2)
var _sun_axis := Vector3.RIGHT
var _capacity := COUNT
var _volume: RID
var _blocks := 0
var _epoch := 1
var _gather_epoch := 1
var _visibility := 2
var _sun_gain := 1.0
var _refresh := true


func _wall(center: Vector3, size: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.material_override = StandardMaterial3D.new()
	node.position = center
	root.add_child(node)
	RenderingServer.call(&"instance_set_openrc_rt_caster", node.get_instance(), true)
	_blocks += 1
	return node


func _run() -> void:
	await process_frame
	_report.fixture = "VQ-RTL-L5a"
	_report.probe_count = COUNT
	_report.volume_bytes = COUNT * STRIDE
	_report.rays_per_probe = 64
	_report.checks = {}
	if not RenderingServer.has_method(&"openrc_rt_get_status"):
		_report.errors.append("Missing scene ray queries")
		_finish()
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(4, 3, 7)
	camera.look_at(Vector3(0, 1.5, 0))
	camera.current = true
	_wall(Vector3(-3, 1.5, 0), Vector3(0.04, 3.1, 6.1))
	for z in [-3.0, 3.0]:
		_wall(Vector3(-1.5, 1.5, z), Vector3(3.1, 3.1, 0.04))
		_wall(Vector3(0, 1.5, z * 0.625), Vector3(0.04, 3.1, 2.25))
	for y in [0.0, 3.0]:
		_wall(Vector3(-1.5, y, 0), Vector3(3, 0.04, 6.1))
	_wall(Vector3(0, 2.7, 0), Vector3(0.04, 0.6, 1.5))
	var door := _wall(Vector3(0, 1.2, 0), Vector3(0.04, 2.4, 1.5))
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	RenderingServer.call(&"openrc_rt_set_debug_flags", 8)
	RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	RenderingServer.call_on_render_thread(_setup_gpu)
	RenderingServer.force_sync()
	if not _report.errors.is_empty():
		_finish()
		return
	await _settle()
	var sealed := _sample("sealed")
	_refresh = false
	_visibility = 0
	var raw := _sample("unguarded")
	_visibility = 1
	_sample("moments")
	_visibility = 2
	_gather_epoch = 2
	_sun_gain = 0.0
	var stale := _sample("stale_light")
	_epoch = 2
	_refresh = true
	var dim := _sample("dim")
	door.position.y = 5.0
	_gather_epoch = 3
	_refresh = false
	await _settle()
	var stale_geometry := _sample("stale_door")
	_epoch = 3
	_refresh = true
	var opened := _sample("open")
	door.position.y = 1.2
	_epoch = 4
	_gather_epoch = 4
	_sun_gain = 1.0
	await _settle()
	var closed := _sample("restored")
	if _report.errors.is_empty():
		_check("relocation", sealed.relocated > 0 and sealed.valid == COUNT)
		_check("wall", sealed.inside[0] < 0.001 and sealed.outside[0] > 0.2 and raw.inside[0] > 0.1)
		_check("dark_room", sealed.room[0] == 0.0 and sealed.door[0] == 0.0 and sealed.room[3] > 0.0)
		_check("stale_light", stale.outside[3] == 0.0 and stale.room[3] == 0.0)
		_check("stale_geometry", stale_geometry.door[3] == 0.0)
		_check("changed_light", sealed.outside[0] - dim.outside[0] > 0.1)
		_check("opening", opened.door[0] > 0.05 and opened.door[4] > 0.05 and opened.room[0] > 0.001)
		_check("outside_volume", sealed.beyond[3] == 0.0)
		_check("restore", closed.door == sealed.door and closed.outside == sealed.outside)
		_check("sun_integral", absf(sealed.outside[0] - sealed.outside[4]) < 0.04)
	_finish()


func _check(label: String, passed: bool) -> void:
	_report.checks[label] = passed
	if not passed:
		_report.errors.append(label)


func _shader_source() -> String:
	return FileAccess.get_file_as_string("res://realism/l5a_volume.glslinc")


func _setup_gpu() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_report.errors.append("Missing device")
		return
	var source := RDShaderSource.new()
	source.source_compute = _shader_source()
	var spirv := _rd.shader_compile_spirv_from_source(source, false)
	if not spirv.compile_error_compute.is_empty():
		_report.errors.append(spirv.compile_error_compute)
		return
	_shader = _rd.shader_create_from_spirv(spirv, "L5a fixed probes")
	if _shader.is_valid():
		_pipeline = _rd.compute_pipeline_create(_shader)
	var values := PackedFloat32Array()
	for point in _points:
		for v: Vector3 in [point[1], point[2], Vector3.ZERO, Vector3.ZERO]:
			values.append_array(PackedFloat32Array([v.x, v.y, v.z, 0.0]))
	_hits = _rd.storage_buffer_create(values.size() * 4, values.to_byte_array())
	_volume = _rd.storage_buffer_create(STRIDE * _capacity)
	if not _pipeline.is_valid() or not _hits.is_valid() or not _volume.is_valid():
		_report.errors.append("Invalid volume resources")


func _dispatch(result: Dictionary) -> void:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var tlas: RID = status.get("material_probe_tlas", RID())
	var generation := int(status.get("material_probe_generation", 0))
	if not tlas.is_valid() or generation <= 0 or generation != status.get("material_probe_attempt") \
			or status.get("material_probe_count") != _blocks:
		result.error = "Missing current room TLAS"
		return
	var bindings: Array[RDUniform] = [
			_uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 0, tlas),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, _volume),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, _hits)]
	var set_id := _rd.uniform_set_create(bindings, _shader, 0)
	if not set_id.is_valid():
		result.error = "Missing bindings"
		return
	var params := PackedFloat32Array([_first.x, _first.y, _first.z, 1.0, _sun_axis.x, _sun_axis.y, _sun_axis.z, _sun_gain]).to_byte_array()
	params.append_array(PackedInt32Array([5, 3, 5, _epoch, 0, _gather_epoch, _points.size(), _visibility]).to_byte_array())
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, set_id, 0)
	if _refresh:
		_rd.compute_list_set_push_constant(list, params, params.size())
		_rd.compute_list_dispatch(list, COUNT, 1, 1)
		_rd.compute_list_add_barrier(list)
	params.encode_u32(48, 1)
	_rd.compute_list_set_push_constant(list, params, params.size())
	_rd.compute_list_dispatch(list, _points.size(), 1, 1)
	_rd.compute_list_end()
	result.points = _rd.buffer_get_data(_hits).to_float32_array()
	result.grid = _rd.buffer_get_data(_volume)
	result.generation = generation
	_rd.free_rid(set_id)


func _sample(label: String) -> Dictionary:
	if not _report.errors.is_empty():
		return {}
	var data := _read_gpu()
	if data.has("error"):
		_report.errors.append(data.error)
		return {}
	var snap := {"name": label, "valid": 0, "relocated": 0, "generation": data.generation, "epoch": _gather_epoch}
	for i in COUNT:
		if data.grid.decode_float(i * STRIDE + 12) == float(_epoch):
			snap.valid += 1
		var center := _first + Vector3(i % 5, floori(i / 5.0) % 3, floori(i / 15.0))
		var actual := Vector3(data.grid.decode_float(i * STRIDE), data.grid.decode_float(i * STRIDE + 4),
				data.grid.decode_float(i * STRIDE + 8))
		if actual.distance_to(center) > 0.01:
			snap.relocated += 1
	for i in _points.size():
		var row: PackedFloat32Array = data.points.slice(i * 16 + 8, i * 16 + 15)
		for value in row:
			if not is_finite(value):
				_report.errors.append("Nonfinite result in " + label)
		snap[_points[i][0]] = Array(row)
	_report.captures.append(snap)
	return snap


func _release_gpu() -> void:
	if _volume.is_valid():
		_rd.free_rid(_volume)
	super._release_gpu()


func _finish() -> void:
	if _rd != null:
		RenderingServer.call_on_render_thread(_release_gpu)
		RenderingServer.force_sync()
	if RenderingServer.has_method(&"openrc_rt_set_engine_scene"):
		RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	_report.adapter = RenderingServer.get_video_adapter_name()
	_report.engine = Engine.get_version_info().string
	_report.ok = not _report.checks.is_empty() and _report.errors.is_empty()
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(_report, "\t") + "\n")
	file.close()
	print("L5a ", _report.captures.size(), " captures, ", _report.errors.size(), " errors")
	quit(0 if _report.ok else 1)
