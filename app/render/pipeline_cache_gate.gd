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


## This autoload leaves the tree only at application exit, after the vehicle scene. From here on no background
## save may start: the pinned engine (4.8-beta2, RenderingDevice::update_pipeline_cache(true) at finalize) holds the
## device lock while it waits for a pending "PipelineCacheSave" task, and that task needs the same lock first, so a
## save started by a pipeline compiled during teardown deadlocked the exit (night captures, cold caches). Saves
## queued before this point are drained when the worker pool leaves the script languages, before the device
## finalizes; the closing save then writes all remaining growth on the main thread.
func _exit_tree() -> void:
	QuitTrace.mark("PipelineCacheGate", "exit_tree: background pipeline-cache saves off until exit")
	_deferring = true
	ProjectSettings.set_setting(SETTING, FLIGHT_CHUNK_MB)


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
	var session: Variant = activity.get(&"session")
	if not is_instance_valid(session):
		return false
	var owner: Variant = session.get(&"sim") if kernel_owns_pause else session
	return is_instance_valid(owner) and is_same(owner.get(&"paused"), false)
