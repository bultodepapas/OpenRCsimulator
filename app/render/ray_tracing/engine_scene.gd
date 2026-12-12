## VQ-RT-E4 stage 1: the controller's side of the engine-owned caster scene of lane patch 0006
## (docs/plans/optional-ray-tracing.md §6.3). The engine builds the BLAS and the TLAS from the instances marked here
## (RenderingServer.instance_set_openrc_rt_caster) once `openrc_rt_set_engine_scene(scenario, true)` is on; the
## application only decides which instances cast. The aircraft set is the one the script registry traces (the
## projected cue's casters, render/projected_shadow.gd); static nodes come from the controller's static plan.
## Main thread only; every engine call goes through `engine` (the controller's `_engine`), so tests can replace it.
## Rendering only: nothing here writes to the simulation.
##
## Stage 2 (lane patch 0008): admitted MultiMesh batches of the static plan are marked the same way (their instance;
## the engine adds one TLAS instance per item and surface), shared ones with the first traced frame and exclusive ones
## with the exclusive state. Marking a batch makes the engine keep a CPU copy of its items (one GPU read-back if they
## were uploaded in bulk).
extends RefCounted

const Projected := preload("res://render/projected_shadow.gd")

enum Kind { AIRCRAFT, STATIC_SHARED, STATIC_EXCLUSIVE, MULTIMESH_SHARED, MULTIMESH_EXCLUSIVE }
const KIND_NAMES: Array[String] = ["aircraft", "static_shared", "static_exclusive", "multimesh_shared",
	"multimesh_exclusive"]
const MARK := &"instance_set_openrc_rt_caster"
const ENABLE := &"openrc_rt_set_engine_scene"
## The engine status keys describe() reports in engine mode.
const STATUS_KEYS: Array[String] = ["engine_scene_available", "engine_scene", "engine_error", "instances",
	"tlas_instances", "blas_count", "pending_builds", "blas_failed", "skipped_hidden", "skipped_multimesh",
	"skipped_skinned", "skipped_other", "skipped_alpha_tested", "skipped_surfaces", "last_build_usec",
	"multimesh_batches", "multimesh_items", "multimesh_items_dropped", "last_multimesh_rebuilds"]
## The engine's MultiMesh status (patch 0008), as reported in the controller's static.multimesh.
const MULTIMESH_STATUS_KEYS: Array[String] = ["multimesh_batches", "multimesh_items", "multimesh_items_dropped",
	"skipped_multimesh", "last_multimesh_rebuilds"]
## Verdict of `verdict` while BLAS builds are still queued (at most eight per frame): wait, it is progress.
const PENDING := "pending"

## (method: StringName, arguments: Array) -> Variant.
var engine: Callable
## The engine scene is enabled for `_world`'s scenario.
var enabled := false
## The marks are applied (the controller's scene is live).
var live := false
var _world: World3D
var _aircraft: Array[WeakRef] = []
## counts() lists the MultiMesh kinds (set by the controller when batches may be marked).
var multimesh := false
## instance id -> {node: WeakRef, mesh: RID (the base the mark covers: mesh or MultiMesh), kind: Kind, exiting: Callable}
var _marks := {}
var _exclusive_marked := false


## The aircraft's ray-traced casters: exactly the MeshInstance3D nodes whose casting triangles the projected cue's
## shape (Projected.collect, which the script registry consumes) contains. Projected.mesh_entries with articulation
## applies the cast-shadow, visibility, rotor-blade, excluded-subtree and casting-surface rules; a node joins when at
## least one triangle surface casts natively.
static func aircraft_casters(model: Node3D) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	if model == null or not is_instance_valid(model):
		return nodes
	for entry: Dictionary in Projected.mesh_entries(model, true):
		var instance := entry.instance as MeshInstance3D
		var mesh := instance.mesh
		for surface in mesh.get_surface_count():
			# Only ArrayMesh can hold lines or points; primitive meshes are triangle lists.
			if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			if Projected.surface_casts(instance, surface):
				nodes.append(instance)
				break
	return nodes


