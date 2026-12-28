## LGT-26: gives the shaders that every world needs their cloud shade before the first model loads, a few in each frame.
## Without it a new player waits up to half as long again for the first Home and flight (cloud_shade_shaders.gd).
extends Node

const Shaders := preload("res://render/world/cloud_shade_shaders.gd")
const NODE := "CloudShadePrimer"
const BUDGET_USEC := 5000

var _paths: Array = []
var _materials: Array = []
var _shaders: Array[RID] = []
var _ear := Shaders.Ear.new()
var _asked := 0


## The caller can wait for tree_exited to avoid loading the same shader resources
## while the primer rewrites them. GPU compilation can still continue afterwards.
static func start(tree: SceneTree) -> Node:
	if Shaders.enabled and Shaders.SkyLight.enabled and Shaders.kept.is_empty() and DisplayServer.get_name() != "headless":
		Shaders.register()
		var primer := new()
		primer.name = NODE
		tree.root.add_child.call_deferred(primer)
		return primer
	return null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var list := Shaders.known()
	_paths = list.get("shaders", [])
	_materials = list.get("materials", [])
	_ear.answered.connect(func(_material: Material, shader: RID) -> void: _shaders.append(shader))
	add_child(_ear)


## All of them first, so that the renderer's threads work on them side by side. Then the new text, one by one.
func _process(_delta: float) -> void:
	var until := Time.get_ticks_usec() + BUDGET_USEC
	while Time.get_ticks_usec() < until:
		if not _materials.is_empty():
			var material := Shaders.known_material(_materials.pop_back())
			Shaders.kept.append(material)
			_ear.ask(material)
			_asked = Engine.get_process_frames()
		elif not _paths.is_empty():
			var shader := load(_paths.pop_back()) as Shader
			if shader != null:
				Shaders.kept.append(shader)
				_shaders.append(shader.get_rid())
		elif not _shaders.is_empty():
			Shaders.shade(_shaders.pop_back())
		else:
			if Engine.get_process_frames() > _asked: # the last answers have come
				queue_free()
			return
