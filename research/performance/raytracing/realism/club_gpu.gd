## VQ-RTL-V2. A tag submitted with the next Club pose travels through the
## RenderingDevice timestamp ring with that draw's root viewport interval.
extends RefCounted

const Gate := preload("res://render/pipeline_cache_gate.gd")
const TAG := "club_tick_"
const WARMUP_US := 10000000
var _viewport: RID
var _begin: String
var _end: String
var _submitted: Array[int] = []
var _stamps: Array[Dictionary] = []
var _first := 0
var _last := 0
var _warmup := 0
var _error := ""


static func _cache_ready(tree: SceneTree) -> bool:
	return tree.root.has_node("PipelineCacheGate") and Gate.flight_running(tree) \
		and ProjectSettings.get_setting(Gate.SETTING) == Gate.FLIGHT_CHUNK_MB


func submit(tree: SceneTree, tick: int) -> void:
	if tick == 0:
		_viewport = tree.root.get_viewport_rid()
		_begin = "vp_begin_" + str(_viewport.get_id())
		_end = "vp_end_" + str(_viewport.get_id())
		RenderingServer.viewport_set_measure_render_time(_viewport, true)
		var start := Time.get_ticks_usec()
		while Time.get_ticks_usec() - start < WARMUP_US:
			await RenderingServer.frame_post_draw
		_first = Time.get_ticks_usec()
		_warmup = _first - start
		if not _cache_ready(tree):
			_error = "Pipeline cache was not deferred at the first submission"
	_last = Time.get_ticks_usec()
	_submitted.append(tick)
	RenderingServer.call_on_render_thread(_timestamps.bind(tick))


func _timestamps(tick: int) -> void:
	var rd := RenderingServer.get_rendering_device()
	var tags := PackedStringArray()
	var starts := PackedInt64Array()
	var ends := PackedInt64Array()
	for i in rd.get_captured_timestamps_count():
		var label := rd.get_captured_timestamp_name(i)
		if label.begins_with(TAG):
			tags.append(label.trim_prefix(TAG))
		elif label == _begin:
			starts.append(rd.get_captured_timestamp_gpu_time(i))
		elif label == _end:
			ends.append(rd.get_captured_timestamp_gpu_time(i))
	if not tags.is_empty():
		_receive.call_deferred(tags, rd.get_captured_timestamps_frame(), starts, ends)
	if tick >= 0:
		rd.capture_timestamp(TAG + str(tick))


func _receive(tags: PackedStringArray, frame: int, starts: PackedInt64Array, ends: PackedInt64Array) -> void:
	var n := _stamps.size()
	if n >= _submitted.size() or tags.size() != 1 or tags[0] != str(_submitted[n]) \
			or starts.size() != 1 or ends.size() != 1 or starts[0] <= 0 or ends[0] <= starts[0] \
			or frame < 0 or (n > 0 and (frame != _stamps.back().frame + 1 or starts[0] < _stamps.back().end_ns)):
		_error = "Invalid or out-of-order GPU interval at draw %d (frame %d, tags %s)" % [n, frame, tags]
		return
	_stamps.append({"tick": _submitted[n], "frame": frame, "begin_ns": starts[0], "end_ns": ends[0]})


func finish(tree: SceneTree, report: Dictionary) -> String:
	var deferred := _cache_ready(tree)
	for i in 64:
		if not _error.is_empty() or _stamps.size() == _submitted.size():
			break
		RenderingServer.call_on_render_thread(_timestamps.bind(-1))
		await RenderingServer.frame_post_draw
	RenderingServer.viewport_set_measure_render_time(_viewport, false)
	if not _error.is_empty():
		return _error
	if not deferred:
		return "Pipeline cache deferral ended before the last GPU submission"
	if _stamps.size() != report.frames:
		return "Expected %d tagged GPU intervals, received %d" % [report.frames, _stamps.size()]
	report.timing = {"warmup_us": _warmup, "submission_span_us": _last - _first,
		"cache_deferred_first": true, "cache_deferred_last": deferred, "intervals": _stamps}
	return ""
