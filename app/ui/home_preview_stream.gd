## One foreground owner (Home). Only the broker starts engine jobs.
## A changed intent invalidates even inline callbacks.
extends RefCounted

const HomePaints := preload("res://app_state/home_paints.gd")

const DWELL_MSEC := 120
const NEAR_TARGETS := 2
const IDLE_MSEC := 400
const IDLE_STEP_MSEC := 40
const PRESSURE_MSEC := 1500
const COVER_BUDGET_USEC := 2500000

var _context := ""
var _generation := 0
var _due_msec := 0
var _idle_due_msec := 0
var _pressure_due_msec := 0
var _cursor := {}
var _visited := 0
var _exhausted := false
var _retry: Array[Dictionary] = []
var _waiting := false
var offered := 0
var completed := 0
## Known stock targets whose inputs finished loading, oldest first. UI-39-S4 builds them while Home is idle.
var ready: Array[Dictionary] = []
## When the current intent began: the last selection, focus or direction change.
var context_since_msec := 0


func stop(broker: Node, release := false) -> void:
	if _context.is_empty() and not release:
		return
	_generation += 1
	_waiting = false
	_exhausted = false
	_cursor.clear()
	_visited = 0
	_retry.clear()
	ready.clear()
	_context = ""
	if is_instance_valid(broker):
		broker.cancel_warm(release)


## Continue the same forward predictions after the brand. Reuse both the
## cursor and ready inputs. Any other direction or paint context still cancels.
func enter_home(key: String, now_msec: int) -> void:
	if _context != "startup":
		return
	_context = key
	_exhausted = false
	context_since_msec = now_msec
	_due_msec = now_msec + DWELL_MSEC
	_idle_due_msec = now_msec + IDLE_MSEC


func suspend(broker: Node, now_msec: int) -> void:
	if not _context.is_empty() or now_msec >= _pressure_due_msec:
		stop(broker)
		broker.trim_warm(true)
		_pressure_due_msec = now_msec + PRESSURE_MSEC


func settled() -> bool:
	return _exhausted and not _waiting and _retry.is_empty()


func tick(broker: Node, key: String, target: Callable, now_msec: int, dwell_msec := DWELL_MSEC,
		extra_scene := false) -> void:
	if key != _context:
		stop(broker)
		_context = key
		context_since_msec = now_msec
		_due_msec = now_msec + dwell_msec
		_idle_due_msec = now_msec + IDLE_MSEC
		_pressure_due_msec = now_msec + PRESSURE_MSEC
	if _waiting or now_msec < _due_msec:
		return
	if settled():
		if key != "startup" and now_msec >= _pressure_due_msec:
			broker.trim_warm()
			_pressure_due_msec = now_msec + PRESSURE_MSEC
		return
	var idle := _visited >= NEAR_TARGETS or _exhausted
	if idle:
		if now_msec < _idle_due_msec:
			return
		_idle_due_msec = now_msec + IDLE_STEP_MSEC
	var next: Dictionary
	if idle and not _retry.is_empty():
		next = _retry.pop_front()
	else:
		# Visit one candidate per turn. Keep the private RNG and position
		# together so later predictions need no second pass over the catalog.
		next = target.call(_cursor)
		if next.is_empty():
			_exhausted = true
			return
		_visited += 1
		_exhausted = key == "startup" and _visited >= NEAR_TARGETS + int(extra_scene)
	var generation := _generation
	_waiting = true
	offered += 1
	var done := func(ok: bool) -> void:
		if generation != _generation:
			return
		_waiting = false
		if ok:
			completed += 1
			if next.known:
				ready.append(next)
		elif not idle and key != "startup":
			_retry.append(next)
	if not broker.warm_vehicle(next.vehicle, next.paint, done, next.known, idle, next.get("part", &"all")):
		done.call(false)


## Keep only stock choice snapshots. Visit one alternative per vehicle before
## a second turn, so a long list of paints cannot monopolize the cache.
static func queue_variants(queue: Array, vehicle: String, selected: Variant, stock: Array, activity: bool, first := false) -> void:
	if stock.is_empty() or (stock.size() == 1 and selected != null):
		return
	var entry := {vehicle = vehicle, selected = selected, stock = stock, activity = activity, index = 0}
	if first:
		queue.push_front(entry)
	else:
		queue.append(entry)


static func next_variant(queue: Array) -> Dictionary:
	while not queue.is_empty():
		var entry: Dictionary = queue.pop_front()
		while entry.index < entry.stock.size():
			var card: int = entry.index
			entry.index += 1
			var paint := HomePaints.build_id(entry.stock, card, entry.activity)
			if paint == entry.selected:
				continue
			if entry.index < entry.stock.size():
				queue.append(entry)
			return {vehicle = entry.vehicle, paint = paint, known = true}
	return {}
