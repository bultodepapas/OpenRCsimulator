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
##
## Flight shell (render/aircraft_flight_shell.gd, the Extra 300 electric): while the shell draws the airframe, its
## separate meshes are hidden in the rendering server and one shadow-only silhouette per carrier casts for them. The
## engine traces only visible instances, so both forms are marked: the separate meshes (traced in a close view) and
## the silhouette instances by RID (traced while the shell draws). Exactly one form is visible at a time, and the
## visible batches (cast Off) are never marked, so nothing is traced twice. Only with engine shadow ownership (lane
## patch 0011, `shell_casters`): the engine then leaves a traced silhouette out of the sun's shadow maps itself; no
## cast setting of the shell is written. A silhouette the shell freed takes its mark with it.
extends RefCounted

const Spec := preload("res://spec.gd")
const Projected := preload("res://render/projected_shadow.gd")
const CasterColor := preload("res://render/ray_tracing/caster_color.gd")
const StaticCasters := preload("res://render/ray_tracing/static_casters.gd")
const FoliageCoverage := preload("res://render/ray_tracing/foliage_coverage.gd")
const Shell := preload("res://render/aircraft_flight_shell.gd")
const MotionProxies := preload("res://render/ray_tracing/motion_proxies.gd")

enum Kind { AIRCRAFT, STATIC_SHARED, STATIC_EXCLUSIVE, MULTIMESH_SHARED, MULTIMESH_EXCLUSIVE, STATIC_TRACED_ONLY,
	MULTIMESH_TRACED_ONLY, AIRCRAFT_SHELL, REFLECTION_FIELD }
const KIND_NAMES: Array[String] = ["aircraft", "static_shared", "static_exclusive", "multimesh_shared",
	"multimesh_exclusive", "static_traced_only", "multimesh_traced_only", "aircraft_shell", "reflection_field"]
## The flight shell's read-only accessor for its casting silhouettes: [{instance: RID, mesh: ArrayMesh,
## carrier: Node3D, members: Array[MeshInstance3D]}], `members` being every separate mesh the carrier's batches replace.
const SHELL_ACCESSOR := &"casting_batches"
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
	"coverage_rays", "coverage_rays_active", "debug_flags", "specular_range", "lit_instances", "lit_reflection_only", "textured_instances",
	"resident_albedos", "albedo_overflow_instances", "surface_table_count", "surface_table_reason", "material_probe_generation", "material_probe_edge_bytes"]
## The engine's MultiMesh status (patch 0008), as reported in the controller's static.multimesh.
const MULTIMESH_STATUS_KEYS: Array[String] = ["multimesh_batches", "multimesh_items", "multimesh_items_dropped",
	"skipped_multimesh", "last_multimesh_rebuilds"]
## Verdict of `verdict` while BLAS builds are still queued (at most eight per frame): wait, it is progress.
const PENDING := "pending"

## (method: StringName, arguments: Array) -> Variant.
var engine: Callable
const PLAN_GATES := &"openrc_rt_plan_gates"
var audit_gates := false
var _gate_comparisons := 0
var _gate_actions := 0
var _gate_errors := 0
## The engine scene is enabled for `_world`'s scenario.
var enabled := false
## The marks are applied (the controller's scene is live).
var live := false
## The engine has lane patch 0010 (set by the controller): a colour is set once per mark and when the material changes.
var colors := false
## The engine has lane patch 0015 (StaticCasters.coverage_supported, read by `enable`): coverage marks are set.
var coverage := false
var _world: World3D
var _reflection_field: Array[WeakRef] = []
var _terrain_camera: Camera3D
var _horizon_sectors: Array[WeakRef] = []
var _aircraft: Array[WeakRef] = []
## counts() lists the MultiMesh kinds (set by the controller when batches may be marked).
var multimesh := false
## instance id -> {node: WeakRef, mesh: RID (the base the mark covers: mesh or MultiMesh), kind: Kind, exiting: Callable,
## with the colour API: color: Color, surface: int, material: int (instance id), fallback: bool; with a coverage mark:
## coverage: float, cells: int, fallback_coverage: bool}
var _marks := {}
var _exclusive_marked := false
## Whole field (static_casters.gd header), set by the controller before each `mark_all`: gated entries that carry
## `whole_field` are marked while the projected cues are shown too.
var whole_field := false
var _whole_marked := false
var _gates_dirty := false
## VQ-RT-N2b (patch 0016): the emissive lamps and strips (emissive_casters.gd), set by the controller when the engine has
## the emission API; `unmark_all` clears them too, so every path that drops the marks drops theirs.
var emissive: RefCounted = null
## Set by the controller when the engine owns each traced instance's sun shadow (lane patch 0011): the flight
## shell's silhouettes are marked too. Without it they stay with the shadow maps and are never marked.
var shell_casters := false
var _model: WeakRef = null
## The flight shell's silhouette marks: instance RID -> {instance: RID, mesh: RID, triangles: int, with the colour
## API: color: Color, fallback: bool}.
var _shell_marks := {}
## Instance ids of the separate meshes the shell's silhouettes stand for (drawn by the shell while it is active).
var _shell_covered := {}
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


