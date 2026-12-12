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
##
## Traced-only nodes and batches (static_casters.gd TRACED_ONLY) are marked with the shared ones: nothing of theirs is
## owned. A traced-only entry that is also `exclusive` (a people batch a projected cell cue may draw, VQ-RT-M1a) is
## marked with the exclusive state instead, and still never owned. Marks follow mesh swaps: the engine drops a mark when an instance's base changes, so `refresh` (the
## controller's slow check) marks again every wanted node whose base changed or that re-entered the tree.
##
## VQ-RT-M1b (lane patch 0015): with every mark of a static node or batch that static_casters.gd coverage_mark gives a
## coverage (people: solid; trees and hedges: their foliage's measured coverage), that coverage is set as well, and it is
## removed (a negative coverage) with the mark. Without the engine method no coverage call is made.
extends RefCounted

const Projected := preload("res://render/projected_shadow.gd")
const CasterColor := preload("res://render/ray_tracing/caster_color.gd")
const StaticCasters := preload("res://render/ray_tracing/static_casters.gd")
const FoliageCoverage := preload("res://render/ray_tracing/foliage_coverage.gd")

enum Kind { AIRCRAFT, STATIC_SHARED, STATIC_EXCLUSIVE, MULTIMESH_SHARED, MULTIMESH_EXCLUSIVE, STATIC_TRACED_ONLY,
	MULTIMESH_TRACED_ONLY }
const KIND_NAMES: Array[String] = ["aircraft", "static_shared", "static_exclusive", "multimesh_shared",
	"multimesh_exclusive", "static_traced_only", "multimesh_traced_only"]
## Lane patch 0011: the engine owns each traced instance's sun shadow.
const OWNERSHIP := &"openrc_rt_set_engine_shadow_ownership"
const IS_TRACED := &"openrc_rt_instance_is_traced"
## The engine's ownership status (patch 0011).
const OWNERSHIP_STATUS_KEYS: Array[String] = ["engine_shadow_ownership", "traced_instances", "instances_partial",
	"excluded_from_shadow_maps"]
const MARK := &"instance_set_openrc_rt_caster"
## Lane patch 0010: the colour the ray-traced reflections show where they hit a marked instance.
const COLOR := &"instance_set_openrc_rt_caster_color"
const ENABLE := &"openrc_rt_set_engine_scene"
## Lane patch 0015: a caster's coverage and pattern cells (a negative coverage removes it).
const COVERAGE := StaticCasters.COVERAGE_METHOD
## The engine status keys describe() reports in engine mode.
const STATUS_KEYS: Array[String] = ["engine_scene_available", "engine_scene", "engine_error", "instances",
	"tlas_instances", "blas_count", "pending_builds", "blas_failed", "skipped_hidden", "skipped_multimesh",
	"skipped_skinned", "skipped_other", "skipped_alpha_tested", "skipped_surfaces", "last_build_usec",
	"multimesh_batches", "multimesh_items", "multimesh_items_dropped", "last_multimesh_rebuilds",
	"engine_shadow_ownership", "traced_instances", "instances_partial", "excluded_from_shadow_maps",
	"coverage_instances", "coverage_tlas_instances", "alpha_tested_traced_solid", "alpha_tested_traced_coverage",
	"coverage_rays", "coverage_rays_active"]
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
## The engine has lane patch 0010 (set by the controller): a colour is set once per mark and when the material changes.
var colors := false
## The engine has lane patch 0015 (StaticCasters.coverage_supported, read by `enable`): coverage marks are set.
var coverage := false
var _world: World3D
var _aircraft: Array[WeakRef] = []
## counts() lists the MultiMesh kinds (set by the controller when batches may be marked).
var multimesh := false
## instance id -> {node: WeakRef, mesh: RID (the base the mark covers: mesh or MultiMesh), kind: Kind, exiting: Callable,
## with the colour API: color: Color, surface: int, material: int (instance id), fallback: bool; with a coverage mark:
## coverage: float, cells: int, fallback_coverage: bool}
var _marks := {}
var _exclusive_marked := false
## VQ-RT-N2b (patch 0016): the emissive lamps and strips (emissive_casters.gd), set by the controller when the engine has
## the emission API; `unmark_all` clears them too, so every path that drops the marks drops theirs.
var emissive: RefCounted = null
## Marks applied again by `refresh` (mesh swaps, re-entered nodes), for describe().
var remarks := 0
## Colours set again by `refresh` after a material change, for describe().
var recolors := 0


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
	coverage = StaticCasters.coverage_supported()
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


