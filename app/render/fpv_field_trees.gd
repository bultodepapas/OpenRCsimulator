## Field treeline for a moving FPV camera. Distant trees share the existing eight card batches.
## Nearby trees use one reusable instance buffer per source mesh part. GPU resources are built
## with the field; moving across a grove updates instance data only.
extends Node3D

const Treeline := preload("res://render/treeline.gd")
const Detail := preload("res://render/field_tree_detail.gd")
const Frames := preload("res://render/frames.gd")
const Vegetation := preload("res://scenery/imported_vegetation.gd")
const Preferences := preload("res://render/field_detail_preferences.gd")

const CELL_M := 32.0
const ENTER_RADIUS_M := {"low": 18.0, "medium": 24.0, "high": 32.0, "extreme": 40.0}
const EXIT_MARGIN_M := 8.0
const UPDATE_TRAVEL_M := 3.0

var _radius: float
var _previous_eye := Vector3.INF
var _cells := {}
var _trunks := PackedVector4Array() # local x, bottom, z, top for the camera distance test
var _trees: Array = []
var _parts := {}
var _detail_ids := {} # Species -> tree IDs in visible MultiMesh slot order, independent of card slots.
var _near := {}
var _pending_treeline := {}


func build(object_data: Dictionary, pilot: Dictionary, quality: String) -> void:
	name = str(object_data.id)
	position = Frames.ned_to_render([pilot.north, pilot.east, pilot.down])
	process_priority = 1 # after the flight camera takes its interpolated pose
	_radius = float(ENTER_RADIUS_M.get(quality, 32.0))
	Preferences.register_tree(self)
	if not visible:
		_pending_treeline = object_data
		return
	_prepare(object_data)


func _prepare(object_data: Dictionary) -> void:
	if Preferences.tree_half_angle(1.0) == 0.0:
		_radius = float(ENTER_RADIUS_M.low)
	_trees.resize(object_data.positions.size())
	var cards := Treeline.build(object_data, {north = 0.0, east = 0.0, down = 0.0}, NAN, 0.0, _trees)
	cards.name = "Cards"
	add_child(cards)
	if _trees.is_empty() or _trees[0] == null:
		set_process(false)
		return

	var batches := {}
	var windows := {}
	var capacities := {}
	var diameter := 2.0 * (_radius + EXIT_MARGIN_M) + 0.01 # include rounding at the visibility boundary
	for id in _trees.size():
		var tree: Dictionary = _trees[id]
		var asset: String = tree.asset
		var origin: Vector3 = tree.origin
		if Vegetation.queue(batches, asset, Vegetation.fit_to_height(asset, tree.height, tree.placement), id).is_empty():
			continue # retain the card if an optional detailed model is unavailable
		# The visibility square can span at most two adjacent diameter-wide cells on each axis.
		# Count the four possible 2x2 windows containing this tree, including coincident trees.
		if not windows.has(asset):
			windows[asset] = {}
			capacities[asset] = 0
		var counts: Dictionary = windows[asset]
		var block := Vector2i(floori(origin.x / diameter), floori(origin.z / diameter))
		for dx in 2:
			for dz in 2:
				var corner := Vector2i(block.x - dx, block.y - dz)
				var count := int(counts.get(corner, 0)) + 1
				counts[corner] = count
				capacities[asset] = maxi(capacities[asset], count)
	# The tallest representative preserves each species' material and LOD setup.
	var representatives := {}
	for asset: String in batches:
		var tallest: Dictionary = batches[asset][0]
		for record: Dictionary in batches[asset]:
			var id: int = record.seed
			_trees[id].placement = record.transform
			if _trees[id].height > _trees[tallest.seed].height:
				tallest = record
		representatives[asset] = [tallest]
	var models := Vegetation.build(representatives, false, {tree_wind = Detail._tree_wind_enabled()})
	add_child(models)
	_trunks.resize(_trees.size())
	for asset: String in representatives:
		_parts[asset] = []
		_detail_ids[asset] = []
		var source_parts := Vegetation.get_parts(asset)
		for i in source_parts.size():
			var node := models.get_node_or_null("%s_Part_%02d" % [asset, i]) as MultiMeshInstance3D
			if node == null:
				continue
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Every close tree uses the mesh's authored vertex colors without an instance tint.
			node.multimesh.instance_count = 0
			node.multimesh.use_colors = false
			node.multimesh.instance_count = capacities[asset]
			node.multimesh.visible_instance_count = 0
			_parts[asset].append({node = node, transform = source_parts[i].transform,
				bounds = source_parts[i].bounds, placed_bounds = []})
	# Index only species that supplied a drawable model. Others keep their cards.
	for id in _trees.size():
		var tree: Dictionary = _trees[id]
		if not _parts.has(tree.asset) or _parts[tree.asset].is_empty():
			continue
		var origin: Vector3 = tree.origin
		_trunks[id] = Vector4(origin.x, origin.y, origin.z, origin.y + float(tree.height))
		var cell := Vector2i(floori(origin.x / CELL_M), floori(origin.z / CELL_M))
		_cells.get_or_add(cell, []).append(id)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not _pending_treeline.is_empty():
		_prepare(_pending_treeline)
		_pending_treeline = {}
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		update_focus(to_local(camera.global_position))