## The flight shell's casting silhouettes of `model`: one record per carrier ({instance: RID, mesh: ArrayMesh,
## carrier: Node3D, members: Array[MeshInstance3D]}), empty without a built shell. Uses the shell's accessor
## (SHELL_ACCESSOR) when it has one; until then the same records are read from the shell's batch list.
static func shell_batches(model: Node3D) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if model == null or not is_instance_valid(model):
		return result
	var shell := Shell.of(model)
	if shell == null:
		return result
	var batches: Variant = shell.call(SHELL_ACCESSOR) if shell.has_method(SHELL_ACCESSOR) else _read_shell(shell)
	if not batches is Array:
		return result
	for batch: Variant in batches:
		if batch is Dictionary and batch.get("instance") is RID and (batch.instance as RID).is_valid() \
				and batch.get("mesh") is ArrayMesh:
			result.append(batch)
	return result


## The records of SHELL_ACCESSOR from a shell that does not offer it yet.
static func _read_shell(shell: Node) -> Array:
	var records: Array = []
	var batches: Variant = shell.get("_batches")
	if shell.get("_valid") != true or not batches is Array:
		return records
	for batch: Variant in batches:
		if not batch is Dictionary or int(batch.get("kind", -1)) != Shell.KIND_SHADOW:
			continue
		var members: Array[MeshInstance3D] = []
		for other: Variant in batches:
			if not other is Dictionary or other.get("carrier") != batch.get("carrier") \
					or int(other.get("kind", -1)) == Shell.KIND_SHADOW:
				continue
			for member: Variant in other.get("members", []):
				if member is MeshInstance3D and not members.has(member):
					members.append(member)
		records.append({"instance": batch.get("instance"), "mesh": batch.get("mesh"), "carrier": batch.get("carrier"),
			"members": members})
	return records


## The engine casters' conservative bounds in `model`'s frame, without a CPU copy of their triangles.
static func caster_bounds(model: Node3D, nodes: Array[MeshInstance3D]) -> AABB:
	var box := AABB()
	var first := true
	for node: MeshInstance3D in nodes:
		if node == null or node.mesh == null:
			continue
		var to_model := Transform3D.IDENTITY
		var current: Node = node
		while current != model and current is Node3D:
			to_model = (current as Node3D).transform * to_model
			current = current.get_parent()
		var part := to_model * node.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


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


## H4a uses the field builder's near mesh. The far sectors are separate children.
## Mask 0x04 admits it to L1 and L2, outside visibility rays. Zero emission takes no light slot.
func set_reflection_field(field: Node3D, camera: Camera3D = null) -> void:
	_terrain_camera = camera if OS.get_environment("OPENRC_RT_TERRAIN") == "clipmap" else null
	for reference in _horizon_sectors + _reflection_field:
		var previous := reference.get_ref() as MeshInstance3D
		if previous != null:
			_unmark(previous.get_instance_id())
	_horizon_sectors.clear()
	_reflection_field.clear()
	if not is_instance_valid(field) or not field.get_meta("surfaces_consolidated", false):
		return
	for child in field.get_children():
		var ground := child as MeshInstance3D
		if ground == null or ground.mesh == null:
			continue
		var material := ground.material_override as ShaderMaterial
		if material != null and material.shader != null and material.shader.resource_path == "res://render/ground.gdshader":
			_reflection_field.append(weakref(ground))
			if is_instance_valid(_terrain_camera):
				for sector in ground.get_children():
					if sector is MeshInstance3D and sector.get_meta("rt_horizon_sector", false) and sector.material_override == material:
						_horizon_sectors.append(weakref(sector))
	if live:
		_mark_reflection_field()
		if not _horizon_sectors.is_empty():
			_sync_horizon()


