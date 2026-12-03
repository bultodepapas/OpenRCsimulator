## NK-10 cost ledger runtime. instrument.py copies it to res://__ledger/ of a disposable instrumented app; it is
## never part of the production app. Wrappers call enter(id) and leave(id) around each renamed original.
## Static state, main thread only: a call from another thread passes through untimed. Clock: Time.get_ticks_usec().
## Exclusive time is inclusive time minus the inclusive time of timed children. The wrappers' own bookkeeping
## between a child's clock reads and its parent's is charged to the parent; OPENRC_LEDGER=0 keeps the wrappers
## and skips all timing, so a paired run measures the wrapper overhead.
extends RefCounted

const Table := preload("res://__ledger/ledger_table.gd")
const FORMAT := "openrc-nk10-ledger v1"
const ROOT_SAMPLE_CAPACITY := 262144

static var enabled: bool = OS.get_environment("OPENRC_LEDGER") != "0"
static var _main_thread: int = OS.get_main_thread_id()
static var _calls := PackedInt64Array()
static var _inclusive := PackedInt64Array()
static var _exclusive := PackedInt64Array()
static var _max_inclusive := PackedInt64Array()
static var _root_calls := PackedInt64Array()
static var _root_inclusive := PackedInt64Array()
static var _root_exclusive := PackedInt64Array()
## Calls whose immediate timed parent is the tick root: kernel callbacks from integrate_tick land here.
static var _root_child_calls := PackedInt64Array()
static var _root_child_inclusive := PackedInt64Array()
static var _active := PackedInt64Array()
static var _stack_id := PackedInt64Array()
static var _stack_start := PackedInt64Array()
static var _stack_child := PackedInt64Array()
static var _depth := 0
static var _root_open := 0
static var _root_samples := PackedInt64Array()
static var _root_count := 0
static var _root_dropped := 0
static var _unbalanced := 0
static var _off_thread := 0
static var _reset_open_depth := 0
static var _resets := 0


static func _static_init() -> void:
	var count: int = Table.NAMES.size()
	_calls.resize(count)
	_inclusive.resize(count)
	_exclusive.resize(count)
	_max_inclusive.resize(count)
	_root_calls.resize(count)
	_root_inclusive.resize(count)
	_root_exclusive.resize(count)
	_root_child_calls.resize(count)
	_root_child_inclusive.resize(count)
	_active.resize(count)
	_stack_id.resize(64)
	_stack_start.resize(64)
	_stack_child.resize(64)
	_root_samples.resize(ROOT_SAMPLE_CAPACITY)
	_clear()


static func enter(id: int) -> void:
	if not enabled:
		return
	if OS.get_thread_caller_id() != _main_thread:
		_off_thread += 1
		return
	if _depth == _stack_id.size():
		var grown: int = _depth * 2
		_stack_id.resize(grown)
		_stack_start.resize(grown)
		_stack_child.resize(grown)
	_stack_id[_depth] = id
	_stack_child[_depth] = 0
	_active[id] += 1
	if id == Table.ROOT:
		_root_open += 1
	_stack_start[_depth] = Time.get_ticks_usec()
	_depth += 1


static func leave(id: int) -> void:
	if not enabled:
		return
	var now: int = Time.get_ticks_usec()
	if OS.get_thread_caller_id() != _main_thread:
		return
	if _depth == 0 or _stack_id[_depth - 1] != id:
		# A runtime script error can abort an original before its wrapper leaves; drop the abandoned frames.
		var found := _depth - 1
		while found >= 0 and _stack_id[found] != id:
			found -= 1
		if found < 0:
			_unbalanced += 1
			return
		while _depth - 1 > found:
			_depth -= 1
			var lost: int = _stack_id[_depth]
			_active[lost] -= 1
			if lost == Table.ROOT:
				_root_open -= 1
			_unbalanced += 1
	_depth -= 1
	var inclusive: int = now - _stack_start[_depth]
	var exclusive: int = inclusive - _stack_child[_depth]
	if _depth > 0:
		_stack_child[_depth - 1] += inclusive
		if _stack_id[_depth - 1] == Table.ROOT:
			_root_child_calls[id] += 1
			_root_child_inclusive[id] += inclusive
	_calls[id] += 1
	_exclusive[id] += exclusive
	_active[id] -= 1
	var outermost: bool = _active[id] == 0
	if outermost:
		_inclusive[id] += inclusive
	if inclusive > _max_inclusive[id]:
		_max_inclusive[id] = inclusive
	if _root_open > 0:
		_root_calls[id] += 1
		_root_exclusive[id] += exclusive
		if outermost:
			_root_inclusive[id] += inclusive
	if id == Table.ROOT:
		_root_open -= 1
		if _root_open == 0:
			if _root_count < ROOT_SAMPLE_CAPACITY:
				_root_samples[_root_count] = inclusive
				_root_count += 1
			else:
				_root_dropped += 1


## Clears every accumulator. Open frames stay on the stack; their count is reported.
static func reset() -> void:
	_reset_open_depth = _depth
	_resets += 1
	_clear()


static func _clear() -> void:
	_calls.fill(0)
	_inclusive.fill(0)
	_exclusive.fill(0)
	_max_inclusive.fill(0)
	_root_calls.fill(0)
	_root_inclusive.fill(0)
	_root_exclusive.fill(0)
	_root_child_calls.fill(0)
	_root_child_inclusive.fill(0)
	_root_count = 0
	_root_dropped = 0
	_unbalanced = 0
	_off_thread = 0


static func report() -> Dictionary:
	return {
		format = FORMAT, enabled = enabled, clock = "Time.get_ticks_usec", unit = "usec",
		root = Table.ROOT, tick_entries = Table.TICK_ENTRIES, names = Table.NAMES, buckets = Table.BUCKETS,
		calls = _calls.duplicate(), inclusive_usec = _inclusive.duplicate(), exclusive_usec = _exclusive.duplicate(),
		max_inclusive_usec = _max_inclusive.duplicate(),
		root_calls = _root_calls.duplicate(), root_inclusive_usec = _root_inclusive.duplicate(),
		root_exclusive_usec = _root_exclusive.duplicate(),
		root_child_calls = _root_child_calls.duplicate(), root_child_inclusive_usec = _root_child_inclusive.duplicate(),
		root_samples_usec = _root_samples.slice(0, _root_count), root_samples_dropped = _root_dropped,
		unbalanced = _unbalanced, off_thread_calls = _off_thread, open_depth = _depth,
		reset_open_depth = _reset_open_depth, resets = _resets,
		definitions = {
			inclusive = "outermost active call of a bucket only (recursion counted once)",
			exclusive = "inclusive minus the inclusive time of timed children",
			root = "root_* fields accumulate calls completed while the tick root is open, the root included",
			root_child = "root_child_* fields accumulate calls whose immediate timed parent frame is the tick root",
		},
	}