## Local render-space eye. Use distance to the full vertical extent so canopy-level flight
## selects the same geometry as a low pass, and high overflights stay inexpensive.
func update_focus(eye: Vector3) -> void:
	if eye.distance_squared_to(_previous_eye) < UPDATE_TRAVEL_M * UPDATE_TRAVEL_M:
		return
	_previous_eye = eye
	var outer := _radius + EXIT_MARGIN_M
	var selected := {}
	for x in range(floori((eye.x - outer) / CELL_M), floori((eye.x + outer) / CELL_M) + 1):
		for z in range(floori((eye.z - outer) / CELL_M), floori((eye.z + outer) / CELL_M) + 1):
			for id: int in _cells.get(Vector2i(x, z), []):
				var trunk := _trunks[id]
				var closest := Vector3(trunk.x, clampf(eye.y, trunk.y, trunk.w), trunk.z)
				var reach := outer if _near.has(id) else _radius
				if closest.distance_squared_to(eye) <= reach * reach:
					selected[id] = true
	if _near == selected:
		return
	# Collapse the replaced cards at their own roots (the scenery damage renderer uses the
	# same degenerate transform). Their encoded position, sector bounds and instance IDs persist.
	var arrivals := {}
	var disjoint := true
	for id: int in _near:
		if selected.has(id):
			disjoint = false
			continue
		var tree: Dictionary = _trees[id]
		arrivals.get_or_add(tree.asset, [])
		tree.batch.set_instance_transform(tree.slot, Transform3D(Basis.IDENTITY, tree.origin))
	for id: int in selected:
		if not _near.has(id):
			var tree: Dictionary = _trees[id]
			arrivals.get_or_add(tree.asset, []).append(id)
			tree.batch.set_instance_transform(tree.slot, Transform3D(Basis.from_scale(Vector3.ZERO), tree.origin))
	_near = selected
	for asset: String in arrivals:
		var changed_slots: Array
		if disjoint: # New grove, first promotion, or every model left the view.
			_detail_ids[asset] = arrivals[asset]
			changed_slots = range(_detail_ids[asset].size())
		else:
			changed_slots = _compact_slots(_detail_ids[asset], arrivals[asset])
		_update_parts(asset, changed_slots)


func _compact_slots(ids: Array, arrivals: Array) -> Array[int]:
	var changed_slots: Array[int] = []
	var slot := 0
	while slot < ids.size():
		if not _near.has(ids[slot]):
			# Fill a vacancy with an arrival or compact the tail. A departing tail
			# needs no upload. Recheck the vacancy until it holds a survivor.
			if not arrivals.is_empty():
				ids[slot] = arrivals.pop_back()
			else:
				var tail: int = ids.pop_back()
				if slot == ids.size():
					break
				ids[slot] = tail
				if not _near.has(tail):
					continue
			changed_slots.append(slot)
		slot += 1
	for id: int in arrivals:
		changed_slots.append(ids.size())
		ids.append(id)
	return changed_slots


func _update_parts(asset: String, changed_slots: Array) -> void:
	var ids: Array = _detail_ids[asset]
	for part: Dictionary in _parts[asset]:
		var node: MultiMeshInstance3D = part.node
		var batch := node.multimesh
		var placed_bounds: Array = part.placed_bounds
		placed_bounds.resize(ids.size())
		for index: int in changed_slots:
			var id: int = ids[index]
			var pose: Transform3D = _trees[id].placement * part.transform
			batch.set_instance_transform(index, pose)
			batch.set_instance_custom_data(index, Color(fposmod(id * 0.61803398875, 1.0), 0, 0, 1))
			placed_bounds[index] = pose * (part.bounds as AABB)
		if not ids.is_empty():
			var bounds: AABB = placed_bounds[0]
			for index in range(1, ids.size()):
				bounds = bounds.merge(placed_bounds[index])
			node.custom_aabb = bounds.grow(Treeline.WIND_LEAN_M + 0.02)
			batch.custom_aabb = node.custom_aabb
		batch.visible_instance_count = ids.size()