## Snap by the coarsest cell. Keep all levels aligned in world space, including
## when the camera cuts to chase. A missing centre denotes an unqualified layout.
static func update_terrain_focus(material: ShaderMaterial, point: Vector3) -> void:
	var prior: Variant = material.get_shader_parameter("rt_terrain_center")
	if prior is Vector2 and point.is_finite():
		var focus := Vector2(point.x, point.z).snapped(Vector2(8.0, 8.0))
		if focus != prior:
			material.set_shader_parameter("rt_terrain_center", focus)


func _follow_terrain() -> void:
	if not _terrain_camera.is_inside_tree():
		return
	for reference in _reflection_field:
		var ground := reference.get_ref() as MeshInstance3D
		if ground != null and ground.is_inside_tree():
			var material := ground.material_override as ShaderMaterial
			if material != null:
				update_terrain_focus(material, _terrain_camera.global_position)


## H4b. Keep the authored horizon geometry around both the viewer and the
## aircraft. A 100 m reflection has 60 m of margin for camera offset and
## pending builds. Camera orientation never removes an off-screen reflector.
func _sync_horizon() -> void:
	var eye := Vector3.INF
	if is_instance_valid(_terrain_camera) and _terrain_camera.is_inside_tree():
		eye = _terrain_camera.global_position
	var model := _shell_model()
	var aircraft := model.global_position if model != null and model.is_inside_tree() else Vector3.INF
	for reference in _horizon_sectors:
		var sector := reference.get_ref() as MeshInstance3D
		if sector == null or not sector.is_inside_tree():
			continue
		if sector.mesh != null and sector.is_visible_in_tree():
			var bounds := (sector.global_transform * sector.get_aabb()).grow(160.0)
			if bounds.has_point(eye) or bounds.has_point(aircraft):
				if _stale(sector):
					_mark(sector, Kind.REFLECTION_FIELD)
				continue
		_unmark(sector.get_instance_id())


func _mark_reflection_field() -> void:
	for reference in _reflection_field:
		var ground := reference.get_ref() as MeshInstance3D
		if ground != null and ground.is_inside_tree() and _stale(ground):
			_mark(ground, Kind.REFLECTION_FIELD)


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
	_reflection_field.clear()
	_horizon_sectors.clear()
	_terrain_camera = null
	_aircraft.clear()
	_shell_covered.clear()
	_model = null


## Recomputes the aircraft's caster set. Call while the aircraft is in the shadow maps (at bind and on resume, the
## events that re-bind the projected cue); marks already applied follow at the next `mark_all`.
func set_aircraft(model: Node3D) -> void:
	_aircraft.clear()
	for node: MeshInstance3D in aircraft_casters(model):
		_aircraft.append(weakref(node))
	_model = weakref(model) if model != null and is_instance_valid(model) else null
	_shell_covered.clear()
	if shell_casters:
		for batch: Dictionary in shell_batches(model):
			for member: Variant in batch.get("members", []):
				if member is MeshInstance3D and is_instance_valid(member):
					_shell_covered[(member as MeshInstance3D).get_instance_id()] = true


## Whether the flight shell draws the airframe now (its silhouettes are visible, the separate meshes it covers are not).
func shell_active() -> bool:
	var shell: Node = Shell.of(_shell_model())
	return shell != null and shell.get("active") == true


## The aircraft `set_aircraft` took, or null once it is freed.
func _shell_model() -> Node3D:
	return _model.get_ref() as Node3D if _model != null else null


## Whether `node` is a separate mesh the flight shell replaces while it is active.
func shell_covers(node: Node) -> bool:
	return node != null and _shell_covered.has(node.get_instance_id())


## Whether the silhouette instance `instance` is marked now.
func shell_marked(instance: RID) -> bool:
	return _shell_marks.has(instance)


## Up to `count` of the shell's silhouette instances with the most triangles, largest first; the controller asks the
## engine whether these are traced while the shell draws. Empty unless the silhouettes may be marked.
func shell_sample(count: int = 3) -> Array[RID]:
	var rids: Array[RID] = []
	if not shell_casters:
		return rids
	var batches := shell_batches(_shell_model())
	batches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var first := _surface_triangles(a.mesh, 0)
		var second := _surface_triangles(b.mesh, 0)
		return first > second if first != second else (a.instance as RID).get_id() < (b.instance as RID).get_id())
	for batch: Dictionary in batches.slice(0, count):
		rids.append(batch.instance)
	return rids


