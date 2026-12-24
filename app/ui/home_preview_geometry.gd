## Home and paused-flight light fitting. Mesh/Node snapshots and publication stay on main;
## one owned worker receives only private value arrays and returns compact layout.
extends Node

const Lights := preload("res://render/world/aircraft_lights.gd")
const Projected := preload("res://render/projected_shadow.gd")
# Each borrowed buffer needs a proxy for the single mask draw.
const MAX_MASK_PARTS := 512
const MAX_SNAPSHOT_BYTES := 96 * 1024 * 1024
const SNAPSHOT_BUDGET_USEC := 3000

## Keep the full collector for moving parts and the meshes that determine the
## frame. Static interior meshes can use their existing GPU buffers directly.
## `keep_vertices` (UI-39-S6): see ProjectedShadow.assemble. Shared parts carry `shared` and reference
## the model's own mesh at `path`.
static func parked_shadow(model: Node3D, keep_vertices := false) -> Dictionary:
	var entries := Projected.mesh_entries(model)
	if entries.size() > MAX_MASK_PARTS:
		return Projected.collect(model, -INF, Callable(), keep_vertices)
	var boxes: Array[AABB] = []
	var envelope := AABB()
	for entry: Dictionary in entries:
		# Include the engine's per-coordinate get_faces() rounding in local space.
		var box: AABB = entry.to_model * entry.instance.mesh.get_aabb().grow(0.0001)
		envelope = box if boxes.is_empty() else envelope.merge(box)
		boxes.append(box)
	var collected: Array[Dictionary] = []
	var faces: Array[PackedVector3Array] = []
	var candidates := {}
	var interior := envelope.grow(-0.00001)
	for i in entries.size():
		var entry := entries[i]
		if entry.part == null and interior.encloses(boxes[i]):
			var triangles := _mask_triangles(entry.instance)
			if triangles > 0:
				candidates[i] = triangles
				continue
		collected.append(entry)
		faces.append(Projected.casting_faces(entry.instance))
	var shape := Projected.assemble(model, collected, faces, -INF, Callable(), keep_vertices)
	# Rotated boxes can overstate the extent. Only skip a read when the exact
	# bounds already contain the entire conservative box of that instance.
	var parts: Array[Dictionary] = []
	var first_count := collected.size()
	for i: int in candidates:
		var entry := entries[i]
		var instance := entry.instance as MeshInstance3D
		if shape.is_empty() or not shape.bounds.encloses(boxes[i]):
			collected.append(entry)
			faces.append(Projected.casting_faces(instance))
		else:
			parts.append({path = model.get_path_to(instance), mesh = instance.mesh, rest = entry.to_model,
				bounds = instance.mesh.get_aabb(), triangles = candidates[i], shared = true})
	if collected.size() != first_count:
		shape = Projected.assemble(model, collected, faces, -INF, Callable(), keep_vertices)
	if not parts.is_empty():
		for part: Dictionary in parts:
			shape.triangles += part.triangles
		parts.append_array(shape.get("parts", []))
		shape.parts = parts
		shape.representation = "parked"
	return shape


static func _mask_triangles(instance: MeshInstance3D) -> int:
	var mesh := instance.mesh as ArrayMesh
	# Share only immutable imported subresources. Procedural builders, skins
	# that replace geometry and custom scripts keep their own vertex snapshot.
	if mesh == null or not mesh.resource_path.begins_with("res://") or "::" not in mesh.resource_path:
		return 0
	if mesh.get_script() != null or mesh.resource_local_to_scene or mesh.get_blend_shape_count() != 0 or mesh.custom_aabb != AABB():
		return 0
	var vertices := 0
	for surface in mesh.get_surface_count():
		if mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES \
				or mesh.surface_get_format(surface) & (Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE | Mesh.ARRAY_FORMAT_BONES) \
				or not Projected.surface_casts(instance, surface):
			return 0
		vertices += Projected.surface_face_vertices(mesh, surface)
	return vertices / 3


