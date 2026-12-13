## Pure numeric entry point for the detached launch-trim worker.
## Arguments are produced from the cache's object-free var_to_bytes round trip on the main thread.
extends RefCounted

# Main-thread owner of one detached numeric solve. No session, model callbacks or scene nodes are retained.
var thread: Thread = null
var owner: String = "menu"
var complete := false
var joined := false
var result: Dictionary = {}
var _tree_exit := Signal()


func start(arguments: Array, speculative := false) -> Error:
	thread = Thread.new()
	# LOW is a scheduling hint; Windows may ignore it.
	var error: Error = thread.start(Callable(get_script(), "solve").bind(arguments),
		Thread.PRIORITY_LOW if speculative else Thread.PRIORITY_NORMAL)
	if error == OK:
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null:
			# A direct SceneTree quit can end frame polling while the numeric solver is still running.
			_tree_exit = tree.root.tree_exiting
			_tree_exit.connect(_join)
	else:
		thread = null
		result = {ok = false, message = "launch trim worker could not start (%d)" % error}
		complete = true
	return error


## Normal frame polling stays nonblocking. Tree teardown can join the active solver directly.
func poll() -> bool:
	if complete:
		return true
	if thread == null or thread.is_alive():
		return false
	_join()
	return true


func _join() -> void:
	if not _tree_exit.is_null():
		_tree_exit.disconnect(_join)
		_tree_exit = Signal()
	var value: Variant = thread.wait_to_finish()
	joined = true
	result = value if typeof(value) == TYPE_DICTIONARY else {ok = false, message = "launch trim worker returned an invalid result"}
	complete = true


func result_copy() -> Dictionary:
	return result.duplicate(true)


const CruiseTrim := preload("res://physics/cruise_trim.gd")


static func solve(arguments: Array) -> Dictionary:
	return CruiseTrim.solve_level_at_throttle(
		float(arguments[0]), float(arguments[1]), float(arguments[2]), arguments[3],
		float(arguments[4]), arguments[5], float(arguments[6]), float(arguments[7]), float(arguments[8]))