## The largest visible aircraft casters. A stowed part cannot confirm until it is shown again.
func aircraft_sample(count: int = 3) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	for reference: WeakRef in _aircraft:
		var node := reference.get_ref() as MeshInstance3D
		if node != null and node.mesh != null and node.is_visible_in_tree():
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
	if is_instance_valid(_terrain_camera):
		_follow_terrain()
	if not live:
		live = true
		_exclusive_marked = false
		_whole_marked = false
		_gates_dirty = false
		for reference: WeakRef in _aircraft:
			var node := reference.get_ref() as MeshInstance3D
			if node != null:
				_mark(node, Kind.AIRCRAFT)
		_sync_shell()
		_mark_reflection_field()
		for entry: Dictionary in static_nodes + batches:
			var node := (entry.node as WeakRef).get_ref() as GeometryInstance3D
			if node != null and not gated(entry):
				_mark(node, kind_of(entry, node))
	if not _horizon_sectors.is_empty():
		_sync_horizon()
	sync_exclusive(static_nodes, exclusive, batches)


## New marks or bases always invalidate ownership. Visibility alone may leave the probes unchanged.
var sample_generation := 0
var aircraft_visibility_changed := false


## While live: marks the flight shell's current silhouettes and forgets the marks of silhouettes the shell freed (a
## freed instance takes its mark with it, so no engine call is made for it). Returns the number of marks applied.
func _sync_shell() -> int:
	if not live or not shell_casters:
		return 0
	var current := {}
	for batch: Dictionary in shell_batches(_shell_model()):
		current[batch.instance] = batch
	var dropped := 0
	for instance: RID in _shell_marks.keys():
		if not current.has(instance) or (current[instance].mesh as ArrayMesh).get_rid() != _shell_marks[instance].mesh:
			_shell_marks.erase(instance)
			dropped += 1
	var applied := 0
	for instance: RID in current:
		if _shell_marks.has(instance):
			continue
		var batch: Dictionary = current[instance]
		engine.call(MARK, [instance, true])
		var record := {"instance": instance, "mesh": (batch.mesh as ArrayMesh).get_rid(),
			"triangles": _surface_triangles(batch.mesh, 0)}
		_shell_marks[instance] = record
		if colors:
			# One colour per silhouette: that of the largest separate mesh it stands for.
			var largest: MeshInstance3D = null
			var most := -1
			for member: Variant in batch.get("members", []):
				if not (member is MeshInstance3D and is_instance_valid(member)) or (member as MeshInstance3D).mesh == null:
					continue
				var total := 0
				for surface in (member as MeshInstance3D).mesh.get_surface_count():
					total += _surface_triangles((member as MeshInstance3D).mesh, surface)
				if total > most:
					most = total
					largest = member
			if largest != null:
				var resolved := CasterColor.resolve(largest)
				record.color = resolved.color
				record.fallback = resolved.fallback
				engine.call(COLOR, [instance, resolved.color])
		applied += 1
	if applied > 0 or dropped > 0:
		sample_generation += 1
	return applied


## Removes the silhouette marks: in the engine for the instances the shell still holds, in the records for all.
func _unmark_shell() -> void:
	if _shell_marks.is_empty():
		return
	var current := {}
	for batch: Dictionary in shell_batches(_shell_model()):
		current[batch.instance] = true
	for instance: RID in _shell_marks:
		if current.has(instance):
			engine.call(MARK, [instance, false])
	_shell_marks.clear()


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
	aircraft_visibility_changed = false
	if not live:
		return 0
	var before := remarks
	for reference: WeakRef in _aircraft:
		var node := reference.get_ref() as MeshInstance3D
		if node == null or not node.is_inside_tree():
			continue
		_refresh_mark(node, Kind.AIRCRAFT)
	remarks += _sync_shell()
	_mark_reflection_field()
	for entry: Dictionary in static_nodes + batches:
		var node := (entry.node as WeakRef).get_ref() as GeometryInstance3D
		if node == null or not node.is_inside_tree() \
				or (gated(entry) and not gate_open(entry, _exclusive_marked, _whole_marked)):
			continue
		_refresh_mark(node, kind_of(entry, node))
	return remarks - before


