## One script at a time outside the WorkerThreadPool, like ui/flight_scene_load.gd. The root owns it, so it can finish its
## current script while the shell leaves.
extends Node

const LateScripts := preload("late_scripts.gd")

var _paths: PackedStringArray
var _thread: Thread
var _path := ""
var _cancelled := false


func _init(paths := LateScripts.BACKGROUND) -> void:
	name = "LateScriptLoader"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_paths = paths


func busy() -> bool:
	return _thread != null


func cancel() -> void:
	_cancelled = true


func _process(_delta: float) -> void:
	if _thread != null:
		if _thread.is_alive():
			return # the loader may need the main thread: never join a live worker
		var script := _thread.wait_to_finish() as GDScript
		_thread = null
		LateScripts.keep(_path, script)
	while not _cancelled and not _paths.is_empty():
		_path = _paths[0]
		_paths.remove_at(0)
		if LateScripts.held(_path):
			continue
		_thread = Thread.new()
		if _thread.start(ResourceLoader.load.bind(_path, "Script"), Thread.PRIORITY_LOW) == OK:
			return
		_thread = null # no thread: the script loads when it is first used
	queue_free()


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
