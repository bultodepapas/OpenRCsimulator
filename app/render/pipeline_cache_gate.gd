extends Node
## F3 (2026-11-26): keeps the RenderingDevice pipeline cache (Vulkan, Direct3D 12, Metal) from being re-serialized
## while a flight runs. Godot writes the whole cache each time it has grown by
## `rendering/rendering_device/pipeline_cache/save_chunk_size_mb` (3 MB by default). On a cold cache that was a
## 40–48 MB write with a 22 MB allocation and a 21–37 ms render stall every few seconds of a player's first flights
## (Windows, Forward+). The engine reads the setting at every check, so while a vehicle session runs it is raised
## beyond any growth, and otherwise it keeps the project value: the deferred growth is written at the next pause,
## menu, loading screen or Home, or at exit. A crash in flight loses at most that flight's growth.

const QuitTrace := preload("res://render/quit_trace.gd")
const SETTING := "rendering/rendering_device/pipeline_cache/save_chunk_size_mb"
const FLIGHT_CHUNK_MB := 1.0e6
## Longest wait at exit for queued background work (pipeline compilations take a few hundred ms each).
const EXIT_DRAIN_LIMIT_MS := 15000

var _idle_chunk_mb := 3.0
var _deferring := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_idle_chunk_mb = float(ProjectSettings.get_setting(SETTING, 3.0))
	set_process(RenderingServer.get_rendering_device() != null)


func _process(_delta: float) -> void:
	var defer := flight_running(get_tree())
	if defer != _deferring:
		_deferring = defer
		ProjectSettings.set_setting(SETTING, FLIGHT_CHUNK_MB if defer else _idle_chunk_mb)


## This autoload leaves the tree only at application exit, after the vehicle scene. Godot 4.6 to 4.8 never finishes
## quitting when more low-priority WorkerThreadPool tasks are queued at that moment than the pool runs at once
## (godotengine/godot#126038: the idle workers are not woken again once the queue empties, so
## WorkerThreadPool::exit_languages_threads() waits forever). A night scene's background pipeline compilations were
## enough on a six-thread machine. So the queue is emptied here, and from here on no background cache save, which is
## one more such task, may start; the engine's closing save writes the remaining growth on the main thread.
func _exit_tree() -> void:
	QuitTrace.mark("PipelineCacheGate", "exit_tree: background pipeline-cache saves off until exit")
	_deferring = true
	ProjectSettings.set_setting(SETTING, FLIGHT_CHUNK_MB)
	var waited_ms := drain_background_tasks(EXIT_DRAIN_LIMIT_MS)
	QuitTrace.mark("PipelineCacheGate", "exit_tree: background tasks %s" % ("drained in %d ms" % waited_ms if waited_ms >= 0 else "still queued at the limit"))


## Waits until every low-priority task queued so far has started: the pool starts them in order, so a marker task
## queued last has finished only when the queue before it is empty. Returns the milliseconds waited, or -1 when
## `limit_ms` passed first (the caller goes on; nothing is cancelled). The wait keeps serving rendering-server
## calls, so a queued task that asks the server for a value from its worker thread cannot stall it.
static func drain_background_tasks(limit_ms: int) -> int:
	var started := Time.get_ticks_msec()
	var marker := WorkerThreadPool.add_task(_exit_marker, false, "ExitDrain")
	while not WorkerThreadPool.is_task_completed(marker):
		if Time.get_ticks_msec() - started >= limit_ms:
			return -1
		RenderingServer.force_sync()
		OS.delay_msec(2)
	WorkerThreadPool.wait_for_task_completion(marker)
	return Time.get_ticks_msec() - started


static func _exit_marker() -> void:
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		QuitTrace.mark("PipelineCacheGate", "predelete: script teardown done; engine cleanup follows")


## Fixed-wing and helicopter sessions pause the kernel. The car, drone and airship
## own their pause flag, including their Ready menus, while the scene tree keeps drawing.
static func flight_running(tree: SceneTree) -> bool:
	if tree == null or tree.paused:
		return false
	var app := tree.root.get_node_or_null(^"AppRoot")
	if app == null:
		return false
	# A root without the property (a test harness's AppRoot) is not loading; bool(null) is not a valid conversion.
	var loading: Variant = app.get(&"_loading_active")
	if loading is bool and loading:
		return false
	var activity: Variant = app.get(&"flight")
	var kernel_owns_pause := is_instance_valid(activity)
	if not kernel_owns_pause:
		activity = app.get(&"ground_vehicle")
	if not is_instance_valid(activity):
		return false
	# Some dedicated activities have a kernel behind the session, or a separate
	# kernel for an aerotow. The activity knows which one is actually advancing.
	if not kernel_owns_pause and activity.has_method(&"is_simulation_running"):
		return activity.is_simulation_running()
	var session: Variant = activity.get(&"session")
	if not is_instance_valid(session):
		return false
	var owner: Variant = session.get(&"sim") if kernel_owns_pause else session
	return is_instance_valid(owner) and is_same(owner.get(&"paused"), false)
