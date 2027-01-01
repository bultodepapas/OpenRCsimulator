## Load the club field's pictures and models on worker threads while the shell's scripts compile. The first Home then
## finds them in memory. They are ordinary scenery files without scripts; the list holds those that take longest. The
## owner calls `release` once Home stands, and the last load is always collected before the node goes.
extends Node

const PATHS: PackedStringArray = [
	"res://assets/landscape/vegetation/models/club_hedge_trees/betula.glb",
	"res://assets/landscape/vegetation/models/club_hedge_trees/fraxinus.glb",
	"res://assets/landscape/vegetation/models/maple_tree/maple_large_3_lod1.gltf",
	"res://assets/landscape/airfield_detail/sparse_grass/sparse_grass_Diffuse_2k.jpg",
	"res://assets/landscape/regional-lighting/radio_tower.glb",
	"res://assets/landscape/pilot-station/Wood050_1K-JPG_Color.jpg",
	"res://assets/landscape/pilot-station/Wood050_1K-JPG_NormalGL.jpg",
	"res://assets/landscape/pilot-station/Wood050_1K-JPG_Roughness.jpg",
	"res://assets/sky/weather/clouds/FX_CloudAlpha03.png",
	"res://assets/sky/weather/clouds/FX_CloudAlpha06.png",
	"res://assets/sky/moon/moon_albedo_2k.jpg",
	"res://assets/sky/moon/moon_normal_1k.png",
	"res://assets/audio/water/randommind-vistula-short.mp3"]

var _pending: PackedStringArray
var _held: Array[Resource] = []
var _released := false


func _init() -> void:
	name = "HomePrefetch"
	process_mode = Node.PROCESS_MODE_ALWAYS
	for path in PATHS:
		if ResourceLoader.load_threaded_request(path) == OK:
			_pending.append(path)


func _process(_delta: float) -> void:
	for index in range(_pending.size() - 1, -1, -1):
		if ResourceLoader.load_threaded_get_status(_pending[index]) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_collect(index)
	if _released and _pending.is_empty():
		queue_free()


func release() -> void:
	_released = true
	_held.clear()


func _collect(index: int) -> void:
	var resource := ResourceLoader.load_threaded_get(_pending[index])
	_pending.remove_at(index)
	if resource != null and not _released:
		_held.append(resource)


func _exit_tree() -> void:
	while not _pending.is_empty():
		_collect(_pending.size() - 1)
