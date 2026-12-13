## One bounded set of optional resource references for Home. Normal builders consume
## the same ResourceLoader paths, so resource promotion never copies a texture or scene.
extends RefCounted

const MIB := 1024 * 1024
const ITEM_LIMIT := 32
const BYTE_LIMIT := 192 * MIB
const PAINT_JOB_LIMIT := 4
const PAINT_MIN_BYTES := 8 * MIB # Estimate for a 1024² RGBA map and staging.
var _admission_costs := preload("res://ui/home_preview_costs.gd").new()
var _resources := {}
var _costs := {}
var _order: Array[String] = []
var _tokens := {}
var _nearby := {} # resident paths from earlier offers in the current ordered lookahead
var _wanted := PackedStringArray()
var _queue := PackedStringArray()
var _callback := Callable()
var _foreground := false
var _complete := true
var _bytes := 0
var _reserved := 0
var _limit := 0
var _started := 0
var _paint_started := 0
var _hits := 0
var _promotions := 0
var _skipped := 0


func stats() -> Dictionary:
	return {retained_items = _resources.size(), retained_bytes = _bytes, reserved_bytes = _reserved,
		byte_limit = _limit, active_jobs = _tokens.size(), started = _started, hits = _hits,
		promotions = _promotions, skipped = _skipped, paint_started = _paint_started}


func busy() -> bool:
	return not _tokens.is_empty() or _callback.is_valid()


func begin(paths: PackedStringArray, callback: Callable, foreground: bool) -> void:
	clear()
	_callback = callback
	if foreground: _nearby.clear()
	_foreground = foreground
	_complete = paths.size() <= ITEM_LIMIT
	_limit = _available_budget()
	# The device's headroom may have fallen since the last selection even
	# when this entire request would otherwise be a hit.
	for key: String in _order.duplicate():
		if _bytes + _reserved <= _limit:
			break
		_forget(key)
	for path in paths.slice(0, ITEM_LIMIT):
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
		elif foreground and ResourceLoader.has_cached(path):
			_hits += 1
		else:
			_queue.append(path)
	poll()


func _available_budget() -> int:
	var memory := OS.get_memory_info()
	var available := int(memory.get("available", -1))
	if available < 0:
		available = int(memory.get("free", -1))
	return mini(BYTE_LIMIT, maxi(0, available - 256 * MIB) >> 2)


func cancel_warm(release: bool) -> void:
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
		if path in _wanted:
			if resource == null or _bytes + _reserved + cost > _limit:
				_complete = false
			else:
				_hold(path, cost, resource)
	if _callback.is_null():
		return
	if not _callback.is_valid():
		clear()
		return
	# Predict one input at a time. A real selection gets one bounded batch
	# alongside any stale tokens. Never wait a frame per map, or wait for
	# unrelated work to free a slot. The builder handles the remainder.
	while not _queue.is_empty() and (_foreground or _tokens.is_empty()):
		if _foreground and _tokens.size() >= PAINT_JOB_LIMIT:
			_skipped += _queue.size()
			_complete = false
			_queue.clear()
			break
		var path := _queue[0]
		_queue.remove_at(0)
		var cost := _estimate(path, {})
		if _foreground and cost > 0 and cost < PAINT_MIN_BYTES:
			continue
		if not _make_room(cost):
			_skipped += 1
			_complete = false
			continue
		var existing := ResourceLoader.get_cached_ref(path)
		if existing != null:
			_hold(path, cost, existing)
			_hits += 1
		elif ResourceLoader.load_threaded_request(path) == OK:
			_tokens[path] = cost
			_reserved += cost
			_started += 1
			if _foreground:
				_paint_started += 1
		else:
			_complete = false
	if not _queue.is_empty():
		return
	for path in _wanted:
		if _tokens.has(path):
			return
	# A second neighbour may use spare capacity but cannot evict the first.
	# The stream cancels this ordering when focus, direction or selection changes.
	if not _foreground:
		for path in _wanted:
			if _resources.has(path): _nearby[path] = true
	var done := _callback
	var result := _complete
	clear()
	done.call(result)


func _hold(path: String, cost: int, resource: Resource) -> void:
	_resources[path] = resource
	_costs[path] = cost
	_order.append(path)
	_bytes += cost


func _make_room(cost: int) -> bool:
	if cost <= 0 or cost > _limit:
		return false
	for key: String in _order.duplicate():
		if _bytes + _reserved + cost <= _limit and _resources.size() + _tokens.size() < ITEM_LIMIT:
			break
		if key not in _wanted and not _nearby.has(key):
			_forget(key)
	return _bytes + _reserved + cost <= _limit and _resources.size() + _tokens.size() < ITEM_LIMIT


func _estimate(path: String, _seen: Dictionary) -> int:
	return _admission_costs.charge(path)


func drain_on_exit() -> void:
	clear(true)
	for path: String in _tokens:
		ResourceLoader.load_threaded_get(path)
	_tokens.clear()
	_reserved = 0