## Up to `count` aircraft casters with the most triangles (the main casters), largest first; the controller asks the
## engine whether these are traced.
func aircraft_sample(count: int = 3) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	for reference: WeakRef in _aircraft:
		var node := reference.get_ref() as MeshInstance3D
		if node != null and node.mesh != null:
			nodes.append(node)
	var triangles := {}
	for node in nodes:
		var total := 0
		for surface in node.mesh.get_surface_count():
			total += _surface_triangles(node.mesh, surface)
		triangles[node] = total
	nodes.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool:
		return int(triangles[a]) > int(triangles[b]) if triangles[a] != triangles[b] else str(a.name) < str(b.name))
	return nodes.slice(0, count)


static func _surface_triangles(mesh: Mesh, surface: int) -> int:
	if not mesh is ArrayMesh:
		return mesh.get_faces().size() / 3
	var indices := (mesh as ArrayMesh).surface_get_array_index_len(surface)
	return (indices if indices > 0 else (mesh as ArrayMesh).surface_get_array_len(surface)) / 3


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
		for entry: Dictionary in static_nodes + batches:
			var node := (entry.node as WeakRef).get_ref() as GeometryInstance3D
			if node != null and not bool(entry.exclusive):
				_mark(node, kind_of(entry, node))
	sync_exclusive(static_nodes, exclusive, batches)


## The mark kind of a static plan entry ({exclusive, traced_only}) for `node` (a mesh or a batch).
static func kind_of(entry: Dictionary, node: GeometryInstance3D) -> Kind:
	var batch := node is MultiMeshInstance3D
	if bool(entry.get("traced_only", false)):
		return Kind.MULTIMESH_TRACED_ONLY if batch else Kind.STATIC_TRACED_ONLY
	if bool(entry.exclusive):
		return Kind.MULTIMESH_EXCLUSIVE if batch else Kind.STATIC_EXCLUSIVE
	return Kind.MULTIMESH_SHARED if batch else Kind.STATIC_SHARED


## While live: marks again every wanted node in the tree whose mark is missing or covers an older base (a replaced
## mesh or MultiMesh, a node that left the tree and came back): the aircraft set, the shared and traced-only static
## entries, and the exclusive ones while they are marked. No engine call for unchanged nodes. Returns the number of
## marks applied.
func refresh(static_nodes: Array[Dictionary], batches: Array[Dictionary] = []) -> int:
	if not live:
		return 0
	var before := remarks
	for reference: WeakRef in _aircraft:
		var node := reference.get_ref() as MeshInstance3D
		if node != null and node.is_inside_tree() and _stale(node):
			_mark(node, Kind.AIRCRAFT)
			remarks += 1
		elif node != null and node.is_inside_tree():
			_refresh_color(node)
	for entry: Dictionary in static_nodes + batches:
		var node := (entry.node as WeakRef).get_ref() as GeometryInstance3D
		if node == null or not node.is_inside_tree() or (bool(entry.exclusive) and not _exclusive_marked):
			continue
		if _stale(node):
			_mark(node, kind_of(entry, node))
			remarks += 1
		else:
			_refresh_color(node)
	return remarks - before


## Whether `node` has no mark or one that covers another base than its current one.
func _stale(node: GeometryInstance3D) -> bool:
	var known: Variant = _marks.get(node.get_instance_id())
	return known == null or (known as Dictionary).mesh != _base(node)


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
			_mark(node, kind_of(entry, node))
		else:
			_unmark(node.get_instance_id())


func unmark_all() -> void:
	if emissive != null:
		emissive.clear()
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
		if int(_marks[id].kind) in [Kind.MULTIMESH_SHARED, Kind.MULTIMESH_EXCLUSIVE, Kind.MULTIMESH_TRACED_ONLY]:
			_unmark(id)


## Marked nodes per kind name: the stage 1 kinds always, the MultiMesh ones when batches may be marked, any other kind
## when marked.
func counts() -> Dictionary:
	var result := {}
	for name: String in KIND_NAMES.slice(0, Kind.MULTIMESH_SHARED if not multimesh else Kind.STATIC_TRACED_ONLY):
		result[name] = 0
	for id: int in _marks:
		var name := KIND_NAMES[int(_marks[id].kind)]
		result[name] = int(result.get(name, 0)) + 1
	return result


