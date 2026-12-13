## One foreground owner (Home) and one rolling, two-neighbour lookahead. Only the
## resource broker starts engine jobs. A changed intent invalidates even inline callbacks.
extends RefCounted

const DWELL_MSEC := 120
const LOOKAHEAD := 2
const COVER_BUDGET_USEC := 2500000

var _context := ""
var _generation := 0
var _due_msec := 0
var _queue: Array = []
var _planned := false
var _waiting := false
var offered := 0
var completed := 0
var ready: Array[Dictionary] = []


func stop(broker: Node, release := false) -> void:
	if _context.is_empty() and not release:
		return
	_generation += 1
	_waiting = false
	_planned = false
	_queue.clear()
	ready.clear()
	_context = ""
	if is_instance_valid(broker):
		broker.cancel_warm(release)


func settled() -> bool:
	return _planned and not _waiting and _queue.is_empty()


func tick(broker: Node, key: String, targets: Callable, now_msec: int, dwell_msec := DWELL_MSEC) -> void:
	if key != _context:
		stop(broker)
		_context = key
		_due_msec = now_msec + dwell_msec
	if _waiting or now_msec < _due_msec:
		return
	if not _planned:
		_planned = true
		_queue = targets.call()
	if _queue.is_empty():
		return
	var next: Dictionary = _queue.pop_front()
	var generation := _generation
	_waiting = true
	offered += 1
	var done := func(ok: bool) -> void:
		if generation == _generation:
			_waiting = false
			if ok:
				completed += 1
				if next.known:
					ready.append(next)
	if not broker.warm_vehicle(next.vehicle, next.paint, done, next.known):
		_waiting = false
