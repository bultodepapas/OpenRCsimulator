## One bounded set of optional resource references for Home. Normal builders consume
## the same ResourceLoader paths, so resource promotion never copies a texture or scene.
extends RefCounted

const Costs := preload("res://ui/home_preview_costs.gd")
const GpuCapability := preload("res://render/gpu_capability.gd")
const MIB := 1024 * 1024
const ITEM_LIMIT := 96
const REQUEST_LIMIT := 32
const BYTE_LIMIT := 192 * MIB
const IDLE_LIMIT := 4096 * MIB
const IDLE_JOBS := 3
const IDLE_SLACK := 32 * MIB
const PAINT_JOB_LIMIT := 4
const PAINT_MIN_BYTES := 8 * MIB # Estimate for a 1024² RGBA map and staging.
var _admission_costs := Costs.new()
var _scan: Costs.SceneScan
var _gpu := {}
var _resources := {}
var _costs := {}
var _order: Array[String] = []
var _tokens := {}
var _idle_tokens := {} # already issued, reusable even if the user moves one slot
var _declined := {} # no repeated scans for the same oversized input in a pass
var _worker_slots := clampi(OS.get_processor_count() - 2, 1, IDLE_JOBS)
var _nearby := {} # resident paths from earlier offers in the current ordered lookahead
var _wanted := PackedStringArray()
var _queue := PackedStringArray()
var _callback := Callable()
var _foreground := false
var _idle := false
var _complete := true
var _bytes := 0
var _reserved := 0
var _limit := 0
var _started := 0
var _peak_idle_jobs := 0
var _paint_started := 0
var _hits := 0
var _promotions := 0
var _skipped := 0


func stats() -> Dictionary:
	return {retained_items = _resources.size(), retained_bytes = _bytes, reserved_bytes = _reserved,
		byte_limit = _limit, active_jobs = _tokens.size(), started = _started, hits = _hits,
		promotions = _promotions, skipped = _skipped, paint_started = _paint_started, peak_idle_jobs = _peak_idle_jobs}


func busy() -> bool:
	return _scan != null or not _tokens.is_empty() or _callback.is_valid()


func begin(paths: PackedStringArray, callback: Callable, foreground: bool, idle := false) -> void:
	clear()
	_callback = callback
	if foreground: _nearby.clear()
	_foreground = foreground
	_idle = idle
	_complete = paths.size() <= REQUEST_LIMIT
	trim()
	# A brief hover can reuse large hits. A click keeps its normal
	# allowance beside any idle reads that have yet to drain.
	if not idle:
		var allowance := BYTE_LIMIT
		if foreground:
			for path: String in _idle_tokens:
				allowance += int(_tokens[path])
		_limit = mini(_limit, maxi(allowance, _bytes + _reserved))
	for path in paths.slice(0, REQUEST_LIMIT):
		if path in _wanted:
			continue
		_wanted.append(path)
		if _resources.has(path):
			_order.erase(path)
			_order.append(path)
			_hits += 1
		elif _tokens.has(path):
			if foreground:
				_promotions += 1
		elif _idle and _declined.has(path):
			_complete = false
		elif foreground and ResourceLoader.has_cached(path):
			_hits += 1
		else:
			_queue.append(path)
	poll()


func suspend() -> void:
	_idle_tokens.clear()
	if not _foreground and _bytes > 0:
		trim(true)


func trim(suspended := false) -> void:
	_limit = _available_budget()
	if suspended:
		_limit = mini(_limit, BYTE_LIMIT)
	# Shed unrelated references first, then the far end of this prediction.
	for path: String in _order.duplicate():
		if _bytes + _reserved <= _limit:
			return
		if not _nearby.has(path):
			_forget(path)
	var protected_paths := _nearby.keys()
	protected_paths.reverse()
	for path: String in protected_paths:
		if _bytes + _reserved <= _limit:
			break
		_forget(path)