func _refresh_mark(node: GeometryInstance3D, kind: Kind) -> void:
	var id := node.get_instance_id()
	if _stale(node):
		if _base(node).is_valid():
			_mark(node, kind)
			remarks += 1
		else:
			# instance_set_base dropped the mark. Forget the old RID even if the same mesh will return.
			_unmark(id)
		return
	if kind == Kind.AIRCRAFT and _marks[id].visible != node.is_visible_in_tree():
		_marks[id].visible = node.is_visible_in_tree()
		aircraft_visibility_changed = true
	_refresh_color(node)


## Patch 0006 forgets the mark on the first base change, even if the original
## mesh returns before refresh. Remember the loss until a new mark is sent.
func _on_base_changed(id: int) -> void:
	var record: Dictionary = _marks[id]
	var node := (record.node as WeakRef).get_ref() as GeometryInstance3D
	if node != null and record.mesh != _base(node):
		record.mesh = RID()


## Whether `node` has no mark or one that covers another base than its current one.
func _stale(node: GeometryInstance3D) -> bool:
	var known: Variant = _marks.get(node.get_instance_id())
	return known == null or not (known.mesh as RID).is_valid() or known.mesh != _base(node)


## Before patch 0011 a single healthy TLAS instance could confirm the whole aircraft.
## Refuse a partial handoff if a bound part left the tree or changed base while building.
func legacy_aircraft_sources() -> Array[MeshInstance3D]:
	var sources: Array[MeshInstance3D] = []
	for reference: WeakRef in _aircraft:
		var node := reference.get_ref() as MeshInstance3D
		if node == null or not node.is_inside_tree() or _stale(node) \
				or _marks[node.get_instance_id()].kind != Kind.AIRCRAFT:
			return []
		sources.append(node)
	return sources


## A plan entry that is marked only in some states: exclusive ones, and whole-field `auto_only` people.
static func gated(entry: Dictionary) -> bool:
	return bool(entry.exclusive) or bool(entry.get("auto_only", false))


## Whether a gated entry is marked: while the projected cues are off (`cues_off`) every exclusive one except the
## `auto_only` people, who then cast in the shadow maps; while the cues are shown, with the whole field traced
## (`whole`), the entries that may be traced beside them (`whole_field`).
static func gate_open(entry: Dictionary, cues_off: bool, whole: bool) -> bool:
	if cues_off:
		return not bool(entry.get("auto_only", false))
	return whole and bool(entry.get("whole_field", false))


## The next `sync_exclusive` applies every gate again (the controller changed an entry's `whole_field`).
func invalidate_gates() -> void:
	_gates_dirty = true


## Marks or unmarks the gated static nodes and batches when `exclusive` (the projected cues are off) or `whole_field`
## changed; otherwise nothing.
func sync_exclusive(static_nodes: Array[Dictionary], exclusive: bool, batches: Array[Dictionary] = []) -> void:
	if not live or (exclusive == _exclusive_marked and whole_field == _whole_marked and not _gates_dirty):
		return
	_exclusive_marked = exclusive
	_whole_marked = whole_field
	_gates_dirty = false
	var entries := static_nodes + batches
	if not audit_gates:
		_sync_entries(entries, exclusive)
		return
	# E2a. Compare value-only plans. Only the existing owner submits marks.
	var rows := _gate_snapshot(entries)
	var predicted: Variant = engine.call(PLAN_GATES, [rows, exclusive, whole_field])
	var original := engine
	var observed := PackedInt64Array()
	engine = func(method: StringName, args: Array) -> Variant:
		if method == MARK or method == COVERAGE:
			observed.append((args[0] as RID).get_id())
			if method == MARK:
				observed.append(1 if args[1] else -1)
			else:
				observed.append(2 if args[1] >= 0.0 else -2)
		return original.call(method, args)
	_sync_entries(entries, exclusive)
	engine = original
	_gate_comparisons += 1
	_gate_actions += observed.size() >> 1
	if not predicted is PackedInt64Array or predicted != observed:
		_gate_errors += 1


