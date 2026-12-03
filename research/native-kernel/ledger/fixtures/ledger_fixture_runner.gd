## NK-10: runs an instrumented ledger_fixture.gd in a disposable project and checks the ledger's arithmetic.
## test_instrument.py builds the project (bucket order: root, child, leaf, static_child, untyped_nothing,
## untyped_value, threaded) and runs this through tools/godot/run_checked.py.
extends SceneTree

const Ledger := preload("res://__ledger/ledger_runtime.gd")
const Fixture := preload("res://fixture.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	var fixture: RefCounted = Fixture.new()
	# Identity: the wrapper keeps the name, so Callables, has_method and dynamic calls reach it.
	_expect(fixture.has_method("child") and fixture.has_method("__ledger_child"), "wrapper and original exist")
	Ledger.reset()
	var results: Array[float] = []
	for i in 10:
		results.append(fixture.root(5))
	# Outside the root: counted, but not in the root_* fields.
	var by_name: Variant = Callable(fixture, "child").call(3, 2.0)
	var untyped: Variant = fixture.untyped_value(3)
	var static_value: int = Fixture.static_child(1)
	var thread := Thread.new()
	thread.start(Callable(fixture, "threaded"))
	var threaded: Variant = thread.wait_to_finish()
	var report: Dictionary = Ledger.report()
	# Behaviour, enabled or not.
	_expect(results.size() == 10 and results.all(func(value: float) -> bool: return value == 29.0), "root value %s" % [results])
	_expect(by_name == 6.0, "Callable(self, name) value %s" % [by_name])
	_expect(untyped == 6, "untyped value %s" % [untyped])
	_expect(static_value == 5, "static value %s" % [static_value])
	_expect(threaded == 7, "threaded value %s" % [threaded])
	_expect(fixture.trace.size() == 51, "leaf side effect count %d" % fixture.trace.size())
	var calls: PackedInt64Array = report.calls
	var inclusive: PackedInt64Array = report.inclusive_usec
	var root_exclusive: PackedInt64Array = report.root_exclusive_usec
	var root_inclusive: PackedInt64Array = report.root_inclusive_usec
	var samples: PackedInt64Array = report.root_samples_usec
	if not Ledger.enabled:
		var any := 0
		for value in calls: any += value
		_expect(any == 0 and samples.is_empty(), "OPENRC_LEDGER=0 must record nothing")
	else:
		_expect(Array(calls) == [10, 51, 51, 11, 10, 1, 0], "calls %s" % [calls])
		_expect(Array(report.root_calls) == [10, 50, 50, 10, 10, 0, 0], "root calls %s" % [report.root_calls])
		_expect(report.off_thread_calls == 1, "off-thread calls %d" % report.off_thread_calls)
		_expect(report.unbalanced == 0 and report.open_depth == 0, "balanced stack")
		var total := 0
		for value in root_exclusive: total += value
		_expect(total == root_inclusive[0], "exclusive sum %d == root inclusive %d" % [total, root_inclusive[0]])
		var sampled := 0
		for value in samples: sampled += value
		_expect(samples.size() == 10 and sampled == inclusive[0], "root samples %d sum %d" % [samples.size(), sampled])
		# Busy loops give lower bounds: child 100 us + leaf 50 us each, 50 calls under the root.
		_expect(root_inclusive[1] >= 50 * 150 and root_inclusive[2] >= 50 * 50, "inclusive lower bounds")
		_expect(report.root_exclusive_usec[0] >= 10 * 200, "root self time includes its unwrapped busy(200)")
	print(JSON.stringify({ledger_enabled = Ledger.enabled, calls = calls, exclusive = report.exclusive_usec,
		root_inclusive = root_inclusive[0], failures = _failures}))
	if _failures.is_empty():
		print("LEDGER_FIXTURE PASS enabled=%s" % Ledger.enabled)
		quit(0)
	else:
		for failure in _failures: printerr("LEDGER_FIXTURE FAIL: " + failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