class Snapshot:
	extends RefCounted
	var data: Dictionary
	var complete := false
	var failed := false
	var max_chunk_usec := 0
	var _meshes: Array[Node] = []
	var _mesh_index := 0
	var _surface_index := 0
	var _bytes := 0
	var _root: Node3D

	func _init(model: Node3D) -> void:
		_root = model
		data = {bounds = Lights.bounds(model, true).all,
			needs_landing = not (model.get_meta("light_anchors", {}) as Dictionary).has("landing"), surfaces = []}
		_meshes = model.find_children("*", "MeshInstance3D", true, false)

	## A large engine surface read is indivisible; retain its observed maximum.
	func advance(budget_usec: int = SNAPSHOT_BUDGET_USEC) -> bool:
		var started := Time.get_ticks_usec()
		while _mesh_index < _meshes.size():
			var mi := _meshes[_mesh_index] as MeshInstance3D
			if not is_instance_valid(mi) or mi.mesh == null or not Lights.is_mount_surface(mi, _root):
				_mesh_index += 1
				_surface_index = 0
				continue
			if _surface_index >= mi.mesh.get_surface_count():
				_mesh_index += 1
				_surface_index = 0
				continue
			var surface := _surface_index
			_surface_index += 1
			var include_points := mi.mesh is ArrayMesh or mi.mesh is PrimitiveMesh
			var include_faces := not (mi.mesh is ArrayMesh and
				(mi.mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES)
			if not include_points and not include_faces:
				continue
			var arrays := mi.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices := PackedInt32Array()
			if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
				indices = arrays[Mesh.ARRAY_INDEX]
			_bytes += vertices.size() * 12 + indices.size() * 4
			if _bytes > MAX_SNAPSHOT_BYTES:
				failed = true
				complete = true
				data.clear()
				break
			var transform := Transform3D.IDENTITY
			var node: Node = mi
			while node != null and node != _root:
				if node is Node3D:
					transform = (node as Node3D).transform * transform
				node = node.get_parent()
			(data.surfaces as Array).append({vertices = vertices.duplicate(), indices = indices.duplicate(),
				transform = transform, points = include_points, faces = include_faces, host_index = _mesh_index})
			if Time.get_ticks_usec() - started >= budget_usec:
				break
		max_chunk_usec = maxi(max_chunk_usec, Time.get_ticks_usec() - started)
		complete = complete or _mesh_index >= _meshes.size()
		if complete:
			_meshes.clear()
			_root = null
		return complete

var _thread: Thread
var _callback := Callable()
var _fallback: Dictionary = {}
var completed_jobs := 0
var last_worker_usec := 0

func _init() -> void:
	# Startup disables AppRoot until the first staged Home is ready. The
	# geometry worker must still be able to deliver that Home's night kit.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

func busy() -> bool:
	return _thread != null or not _fallback.is_empty()


## The loading surface or paused dialog owns the frozen model and yields one
## frame per checkpoint. Cancellation leaves the worker to drain its private
## arrays. Oversized snapshots retain the synchronous fit at attachment.
func fit_staged(model: Node3D, checkpoint: Callable) -> Dictionary:
	var snapshot := Snapshot.new(model)
	var receipt := {}
	var submitted := false
	while receipt.is_empty():
		if not await checkpoint.call() or not is_instance_valid(model):
			return {cancelled = true}
		if submitted or busy() or not snapshot.advance():
			continue
		if snapshot.failed:
			break
		submitted = request(snapshot.data, func(layout: Dictionary) -> void: receipt.layout = layout)
		if not submitted:
			break
	return receipt


## No queue of model snapshots: callers wait with only their latest intent.
func request(snapshot: Dictionary, callback: Callable) -> bool:
	if busy() or not snapshot.get("surfaces") is Array \
			or not snapshot.get("bounds") is AABB or not snapshot.get("needs_landing") is bool:
		return false
	_callback = callback
	_thread = Thread.new()
	var error := _thread.start(compute.bind(snapshot))
	if error != OK:
		_thread = null
		# Platforms without threads retain the previous synchronous capability.
		_fallback = snapshot
	set_process(true)
	return true

static func compute(snapshot: Dictionary) -> Dictionary:
	var started := Time.get_ticks_usec()
	var points := PackedVector3Array()
	var triangles := PackedVector3Array()
	var host_starts := {}
	for surface: Dictionary in snapshot.surfaces:
		var vertices: PackedVector3Array = (surface.transform as Transform3D) * (surface.vertices as PackedVector3Array)
		if surface.points:
			points.append_array(vertices)
		if surface.faces:
			host_starts[triangles.size()] = surface.host_index
			var indices: PackedInt32Array = surface.indices
			if indices.is_empty():
				triangles.append_array(vertices)
			else:
				for index: int in indices:
					triangles.append(vertices[index])
	var layout: Dictionary = Lights.layout_from_geometry({points = points, triangles = triangles, host_starts = host_starts},
		snapshot.bounds, bool(snapshot.needs_landing))
	return {layout = layout, worker_usec = Time.get_ticks_usec() - started}

func _process(_delta: float) -> void:
	var result: Variant
	if _thread != null:
		if _thread.is_alive():
			return
		result = _thread.wait_to_finish()
		_thread = null
	elif not _fallback.is_empty():
		result = compute(_fallback)
		_fallback.clear()
	else:
		set_process(false)
		return
	var callback := _callback
	_callback = Callable()
	completed_jobs += 1
	if not result is Dictionary:
		result = {}
	last_worker_usec = int(result.get("worker_usec", 0))
	set_process(false)
	if callback.is_valid():
		callback.call(result.get("layout", {}))

func cancel_for(owner: Object) -> void:
	if _callback.get_object_id() == owner.get_instance_id():
		_callback = Callable()

func _exit_tree() -> void:
	_callback = Callable()
	_fallback.clear()
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
