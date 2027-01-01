## X-PERC-9.4a. One uninterrupted flight segment. Process time includes waits.
## A viewport GPU reading has no frame ID. Neither measures presentation.
extends RefCounted

const Diagnostics := preload("res://render/frame_diagnostics.gd")
const Hud := preload("res://render/hud.gd")
const MAX_FRAMES := 16384 # More than 60 s at 240 Hz.
const WINDOW_USEC := 60_000_000

var timing := Diagnostics.new()
var _last_usec: int
var _start_usec: int
var _interval := PackedFloat64Array()
var _cpu := PackedFloat64Array()
var _gpu := PackedFloat64Array()
var _setup := PackedFloat64Array()
var _before_draw := PackedFloat64Array()
var _draw := PackedFloat64Array()
var _after_draw := PackedFloat64Array()
var _physics := PackedFloat64Array()
var _pre_usec := 0
var _post_usec := 0
var _first_tick_usec := 0
var _tree: SceneTree
var _skipped := 0
var _pipeline_start: int
var _pipeline_end: int
var _kernel: Object
var _before := 0
var _backend: Dictionary
var _started_tick: int
var _totals: Dictionary


func start(viewport: Viewport, session: Node) -> void:
	_backend = session.stage_backend_identity()
	_started_tick = session.sim.tick
	if _backend.backend == "native":
		_kernel = session._native_stage._native
		_before = _kernel.tick_stats().answers
	timing.start(viewport)
	_pipeline_start = int(timing.sample().pipeline_draw)
	_pipeline_end = _pipeline_start
	_tree = viewport.get_tree()
	_tree.physics_frame.connect(_physics_frame)
	RenderingServer.frame_pre_draw.connect(_pre_draw)
	RenderingServer.frame_post_draw.connect(_post_draw)
	_last_usec = Time.get_ticks_usec()
	_start_usec = _last_usec


func _physics_frame() -> void:
	if _first_tick_usec == 0:
		_first_tick_usec = Time.get_ticks_usec()


func _pre_draw() -> void:
	_pre_usec = Time.get_ticks_usec()


func _post_draw() -> void:
	_post_usec = Time.get_ticks_usec()


## Each process interval can have no draw or no ticks. Only partition
## intervals where the observed engine signals arrived in order.
func observe_phases(now: int) -> void:
	if _interval.size() < MAX_FRAMES and _last_usec <= _pre_usec and _pre_usec > 0 \
			and _pre_usec <= _post_usec and _post_usec <= now:
		_before_draw.append((_pre_usec - _last_usec) / 1000.0)
		_draw.append((_post_usec - _pre_usec) / 1000.0)
		_after_draw.append((now - _post_usec) / 1000.0)
		if _post_usec <= _first_tick_usec and _first_tick_usec <= now:
			_physics.append((now - _first_tick_usec) / 1000.0)
	_pre_usec = 0
	_post_usec = 0
	_first_tick_usec = 0


func sample_frame() -> void:
	var now := Time.get_ticks_usec()
	observe_phases(now)
	observe((now - _last_usec) / 1000.0, timing.sample())
	_last_usec = now


func observe(interval_ms: float, metrics: Dictionary) -> void:
	if _interval.size() >= MAX_FRAMES:
		_skipped += 1
		return
	_interval.append(interval_ms)
	if metrics.render_cpu_ms > 0.0:
		_cpu.append(metrics.render_cpu_ms)
	if metrics.frame_setup_cpu_ms > 0.0:
		_setup.append(metrics.frame_setup_cpu_ms)
	if metrics.render_gpu_status == Diagnostics.GPU_STATUS_POSITIVE_UNVERIFIED:
		_gpu.append(metrics.render_gpu_ms)
	_pipeline_end = int(metrics.pipeline_draw)


static func distribution(values: PackedFloat64Array) -> Dictionary:
	if values.is_empty():
		return {"samples": 0}
	return {samples = values.size(), p50 = Hud.percentile(values, 0.50),
		p95 = Hud.percentile(values, 0.95), p99 = Hud.percentile(values, 0.99),
		max = Hud.percentile(values, 1.0)}


func elapsed_usec() -> int:
	return _last_usec - _start_usec


func sampling_limit() -> String:
	if elapsed_usec() >= WINDOW_USEC:
		return "window"
	return "capacity" if _interval.size() >= MAX_FRAMES else ""


func disconnect_timing() -> void:
	if not is_instance_valid(_tree):
		return
	_tree.physics_frame.disconnect(_physics_frame)
	RenderingServer.frame_pre_draw.disconnect(_pre_draw)
	RenderingServer.frame_post_draw.disconnect(_post_draw)
	timing.stop()
	_tree = null


## Freeze tick counters at the end of the sampling window. Sort the readings
## later, once the flight is paused, to avoid a hitch in the pilot view.
func stop(session: Node) -> void:
	if not _totals.is_empty():
		return
	disconnect_timing()
	var accepted: int = session.sim.tick - _started_tick
	var native := int(_kernel.tick_stats().answers) - _before if _kernel != null else 0
	_totals = {
		backend = _backend.backend, start_tick = _started_tick, accepted_ticks = accepted, native_ticks = native,
		backend_ok = _backend == session.stage_backend_identity() and (_kernel == null or native == accepted),
		max_fps = Engine.max_fps, vsync_mode = DisplayServer.window_get_vsync_mode(),
		elapsed_usec = elapsed_usec(), draw_pipeline_delta = _pipeline_end - _pipeline_start,
		skipped_samples = _skipped,
	}


func finish(session: Node) -> Dictionary:
	stop(session)
	return _totals.merged({
		process_to_pre_draw_ms = distribution(_before_draw), pre_to_post_draw_ms = distribution(_draw),
		post_draw_to_process_ms = distribution(_after_draw), first_physics_to_process_ms = distribution(_physics),
		interval_ms = distribution(_interval), render_cpu_ms = distribution(_cpu),
		frame_setup_cpu_ms = distribution(_setup), cached_gpu_ms = distribution(_gpu),
		gpu_freshness = "unknown", compositor_misses = null, dropped_frames = null, synthesized_frames = null,
	})
