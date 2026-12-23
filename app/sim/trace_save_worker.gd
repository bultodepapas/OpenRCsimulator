## Writes one stopped trace off the main thread: a CSV costs seconds for a long flight. The recorder keeps the trace
## frozen until the result is collected, once per frame or at once by a caller that must not continue without it.
extends RefCounted

var _thread: Thread
var _done: Callable


## False when no thread could start; the caller then saves in place.
func start(job: Callable, done: Callable) -> bool:
	_thread = Thread.new()
	if _thread.start(job, Thread.PRIORITY_LOW) != OK:
		_thread = null
		return false
	_done = done
	(Engine.get_main_loop() as SceneTree).process_frame.connect(_poll)
	return true


## True until the result has been handed to `done`.
func running() -> bool:
	return _thread != null


## Wait for the file and hand over its result.
func finish() -> void:
	if _thread != null:
		_done.call(_join())


## Wait for the file without reporting: the recorder is going away.
func abandon() -> void:
	if _thread != null:
		_join()


func _poll() -> void:
	if not _thread.is_alive():
		finish()


func _join() -> Variant:
	(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_poll)
	var result: Variant = _thread.wait_to_finish()
	_thread = null
	return result
