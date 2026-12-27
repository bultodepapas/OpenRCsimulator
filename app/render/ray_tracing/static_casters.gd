## VQ-RT-S5: static opaque world casters for the ray-traced scene (docs/plans/optional-ray-tracing.md §4.2, §4.3).
## Pure helpers without a RenderingDevice: candidate collection from a built field (once, at flight load, on the main
## thread), admission rules, the world-space merge into a few chunks and the bounding-sphere reduction. Rendering only:
## nothing here writes to the scene, the simulation or the collision world.
##
## Admission follows the field's own shadow representation, so no object ever gets two shadows or none:
## - A projector source of the projected field cues (render/field_projected_shadows.gd) whose projected meshes are all
##   admitted and that carries no people is SHARED: it may be ray traced under every technique in which the native
##   sun shadow is effective, and its projector is hidden while the controller owns it.
## - Any other mesh the field policy casts natively under the Native technique (render/shadow_field_policy.gd), such as
##   a shelter or a cell whose cue also draws people, is EXCLUSIVE: ray traced only while the projected field cues are
##   off, because its cue cannot be hidden without hiding something that is not traced.
## - A mesh that casts natively in every technique (cast_shadow not Off) under the field's Scenery is SHARED.
## Vegetation, terrain, water, decals, MultiMesh batches, alpha-tested and vertex-displaced surfaces and anything
## animated stay with the shadow maps.
##
## VQ-RT-E4 stage 2 (`allow_multimesh`, engine-owned scene with lane patch 0008 only): MultiMesh batches under the
## field's prop owners (MULTIMESH_OWNERS) may join too. The engine instances them per item, so they are listed
## separately, never merged. A batch follows the same rules as a mesh (casts natively, opaque, no vertex motion, no
## visibility range); people, vegetation, birds and batches of any other owner are refused. Batches whose shadow cue is
## a contact decal in the shared PopulationContacts mesh (MULTIMESH_DECAL_OWNERS) are EXCLUSIVE: one batch's decal
## cannot be hidden alone. Projected field cues never draw MultiMesh items other than people, so a batch elsewhere that
## casts natively in every technique is SHARED with nothing to hide.
##
## VQ-RT-E4 engine rules (`engine_rules`, the engine-owned scene only; the script registry keeps the rules above):
## - TRACED_ONLY: a mesh refused only because its cast_shadow is Off (a cell without a projected cue, the tractor) and a
##   prop batch with cast_shadow Off (cars, parked aircraft, rocks) are traced although they cast nothing natively:
##   their native shadow is off for cost, not by design. Nothing is owned (no cast setting, no cue). Flat ground
##   pieces (bounds lower than FLAT_M) and ground overlays (GROUND_OVERLAY names) are refused.
## - A visibility range that is only a far cut-off no longer refuses; a LOD set (a range that begins above zero, a
##   sibling whose range does, or a visibility parent) still does.
## - Blended surfaces are left out (the engine skips them) when another surface casts; only alpha-tested and
##   vertex-displacing surfaces refuse a whole node or batch.
## - The plan lists nodes, not chunks: the engine builds one BLAS per mesh surface, so the registry's chunk and
##   triangle caps do not apply; the 120 m reach does.
##
## VQ-RT-M1a, engine rules only: people batches (is_person) are TRACED_ONLY by an explicit allow-rule for the people's
## shader, in their rest pose as solid triangles. Two accepted approximations: the shader's vertex motion (head turn
## about the neck, centimetre sway and hem flutter) is ignored, and alpha-cut texels (brows, hair edges) cast solid.
## Their contact patch in PopulationContacts is a sun-independent ellipse at the feet (ground_features.gd "person"), so
## it stays. Their sun shadow elsewhere: a field-policy native batch casts with its real alpha cut under Native and is
## refused; a batch with an item that a projected cell cue may draw (CUE_POSES within the bounds of a cue that carries
## people) is listed `exclusive` as well, so it is marked only while the projected cues are off and never owned.
##
## VQ-RT-M1b, engine rules only, while `vegetation_casters` is on and the engine has lane patch 0015's coverage marks
## (coverage_supported): trees with real 3D geometry join by an explicit allow-rule. A tree batch is one that
## ImportedVegetation.build made (its VEGETATION_META) for a catalog asset of role "tree", every surface drawn with the
## builder's own materials (its TREE_WIND_SHADER_PATHS, or an opaque or alpha-cut BaseMaterial3D). The club hedge's
## fixed world-space clump quads (HEDGE_SHADER) and its alpha-cut twig meshes join through the mesh path. engine_scene.gd marks their
## foliage with a coverage (coverage_mark, foliage_coverage.gd); people get a solid mark (coverage 1). Accepted
## approximations: the rest pose (the tree-wind bend is ignored), LOD 0, and a pattern that ignores the leaf texture.
## A tree's bark in a mesh whose foliage uses the tree-wind shaders takes the foliage coverage too: the engine treats
## their discard as solid, so the mesh has no alpha-tested surface to keep apart (patch 0015's rule).
## Classes: a tree batch that casts natively and whose items the scenery draws a sun-following contact hull for (the
## shared `shadows_` cell meshes, hidden only with every projected cue) is EXCLUSIVE; one that casts natively without a
## hull is SHARED; one with cast_shadow Off (the 3D front trees, the hedges' trees) is TRACED_ONLY, as the hedge meshes.
## Refused: camera-facing cards (`*_vegetation_impostor`), every other plant (`*_vegetation_ground_cover`: grass,
## flowers, meadows, crops, reeds, shrubs, habitats) and a tree with any other material (`*_vegetation_material`).
## Vegetation has its own reach (VEGETATION_REACH_M) and budget, nearest first (prepare_batches, prepare_nodes).
##
## Whole field (`whole_field`, engine rules with the engine's shadow ownership of lane patch 0011 only; the full
## ray-tracing mode): EXCLUSIVE casters may be traced while the projected cues are shown too, each by what its other
## shadow is then. Plan entries carry `whole_field` (may be marked while the cues are shown):
## - A field-policy caster outside every projector (a pit shelter) whose contact hull is not drawn (its `shadows_`
##   cell mesh is replaced by a projected cell cue) has no shadow at all under the Auto technique: traced.
## - The meshes of a projected cell cue that also draws people are traced when every people batch that cue may draw
##   is traced too, and each of those batches only when every cue that may draw it is such a cue (`resolve_whole_field`).
##   The cue is then hidden once the engine confirms its meshes and people traced (`people_sources`).
## - The field policy's native people batches (pilots, standing and seated people: refused otherwise, because they cast
##   with their real alpha cut under Native) join as traced-only people that are marked only while the cues are shown
##   (`auto_only`); under Native they keep their shadow-map shadow, as before.
## - A prop batch that casts natively and has a contact decal is traced with its decal left in place, like the
##   traced-only cars; the engine takes it out of the shadow maps while it traces it.
## - A tree batch whose sun-following contact hull is drawn keeps hull and shadow-map shadow (not traced).
extends RefCounted

const Projected := preload("res://render/projected_shadow.gd")
const SceneGeometry := preload("res://render/ray_tracing/scene_geometry.gd")
const FoliageCoverage := preload("res://render/ray_tracing/foliage_coverage.gd")
const ImportedVegetation := preload("res://scenery/imported_vegetation.gd")

enum Ownership { SHARED, EXCLUSIVE, TRACED_ONLY }

## Greedy grid used to cluster objects into chunks, metres.
const CHUNK_CELL_M := 16.0
const MAX_CHUNK_TRIANGLES := 200_000
const MAX_CHUNKS := 12
const MAX_TOTAL_TRIANGLES := 1_200_000
## The engine's early-out takes four spheres; the aircraft keeps the first one.
const MAX_STATIC_SPHERES := 3
## Only objects whose bounds lie wholly within this horizontal distance of the observer (the pilot camera at flight
## load) are traced: the spheres gate every trace, so far objects would widen them over the near ground.
const WORLD_REACH_M := 120.0
## Up to this many chunk spheres the merge tries every grouping into three.
const EXACT_MERGE_SPHERES := 8
## Added to every merged sphere so float32 rounding on the GPU cannot cut off a chunk corner.
const SPHERE_PAD_M := 0.01
## The projected field cue drops triangles at or below this height in its source's frame (FieldProjectedShadows).
const PROJECTOR_MIN_HEIGHT_M := 0.04
const MANAGER := "ProjectedFieldShadows"
const POLICY_META := "shadow_field_policy"
const SCENERY := "Scenery"
## VQ-RT-S9: a windsock's root (windsock.gd) and the refusal of its sock, whose motion proxies cast in its place.
const WINDSOCK_META := "windsock_motion"
const MOTION_PROXY_REASON := "motion_proxy"
## Scenery children that are vegetation, people and vehicle batches, decals or animated parts: never walked.
const SCENERY_SKIP: Array[String] = ["Population", "ParkedAircraft", "ImportedVegetationBatches", "PropertyTrees",
	"PropertyTreesOuter", "BotanicalHabitats",
	"WoodlandEdges", "AirfieldDetail", "Birds", "Motion", "PopulationContacts", "BuildingRoofs"]
const SCENERY_SKIP_PREFIXES: Array[String] = ["ImportedHedge_", "shadows_"]
## VQ-RT-E4 stage 2: Scenery children whose MultiMesh batches may be traced (cars, parked aircraft, small props);
## a batch anywhere else is refused.
const MULTIMESH_OWNERS: Array[String] = ["Population", "ParkedAircraft", "AirfieldDetail"]
## Owners whose batches' contact decals share one mesh (scenery.gd PopulationContacts), hidden only with every cue.
const MULTIMESH_DECAL_OWNERS: Array[String] = ["Population", "ParkedAircraft"]
## Population batches of people (scenery/population.gd HUMAN_POSES): skinned-looking, animated, alpha-cut.
const PEOPLE_ASSETS: Array[String] = ["standing", "sitting", "pilot", "working"]
const PEOPLE_SHADER := "res://scenery/population_person.gdshader"
## The poses whose items the projected cell cues draw (render/field_projected_shadows.gd collect_cell_shape).
const CUE_POSES: Array[String] = ["standing", "sitting", "pilot"]
## Lane patch 0008 traces at most this many TLAS instances (items x traced surfaces) from MultiMeshes per frame.
const MAX_MULTIMESH_INSTANCES := 4096
## Engine rules: a TRACED_ONLY node or batch whose bounds (per item for a batch) are lower than this lies flat on the
## ground (a decal, a mark, a paving piece) and is refused.
const FLAT_M := 0.03
## Engine rules: names of ground overlays, contact decals and water, refused as TRACED_ONLY (path below the field).
const GROUND_OVERLAY := "(?i)shadow|decal|contact|overlay|marking|stripe|puddle|pool|terrain|ground|road|runway|taxiway|apron|soil|collar|lake|water"
## VQ-RT-M1b: lane patch 0015's setter of a caster's coverage.
const COVERAGE_METHOD := &"instance_set_openrc_rt_caster_coverage"
## Set by ImportedVegetation.build on every batch it makes.
const VEGETATION_META := "_imported_vegetation_tree_wind_enabled"
## The club hedge's clump quads (scenery/club_hedge.gd): fixed world-space quads, cut at HEDGE_THRESHOLD.
const HEDGE_SHADER := "res://scenery/club_hedge.gdshader"
const HEDGE_THRESHOLD := 0.35
const HEDGE_TEXTURE := &"clumps"
const HEDGE_PREFIX := "ImportedHedge_"
## Camera-facing vegetation cards: distant treeline, imported hedge 4-view, woodland edge cards.
const IMPOSTOR_SHADERS: Array[String] = ["res://render/treeline.gdshader",
	"res://assets/landscape/vegetation/impostors/bush_common_4view.gdshader", "res://scenery/woodland_cards.gdshader",
	"res://scenery/woodland_shrub_cards.gdshader"]
