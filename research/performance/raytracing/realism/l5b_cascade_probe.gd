## Two snapped levels at the pilot and at the aircraft. Real ray queries, synthetic pose tape.
extends "l5a_volume_probe.gd"

const Schedule := preload("l5b_schedule.gd")
const PILOT := Vector3(-0.5, 1.5, 0)
const FAR := Vector3(50.5, 2.0, 1.0)
var _plan := {}
var _queue: RID
var _scheduler := Schedule.new()


func _run() -> void:
	await process_frame
	_report.fixture = "VQ-RTL-L5b"
	_report.checks = {}
	_capacity = Schedule.CAPACITY
	_report.volume_bytes = _capacity * STRIDE
	_report.queue_bytes = 4 * (Schedule.LIMIT * 4 + _capacity)
	_report.rays_per_update = 64
	if not RenderingServer.has_method(&"openrc_rt_get_status"):
		_report.errors.append("Missing scene ray queries")
		_finish()
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 4, 8)
	camera.current = true
	_wall(Vector3(0, 1.5, 0), Vector3(0.04, 12, 12))
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	RenderingServer.call(&"openrc_rt_set_debug_flags", 8)
	RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	RenderingServer.call_on_render_thread(_setup_gpu)
	RenderingServer.force_sync()
	await _settle()
	var shared := _frame("shared", PILOT, 0, 1, 512)
	var frozen := _frame("hold", PILOT, 0, 1, 0)
	var split := _frame("split", FAR, 4, 1, 512)
	var scroll := _frame("advance", FAR + Vector3.RIGHT, 8, 1, 128)
	var jumped := _frame("teleport", FAR * 2, 12, 1, 0)
	var refill := _frame("refill", FAR * 2, 16, 1, 128)
	_sun_gain = 0.0
	var dark := _frame("light_off", FAR * 2, 17, 2, 0)
	var dim := _frame("relight", FAR * 2, 18, 2, 256)
	var expired := _frame("age_limit", FAR * 2, 138, 2, 0)
	_frame("rebuild", FAR * 2, 139, 2, 128)
	var seek := _frame("seek", FAR * 2, 0, 2, 0)
	if _report.errors.is_empty():
		_check("overlap", shared.unique == 7680 and split.unique == 15360 and shared.views[0] == shared.views[2])
		_check("hold", frozen.views == shared.views and frozen.updates == 0)
		_check("split", split.views[2][0] > split.views[0][0] + 0.1 and split.views[2][3] > 0.0)
		_check("scroll", scroll.updates == 128 and scroll.age_ticks == 8 and scroll.views[2][3] > 0.0)
		_check("teleport", jumped.views[0][3] > 0.0 and jumped.views[2][3] == 0.0 and jumped.views[3][3] == 0.0)
		_check("refill", refill.views[2][3] > 0.0 and refill.views[3][3] > 0.0)
		_check("strobe", dark.resident == 0 and dark.views[2][3] == 0.0 and dim.views[2][0] < refill.views[2][0] - 0.1)
		_check("expiry", expired.resident == 0 and expired.views[0][3] == 0.0)
		_check("seek", seek.resident == 0 and seek.views[2][3] == 0.0)
	_finish()


func _shader_source() -> String:
	return super._shader_source().replace("#version 460", "#version 460\n#define SCROLL_VOLUME 1")


func _setup_gpu() -> void:
	super._setup_gpu()
	if _report.errors.is_empty():
		_queue = _rd.storage_buffer_create(_report.queue_bytes)
		if not _queue.is_valid():
			_report.errors.append("Missing probe schedule buffer")


func _frame(label: String, aircraft: Vector3, tick: int, epoch: int, budget: int) -> Dictionary:
	if not _report.errors.is_empty():
		return {}
	_plan = _scheduler.advance(PILOT, aircraft, tick, epoch, budget)
	var data := _read_gpu()
	if data.has("error"):
		_report.errors.append(data.error)
		return {}
	var row := {"name": label, "tick": tick, "epoch": epoch, "updates": _plan.updates, "unique": _plan.unique,
			"resident": _plan.resident, "age_ticks": _plan.age_ticks, "views": []}
	for i in 4:
		var value: PackedFloat32Array = data.values_read.slice(i * 16 + 8, i * 16 + 15)
		for sample in value:
			if not is_finite(sample):
				_report.errors.append("Nonfinite gather in " + label)
		row.views.append(Array(value))
	_report.captures.append(row)
	return row


func _dispatch(result: Dictionary) -> void:
	var s: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	var tlas: RID = s.get("material_probe_tlas", RID())
	if not tlas.is_valid() or s.material_probe_generation != s.material_probe_attempt or s.material_probe_count != _blocks:
		result.error = "No current scene"
		return
	var values := PackedFloat32Array()
	for grid in _plan.grids:
		var p: Vector3 = grid.focus
		values.append_array(PackedFloat32Array([p.x,p.y,p.z,0, 1,0,0,0, 0,0,0,0, 0,0,0,0]))
	if _rd.buffer_update(_queue, 0, _plan.table.size(), _plan.table) != OK \
			or _rd.buffer_update(_hits, 0, values.size() * 4, values.to_byte_array()) != OK:
		result.error = "Schedule upload failed"
		return
	var bindings: Array[RDUniform] = [
			_uniform(RenderingDevice.UNIFORM_TYPE_ACCELERATION_STRUCTURE, 0, tlas),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, _volume),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, _hits),
			_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 3, _queue)]
	var set_id := _rd.uniform_set_create(bindings, _shader, 0)
	if not set_id.is_valid():
		result.error = "Missing cascade bindings"
		return
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, set_id, 0)
	for pass_id in 5:
		if pass_id == 0 and _plan.updates == 0:
			continue
		var grid: Dictionary = _plan.grids[maxi(pass_id - 1, 0)]
		var p: Vector3 = Schedule.ANCHOR if pass_id == 0 else grid.first
		var step: float = 1.0 if pass_id == 0 else float(grid.step)
		var params := PackedFloat32Array([p.x, p.y, p.z, step, 1, 0, 0, _sun_gain]).to_byte_array()
		params.append_array(PackedInt32Array([16, 16, 16, _plan.epoch, pass_id, _plan.epoch, 1, 2]).to_byte_array())
		_rd.compute_list_set_push_constant(list, params, 64)
		_rd.compute_list_dispatch(list, _plan.updates if pass_id == 0 else 1, 1, 1)
		if pass_id == 0:
			_rd.compute_list_add_barrier(list)
	_rd.compute_list_end()
	result.values_read = _rd.buffer_get_data(_hits).to_float32_array()
	_rd.free_rid(set_id)


func _release_gpu() -> void:
	if _queue.is_valid():
		_rd.free_rid(_queue)
	super._release_gpu()