func _gate_snapshot(entries: Array) -> PackedInt64Array:
	var rows := PackedInt64Array()
	for entry: Dictionary in entries:
		var node := (entry.node as WeakRef).get_ref() as GeometryInstance3D
		if node == null:
			continue
		var prior: Dictionary = _marks.get(node.get_instance_id(), {})
		var flags := int(bool(entry.exclusive)) | (int(bool(entry.get("auto_only", false))) << 1)
		flags |= int(bool(entry.get("whole_field", false))) << 2
		flags |= int(prior.has("coverage")) << 3
		flags |= int(coverage and not StaticCasters.coverage_mark(node).is_empty()) << 4
		rows.append(node.get_instance().get_id())
		rows.append(_base(node).get_id())
		rows.append(0 if prior.is_empty() else prior.mesh.get_id())
		rows.append(flags)
	return rows


func _sync_entries(entries: Array, exclusive: bool) -> void:
	for entry: Dictionary in entries:
		if not gated(entry):
			continue
		var node := (entry.node as WeakRef).get_ref() as GeometryInstance3D
		if node == null:
			continue
		if gate_open(entry, exclusive, whole_field):
			_mark(node, kind_of(entry, node)) # a no-op for a node whose mark covers its current base
		else:
			_unmark(node.get_instance_id())


func unmark_all() -> void:
	if emissive != null:
		emissive.clear()
	for id: int in _marks.keys():
		_unmark(id)
	_unmark_shell()
	live = false
	_exclusive_marked = false
	_whole_marked = false


func unmark_static() -> void:
	for id: int in _marks.keys():
		if int(_marks[id].kind) not in [Kind.AIRCRAFT, Kind.REFLECTION_FIELD]:
			_unmark(id)
	_exclusive_marked = false
	_whole_marked = false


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
	if not _shell_marks.is_empty():
		result[KIND_NAMES[Kind.AIRCRAFT_SHELL]] = _shell_marks.size()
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
	if audit_gates:
		result.gate_audit = {"comparisons": _gate_comparisons, "actions": _gate_actions, "errors": _gate_errors}
	result.colors = _describe_colors()
	result.coverage = _describe_coverage()
	if shell_casters and (not _shell_covered.is_empty() or not _shell_marks.is_empty()):
		var triangles := 0
		for instance: RID in _shell_marks:
			triangles += int(_shell_marks[instance].triangles)
		result.shell = {"active": shell_active(), "silhouettes": _shell_marks.size(), "triangles": triangles,
			"covered_meshes": _shell_covered.size()}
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
	MotionProxies.set_marked(node, true) # VQ-RT-S9: a proxy is visible, and so traced, only while marked
	if known != null and (known as Dictionary).mesh == mesh:
		known.kind = kind
		return
	engine.call(MARK, [node.get_instance(), true])
	var exiting: Callable = known.exiting if known != null else _on_node_exiting.bind(id)
	if known == null:
		node.tree_exiting.connect(exiting)
		if node is MeshInstance3D:
			node.property_list_changed.connect(_on_base_changed.bind(id))
	var record := {"node": weakref(node), "mesh": mesh, "kind": kind, "exiting": exiting}
	_marks[id] = record
	if kind == Kind.AIRCRAFT:
		record.visible = node.is_visible_in_tree()
		sample_generation += 1
	if kind == Kind.REFLECTION_FIELD:
		record.color = Spec.GRASS
		record.fallback = false
		engine.call(COLOR, [node.get_instance(), record.color])
		engine.call(&"instance_set_openrc_rt_caster_emission", [node.get_instance(), Color.BLACK, 0.0, true])
		return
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
	if int(known.kind) == Kind.AIRCRAFT:
		sample_generation += 1
	var node := (known.node as WeakRef).get_ref() as GeometryInstance3D
	if node == null:
		return
	MotionProxies.set_marked(node, false) # VQ-RT-S9: an unmarked proxy must not reach the sun's shadow maps
	if (known as Dictionary).has("coverage"):
		engine.call(COVERAGE, [node.get_instance(), -1.0, 1]) # the engine keeps a coverage apart from the mark
	engine.call(MARK, [node.get_instance(), false])
	if int(known.kind) == Kind.REFLECTION_FIELD:
		engine.call(&"instance_set_openrc_rt_caster_emission", [node.get_instance(), Color.BLACK, 0.0, false])
	if node.tree_exiting.is_connected(known.exiting):
		node.tree_exiting.disconnect(known.exiting)
	if node is MeshInstance3D:
		node.property_list_changed.disconnect(_on_base_changed.bind(id))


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