## Vegetation bounds must lie wholly within this horizontal distance of the observer: the 3D front trees stand up to
## 600 m from the pilot (render/treeline.gd DETAIL_MAX_RADIUS_M) and their 256 m cell batches reach a little beyond.
const VEGETATION_REACH_M := 700.0
## The reach traced by default. Measured on the RTX 3060 Ti at 1080p (VQ-RT-M1 record): trees within 300 m add 0.1 ms to
## a flight frame and the whole 700 m adds 0.5 ms (1.1 ms at p95), for shadows too far away to read.
const VEGETATION_REACH_DEFAULT_M := 300.0
## Vegetation budget, nearest first: TLAS instances (items x traced surfaces) and instanced triangles (items x triangles
## per item, the traversal work); the engine's MultiMesh cap (MAX_MULTIMESH_INSTANCES) still bounds every batch. Club:
## see docs/plans/optional-ray-tracing.md §6.0 M1b.
const MAX_VEGETATION_INSTANCES := 1024
const MAX_VEGETATION_TRIANGLES := 4_000_000
## Vegetation meshes (the hedge's quads and twigs), nearest first.
const MAX_VEGETATION_NODES := 64

## VQ-RT-M1b switch, default on: trees and hedges may join the engine-owned scene (with `world_casters`). Off, the
## collection is exactly that of VQ-RT-M1a. Developer-only; set before the controller prepares the static world.
static var vegetation_casters := true
## Reach in use for tree batches, at most VEGETATION_REACH_M (hedge meshes keep the full reach); a developer argument
## changes it for measurements. Set with the switch.
static var vegetation_reach_limit_m := VEGETATION_REACH_DEFAULT_M
## Test override of coverage_supported(): null asks the running engine.
static var coverage_api: Variant = null

static var _vertex_write: RegEx = null
static var _vegetation: RegEx = null
static var _include: RegEx = null
static var _comments: RegEx = null
static var _unshaded: RegEx = null
static var _overlay: RegEx = null


## Main thread, once per flight. Returns {candidates: [{node, ownership, source}], refused: [{node, path, reason}],
## sources: [Node3D]} where `sources` are the projector sources whose cue the controller hides while it owns them.
## With `allow_multimesh` it also returns {multimesh: [{node, ownership, path, items, surfaces, triangles_per_item,
## bounds}], multimesh_refused: [...]} (collect_batches), and MultiMesh nodes leave the mesh path's refusals.
## `engine_rules`: the engine-owned scene's rules (TRACED_ONLY, far cut-off ranges; see the header).
## `whole_field` (engine rules only): the whole-field facts of the header are recorded for `prepare`; without it the
## result is exactly as before.
static func collect(field: Node3D, allow_multimesh: bool = false, engine_rules: bool = false,
		whole_field: bool = false) -> Dictionary:
	var result := {"candidates": [], "refused": [], "sources": []}
	if field == null or not is_instance_valid(field):
		return result
	var whole := whole_field and engine_rules
	if whole:
		result.whole_field = true
		result.people_sources = []
	var policy: Node = field.get_meta(POLICY_META) if field.has_meta(POLICY_META) else null
	var natives: Array = policy.call("native_casters") if is_instance_valid(policy) and policy.has_method("native_casters") else []
	var wind: Array = field.get_meta("wind_cues", [])
	var visited := {}
	var shader_cache := {}
	var manager := field.get_node_or_null(MANAGER)
	if manager != null:
		for projector: Node in manager.get("projectors"):
			var source := projector.get("source") as Node3D
			if not is_instance_valid(source) or visited.has(source):
				continue
			visited[source] = true
			_collect_source(field, source, int(projector.get_meta("population_triangles", 0)) > 0, natives, wind,
				visited, shader_cache, result, engine_rules, whole)
	# Native casters outside every projector (pit shelters, people batches).
	for caster: Variant in natives:
		if not is_instance_valid(caster) or visited.has(caster):
			continue
		visited[caster] = true
		if not caster is MeshInstance3D:
			if not (allow_multimesh and caster is MultiMeshInstance3D): # judged by collect_batches instead
				_refuse(result, field, caster, "multimesh" if caster is MultiMeshInstance3D else "not_a_mesh")
			continue
		var reason := animated_reason(caster, field, wind)
		if reason.is_empty():
			reason = admission_reason(caster, false, shader_cache, engine_rules)
		if reason.is_empty():
			var candidate := {"node": caster, "ownership": Ownership.EXCLUSIVE, "source": null}
			if whole:
				candidate.whole_field = not hull_shown(caster, field)
			result.candidates.append(candidate)
		else:
			_refuse(result, field, caster, reason)
	# Anything else under Scenery that casts natively in every technique.
	var scenery := field.get_node_or_null(SCENERY)
	if scenery != null:
		_walk_scenery(field, scenery, wind, visited, shader_cache, result, allow_multimesh, engine_rules)
		if vegetation_rules(engine_rules):
			_collect_hedges(field, scenery, wind, visited, result)
	if allow_multimesh:
		collect_batches(field, natives, wind, shader_cache, result, engine_rules, whole)
	return result


## Whole field: whether the sun-following contact hull of a field-policy caster outside every projector is drawn while
## the projected cues are shown. Only a pit shelter is known (scenery.gd names it after its hull's damage id and
## draws the hull in its cell's `shadows_` mesh, which a projected cell cue replaces); anything else counts as drawn.
static func hull_shown(node: Node, field: Node) -> bool:
	var scenery := field.get_node_or_null(SCENERY) if field != null else null
	var node_name := str(node.name)
	if scenery == null or node.get_parent() != scenery or not node_name.begins_with("PitShelter_") \
			or not scenery.has_meta("directional_shadow_groups"):
		return true
	var manager := field.get_node_or_null(MANAGER)
	var groups: Dictionary = scenery.get_meta("directional_shadow_groups")
	for key: Variant in groups:
		for source: Variant in groups[key]:
			if not source is Dictionary \
					or "PitShelter_" + str((source as Dictionary).get("damage_id", "")).replace(":", "_") != node_name:
				continue
			if not key is Vector2i:
				return true
			var plane := scenery.get_node_or_null("shadows_%d_%d" % [(key as Vector2i).x, (key as Vector2i).y])
			if plane == null:
				return false
			# Replaced for good only by a cell cue (FieldProjectedShadows.attach hides it when it admits the cell).
			var cell := scenery.get_node_or_null("cell_%d_%d" % [(key as Vector2i).x, (key as Vector2i).y])
			if manager == null or cell == null:
				return true
			for projector: Node in manager.get("projectors"):
				if is_instance_valid(projector) and projector.get("source") == cell:
					return false
			return true
	return false # no hull was built for it


## One projector source: SHARED when every mesh its cue draws is admitted and it draws no people, EXCLUSIVE otherwise.
## `whole`: the meshes of a cue that only people keep from being hidden carry `cue_source` (resolve_whole_field).
static func _collect_source(field: Node3D, source: Node3D, carries_people: bool, natives: Array, wind: Array,
		visited: Dictionary, shader_cache: Dictionary, result: Dictionary, engine_rules: bool = false,
		whole: bool = false) -> void:
	# VQ-RT-S9: under the whole field a windsock's rigid hardware is traced (the basket turns by its node transform,
	# which the engine follows every frame), and its sock, which the shader deforms, is stood in for by rigid motion
	# proxies (motion_proxies.gd); the cue can then be hidden once all of them are traced.
	var windsock := whole and engine_rules and source.has_meta(WINDSOCK_META)
	var animated := "" if windsock else animated_reason(source, field, wind)
	var entries := Projected.mesh_entries(source, false)
	var reasons: Array[String] = []
	var meshes_traceable := animated.is_empty()
	var suppressible := not carries_people and animated.is_empty()
	for entry: Dictionary in entries:
		var mesh := entry.instance as MeshInstance3D
		visited[mesh] = true
		var reason := animated
		if reason.is_empty() and not windsock:
			reason = animated_reason(mesh, field, wind)
		if reason.is_empty():
			reason = admission_reason(mesh, false, shader_cache, engine_rules)
		if windsock and reason == "vertex_displacement":
			reasons.append(MOTION_PROXY_REASON) # the sock: its proxies cast instead, so the cue stays suppressible
			continue
		if reason.is_empty() and not natives.has(mesh):
			reason = "not_a_native_caster"
		if reason.is_empty() and dropped_surfaces(mesh) > 0 and projects_above(mesh, entry.to_model):
			reason = "cue_draws_blended_surface"
		reasons.append(reason)
		if not reason.is_empty() and projects_above(mesh, entry.to_model):
			suppressible = false
			meshes_traceable = false
	# Whole field: only the people keep this cue; with the people traced as well it can be hidden (lane patch 0015
	# traces their alpha-cut surfaces solid).
	var people_cue := whole and carries_people and meshes_traceable and not entries.is_empty() and coverage_supported()
	for index in entries.size():
		var mesh := entries[index].instance as MeshInstance3D
		if not reasons[index].is_empty():
			_refuse(result, field, mesh, reasons[index])
		else:
			var candidate := {"node": mesh, "ownership": Ownership.SHARED if suppressible else Ownership.EXCLUSIVE,
				"source": source if suppressible else null}
			if people_cue:
				candidate.cue_source = source
			result.candidates.append(candidate)
	if suppressible and not entries.is_empty():
		result.sources.append(source)
	if people_cue:
		(result.people_sources as Array).append(source)