## Whether the engine's status shows a complete, usable caster scene: "" when it does, PENDING while builds are
## queued, otherwise the reason. Failures the engine cannot recover from start with "failed:".
static func verdict(status: Dictionary) -> String:
	if status.get("engine_scene", false) != true:
		return "engine scene not enabled"
	if str(status.get("engine_error", "")) != "":
		return "failed: engine error: " + str(status.engine_error)
	if int(status.get("blas_failed", 0)) > 0:
		return "failed: %d engine BLAS builds failed" % int(status.blas_failed)
	if int(status.get("pending_builds", 0)) > 0:
		return PENDING
	if int(status.get("tlas_instances", 0)) <= 0:
		return "engine TLAS is empty"
	return ""


## Whether a marked node draws from a per-instance buffer (skeleton or blend shapes), which stage 1 skips.
static func deformed(node: MeshInstance3D) -> bool:
	return node.get_blend_shape_count() > 0 or node.get_skin_reference() != null


## Hands the caster scene of `world` to the engine. The scenario stays alive with the held World3D until `disable`.
func enable(world: World3D) -> void:
	_world = world
	engine.call(ENABLE, [world.scenario, true])
	enabled = true


## Removes every mark, then turns the engine scene off; the engine frees its acceleration structures.
func disable() -> void:
	unmark_all()
	if enabled and _world != null:
		engine.call(ENABLE, [_world.scenario, false])
	enabled = false
	_world = null
	_aircraft.clear()


## Recomputes the aircraft's caster set. Call while the aircraft is in the shadow maps (at bind and on resume, the
## events that re-bind the projected cue); marks already applied follow at the next `mark_all`.
func set_aircraft(model: Node3D) -> void:
	_aircraft.clear()
	for node: MeshInstance3D in aircraft_casters(model):
		_aircraft.append(weakref(node))


## Applies the marks: the aircraft set and the static plan's shared nodes and `batches` (MultiMeshInstance3D entries of
## the same shape), then the exclusive ones per `exclusive`. Repeated calls are no-ops until `unmark_all`.
func mark_all(static_nodes: Array[Dictionary], exclusive: bool, batches: Array[Dictionary] = []) -> void:
	if not enabled:
		return
	if not live:
		live = true
		_exclusive_marked = false
		for reference: WeakRef in _aircraft:
			var node := reference.get_ref() as MeshInstance3D
			if node != null:
				_mark(node, Kind.AIRCRAFT)
		for entry: Dictionary in static_nodes:
			var node := (entry.node as WeakRef).get_ref() as MeshInstance3D
			if node != null and not bool(entry.exclusive):
				_mark(node, Kind.STATIC_SHARED)
		for entry: Dictionary in batches:
			var batch := (entry.node as WeakRef).get_ref() as MultiMeshInstance3D
			if batch != null and not bool(entry.exclusive):
				_mark(batch, Kind.MULTIMESH_SHARED)
	sync_exclusive(static_nodes, exclusive, batches)


## Marks or unmarks the exclusive static nodes and batches when `exclusive` changed; otherwise nothing.
func sync_exclusive(static_nodes: Array[Dictionary], exclusive: bool, batches: Array[Dictionary] = []) -> void:
	if not live or exclusive == _exclusive_marked:
		return
	_exclusive_marked = exclusive
	for entry: Dictionary in static_nodes + batches:
		if not bool(entry.exclusive):
			continue
		var node := (entry.node as WeakRef).get_ref() as GeometryInstance3D
		if node == null:
			continue
		if exclusive:
			_mark(node, Kind.MULTIMESH_EXCLUSIVE if node is MultiMeshInstance3D else Kind.STATIC_EXCLUSIVE)
		else:
			_unmark(node.get_instance_id())


func unmark_all() -> void:
	for id: int in _marks.keys():
		_unmark(id)
	live = false
	_exclusive_marked = false


func unmark_static() -> void:
	for id: int in _marks.keys():
		if int(_marks[id].kind) != Kind.AIRCRAFT:
			_unmark(id)
	_exclusive_marked = false


## Stage 2: removes the MultiMesh marks only (the batches are handed back; the static meshes stay).
func unmark_batches() -> void:
	for id: int in _marks.keys():
		if int(_marks[id].kind) in [Kind.MULTIMESH_SHARED, Kind.MULTIMESH_EXCLUSIVE]:
			_unmark(id)