## Whether `node` is one of this scene's casters now (the emissive marks never take one over).
func is_marked(node: GeometryInstance3D) -> bool:
	return node != null and _marks.has(node.get_instance_id())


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
	result.colors = _describe_colors()
	result.coverage = _describe_coverage()
	return result


## Lane patch 0015: the coverage marks set now: solid ones (people), partial ones (vegetation) with their range and
## cells, the marked vegetation items, the measured textures (FoliageCoverage.stats) and those that fell back.
func _describe_coverage() -> Dictionary:
	var solid := 0
	var partial := 0
	var low := INF
	var high := -INF
	var items := 0
	var fallback := 0
	for id: int in _marks:
		var record: Dictionary = _marks[id]
		if not record.has("coverage"):
			continue
		if float(record.coverage) >= 1.0:
			solid += 1
			continue
		partial += 1
		low = minf(low, float(record.coverage))
		high = maxf(high, float(record.coverage))
		fallback += 1 if bool(record.fallback_coverage) else 0
		var batch := (record.node as WeakRef).get_ref() as MultiMeshInstance3D
		items += StaticCasters.batch_items(batch.multimesh) if batch != null and batch.multimesh != null else 1
	var measured := FoliageCoverage.stats()
	return {"api": coverage, "solid": solid, "partial": partial, "items": items,
		"range": [snappedf(low, 0.01), snappedf(high, 0.01)] if partial > 0 else [], "fallback_marks": fallback,
		"textures": measured.textures, "texture_fallbacks": measured.fallback}


## Lane patch 0010: the colours set now: counts (set, fallback) and up to three example node names with their hex.
func _describe_colors() -> Dictionary:
	var set_count := 0
	var fallback := 0
	var examples := {}
	for id: int in _marks:
		var record: Dictionary = _marks[id]
		if not record.has("color"):
			continue
		set_count += 1
		fallback += 1 if bool(record.fallback) else 0
		var node := (record.node as WeakRef).get_ref() as Node
		if node != null and examples.size() < 3:
			examples[str(node.name)] = (record.color as Color).to_html(false)
	return {"api": colors, "set": set_count, "fallback": fallback, "recolors": recolors, "examples": examples}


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
	var record := {"node": weakref(node), "mesh": mesh, "kind": kind, "exiting": exiting}
	_marks[id] = record
	_apply_coverage(node, record)
	_apply_color(node, record)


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
	if (known as Dictionary).has("coverage"):
		engine.call(COVERAGE, [node.get_instance(), -1.0, 1]) # the engine keeps a coverage apart from the mark
	engine.call(MARK, [node.get_instance(), false])
	if node.tree_exiting.is_connected(known.exiting):
		node.tree_exiting.disconnect(known.exiting)


## Lane patch 0015: sets the coverage of a marked static node or batch that has one (never the aircraft's); kept in
## the mark record. Measures are cached at flight load (static_casters.gd collect_batches), so this is a lookup.
func _apply_coverage(node: GeometryInstance3D, record: Dictionary) -> void:
	if not coverage or int(record.kind) == Kind.AIRCRAFT:
		return
	var mark := StaticCasters.coverage_mark(node)
	if mark.is_empty():
		return
	record.coverage = float(mark.coverage)
	record.cells = int(mark.cells)
	record.fallback_coverage = bool(mark.get("fallback", false))
	engine.call(COVERAGE, [node.get_instance(), record.coverage, record.cells])


## Lane patch 0010: computes the node's colour and hands it to the engine; keeps it in the mark record. Never for an
## unmarked node (callers pass marked nodes only) and never without the engine API.
func _apply_color(node: GeometryInstance3D, record: Dictionary) -> void:
	if not colors:
		return
	var resolved := CasterColor.resolve(node)
	record.color = resolved.color
	record.surface = resolved.surface
	record.material = resolved.material
	record.fallback = resolved.fallback
	engine.call(COLOR, [node.get_instance(), resolved.color])


## The slow check's look at a livery change: the chosen surface's active material is another object than at the mark.
func _refresh_color(node: GeometryInstance3D) -> void:
	var record: Variant = _marks.get(node.get_instance_id())
	if not colors or record == null or not (record as Dictionary).has("surface"):
		return
	var material := CasterColor.active_material(node, int(record.surface))
	if (material.get_instance_id() if material != null else 0) != int(record.material):
		_apply_color(node, record)
		recolors += 1


func _on_node_exiting(id: int) -> void:
	_unmark(id)