static func _walk_scenery(field: Node3D, node: Node, wind: Array, visited: Dictionary, shader_cache: Dictionary,
		result: Dictionary, allow_multimesh: bool = false, engine_rules: bool = false) -> void:
	for child: Node in node.get_children():
		if node.get_parent() == field and node.name == SCENERY:
			var child_name := str(child.name)
			if child_name in SCENERY_SKIP or SCENERY_SKIP_PREFIXES.any(func(p: String) -> bool: return child_name.begins_with(p)):
				continue
		if child is MeshInstance3D and not visited.has(child):
			var mesh := child as MeshInstance3D
			var reason := admission_reason(mesh, true, shader_cache, engine_rules)
			var ownership := Ownership.SHARED
			if reason == "cast_shadow_off" and engine_rules:
				# Engine rules: off for cost only, so traced without a native shadow (TRACED_ONLY), if nothing else refuses.
				reason = admission_reason(mesh, false, shader_cache, true)
				if reason.is_empty():
					reason = ground_reason(mesh, field)
				ownership = Ownership.TRACED_ONLY
			if reason.is_empty():
				reason = animated_reason(mesh, field, wind)
			if reason.is_empty():
				result.candidates.append({"node": mesh, "ownership": ownership, "source": null})
			else:
				_refuse(result, field, mesh, reason)
		elif child is MultiMeshInstance3D and not visited.has(child) and not allow_multimesh \
				and (child as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			_refuse(result, field, child, "multimesh")
		_walk_scenery(field, child, wind, visited, shader_cache, result, allow_multimesh, engine_rules)


## VQ-RT-M1b: whether vegetation may join: engine rules, the `vegetation_casters` switch and the coverage API.
static func vegetation_rules(engine_rules: bool) -> bool:
	return engine_rules and vegetation_casters and coverage_supported()


## Whether the running engine (or the test override `coverage_api`) sets coverage marks (lane patch 0015).
static func coverage_supported() -> bool:
	return bool(coverage_api) if coverage_api != null else RenderingServer.has_method(COVERAGE_METHOD)


## VQ-RT-M1b: the meshes of the Scenery's hedges (HEDGE_PREFIX children, which the walk skips): admitted ones are
## TRACED_ONLY (SHARED if one casts natively; no hedge has a projected cue or contact hull) and carry `vegetation`.
static func _collect_hedges(field: Node3D, scenery: Node, wind: Array, visited: Dictionary, result: Dictionary) -> void:
	for hedge: Node in scenery.get_children():
		if not str(hedge.name).begins_with(HEDGE_PREFIX):
			continue
		for node: Node in hedge.find_children("*", "MeshInstance3D", true, false):
			if visited.has(node):
				continue
			visited[node] = true
			var mesh := node as MeshInstance3D
			var reason := vegetation_mesh_reason(mesh, field, wind)
			if not reason.is_empty():
				_refuse(result, field, mesh, reason)
				continue
			var ownership := Ownership.TRACED_ONLY if mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
				else Ownership.SHARED
			coverage_mark(mesh) # measured now, at flight load, so the mark (engine_scene.gd) finds it cached
			result.candidates.append({"node": mesh, "ownership": ownership, "source": null, "vegetation": true})


## VQ-RT-M1b: why a hedge mesh is not traced, or "". Its surfaces must be drawn with the hedge's own materials
## (vegetation_material_reason); a far cut-off range is allowed (the twigs), a LOD set is not.
static func vegetation_mesh_reason(node: MeshInstance3D, field: Node, wind: Array = []) -> String:
	if node.mesh == null or node.mesh.get_surface_count() == 0:
		return "no_mesh"
	if not node.is_visible_in_tree():
		return "hidden"
	var range_refusal := range_reason(node, true)
	if not range_refusal.is_empty():
		return range_refusal
	if node.transparency > 0.0:
		return "transparency"
	if node.material_overlay != null:
		return "material_overlay"
	var casting := 0
	for surface in node.mesh.get_surface_count():
		if node.mesh is ArrayMesh and (node.mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		match vegetation_material_reason(node.get_active_material(surface)):
			"", "foliage":
				casting += 1
			"blended":
				continue
			"impostor":
				return "vegetation_impostor"
			_:
				return "vegetation_material"
	if casting == 0:
		return "no_casting_surface"
	return animated_reason(node, field, wind)


## VQ-RT-M1b, the vegetation allow-rule per surface material: "" (solid: bark, an opaque material), "foliage" (an
## alpha cut the engine traces with a coverage: an alpha-scissor or hash BaseMaterial3D, the hedge's clump shader, a
## tree-wind shader with `use_alpha_scissor`), "blended" (casts nothing, left out), "impostor" (a camera-facing card)
## or the refusal (any other shader or material).
static func vegetation_material_reason(material: Material) -> String:
	if material == null:
		return ""
	if material.next_pass != null:
		return "next_pass"
	if material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		if base.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			return "impostor"
		if base.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			return "unshaded"
		match base.transparency:
			BaseMaterial3D.TRANSPARENCY_ALPHA:
				return "blended"
			BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
				return "foliage"
		return ""
	if material is ShaderMaterial:
		var shader := (material as ShaderMaterial).shader
		if shader == null:
			return "shader_missing"
		var path := shader.resource_path
		if path == HEDGE_SHADER:
			return "foliage"
		if IMPOSTOR_SHADERS.has(path):
			return "impostor"
		if ImportedVegetation.TREE_WIND_SHADER_PATHS.values().has(path):
			return "foliage" if bool(_shader_value(material as ShaderMaterial, &"use_alpha_scissor", false)) else ""
		return "shader"
	return "material_class:" + material.get_class()


## VQ-RT-M1b: why the vegetation batch `batch` (vegetation by name, builder or card shader) is not a tree the engine
## may trace, or "": camera-facing cards are `multimesh_vegetation_impostor`; a batch the vegetation builder did not
## make, or made for a catalog asset whose role is not "tree", is `multimesh_vegetation_ground_cover`. Its surfaces
## are judged later (batch_surface_reason with `tree`).
static func vegetation_class_reason(batch: MultiMeshInstance3D) -> String:
	var mesh: Mesh = batch.multimesh.mesh if batch.multimesh != null else null
	for surface in (mesh.get_surface_count() if mesh != null else 0):
		var material: Material = batch.material_override if batch.material_override != null else mesh.surface_get_material(surface)
		if vegetation_material_reason(material) == "impostor":
			return "multimesh_vegetation_impostor"
	if not batch.has_meta(VEGETATION_META):
		return "multimesh_vegetation_ground_cover"
	var asset := ImportedVegetation.get_asset(vegetation_asset(batch))
	return "" if str(asset.get("role", "")) == "tree" else "multimesh_vegetation_ground_cover"


## The catalog asset of a batch ImportedVegetation.build made ("<asset>_Part_<nn>[_Cell_<x>_<z>]"), or "".
static func vegetation_asset(batch: Node) -> String:
	var name := str(batch.name)
	var part := name.rfind("_Part_")
	return name.substr(0, part) if part > 0 else ""


## Whether `node` is a vegetation caster of the allow-rule's builders: a batch ImportedVegetation.build made or a mesh
## under a Scenery hedge.
static func is_vegetation(node: Node) -> bool:
	if node is MultiMeshInstance3D:
		return node.has_meta(VEGETATION_META)
	var walk := node.get_parent()
	while walk != null:
		if str(walk.name).begins_with(HEDGE_PREFIX):
			return true
		walk = walk.get_parent()
	return false


## VQ-RT-M1b: the coverage mark engine_scene.gd sets on a marked caster, or {} for none: {coverage, cells} and, for
## vegetation, {textures (measured names), fallback (a texture could not be read)}. People batches are solid
## (coverage 1, one cell: their alpha cut removes little). A vegetation caster (is_vegetation) takes the mean coverage
## of its foliage surfaces weighted by triangles, and the finest cell count among them (FoliageCoverage.cells_for_edge of
## the median triangle edge at the items' scale); one without foliage surfaces gets no mark (opaque). Cached measures.
static func coverage_mark(node: GeometryInstance3D) -> Dictionary:
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = (node as MeshInstance3D).mesh
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
		mesh = (node as MultiMeshInstance3D).multimesh.mesh
	if mesh == null:
		return {}
	if node is MultiMeshInstance3D and is_person(node as MultiMeshInstance3D):
		return {"coverage": 1.0, "cells": 1}
	if not is_vegetation(node):
		return {}
	var weighted := 0.0
	var triangles := 0
	var cells := 0
	var textures: Array[String] = []
	var fallback := false
	var scale := vegetation_scale(node)
	for surface in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var material: Material = (node as MeshInstance3D).get_active_material(surface) if node is MeshInstance3D \
			else (node.material_override if node.material_override != null else mesh.surface_get_material(surface))
		var cut := foliage_cut(material)
		if cut.is_empty():
			continue
		var measured := FoliageCoverage.texture_coverage(cut.texture, float(cut.threshold), float(cut.alpha_scale),
			bool(cut.hashed))
		var count := surface_triangles(mesh, surface)
		weighted += float(measured.coverage) * count
		triangles += count
		cells = maxi(cells, FoliageCoverage.cells_for_edge(FoliageCoverage.median_edge(mesh, surface) * scale))
		textures.append(str(measured.name).get_file())
		fallback = fallback or bool(measured.fallback)
	if triangles == 0:
		return {}
	return {"coverage": weighted / triangles, "cells": cells, "textures": textures, "fallback": fallback}


## The alpha cut of a foliage material (vegetation_material_reason "foliage"): {texture (or null), threshold,
## alpha_scale, hashed}, or {} for a material that does not cut.
static func foliage_cut(material: Material) -> Dictionary:
	if vegetation_material_reason(material) != "foliage":
		return {}
	if material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		return {"texture": base.albedo_texture, "threshold": base.alpha_scissor_threshold, "alpha_scale": base.albedo_color.a,
			"hashed": base.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH}
	var shader_material := material as ShaderMaterial
	if shader_material.shader.resource_path == HEDGE_SHADER:
		return {"texture": _shader_value(shader_material, HEDGE_TEXTURE) as Texture2D, "threshold": HEDGE_THRESHOLD,
			"alpha_scale": 1.0, "hashed": false}
	# A tree-wind shader: albedo_color.a times the texture's alpha, discarded below alpha_scissor_threshold.
	var tint: Variant = _shader_value(shader_material, &"albedo_color", Color.WHITE)
	var textured := bool(_shader_value(shader_material, &"use_albedo_texture", false))
	return {"texture": _shader_value(shader_material, &"albedo_texture") as Texture2D if textured else null,
		"threshold": float(_shader_value(shader_material, &"alpha_scissor_threshold", 0.5)),
		"alpha_scale": (tint as Color).a if tint is Color else 1.0, "hashed": false}


## A shader parameter of `material`, else its shader's default, else `fallback`.
static func _shader_value(material: ShaderMaterial, parameter: StringName, fallback: Variant = null) -> Variant:
	var value: Variant = material.get_shader_parameter(parameter)
	if value == null:
		value = RenderingServer.shader_get_parameter_default(material.shader.get_rid(), parameter)
	return value if value != null else fallback


## The scale from mesh units to metres of a vegetation caster's items: a mesh's world scale; for a builder batch the
## mean scale of its asset's placements in the builder's records (the batch's own items cannot be read back), times
## the batch's world scale.
static func vegetation_scale(node: GeometryInstance3D) -> float:
	var own := node.global_transform.basis.get_scale() if node.is_inside_tree() else node.transform.basis.get_scale()
	var world := (absf(own.x) + absf(own.y) + absf(own.z)) / 3.0
	if not node is MultiMeshInstance3D:
		return world
	var root := node.get_parent()
	var asset := vegetation_asset(node)
	var total := 0.0
	var count := 0
	if root != null and root.has_meta("_imported_vegetation_state"):
		for record: Dictionary in (root.get_meta("_imported_vegetation_state") as Dictionary).get("bounds", []):
			if str(record.get("asset_id", "")) == asset and record.get("transform") is Transform3D:
				var scale := (record.transform as Transform3D).basis.get_scale()
				total += (absf(scale.x) + absf(scale.y) + absf(scale.z)) / 3.0
				count += 1
	return world * (total / count if count > 0 else 1.0)


## VQ-RT-M1b: a natively casting tree batch whose items the scenery also draws a sun-following contact hull for (in
## the shared `shadows_` cell meshes, scenery.gd SHADOW_RANGE_M), so tracing it while that hull shows would shadow the
## tree twice. Conservative: true when the builder's or the scenery's records are missing.
static func vegetation_hull_drawn(batch: MultiMeshInstance3D, field: Node) -> bool:
	var scenery := field.get_node_or_null(SCENERY) if field != null else null
	var root := batch.get_parent()
	if scenery == null or root == null or not root.has_meta("_imported_vegetation_state") \
			or not scenery.has_meta("directional_shadow_groups"):
		return true
	var hulls := {}
	for sources: Variant in (scenery.get_meta("directional_shadow_groups") as Dictionary).values():
		for source: Variant in sources:
			if source is Dictionary and not str((source as Dictionary).get("damage_id", "")).is_empty():
				hulls[str(source.damage_id)] = true
	var damage: Dictionary = (root.get_meta("_imported_vegetation_state") as Dictionary).get("damage", {})
	var identified := 0
	for id: String in damage:
		for item: Dictionary in damage[id]:
			if item.get("multimesh") == batch.multimesh:
				identified += 1
				if hulls.has(id):
					return true
	# An item without a damage id has no record to look its hull up by.
	return identified < batch_items(batch.multimesh)


## Why `node` is not a static world caster, or "" when its geometry may be traced. `require_cast`: the mesh must cast
## natively now (cast_shadow not Off); field-policy casters are judged by material only. `engine_rules`: a far
## cut-off visibility range is allowed (range_reason).
static func admission_reason(node: MeshInstance3D, require_cast: bool = true, shader_cache: Dictionary = {},
		engine_rules: bool = false) -> String:
	if require_cast and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return "cast_shadow_off"
	if node.mesh == null or node.mesh.get_surface_count() == 0:
		return "no_mesh"
	if not (node.is_visible_in_tree() if node.is_inside_tree() else node.visible):
		return "hidden"
	var range_refusal := range_reason(node, engine_rules)
	if not range_refusal.is_empty():
		return range_refusal
	if node.transparency > 0.0:
		return "transparency" # faded instances cast dithered shadows natively
	if node.material_overlay != null:
		return "material_overlay"
	var casting := 0
	var blended := 0
	for surface in node.mesh.get_surface_count():
		if node.mesh is ArrayMesh and (node.mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var reason := surface_reason(node, surface, shader_cache)
		if reason == "blended":
			blended += 1
			continue
		if not reason.is_empty():
			return reason
		casting += 1
	return "" if casting > 0 else ("blended" if blended > 0 else "no_casting_surface")


## Why the visibility range of `node` keeps it out, or "". Script rules: any range (the shadow maps drop it with
## distance; a traced copy would not). Engine rules: only a LOD set — a range that begins above zero, a sibling whose
## range does (the complementary level), or a visibility parent; a lone far cut-off is traced beyond it.
static func range_reason(node: GeometryInstance3D, engine_rules: bool = false) -> String:
	if not engine_rules:
		return "visibility_range" if node.visibility_range_begin > 0.0 or node.visibility_range_end > 0.0 else ""
	if node.visibility_range_begin > 0.0 or not node.visibility_parent.is_empty():
		return "visibility_range_lod"
	if node.visibility_range_end > 0.0 and node.get_parent() != null:
		for sibling: Node in node.get_parent().get_children():
			if sibling != node and sibling is GeometryInstance3D and (sibling as GeometryInstance3D).visibility_range_begin > 0.0:
				return "visibility_range_lod"
	return ""


## Engine rules, TRACED_ONLY meshes: "flat" when the world bounds are lower than FLAT_M, "ground_overlay" for a decal,
## mark, paving or water name in its path below `field`, else "".
static func ground_reason(node: MeshInstance3D, field: Node) -> String:
	var box: AABB = node.global_transform * node.mesh.get_aabb() if node.is_inside_tree() else node.mesh.get_aabb()
	if box.size.y < FLAT_M:
		return "flat"
	return "ground_overlay" if overlay_name(node, field) else ""


## Whether the name of `node` or of an ancestor below `field` names a ground overlay.
static func overlay_name(node: Node, field: Node) -> bool:
	if _overlay == null:
		_overlay = RegEx.create_from_string(GROUND_OVERLAY)
	var walk: Node = node
	while walk != null and walk != field:
		if _overlay.search(str(walk.name)) != null:
			return true
		walk = walk.get_parent()
	return false


## "" when the surface casts solid, "blended" when it casts nothing natively (dropped from the traced geometry), or
## the reason that keeps the whole mesh in the shadow maps.
static func surface_reason(node: MeshInstance3D, surface: int, shader_cache: Dictionary = {}) -> String:
	return material_reason(node.get_active_material(surface), shader_cache)


## surface_reason for a surface drawn with `material` (null: Godot's opaque default).
static func material_reason(material: Material, shader_cache: Dictionary = {}) -> String:
	if material == null:
		return "" # Godot's default material is opaque.
	if material.next_pass != null:
		return "next_pass"
	if material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		if base.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			return "unshaded"
		if base.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			return "billboard"
		match base.transparency:
			BaseMaterial3D.TRANSPARENCY_ALPHA:
				return "blended"
			BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR, BaseMaterial3D.TRANSPARENCY_ALPHA_HASH:
				return "alpha_tested"
		return ""
	if material is ShaderMaterial:
		var shader := (material as ShaderMaterial).shader
		if shader == null:
			return "shader_missing"
		if Projected._shader_blends(shader):
			return "blended"
		var code := shader_code(shader, shader_cache)
		if "ALPHA_SCISSOR_THRESHOLD" in code or "ALPHA_HASH_SCALE" in code:
			return "alpha_tested"
		if displaces_vertices(code):
			return "vertex_displacement"
		if _unshaded_mode().search(code) != null:
			return "unshaded"
		return ""
	return "material_class:" + material.get_class()


## Surfaces of `node` that cast nothing natively and are left out of the traced geometry.
static func dropped_surfaces(node: MeshInstance3D) -> int:
	var dropped := 0
	for surface in node.mesh.get_surface_count():
		if surface_reason(node, surface) == "blended":
			dropped += 1
	return dropped


## Whether the mesh puts a triangle above the projected cue's cut-off height in its source's frame.
static func projects_above(node: MeshInstance3D, to_source: Transform3D) -> bool:
	var faces: PackedVector3Array = to_source * node.mesh.get_faces()
	for first in range(0, faces.size() - 2, 3):
		if maxf(faces[first].y, maxf(faces[first + 1].y, faces[first + 2].y)) > PROJECTOR_MIN_HEIGHT_M:
			return true
	return false


## Shader source with comments removed and `#include` files inlined (four levels), cached per shader.
static func shader_code(shader: Shader, cache: Dictionary = {}) -> String:
	var key := shader.get_instance_id()
	if cache.has(key):
		return cache[key]
	var code := _inline(shader.code, 0)
	cache[key] = code
	return code


static func _inline(source: String, depth: int) -> String:
	if _comments == null:
		_comments = RegEx.create_from_string("(?s)/\\*.*?\\*/|//[^\\n]*")
		# Read before comments are removed: an include path ("res://...") contains "//".
		_include = RegEx.create_from_string("(?m)^\\s*#include\\s+\"([^\"]+)\"")
	var code := _comments.sub(source, " ", true)
	if depth >= 4:
		return code
	for found: RegExMatch in _include.search_all(source):
		var included := load(found.get_string(1)) as ShaderInclude if ResourceLoader.exists(found.get_string(1)) else null
		code += "\n" + (_inline(included.code, depth + 1) if included != null else "")
	return code


## A spatial shader moves geometry when it writes VERTEX, POSITION or MODELVIEW_MATRIX (only vertex() may). The
## traced copy would then stand where the raster mesh is not, so such a surface stays with the shadow maps.
static func displaces_vertices(code: String) -> bool:
	if _vertex_write == null:
		_vertex_write = RegEx.create_from_string(
			"\\b(VERTEX|POSITION|MODELVIEW_MATRIX)\\b\\s*(\\.\\s*[xyzw]+\\s*)?(\\[[^\\]]*\\]\\s*)?[-+*/]?=(?!=)")
	return _vertex_write.search(code) != null


static func _unshaded_mode() -> RegEx:
	if _unshaded == null:
		_unshaded = RegEx.create_from_string("\\brender_mode\\b[^;]*\\bunshaded\\b")
	return _unshaded


## Why `node` may move during the flight, or "". Checks every ancestor below the field: the windsock's motion tag,
## the field's wind cues (windsock, flags), animation players and scripts that run every frame. Conservative.
static func animated_reason(node: Node, field: Node, wind: Array = []) -> String:
	var walk: Node = node
	while walk != null and walk != field:
		if walk.has_meta("windsock_motion"):
			return "animated:windsock"
		if wind.has(walk):
			return "animated:wind_cue"
		for child: Node in walk.get_children():
			if child is AnimationMixer:
				return "animated:animation_player"
		if walk.get_script() != null and (walk.has_method("_process") or walk.has_method("_physics_process")):
			return "animated:script"
		walk = walk.get_parent()
	return ""


static func _refuse(result: Dictionary, field: Node, node: Node, reason: String) -> void:
	result.refused.append(_refusal(field, node, reason))


static func _refusal(field: Node, node: Node, reason: String) -> Dictionary:
	return {"node": node, "path": str(field.get_path_to(node)) if field.is_ancestor_of(node) else str(node.name),
		"reason": reason}


## VQ-RT-E4 stage 2, main thread, once per flight: judges every MultiMesh batch under `field`, the prop owners' first
## (so their verdicts lead the refusal examples). Adds result.multimesh (admitted, see `collect`) and
## result.multimesh_refused. `natives`: the field policy's native casters (judged by material only, EXCLUSIVE).
## `engine_rules`: people batches may join (VQ-RT-M1a: TRACED_ONLY, `cue_drawn` when a projected cue may draw an item).
## `whole` (whole field): the policy's native people batches join as `auto_only` people; people entries list the cues
## that may draw them (`cue_sources`) and every exclusive entry says whether it may be traced beside the cues.
static func collect_batches(field: Node3D, natives: Array, wind: Array, shader_cache: Dictionary, result: Dictionary,
		engine_rules: bool = false, whole: bool = false) -> void:
	result.multimesh = []
	result.multimesh_refused = []
	var owner_of := {}
	var ordered: Array[Node] = []
	var scenery := field.get_node_or_null(SCENERY)
	if scenery != null:
		for owner_name: String in MULTIMESH_OWNERS:
			var owner := scenery.get_node_or_null(owner_name)
			if owner == null:
				continue
			for node: Node in owner.find_children("*", "MultiMeshInstance3D", true, false):
				owner_of[node] = owner_name
				ordered.append(node)
	for node: Node in field.find_children("*", "MultiMeshInstance3D", true, false):
		if not owner_of.has(node):
			owner_of[node] = ""
			ordered.append(node)
	for node: Node in ordered:
		var batch := node as MultiMeshInstance3D
		var native := natives.has(batch)
		var owner_name := str(owner_of[batch])
		var reason := batch_reason(batch, field, owner_name, wind, native, shader_cache, engine_rules, whole)
		var bounds := AABB()
		if reason.is_empty():
			bounds = batch_bounds(batch)
			if bounds.size == Vector3.ZERO:
				reason = "multimesh_no_bounds"
		if not reason.is_empty():
			(result.multimesh_refused as Array).append(_refusal(field, batch, reason))
			continue
		# Cast Off (and not a policy caster): its native shadow is off for cost, so it is traced only (engine rules).
		var ownership := Ownership.SHARED
		var person := engine_rules and is_person(batch) # admitted by batch_reason, so never native
		var tree := vegetation_rules(engine_rules) and not person and is_vegetation(batch) # admitted: a tree
		var casts := batch.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var decal_only := false
		if person:
			ownership = Ownership.TRACED_ONLY # nothing to own: no shadow-map shadow, and the contact patch stays
		elif native or (casts and MULTIMESH_DECAL_OWNERS.has(owner_name)) or (tree and casts and vegetation_hull_drawn(batch, field)):
			ownership = Ownership.EXCLUSIVE
			decal_only = not native and not tree # its other cue is a contact decal, which stays (as under traced-only props)
		elif not casts:
			ownership = Ownership.TRACED_ONLY
		var casting := batch_casting(batch, shader_cache, person, tree)
		var entry := {"node": batch, "ownership": ownership,
			"path": str(field.get_path_to(batch)), "items": batch_items(batch.multimesh),
			"surfaces": int(casting.surfaces), "triangles_per_item": int(casting.triangles), "bounds": bounds,
			"people": person, "cue_drawn": person and people_cue_drawn(batch, field), "vegetation": tree}
		if whole:
			# A native people batch casts in the shadow maps under Native: it is marked only while the cues are shown.
			entry.auto_only = person and native
			entry.cue_sources = people_cue_sources(batch, field) if bool(entry.cue_drawn) else []
			entry.whole_field = decal_only
		if tree:
			# Measured here, at flight load, so the mark (engine_scene.gd) finds it cached.
			var mark := coverage_mark(batch)
			entry.coverage = float(mark.get("coverage", 1.0))
			entry.cells = int(mark.get("cells", 1))
		(result.multimesh as Array).append(entry)


## Why the MultiMesh `batch` (under the prop owner `owner`, "" for none) is not traced, or "". Class first (people,
## vegetation, birds, other owners, animation), then the mesh rules of `admission_reason` under engine rules, with
## `multimesh_` reasons: cast_shadow Off does not refuse (TRACED_ONLY), a far cut-off range does not, a LOD set does,
## flat items (mesh bounds x item scale lower than FLAT_M) and ground-overlay names do. People (VQ-RT-M1a) only under
## `engine_rules`, never as a field-policy native caster, with the people's shader exempt from the alpha-test and
## vertex-motion refusals (every other material still refuses).
## `whole` (whole field): a field-policy native people batch is not refused (collect_batches lists it `auto_only`).
static func batch_reason(batch: MultiMeshInstance3D, field: Node, owner: String = "", wind: Array = [],
		native: bool = false, shader_cache: Dictionary = {}, engine_rules: bool = false, whole: bool = false) -> String:
	var path := str(field.get_path_to(batch)) if field != null and field.is_ancestor_of(batch) else str(batch.name)
	if _vegetation == null:
		_vegetation = RegEx.create_from_string("(?i)vegetation|botanical|woodland|hedge|meadow|tree|grass|clover|flower"
			+ "|fern|shrub|bush|reed|lily|nymphaea|plant|corn|wheat|foliage")
	var person := false
	var tree := false
	if owner.is_empty():
		if _under(batch, field, "Birds"):
			return "multimesh_birds"
		if _vegetation.search(path) == null and not batch.has_meta(VEGETATION_META):
			return "multimesh_owner"
	else:
		person = is_person(batch)
		if person and (not engine_rules or owner != "Population"):
			return "multimesh_population"
		if person and native and not (whole and coverage_supported()):
			return "multimesh_population_native" # casts with its real alpha cut in the shadow maps under Native
	if not person and (_vegetation.search(path) != null or batch.has_meta(VEGETATION_META)):
		# VQ-RT-M1b: trees by the allow-rule only; every other plant, and every plant without the rule, stays out.
		if not vegetation_rules(engine_rules):
			return "multimesh_vegetation"
		var plant := vegetation_class_reason(batch)
		if not plant.is_empty():
			return plant
		tree = true
	var animated := animated_reason(batch, field, wind)
	if not animated.is_empty():
		return "multimesh_" + animated
	if overlay_name(batch, field):
		return "multimesh_ground_overlay"
	if not batch.is_inside_tree():
		return "multimesh_not_in_tree"
	if not batch.is_visible_in_tree():
		return "multimesh_hidden"
	var multimesh := batch.multimesh
	if multimesh == null or multimesh.mesh == null or multimesh.mesh.get_surface_count() == 0:
		return "multimesh_no_mesh"
	if multimesh.transform_format != MultiMesh.TRANSFORM_3D:
		return "multimesh_2d" # the engine refuses 2D transforms (skipped_multimesh)
	if batch_items(multimesh) <= 0:
		return "multimesh_empty"
	var range_refusal := range_reason(batch, true)
	if not range_refusal.is_empty():
		return "multimesh_" + range_refusal
	if multimesh.mesh.get_aabb().size.y * batch.global_transform.basis.get_scale().y < FLAT_M:
		return "multimesh_flat"
	if batch.transparency > 0.0:
		return "multimesh_transparency"
	if batch.material_overlay != null:
		return "multimesh_overlay"
	return batch_surface_reason(batch, shader_cache, person, tree)


## The surface rules for every triangle surface of the batch's mesh: blended surfaces are left out (the engine skips
## them), any other refusal (alpha test, vertex motion, unshaded, ...) refuses the batch; at least one must cast.
## `people`: surfaces drawn with the people's shader cast solid (people_material_reason). `tree` (VQ-RT-M1b): the
## vegetation allow-rule (vegetation_material_reason); a material override or any other material refuses.
static func batch_surface_reason(batch: MultiMeshInstance3D, shader_cache: Dictionary = {}, people: bool = false,
		tree: bool = false) -> String:
	var mesh := batch.multimesh.mesh
	var casting := 0
	if tree and batch.material_override != null:
		return "multimesh_vegetation_material"
	for surface in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var material: Material = batch.material_override if batch.material_override != null else mesh.surface_get_material(surface)
		if tree:
			match vegetation_material_reason(material):
				"", "foliage":
					casting += 1
				"blended":
					pass
				_:
					return "multimesh_vegetation_material"
			continue
		var reason := people_material_reason(material, shader_cache) if people else material_reason(material, shader_cache)
		match reason:
			"":
				casting += 1
			"alpha_tested":
				return "multimesh_alpha"
			"blended":
				continue
			"vertex_displacement":
				return "multimesh_vertex_shader"
			_:
				return "multimesh_" + reason
	return "" if casting > 0 else "multimesh_no_casting_surface"


## VQ-RT-M1a: material_reason for a people batch's surface. The people's own shader casts solid in its rest pose (the
## two accepted approximations, see the header); any other material keeps every rule.
static func people_material_reason(material: Material, shader_cache: Dictionary = {}) -> String:
	if material is ShaderMaterial and (material as ShaderMaterial).shader != null \
			and (material as ShaderMaterial).shader.resource_path == PEOPLE_SHADER and material.next_pass == null:
		return ""
	return material_reason(material, shader_cache)


## The surfaces of the batch's mesh that cast solid (one TLAS instance per item each) and their triangles per item.
## `people`, `tree`: as batch_surface_reason (a tree's foliage surfaces are traced with their coverage).
static func batch_casting(batch: MultiMeshInstance3D, shader_cache: Dictionary = {}, people: bool = false,
		tree: bool = false) -> Dictionary:
	var mesh := batch.multimesh.mesh
	var surfaces := 0
	var triangles := 0
	for surface in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var material: Material = batch.material_override if batch.material_override != null else mesh.surface_get_material(surface)
		var reason := ""
		if tree:
			reason = "" if vegetation_material_reason(material) in ["", "foliage"] else "skip"
		else:
			reason = people_material_reason(material, shader_cache) if people else material_reason(material, shader_cache)
		if not reason.is_empty():
			continue
		surfaces += 1
		triangles += surface_triangles(mesh, surface)
	return {"surfaces": surfaces, "triangles": triangles}


## Triangles of one surface: index count of an ArrayMesh, faces of a primitive mesh (one surface).
static func surface_triangles(mesh: Mesh, surface: int) -> int:
	if not mesh is ArrayMesh:
		return mesh.get_faces().size() / 3
	var array_mesh := mesh as ArrayMesh
	var indices := array_mesh.surface_get_array_index_len(surface)
	return (indices if indices > 0 else array_mesh.surface_get_array_len(surface)) / 3


## A Population batch of people: by its pose tag or the people's shader.
static func is_person(batch: MultiMeshInstance3D) -> bool:
	if str(batch.get_meta("source_asset", "")) in PEOPLE_ASSETS:
		return true
	var mesh: Mesh = batch.multimesh.mesh if batch.multimesh != null else null
	for surface in (mesh.get_surface_count() if mesh != null else 0):
		var material: Material = batch.material_override if batch.material_override != null else mesh.surface_get_material(surface)
		if material is ShaderMaterial and (material as ShaderMaterial).shader != null \
				and (material as ShaderMaterial).shader.resource_path == PEOPLE_SHADER:
			return true
	return false


## VQ-RT-M1a: whether a projected cell cue may draw an item of the people `batch`, so tracing it while the cues are
## shown would shadow that person twice. Conservative: the batch's pose is one the cues draw (CUE_POSES) and an item's
## horizontal bounds meet the bounds of a cue that carries people; without the builder's item transforms, any such cue.
static func people_cue_drawn(batch: MultiMeshInstance3D, field: Node) -> bool:
	if str(batch.get_meta("source_asset", "")) not in CUE_POSES:
		return false
	var manager := field.get_node_or_null(MANAGER) if field != null else null
	if manager == null:
		return false
	var cues: Array[Rect2] = []
	for projector: Node in manager.get("projectors"):
		var source := projector.get("source") as Node3D
		if is_instance_valid(source) and source.is_inside_tree() and int(projector.get_meta("population_triangles", 0)) > 0:
			var bounds: Variant = projector.get("bounds")
			if not bounds is AABB:
				return true # a cue of unknown extent may draw any item
			cues.append(_footprint(source.global_transform * (bounds as AABB)))
	if cues.is_empty():
		return false
	var transforms: Array = batch.get_meta("instance_transforms", [])
	if batch.multimesh == null or batch.multimesh.mesh == null or transforms.size() < batch.multimesh.instance_count \
			or not batch.is_inside_tree():
		return true
	var box := batch.multimesh.mesh.get_aabb()
	for index in batch_items(batch.multimesh):
		var placed: Transform3D = transforms[index]
		var item := _footprint(batch.global_transform * (placed * box))
		for cue: Rect2 in cues:
			if cue.intersects(item, true):
				return true
	return false


## Whole field: the sources of the projected cues that carry people and may draw an item of the people `batch` (the
## footprint test of people_cue_drawn, per cue). Conservative: every such cue when the builder's item transforms or a
## cue's extent are missing.
static func people_cue_sources(batch: MultiMeshInstance3D, field: Node) -> Array:
	var sources: Array = []
	var manager := field.get_node_or_null(MANAGER) if field != null else null
	if manager == null or str(batch.get_meta("source_asset", "")) not in CUE_POSES:
		return sources
	var cues: Array = []
	var unknown := false
	for projector: Node in manager.get("projectors"):
		var source := projector.get("source") as Node3D
		if is_instance_valid(source) and source.is_inside_tree() and int(projector.get_meta("population_triangles", 0)) > 0:
			var bounds: Variant = projector.get("bounds")
			unknown = unknown or not bounds is AABB
			cues.append({"source": source, "rect": _footprint(source.global_transform * (bounds as AABB)) if bounds is AABB else Rect2()})
	var transforms: Array = batch.get_meta("instance_transforms", [])
	if unknown or batch.multimesh == null or batch.multimesh.mesh == null \
			or transforms.size() < batch.multimesh.instance_count or not batch.is_inside_tree():
		for cue: Dictionary in cues:
			sources.append(cue.source)
		return sources
	var box := batch.multimesh.mesh.get_aabb()
	for cue: Dictionary in cues:
		for index in batch_items(batch.multimesh):
			var placed: Transform3D = transforms[index]
			if (cue.rect as Rect2).intersects(_footprint(batch.global_transform * (placed * box)), true):
				sources.append(cue.source)
				break
	return sources


static func _footprint(box: AABB) -> Rect2:
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


static func _under(node: Node, field: Node, owner_name: String) -> bool:
	var walk := node.get_parent()
	while walk != null and walk != field:
		if walk.name == owner_name:
			return true
		walk = walk.get_parent()
	return false


## Items the engine draws: visible_instance_count, or every instance when it is -1.
static func batch_items(multimesh: MultiMesh) -> int:
	var shown := multimesh.visible_instance_count
	return multimesh.instance_count if shown < 0 else mini(shown, multimesh.instance_count)


## World bounds of the batch's items, or an empty AABB. Sources, first non-empty: the node's custom AABB, the
## MultiMesh's custom AABB, the builder's CPU copy of the item transforms (meta `instance_transforms`), the engine's
## AABB of the items (computed from the CPU data, no read-back; empty in the headless dummy renderer).
static func batch_bounds(batch: MultiMeshInstance3D) -> AABB:
	var multimesh := batch.multimesh
	if multimesh == null or multimesh.mesh == null or not batch.is_inside_tree():
		return AABB()
	var local := batch.custom_aabb
	if local.size == Vector3.ZERO:
		local = multimesh.custom_aabb
	if local.size == Vector3.ZERO:
		var transforms: Array = batch.get_meta("instance_transforms", [])
		if multimesh.instance_count > 0 and transforms.size() >= multimesh.instance_count:
			var box := multimesh.mesh.get_aabb()
			for index in multimesh.instance_count:
				var placed: AABB = (transforms[index] as Transform3D) * box
				local = placed if index == 0 else local.merge(placed)
	if local.size == Vector3.ZERO:
		local = multimesh.get_aabb()
	if local.size == Vector3.ZERO:
		return AABB()
	return batch.global_transform * local


## Triangle surfaces of `mesh` (each becomes one TLAS instance per item in the engine).
static func triangle_surfaces(mesh: Mesh) -> int:
	var count := 0
	for surface in mesh.get_surface_count():
		if not (mesh is ArrayMesh) or (mesh as ArrayMesh).surface_get_primitive_type(surface) == Mesh.PRIMITIVE_TRIANGLES:
			count += 1
	return count


## Triangles of one item, for the report: index counts of an ArrayMesh's triangle surfaces, faces otherwise.
static func mesh_triangles(mesh: Mesh) -> int:
	if not mesh is ArrayMesh:
		return mesh.get_faces().size() / 3
	var array_mesh := mesh as ArrayMesh
	var total := 0
	for surface in array_mesh.get_surface_count():
		if array_mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var indices := array_mesh.surface_get_array_index_len(surface)
		total += (indices if indices > 0 else array_mesh.surface_get_array_len(surface)) / 3
	return total


## Whether every corner of `box` lies within `reach_m` of `observer`, horizontally (as `within_reach`).
static func box_within_reach(box: AABB, observer: Vector3, reach_m: float) -> bool:
	for corner in 8:
		var point := box.get_endpoint(corner)
		if Vector2(point.x - observer.x, point.z - observer.z).length() > reach_m:
			return false
	return true


## VQ-RT-E4 stage 2, main thread: the reach filter and the engine's per-frame instance cap for the admitted batches of
## `collect_batches`, nearest bounds centre to `observer` first; once a batch does not fit, it and every farther one is
## refused (`multimesh_cap`). VQ-RT-M1b: vegetation batches (`vegetation`) come after every other batch, within
## `vegetation_reach_m`, and within their own instance and triangle budget first (`multimesh_vegetation_cap`, same
## rule). Returns {batches: [{node, exclusive, path, items, surfaces, instances, triangles_per_item, triangles, bounds,
## transform, multimesh: WeakRef, mesh: WeakRef, instance_count, visible_count, vegetation, coverage, cells}], refused,
## items, instances, triangles, vegetation: {batches, items, instances, triangles, dropped_batches, dropped_items}}.
static func prepare_batches(candidates: Array, refused_in: Array, observer: Vector3, reach_m: float = WORLD_REACH_M,
		max_instances: int = MAX_MULTIMESH_INSTANCES, vegetation_reach_m: float = VEGETATION_REACH_M,
		max_vegetation_instances: int = MAX_VEGETATION_INSTANCES,
		max_vegetation_triangles: int = MAX_VEGETATION_TRIANGLES) -> Dictionary:
	var refused: Array = refused_in.duplicate()
	var near: Array[Dictionary] = []
	for candidate: Dictionary in candidates:
		var vegetation := bool(candidate.get("vegetation", false))
		if box_within_reach(candidate.bounds, observer, vegetation_reach_m if vegetation else reach_m):
			near.append(candidate)
		else:
			refused.append({"node": candidate.node, "path": candidate.path, "reason": "multimesh_out_of_reach"})
	# Props and people first, then vegetation; nearest first within each.
	var order: Array = range(near.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var va := bool(near[a].get("vegetation", false))
		var vb := bool(near[b].get("vegetation", false))
		if va != vb:
			return vb
		var da := ((near[a].bounds as AABB).get_center() - observer).length_squared()
		var db := ((near[b].bounds as AABB).get_center() - observer).length_squared()
		return da < db if da != db else a < b)
	var batches: Array[Dictionary] = []
	var items := 0
	var instances := 0
	var triangles := 0
	var capped := false
	var plants := {"batches": 0, "items": 0, "instances": 0, "triangles": 0, "dropped_batches": 0, "dropped_items": 0}
	var plants_capped := false
	for index: int in order:
		var candidate := near[index]
		var batch_instances := int(candidate.items) * int(candidate.surfaces)
		var batch_triangles := int(candidate.triangles_per_item) * int(candidate.items)
		if bool(candidate.get("vegetation", false)):
			# VQ-RT-M1b budget: once a batch does not fit, it and every farther one is dropped (one alone over a cap too).
			var over := batch_instances > max_vegetation_instances or batch_triangles > max_vegetation_triangles
			if over or plants_capped or int(plants.instances) + batch_instances > max_vegetation_instances \
					or int(plants.triangles) + batch_triangles > max_vegetation_triangles:
				plants_capped = plants_capped or not over
				refused.append({"node": candidate.node, "path": candidate.path, "reason": "multimesh_vegetation_cap"})
				plants.dropped_batches = int(plants.dropped_batches) + 1
				plants.dropped_items = int(plants.dropped_items) + int(candidate.items)
				continue
		if batch_instances > max_instances or capped or instances + batch_instances > max_instances:
			capped = capped or batch_instances <= max_instances
			refused.append({"node": candidate.node, "path": candidate.path, "reason": "multimesh_cap"})
			continue
		var node := candidate.node as MultiMeshInstance3D
		# A people batch a projected cue may draw is traced only (never owned) and marked with the exclusive state
		# (while the projected cues are off), as engine_scene.gd sync_exclusive marks `exclusive` entries.
		var listed := {"node": node, "exclusive": int(candidate.ownership) == Ownership.EXCLUSIVE
			or bool(candidate.get("cue_drawn", false)) or bool(candidate.get("auto_only", false)),
			"people": bool(candidate.get("people", false)),
			"traced_only": int(candidate.ownership) == Ownership.TRACED_ONLY, "path": candidate.path,
			"items": int(candidate.items), "surfaces": int(candidate.surfaces), "instances": batch_instances,
			"triangles_per_item": int(candidate.triangles_per_item), "triangles": batch_triangles,
			"bounds": candidate.bounds, "transform": node.global_transform, "multimesh": weakref(node.multimesh),
			"mesh": weakref(node.multimesh.mesh), "instance_count": node.multimesh.instance_count,
			"visible_count": node.multimesh.visible_instance_count, "vegetation": bool(candidate.get("vegetation", false)),
			"coverage": float(candidate.get("coverage", 1.0)), "cells": int(candidate.get("cells", 1))}
		if candidate.has("auto_only"): # whole field (collect_batches); resolve_whole_field decides `whole_field`
			listed.auto_only = bool(candidate.auto_only)
			listed.cue_drawn = bool(candidate.get("cue_drawn", false))
			listed.cue_sources = candidate.get("cue_sources", [])
			listed.whole_field = bool(candidate.get("whole_field", false))
		batches.append(listed)
		items += int(candidate.items)
		instances += batch_instances
		triangles += batch_triangles
		if bool(candidate.get("vegetation", false)):
			plants.batches = int(plants.batches) + 1
			plants.items = int(plants.items) + int(candidate.items)
			plants.instances = int(plants.instances) + batch_instances
			plants.triangles = int(plants.triangles) + batch_triangles
	return {"batches": batches, "refused": refused, "items": items, "instances": instances, "triangles": triangles,
		"vegetation": plants}


## Main thread. Builds the traced geometry for `collected` (from `collect`): units (one per hidden projector source, or
## one per mesh), the reach filter and the total and per-chunk triangle caps around `observer` (the pilot camera at
## flight load), world-space chunks validated by SceneGeometry and the merged spheres, verified to contain every chunk.
## Returns {chunks: [{geometry, exclusive, triangles, bounds, units}], nodes: [{node, exclusive, transform}],
## sources: [Node3D], refused: [...], spheres_shared, spheres_all, triangles, error}, plus `multimesh`
## (prepare_batches) when `collected` has batches. With a non-empty `error` nothing may be traced.
static func prepare(collected: Dictionary, observer: Vector3 = Vector3.ZERO, reach_m: float = WORLD_REACH_M,
		engine_rules: bool = false) -> Dictionary:
	if engine_rules:
		return prepare_nodes(collected, observer, reach_m)
	var refused: Array = (collected.get("refused", []) as Array).duplicate()
	var units: Array[Dictionary] = []
	var by_source := {}
	for candidate: Dictionary in collected.get("candidates", []):
		var source: Node3D = candidate.get("source")
		if source != null and by_source.has(source):
			(units[by_source[source]].nodes as Array).append(candidate.node)
			continue
		if source != null:
			by_source[source] = units.size()
		units.append({"nodes": [candidate.node], "exclusive": int(candidate.ownership) == Ownership.EXCLUSIVE,
			"source": source})
	var objects: Array[Dictionary] = []
	var arrays: Array[Dictionary] = []
	var kept: Array[Dictionary] = []
	for unit: Dictionary in units:
		if not within_reach(unit.nodes, observer, reach_m):
			for node: Node in unit.nodes:
				refused.append({"node": node, "path": str(node.name), "reason": "out_of_reach"})
			continue
		var merged := unit_arrays(unit.nodes)
		if int(merged.triangles) == 0:
			for node: Node in unit.nodes:
				refused.append({"node": node, "path": str(node.name), "reason": merged.get("error", "no_casting_surface")})
			continue
		kept.append(unit)
		arrays.append(merged)
		objects.append({"triangles": int(merged.triangles), "bounds": merged.bounds,
			"ownership": Ownership.EXCLUSIVE if unit.exclusive else Ownership.SHARED})
	var plan := plan_chunks(objects, observer)
	for drop: Dictionary in plan.dropped:
		for node: Node in kept[int(drop.index)].nodes:
			refused.append({"node": node, "path": str(node.name), "reason": drop.reason})
	var chunks: Array[Dictionary] = []
	var nodes: Array[Dictionary] = []
	var paths: Array[String] = []
	var sources: Array[Node3D] = []
	var triangles := 0
	for chunk: Dictionary in plan.chunks:
		var vertices := PackedVector3Array()
		for index: int in chunk.objects:
			vertices.append_array((arrays[index] as Dictionary).vertices)
		var geometry := SceneGeometry.from_arrays(vertices)
		if not geometry.ok:
			for index: int in chunk.objects:
				for node: Node in kept[index].nodes:
					refused.append({"node": node, "path": str(node.name), "reason": "geometry: " + str(geometry.error)})
			continue
		chunks.append({"geometry": geometry, "exclusive": int(chunk.ownership) == Ownership.EXCLUSIVE,
			"triangles": int(geometry.triangles), "bounds": geometry.bounds, "units": (chunk.objects as Array).size()})
		triangles += int(geometry.triangles)
		for index: int in chunk.objects:
			var unit := kept[index]
			for node: Node in unit.nodes:
				nodes.append({"node": node, "exclusive": unit.exclusive, "transform": (node as Node3D).global_transform})
				paths.append(str(node.name) + (" (exclusive)" if unit.exclusive else ""))
			if unit.source != null:
				sources.append(unit.source)
	var shared_bounds: Array[AABB] = []
	var all_bounds: Array[AABB] = []
	for chunk: Dictionary in chunks:
		all_bounds.append(chunk.bounds)
		if not chunk.exclusive:
			shared_bounds.append(chunk.bounds)
	var spheres_shared := merge_spheres(bound_spheres(shared_bounds))
	var spheres_all := merge_spheres(bound_spheres(all_bounds))
	# The spheres are the trace gate: a chunk outside them would cast nothing while its nodes are out of the maps.
	var error := "" if spheres_contain(shared_bounds, spheres_shared) and spheres_contain(all_bounds, spheres_all) \
		else "sphere_fit"
	var result := {"chunks": chunks if error.is_empty() else [], "nodes": nodes if error.is_empty() else [],
		"admitted_paths": paths, "sources": sources if error.is_empty() else [], "refused": refused,
		"triangles": triangles if error.is_empty() else 0, "spheres_shared": spheres_shared, "spheres_all": spheres_all,
		"observer": observer, "error": error}
	if collected.has("multimesh"):
		# VQ-RT-E4 stage 2: batches stay out of the chunks and spheres (the engine instances them and bounds each).
		result.multimesh = prepare_batches(collected.multimesh, collected.get("multimesh_refused", []), observer, reach_m,
			MAX_MULTIMESH_INSTANCES, vegetation_reach_limit_m)
	return result


## VQ-RT-E4 engine rules: the plan of `prepare` without chunks, spheres or triangle caps (the engine builds one BLAS
## per mesh surface and its own spheres). Units (a SHARED projector source's meshes together) within the reach are
## listed node by node with their class; `triangles` counts their casting surfaces. Nodes carry `traced_only`.
## VQ-RT-M1b: vegetation meshes (`vegetation`, single-node units) come last, within VEGETATION_REACH_M, nearest first,
## at most MAX_VEGETATION_NODES (`vegetation_cap`); their foliage surfaces count as casting.
static func prepare_nodes(collected: Dictionary, observer: Vector3 = Vector3.ZERO, reach_m: float = WORLD_REACH_M) -> Dictionary:
	var refused: Array = (collected.get("refused", []) as Array).duplicate()
	var units: Array[Dictionary] = []
	var plants: Array[Dictionary] = []
	var by_source := {}
	for candidate: Dictionary in collected.get("candidates", []):
		var source: Node3D = candidate.get("source")
		if bool(candidate.get("vegetation", false)):
			plants.append({"nodes": [candidate.node], "ownership": int(candidate.ownership), "source": null,
				"vegetation": true})
			continue
		if source != null and by_source.has(source):
			(units[by_source[source]].nodes as Array).append(candidate.node)
			continue
		if source != null:
			by_source[source] = units.size()
		units.append({"nodes": [candidate.node], "ownership": int(candidate.ownership), "source": source,
			"whole_field": bool(candidate.get("whole_field", false)), "cue_source": candidate.get("cue_source")})
	plants.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := _node_distance_squared(a.nodes[0] as MeshInstance3D, observer)
		var db := _node_distance_squared(b.nodes[0] as MeshInstance3D, observer)
		return da < db if da != db else str((a.nodes[0] as Node).get_path()) < str((b.nodes[0] as Node).get_path()))
	units.append_array(plants)
	var nodes: Array[Dictionary] = []
	var paths: Array[String] = []
	var sources: Array[Node3D] = []
	var triangles := 0
	var counts := {"shared": 0, "exclusive": 0, "traced_only": 0}
	var plant_nodes := 0
	for unit: Dictionary in units:
		var vegetation := bool(unit.get("vegetation", false))
		if not within_reach(unit.nodes, observer, VEGETATION_REACH_M if vegetation else reach_m):
			for node: Node in unit.nodes:
				refused.append({"node": node, "path": str(node.name), "reason": "out_of_reach"})
			continue
		var unit_triangles := 0
		for node: Node in unit.nodes:
			unit_triangles += casting_triangles(node as MeshInstance3D, vegetation)
		if unit_triangles == 0:
			for node: Node in unit.nodes:
				refused.append({"node": node, "path": str(node.name), "reason": "no_casting_surface"})
			continue
		if vegetation:
			if plant_nodes >= MAX_VEGETATION_NODES:
				refused.append({"node": unit.nodes[0], "path": str((unit.nodes[0] as Node).name), "reason": "vegetation_cap"})
				continue
			plant_nodes += 1
		triangles += unit_triangles
		var ownership := int(unit.ownership)
		var label: String = ["shared", "exclusive", "traced_only"][ownership]
		for node: Node in unit.nodes:
			var listed := {"node": node, "exclusive": ownership == Ownership.EXCLUSIVE,
				"traced_only": ownership == Ownership.TRACED_ONLY, "transform": (node as Node3D).global_transform,
				"triangles": casting_triangles(node as MeshInstance3D, vegetation), "source": unit.source,
				"vegetation": vegetation}
			if bool(collected.get("whole_field", false)):
				listed.whole_field = bool(unit.get("whole_field", false))
				listed.cue_source = unit.get("cue_source")
			nodes.append(listed)
			paths.append(str(node.name) + ("" if ownership == Ownership.SHARED else " (%s)" % label))
			counts[label] = int(counts[label]) + 1
		if unit.source != null:
			sources.append(unit.source)
	var result := {"chunks": [], "nodes": nodes, "admitted_paths": paths, "sources": sources, "refused": refused,
		"triangles": triangles, "spheres_shared": [] as Array[Vector4], "spheres_all": [] as Array[Vector4],
		"observer": observer, "error": "", "engine_rules": true, "classes": counts}
	if collected.has("multimesh"):
		result.multimesh = prepare_batches(collected.multimesh, collected.get("multimesh_refused", []), observer, reach_m,
			MAX_MULTIMESH_INSTANCES, vegetation_reach_limit_m)
	if bool(collected.get("whole_field", false)):
		resolve_whole_field(collected, result)
	return result


## Whole field, after the reach and the caps: which cue cells with people are traced beside the projected cues. A
## cue's meshes and the people batches it may draw are traced together or not at all, and a batch only when every cue
## that may draw it is traced with it, so no person and no building ever has a cue shadow and a traced one for longer
## than the confirmation frames. Sets `whole_field` on the plan's nodes (those with a `cue_source`) and people
## batches, and `plan.people_sources`: [{source, nodes: [MeshInstance3D], batches: [MultiMeshInstance3D]}] for the
## controller to confirm and hide. `plan.whole_field` counts what it decided.
static func resolve_whole_field(collected: Dictionary, plan: Dictionary) -> void:
	var listed_nodes := {}
	for entry: Dictionary in plan.nodes:
		listed_nodes[entry.node] = entry
	var listed_batches := {}
	var batches: Array = (plan.get("multimesh", {}) as Dictionary).get("batches", [])
	for entry: Dictionary in batches:
		listed_batches[entry.node] = entry
	# Cue -> its meshes; traceable only when every mesh the cue draws is in the plan.
	var cue_ok := {}
	var cue_nodes := {}
	for source: Variant in collected.get("people_sources", []):
		cue_ok[source] = true
		cue_nodes[source] = []
	for candidate: Dictionary in collected.get("candidates", []):
		var source: Variant = candidate.get("cue_source")
		if source == null or not cue_ok.has(source):
			continue
		(cue_nodes[source] as Array).append(candidate.node)
		if not listed_nodes.has(candidate.node):
			cue_ok[source] = false
	# People batches a cue may draw: in the plan, or the cue stays.
	var links: Array[Dictionary] = [] # {batch, sources, ok}
	for candidate: Dictionary in collected.get("multimesh", []):
		if not bool(candidate.get("cue_drawn", false)):
			continue
		links.append({"batch": candidate.node, "sources": candidate.get("cue_sources", []),
			"ok": listed_batches.has(candidate.node)})
	# A refused people batch that a cue may draw keeps that cue (the policy's native batches are admitted above; any
	# other people refusal is judged here by its pose and place).
	var field: Node = null
	for entry: Dictionary in collected.get("multimesh_refused", []):
		var batch := entry.get("node") as MultiMeshInstance3D
		if batch == null or not is_instance_valid(batch) or str(batch.get_meta("source_asset", "")) not in CUE_POSES:
			continue
		if field == null:
			field = _field_of(batch)
		links.append({"batch": batch, "sources": people_cue_sources(batch, field), "ok": false})
	var changed := true
	while changed:
		changed = false
		for link: Dictionary in links:
			if bool(link.ok) and (link.sources as Array).any(func(source: Variant) -> bool: return not bool(cue_ok.get(source, false))):
				link.ok = false
				changed = true
			if not bool(link.ok):
				for source: Variant in link.sources:
					if bool(cue_ok.get(source, false)):
						cue_ok[source] = false
						changed = true
	var people_sources: Array[Dictionary] = []
	var counts := {"nodes": 0, "batches": 0, "people_cues": 0, "people_cues_kept": 0}
	for source: Variant in cue_ok:
		if not bool(cue_ok[source]):
			counts.people_cues_kept = int(counts.people_cues_kept) + 1
			continue
		var drawn: Array = []
		for link: Dictionary in links:
			if (link.sources as Array).has(source):
				drawn.append(link.batch)
		people_sources.append({"source": source, "nodes": cue_nodes[source], "batches": drawn})
		counts.people_cues = int(counts.people_cues) + 1
		for node: Variant in cue_nodes[source]:
			(listed_nodes[node] as Dictionary).whole_field = true
	for link: Dictionary in links:
		if listed_batches.has(link.batch):
			(listed_batches[link.batch] as Dictionary).whole_field = bool(link.ok)
	for entry: Dictionary in batches:
		# A native people batch no cue may draw has no shadow at all while the cues are shown: traced.
		if bool(entry.get("auto_only", false)) and not bool(entry.get("cue_drawn", false)):
			entry.whole_field = true
		counts.batches = int(counts.batches) + (1 if bool(entry.get("whole_field", false)) and bool(entry.exclusive) else 0)
	for entry: Dictionary in plan.nodes:
		counts.nodes = int(counts.nodes) + (1 if bool(entry.get("whole_field", false)) and bool(entry.exclusive) else 0)
	plan.people_sources = people_sources
	plan.whole_field = counts


## The field a Scenery batch belongs to (the parent of its Scenery ancestor), or null.
static func _field_of(node: Node) -> Node:
	var walk := node.get_parent()
	while walk != null:
		if walk.name == SCENERY:
			return walk.get_parent()
		walk = walk.get_parent()
	return null


## Triangles of the natively casting (non-blended) triangle surfaces of `node`, from index counts (no copy).
## `vegetation` (VQ-RT-M1b): foliage surfaces count too (traced with their coverage).
static func casting_triangles(node: MeshInstance3D, vegetation: bool = false) -> int:
	if node == null or node.mesh == null:
		return 0
	var total := 0
	for surface in node.mesh.get_surface_count():
		if node.mesh is ArrayMesh and (node.mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var casts := vegetation_material_reason(node.get_active_material(surface)) in ["", "foliage"] if vegetation \
			else surface_reason(node, surface).is_empty()
		if casts:
			total += surface_triangles(node.mesh, surface)
	return total


## Horizontal distance squared from `observer` to the centre of the world bounds of `node`.
static func _node_distance_squared(node: MeshInstance3D, observer: Vector3) -> float:
	if node == null or node.mesh == null or not node.is_inside_tree():
		return INF
	var centre := (node.global_transform * node.mesh.get_aabb()).get_center()
	return Vector2(centre.x - observer.x, centre.z - observer.z).length_squared()


## Whether the bounds of every node lie within `reach_m` of `observer`, measured horizontally to the farthest corner.
static func within_reach(nodes: Array, observer: Vector3, reach_m: float) -> bool:
	for item: Variant in nodes:
		var node := item as MeshInstance3D
		if node == null or node.mesh == null or not node.is_inside_tree():
			return false
		var box: AABB = node.global_transform * node.mesh.get_aabb()
		for corner in 8:
			var point := box.get_endpoint(corner)
			if Vector2(point.x - observer.x, point.z - observer.z).length() > reach_m:
				return false
	return true


## Whether every corner of every box lies inside at least one sphere.
static func spheres_contain(boxes: Array[AABB], spheres: Array[Vector4]) -> bool:
	for box in boxes:
		for corner in 8:
			var point := box.get_endpoint(corner)
			var inside := false
			for sphere in spheres:
				inside = inside or point.distance_to(Vector3(sphere.x, sphere.y, sphere.z)) <= sphere.w
			if not inside:
				return false
	return true


## World-space triangle soup of the natively casting surfaces of `nodes`, at each node's current global transform.
## Returns {vertices, triangles, bounds, error}. Soup, as the aircraft intake: 36 bytes per triangle, built by native
## array operations.
static func unit_arrays(nodes: Array) -> Dictionary:
	var vertices := PackedVector3Array()
	for item: Variant in nodes:
		var node := item as MeshInstance3D
		if node == null or not node.is_inside_tree():
			return {"vertices": PackedVector3Array(), "triangles": 0, "bounds": AABB(), "error": "not_in_tree"}
		vertices.append_array(mesh_arrays(node, node.global_transform).vertices)
	return {"vertices": vertices, "triangles": vertices.size() / 3, "bounds": _box(vertices), "error": ""}


## Triangles of one mesh's natively casting surfaces (Projected.casting_faces: blended surfaces dropped), transformed
## by `to_world`, in get_faces() order. Returns {vertices, triangles}.
static func mesh_arrays(node: MeshInstance3D, to_world: Transform3D) -> Dictionary:
	var vertices: PackedVector3Array = to_world * Projected.casting_faces(node)
	return {"vertices": vertices, "triangles": vertices.size() / 3}


## Groups objects ({triangles, bounds, ownership}) into chunks. Objects nearest `origin` are kept first: once the
## total cap is exceeded, that object and every farther one is dropped. Objects of one ownership in one grid cell share
## a chunk up to the chunk cap; chunks beyond MAX_CHUNKS are merged pairwise (same ownership, smallest union) and,
## when no merge fits, the farthest chunk is dropped. Returns {chunks: [{objects, triangles, bounds, ownership}],
## dropped: [{index, reason}]}. Deterministic.
static func plan_chunks(objects: Array[Dictionary], origin: Vector3 = Vector3.ZERO, cell_m: float = CHUNK_CELL_M,
		max_chunk: int = MAX_CHUNK_TRIANGLES, max_chunks: int = MAX_CHUNKS, max_total: int = MAX_TOTAL_TRIANGLES) -> Dictionary:
	var order: Array = range(objects.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var da := ((objects[a].bounds as AABB).get_center() - origin).length_squared()
		var db := ((objects[b].bounds as AABB).get_center() - origin).length_squared()
		return da < db if da != db else a < b)
	var dropped: Array[Dictionary] = []
	var total := 0
	var capped := false
	var groups := {}
	var keys: Array = []
	for index: int in order:
		var tris := int(objects[index].triangles)
		if tris > max_chunk:
			dropped.append({"index": index, "reason": "object_over_chunk_limit"})
			continue
		if capped or total + tris > max_total:
			capped = true
			dropped.append({"index": index, "reason": "triangle_cap"})
			continue
		total += tris
		var centre := (objects[index].bounds as AABB).get_center()
		var key := [int(objects[index].ownership), floori(centre.x / cell_m), floori(centre.z / cell_m)]
		if not groups.has(key):
			groups[key] = []
			keys.append(key)
		(groups[key] as Array).append(index)
	keys.sort()
	var chunks: Array[Dictionary] = []
	for key: Array in keys:
		var current: Dictionary = {}
		for index: int in groups[key]:
			var tris := int(objects[index].triangles)
			if current.is_empty() or int(current.triangles) + tris > max_chunk:
				current = {"objects": [], "triangles": 0, "bounds": objects[index].bounds, "ownership": key[0]}
				chunks.append(current)
			(current.objects as Array).append(index)
			current.triangles = int(current.triangles) + tris
			current.bounds = (current.bounds as AABB).merge(objects[index].bounds)
	while chunks.size() > max_chunks:
		var best := Vector2i(-1, -1)
		var best_size := INF
		for i in chunks.size():
			for j in range(i + 1, chunks.size()):
				if chunks[i].ownership != chunks[j].ownership \
						or int(chunks[i].triangles) + int(chunks[j].triangles) > max_chunk:
					continue
				var size := (chunks[i].bounds as AABB).merge(chunks[j].bounds).size.length()
				if size < best_size:
					best_size = size
					best = Vector2i(i, j)
		if best.x >= 0:
			var keep := chunks[best.x]
			var other := chunks[best.y]
			(keep.objects as Array).append_array(other.objects)
			keep.triangles = int(keep.triangles) + int(other.triangles)
			keep.bounds = (keep.bounds as AABB).merge(other.bounds)
			chunks.remove_at(best.y)
			continue
		var far := 0
		for i in chunks.size():
			if ((chunks[i].bounds as AABB).get_center() - origin).length_squared() \
					>= ((chunks[far].bounds as AABB).get_center() - origin).length_squared():
				far = i
		for index: int in chunks[far].objects:
			dropped.append({"index": index, "reason": "chunk_cap"})
		chunks.remove_at(far)
	return {"chunks": chunks, "dropped": dropped}


## The sphere around each box (centre, half diagonal).
static func bound_spheres(boxes: Array[AABB]) -> Array[Vector4]:
	var spheres: Array[Vector4] = []
	for box in boxes:
		var centre := box.get_center()
		spheres.append(Vector4(centre.x, centre.y, centre.z, 0.5 * box.size.length()))
	return spheres


## Reduces `spheres` to at most `limit` so every input sphere lies inside one output sphere, choosing the grouping by
## the least total gate area (the sum of r², proportional to the ground the early-out lets through). Up to
## EXACT_MERGE_SPHERES inputs every grouping is tried (1,094 for eight); beyond that the better of two greedy pair
## merges (least added r², smallest union) is kept. A large merged sphere makes more receivers fall inside the
## early-out cone and trace: the accepted v1 cost, to be measured (VQ-RT-S5).
static func merge_spheres(spheres: Array[Vector4], limit: int = MAX_STATIC_SPHERES) -> Array[Vector4]:
	var groups := maxi(limit, 1)
	var result: Array[Vector4] = []
	if spheres.size() <= groups:
		result = spheres.duplicate()
	elif spheres.size() <= EXACT_MERGE_SPHERES:
		result = _exact_merge(spheres, groups)
	else:
		var by_area := _greedy_merge(spheres, groups, true)
		var by_radius := _greedy_merge(spheres, groups, false)
		result = by_area if gate_area(by_area) <= gate_area(by_radius) else by_radius
	for i in result.size():
		var padded := result[i]
		padded.w += SPHERE_PAD_M
		result[i] = padded
	return result


## Sum of r² of `spheres`: the ground the early-out lets through, up to a constant.
static func gate_area(spheres: Array[Vector4]) -> float:
	var total := 0.0
	for sphere in spheres:
		total += sphere.w * sphere.w
	return total


## Every partition of `spheres` into at most `groups` groups (restricted growth strings), each group enclosed largest
## sphere first; the partition with the least gate area wins. Deterministic.
static func _exact_merge(spheres: Array[Vector4], groups: int) -> Array[Vector4]:
	var order: Array[Vector4] = spheres.duplicate()
	order.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.w > b.w if a.w != b.w else a.x < b.x)
	var best: Array[Vector4] = []
	var best_area := INF
	var labels := PackedInt32Array()
	labels.resize(order.size())
	# Iterative enumeration: label[i] ranges over 0..used (a new group only as the next unused label).
	var choice := PackedInt32Array()
	choice.resize(order.size())
	var used := PackedInt32Array()
	used.resize(order.size() + 1)
	var i := 0
	choice[0] = -1
	used[0] = 0
	while i >= 0:
		choice[i] += 1
		var limit := mini(used[i], groups - 1)
		if choice[i] > limit:
			i -= 1
			continue
		labels[i] = choice[i]
		used[i + 1] = maxi(used[i], choice[i] + 1)
		if i == order.size() - 1:
			var enclosed: Array[Vector4] = []
			enclosed.resize(used[i + 1])
			var started := PackedByteArray()
			started.resize(used[i + 1])
			for k in order.size():
				var g := labels[k]
				enclosed[g] = order[k] if started[g] == 0 else enclosing(enclosed[g], order[k])
				started[g] = 1
			var area := gate_area(enclosed)
			if area < best_area:
				best_area = area
				best = enclosed
		else:
			i += 1
			choice[i] = -1
	return best


static func _greedy_merge(spheres: Array[Vector4], groups: int, by_area: bool) -> Array[Vector4]:
	var result: Array[Vector4] = spheres.duplicate()
	while result.size() > groups:
		var best := Vector2i(0, 1)
		var best_sphere := enclosing(result[0], result[1])
		var best_cost := INF
		for i in result.size():
			for j in range(i + 1, result.size()):
				var candidate := enclosing(result[i], result[j])
				var cost := candidate.w * candidate.w - result[i].w * result[i].w - result[j].w * result[j].w \
					if by_area else candidate.w
				if cost < best_cost:
					best_cost = cost
					best_sphere = candidate
					best = Vector2i(i, j)
		result[best.x] = best_sphere
		result.remove_at(best.y)
	return result


## The smallest sphere containing spheres `a` and `b` (centre xyz, radius w).
static func enclosing(a: Vector4, b: Vector4) -> Vector4:
	var ca := Vector3(a.x, a.y, a.z)
	var cb := Vector3(b.x, b.y, b.z)
	var distance := ca.distance_to(cb)
	if distance + b.w <= a.w:
		return a
	if distance + a.w <= b.w:
		return b
	var radius := 0.5 * (distance + a.w + b.w)
	var centre := ca + (cb - ca) * ((radius - a.w) / distance) if distance > 0.0 else ca
	return Vector4(centre.x, centre.y, centre.z, radius)


static func _box(points: PackedVector3Array) -> AABB:
	if points.is_empty():
		return AABB()
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	return box


## Counts refusals by reason and keeps a few examples, for describe().
static func summarize_refused(refused: Array, examples: int = 6) -> Dictionary:
	var reasons := {}
	var listed: Array[String] = []
	for entry: Dictionary in refused:
		reasons[entry.reason] = int(reasons.get(entry.reason, 0)) + 1
		if listed.size() < examples and entry.reason != "cast_shadow_off":
			listed.append("%s: %s" % [str(entry.path), str(entry.reason)])
	return {"count": refused.size(), "reasons": reasons, "examples": listed}
