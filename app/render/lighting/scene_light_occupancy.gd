extends RefCounted
## Tracks positional sources outside the field allocator, including internal and zero-energy nodes.
## The field reads the two counts without enumerating the scene on steady frames.

var _field: WeakRef
var _tree: SceneTree
var _peers := {}
var counts := Vector2i.ZERO
var revision := 0
var _queued := false
var _attaching := false


func attach(field: Node3D) -> void:
	_attaching = true
	_field = weakref(field)
	_tree = field.get_tree()
	_tree.node_added.connect(_added)
	_tree.node_removed.connect(_removed)
	var pending: Array[Node] = [_tree.root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		_added(node)
		pending.append_array(node.get_children(true))
	_attaching = false


func detach() -> void:
	if is_instance_valid(_tree):
		_tree.node_added.disconnect(_added)
		_tree.node_removed.disconnect(_removed)
	for entry: Dictionary in _peers.values():
		var light := (entry.light as WeakRef).get_ref() as Light3D
		if is_instance_valid(light):
			light.visibility_changed.disconnect(entry.callback)
	_peers.clear()
	_tree = null
	_field = null
	counts = Vector2i.ZERO


func _added(node: Node) -> void:
	if not (node is OmniLight3D or node is SpotLight3D):
		return
	var light := node as Light3D
	var field := _field.get_ref() as Node3D
	if not is_instance_valid(field) or light.get_world_3d() != field.get_world_3d():
		return
	if field.owns_direct_light(light):
		return
	var id := light.get_instance_id()
	var callback := _visibility_changed.bind(id)
	_peers[id] = {"light": weakref(light), "callback": callback, "charge": Vector2i.ZERO}
	light.visibility_changed.connect(callback)
	_visibility_changed(id)


func _visibility_changed(id: int) -> void:
	var entry: Dictionary = _peers[id]
	var light := (entry.light as WeakRef).get_ref() as Light3D
	var charge := Vector2i.ZERO
	if is_instance_valid(light) and light.is_visible_in_tree():
		charge = Vector2i(1, 0) if light is SpotLight3D else Vector2i(0, 1)
	if charge != entry.charge:
		counts += charge - Vector2i(entry.charge)
		entry.charge = charge
		_changed()


func _removed(node: Node) -> void:
	var id := node.get_instance_id()
	if not _peers.has(id):
		return
	var entry: Dictionary = _peers[id]
	node.disconnect("visibility_changed", entry.callback)
	counts -= Vector2i(entry.charge)
	_peers.erase(id)
	_changed()


func _changed() -> void:
	revision += 1
	if _attaching or _queued or _field == null:
		return
	_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_queued = false
	var field := _field.get_ref() as Node3D if _field != null else null
	if is_instance_valid(field) and field.is_inside_tree() and field._occupancy == self:
		field.refresh_scene_lights()
