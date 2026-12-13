## Paired GPU durations on the R0b fixture. Only the root viewport interval
## is measured. Current-frame tags are read back with the completed timestamps.
extends "../r0b_hit_color_probe.gd"

const CANDIDATE := 1736
const TAG := "vq_rtl_"
var _variant := 0
var _candidate := false
var _strata := false
var _workload := "r0b-v1-1080-vulkan-4x"
var _limit := 3660
var _round := 1
var _started := 0
var _begin := ""
var _end := ""
var _sent := 0
var _received := 0
var _elapsed := 0
var _first_submission := 0
var _stamp_rows := PackedStringArray()
var _last_finish := 0
var _last_frame := -1


func _initialize() -> void:
	super._initialize()
	Engine.max_fps = 60
	_fixed_sample_frame = 0
	_mode = "hit_color"
	_sun_energy = 1.0
	_max_roughness = 0.25
	for arg in OS.get_cmdline_user_args():
		if arg == "--candidate":
			_candidate = true
		elif arg.begins_with("--round="):
			_round = int(arg.trim_prefix("--round="))
		elif arg.begins_with("--frames="):
			_limit = int(arg.trim_prefix("--frames="))

	_variant = CANDIDATE if _candidate else 0
	if "--strata" in OS.get_cmdline_user_args():
		_strata = true
		_workload = "r0b-diffuse-1080-vulkan-4x"
		_variant = CANDIDATE | 4194304 if _candidate else CANDIDATE


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame < 3:
		return false
	if _frame == 3:
		if _limit <= 0 or _round <= 0 or root.size != Vector2i(1920, 1080) or not RenderingServer.has_method(&"openrc_rt_set_debug_flags"):
			return _abort("Expected the 1080p research engine and positive sample counts")
		_build_scene()
		if _strata:
			var found := 0
			for node in _red.get_parent().get_children():
				if node is MeshInstance3D and node.mesh is PlaneMesh:
					var material := node.material_override as StandardMaterial3D
					material.metallic = 0.0
					material.roughness = 1.0
					_report.scene.floor_brdf = [material.metallic, material.roughness]
					found += 1
			if found != 1:
				return _abort("Expected one diffuse receiver")
		for box in [_red, _white]:
			RenderingServer.call(&"instance_set_openrc_rt_caster_color", box.get_instance(), RED_ALBEDO if box == _red else WHITE_ALBEDO)
		RenderingServer.call(&"openrc_rt_set_debug_flags", _variant)
		RenderingServer.call(&"openrc_rt_set_ambient", 4, 3.0, 1.0)
		var rid := root.get_viewport_rid()
		_begin = "vp_begin_" + str(rid.get_id())
		_end = "vp_end_" + str(rid.get_id())
		RenderingServer.viewport_set_measure_render_time(rid, true)
		return false
	_send_frame()
	if _frame == 60:
		_started = Time.get_ticks_usec()
	return _sample_frame()


func _sample_frame() -> bool:
	if _started == 0 or Time.get_ticks_usec() - _started < 11000000:
		return false
	if _sent == 0:
		if not _valid():
			return _abort("Unexpected RT state before tape")
		_first_submission = Time.get_ticks_usec()
	if _failed != "":
		return _abort(_failed)
	if _received == _limit:
		return _write_report()
	var tag := 0
	if _sent < _limit:
		_sent += 1
		tag = _sent
		_elapsed = Time.get_ticks_usec() - _first_submission
	elif _frame > _wait + 64:
		return _abort("Incomplete timestamp tape")
	if tag == _limit:
		_wait = _frame
	RenderingServer.call_on_render_thread(_timestamps.bind(tag, _begin, _end))
	return false


func _valid() -> bool:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	return status.active and status.tlas_instances == 2 and status.debug_flags == _variant \
		and status.samples == 4 and status.specular_samples == 1 and status.ambient_samples == 4 \
		and (_variant == 0 or status.lit_instances == 2)


func _timestamps(submission: int, begin_name: String, end_name: String) -> void:
	var rd := RenderingServer.get_rendering_device()
	var tag := 0
	var begin := 0
	var end := 0
	for i in rd.get_captured_timestamps_count():
		var label := rd.get_captured_timestamp_name(i)
		if label.begins_with(TAG):
			tag = int(label.trim_prefix(TAG))
		elif label == begin_name:
			begin = rd.get_captured_timestamp_gpu_time(i)
		elif label == end_name:
			end = rd.get_captured_timestamp_gpu_time(i)
	if tag > 0:
		_receive.call_deferred(tag, rd.get_captured_timestamps_frame(), begin, end)
	if submission > 0:
		rd.capture_timestamp(TAG + str(submission))


func _receive(tag: int, frame_id: int, begin: int, end: int) -> void:
	if tag != _received + 1 or begin <= 0 or begin < _last_finish or end <= begin or frame_id <= _last_frame:
		_failed = "Invalid GPU sample %d frame %d [%d,%d] after %d frame %d" % [tag, frame_id, begin, end, _received, _last_frame]
		return
	_last_finish = end
	_last_frame = frame_id
	_received += 1
	var arm := "candidate" if _candidate else "control"
	_stamp_rows.append("%d,%s,%s,%d,%d,frozen-%d,%.6f" % [_round, arm, _workload, _variant, tag, tag, float(end - begin) / 1e6])


func _write_report() -> bool:
	if not _valid():
		return _abort("Unexpected RT state after tape")
	var f := FileAccess.open(_out.path_join("timings.csv"), FileAccess.WRITE)
	if f == null:
		return _abort("Could not write timing rows")
	f.store_line("round,arm,workload,variant,sample,sample_id,gpu_ms")
	f.store_line("\n".join(_stamp_rows))
	f.close()
	var result := {"round": _round, "flags": _variant, "samples": _received,
		"warmup_us": _first_submission - _started, "submission_span_us": _elapsed, "last_readback_frame": _last_frame,
		"scene": _report.scene, "adapter": RenderingServer.get_video_adapter_name()}
	for key in ["before","after"]:
		if _report.has(key):
			result[key] = _report[key]
	f = FileAccess.open(_out.path_join("result.json"), FileAccess.WRITE)
	if f == null:
		return _abort("Missing timing receipt")
	f.store_string(JSON.stringify(result))
	f.close()
	print("V2 ", JSON.stringify(result))
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), false)
	_retire()
	return true


func _retire() -> void:
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)


func _abort(message: String) -> bool:
	printerr(message)
	quit(1)
	return false