func _available_budget() -> int:
	if _gpu.is_empty():
		_gpu = GpuCapability.lookup(RenderingServer.get_video_adapter_name())
	return budget(OS.get_memory_info(), _gpu, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))


static func budget(memory: Dictionary, gpu: Dictionary, video_bytes: int) -> int:
	var available := int(memory.get("available", -1))
	if available < 0:
		available = int(memory.get("free", -1))
	var base := mini(BYTE_LIMIT, maxi(0, available - 256 * MIB) >> 2)
	var physical := int(memory.get("physical", 0))
	if physical <= 0 or video_bytes <= 0 or not gpu.get("matched", false) or gpu.get("family_only", false):
		return base
	# Reserve 1 GiB and 40% of the remaining available RAM. The GPU
	# table is an estimate, so reserve half of graphics headroom too.
	var system := mini(physical >> 2, int(0.6 * maxi(0, available - 1024 * MIB)))
	var graphics: int
	if gpu.get("class") == "integrated":
		graphics = maxi(0, (physical >> 1) - video_bytes) >> 1
	elif int(gpu.get("vram_gb", 0)) > 0:
		graphics = maxi(0, int(gpu.vram_gb) * 1024 * MIB - video_bytes - 512 * MIB) >> 1
	else:
		return base
	return mini(graphics, mini(IDLE_LIMIT, maxi(base, system)))


func cancel_warm(release: bool) -> void:
	_declined.clear()
	_nearby.clear()
	if not _foreground:
		clear(release)
	elif release:
		_release_retained()


func clear(release := false) -> void:
	_queue.clear()
	_wanted.clear()
	_callback = Callable()
	_foreground = false
	if release:
		_release_retained()


func _release_retained() -> void:
	_idle_tokens.clear()
	_declined.clear()
	_nearby.clear()
	_resources.clear()
	_costs.clear()
	_order.clear()
	_bytes = 0


## Transfer sole ownership of an engine token when a demanded scene matches a prediction.
func take_token(path: String) -> bool:
	if not _tokens.has(path):
		return false
	_reserved -= int(_tokens[path])
	_idle_tokens.erase(path)
	_tokens.erase(path)
	_promotions += 1
	return true


func take_scene(path: String) -> PackedScene:
	var scene := _resources.get(path) as PackedScene
	if scene != null:
		_forget(path)
		_promotions += 1
	return scene


func _forget(path: String) -> void:
	_nearby.erase(path)
	_order.erase(path)
	_resources.erase(path)
	_bytes -= int(_costs[path])
	_costs.erase(path)