## Marked nodes per kind name.
func counts() -> Dictionary:
	var result := {}
	for name: String in KIND_NAMES.slice(0, Kind.MULTIMESH_SHARED if not multimesh else KIND_NAMES.size()):
		result[name] = 0
	for id: int in _marks:
		var name := KIND_NAMES[int(_marks[id].kind)]
		result[name] = int(result.get(name, 0)) + 1
	return result


## Names of marked nodes the engine skips in stage 1 (skeleton or blend shapes).
func deformed_names() -> Array[String]:
	var names: Array[String] = []
	for id: int in _marks:
		var node := (_marks[id].node as WeakRef).get_ref() as MeshInstance3D
		if node != null and deformed(node):
			names.append(str(node.name))
	return names


## The marked MultiMesh batches (live ones only), for tests and diagnostics.
func marked_batches() -> Array[MultiMeshInstance3D]:
	var batches: Array[MultiMeshInstance3D] = []
	for id: int in _marks:
		var batch := (_marks[id].node as WeakRef).get_ref() as MultiMeshInstance3D
		if batch != null:
			batches.append(batch)
	return batches


## The marked mesh nodes (live ones only), for tests and diagnostics.
func marked_nodes(kind: int = -1) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	for id: int in _marks:
		var node := (_marks[id].node as WeakRef).get_ref() as MeshInstance3D
		if node != null and (kind < 0 or int(_marks[id].kind) == kind):
			nodes.append(node)
	return nodes


func describe(status: Dictionary) -> Dictionary:
	var engine_status := {}
	for key: String in STATUS_KEYS:
		if status.has(key):
			engine_status[key] = status[key]
	var result := {"enabled": enabled, "marks_live": live, "marked": counts(), "status": engine_status,
		"verdict": verdict(status)}
	if int(status.get("skipped_skinned", 0)) > 0 or int(status.get("skipped_multimesh", 0)) > 0:
		# The engine reports counts only; the marked nodes it skips for their skeleton or blend shapes are named here.
		# A multimesh count is a batch the engine refused (2D, indirect, no CPU copy) or one this controller did not mark.
		result.skipped_marked_deformed = deformed_names()
	return result


## Marks `node` (a MeshInstance3D or MultiMeshInstance3D) unless it is marked with its current base already. The engine
## drops a mark when the instance's base changes, so a node whose mesh or MultiMesh was replaced is marked again.
func _mark(node: GeometryInstance3D, kind: Kind) -> void:
	var mesh := _base(node)
	if not mesh.is_valid():
		return
	var id := node.get_instance_id()
	var known: Variant = _marks.get(id)
	if known != null and (known as Dictionary).mesh == mesh:
		known.kind = kind
		return
	engine.call(MARK, [node.get_instance(), true])
	var exiting: Callable = known.exiting if known != null else _on_node_exiting.bind(id)
	if known == null:
		node.tree_exiting.connect(exiting)
	_marks[id] = {"node": weakref(node), "mesh": mesh, "kind": kind, "exiting": exiting}


## The resource the instance draws (its base in the RenderingServer), or an invalid RID.
static func _base(node: GeometryInstance3D) -> RID:
	if node is MeshInstance3D:
		return (node as MeshInstance3D).mesh.get_rid() if (node as MeshInstance3D).mesh != null else RID()
	if node is MultiMeshInstance3D:
		var batch := node as MultiMeshInstance3D
		return batch.multimesh.get_rid() if batch.multimesh != null else RID()
	return RID()


## A freed node's instance is gone with it; only a live one is unmarked in the engine.
func _unmark(id: int) -> void:
	var known: Variant = _marks.get(id)
	if known == null:
		return
	_marks.erase(id)
	var node := (known.node as WeakRef).get_ref() as GeometryInstance3D
	if node == null:
		return
	engine.call(MARK, [node.get_instance(), false])
	if node.tree_exiting.is_connected(known.exiting):
		node.tree_exiting.disconnect(known.exiting)


func _on_node_exiting(id: int) -> void:
	_unmark(id)