func poll() -> void:
	var scanned: Costs.SceneScan
	if _scan != null and WorkerThreadPool.is_task_completed(_scan.task):
		WorkerThreadPool.wait_for_task_completion(_scan.task)
		scanned = _scan
		_scan = null
	for path: String in _tokens.keys():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var cost := int(_tokens[path])
		_tokens.erase(path)
		_reserved -= cost
		var resource: Resource
		if status in [ResourceLoader.THREAD_LOAD_LOADED, ResourceLoader.THREAD_LOAD_FAILED]:
			resource = ResourceLoader.load_threaded_get(path)
		# A direction change cancels delivery, not the engine read. Keep
		# the paid immutable input as an unpinned cache hit within budget.
		var reusable := _idle_tokens.erase(path)
		if path in _wanted or reusable:
			if resource != null and _bytes + _reserved + cost <= _limit:
				_hold(path, cost, resource)
			elif path in _wanted:
				_complete = false
	if _callback.is_null():
		return
	if not _callback.is_valid():
		clear()
		return
	# Parallelize independent maps during idle. Keep one slot for demand
	# and leave large scene uploads on one background loader at a time.
	var slots := _worker_slots if _idle and _limit > BYTE_LIMIT else 1
	while not _queue.is_empty() and (_foreground or _tokens.size() < slots):
		if _foreground and _tokens.size() >= PAINT_JOB_LIMIT:
			_skipped += _queue.size()
			_complete = false
			_queue.clear()
			break
		var path := _queue[0]
		var scene := path.ends_with(".glb") or path.ends_with(".scn")
		if not _foreground and not _tokens.is_empty() and (scene or _scene_loading()):
			return
		var cost: int
		if not _foreground and scanned != null and scanned.path == path:
			cost = Costs.finish_scene(scanned)
		else:
			if not _foreground:
				if _scan != null:
					return
				_scan = _admission_costs.scan_scene(path)
				if _scan != null:
					return
			cost = _estimate(path, {})
		_queue.remove_at(0)
		if _foreground and cost > 0 and cost < PAINT_MIN_BYTES:
			continue
		if not _make_room(cost):
			if _idle:
				_declined[path] = true
			_skipped += 1
			_complete = false
			continue
		var existing := ResourceLoader.get_cached_ref(path)
		if existing != null:
			_hold(path, cost, existing)
			_hits += 1
		# In Godot 4.8 beta 2, threaded shader loads (including dependencies
		# of .tres materials) can leak RefCounteds at exit. Resolve cold ones
		# in the selected model's builder. Keep warming independent maps.
		elif path.get_extension() in ["tres", "gdshader", "gdshaderinc"]:
			_skipped += 1
			_complete = false
		elif ResourceLoader.load_threaded_request(path) == OK:
			_tokens[path] = cost
			_reserved += cost
			_started += 1
			if _foreground:
				_paint_started += 1
			elif _idle:
				_idle_tokens[path] = true
				_peak_idle_jobs = maxi(_peak_idle_jobs, _idle_tokens.size())
		else:
			_complete = false
	if not _queue.is_empty():
		return
	for path in _wanted:
		if _tokens.has(path):
			return
	# Later targets use spare capacity without evicting earlier predictions.
	# The stream cancels this ordering when focus, direction or selection changes.
	if not _foreground:
		for path in _wanted:
			if _resources.has(path): _nearby[path] = true
	var done := _callback
	var result := _complete
	clear()
	done.call(result)


func _scene_loading() -> bool:
	for path: String in _tokens:
		if path.ends_with(".glb") or path.ends_with(".scn"):
			return true
	return false


func _hold(path: String, cost: int, resource: Resource) -> void:
	_resources[path] = resource
	_costs[path] = cost
	_order.append(path)
	_bytes += cost


func _make_room(cost: int) -> bool:
	if cost <= 0 or cost > _limit:
		return false
	# Reuse large hits, but a brief focus cannot spend the old idle set
	# on a new heavy request. Protect earlier predictions in this pass.
	var protected := _reserved
	for path: String in _nearby:
		protected += int(_costs[path])
	# A small margin absorbs frame-to-frame fluctuations. Otherwise
	# loading a tiny paint may immediately evict an entire warm vehicle.
	var ceiling := _limit - IDLE_SLACK if _idle and _limit >= 512 * MIB else _limit
	if protected + cost > ceiling or (not _idle and not _foreground and cost > BYTE_LIMIT):
		return false
	for key: String in _order.duplicate():
		if _bytes + _reserved + cost <= ceiling and _resources.size() + _tokens.size() < ITEM_LIMIT:
			break
		if key not in _wanted and not _nearby.has(key):
			_forget(key)
	return _bytes + _reserved + cost <= ceiling and _resources.size() + _tokens.size() < ITEM_LIMIT


func _estimate(path: String, _seen: Dictionary) -> int:
	return _admission_costs.charge(path)


func drain_on_exit() -> void:
	clear(true)
	if _scan != null:
		WorkerThreadPool.wait_for_task_completion(_scan.task)
		_scan = null
	for path: String in _tokens:
		ResourceLoader.load_threaded_get(path)
	_tokens.clear()
	_idle_tokens.clear()
	_reserved = 0
