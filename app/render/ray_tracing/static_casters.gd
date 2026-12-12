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
extends RefCounted

const Projected := preload("res://render/projected_shadow.gd")
const SceneGeometry := preload("res://render/ray_tracing/scene_geometry.gd")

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
## Scenery children that are vegetation, people and vehicle batches, decals or animated parts: never walked.
const SCENERY_SKIP: Array[String] = ["Population", "ParkedAircraft", "ImportedVegetationBatches", "BotanicalHabitats",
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
static func collect(field: Node3D, allow_multimesh: bool = false, engine_rules: bool = false) -> Dictionary:
	var result := {"candidates": [], "refused": [], "sources": []}
	if field == null or not is_instance_valid(field):
		return result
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
				visited, shader_cache, result, engine_rules)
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
			result.candidates.append({"node": caster, "ownership": Ownership.EXCLUSIVE, "source": null})
		else:
			_refuse(result, field, caster, reason)
	# Anything else under Scenery that casts natively in every technique.
	var scenery := field.get_node_or_null(SCENERY)
	if scenery != null:
		_walk_scenery(field, scenery, wind, visited, shader_cache, result, allow_multimesh, engine_rules)
	if allow_multimesh:
		collect_batches(field, natives, wind, shader_cache, result, engine_rules)
	return result


## One projector source: SHARED when every mesh its cue draws is admitted and it draws no people, EXCLUSIVE otherwise.
static func _collect_source(field: Node3D, source: Node3D, carries_people: bool, natives: Array, wind: Array,
		visited: Dictionary, shader_cache: Dictionary, result: Dictionary, engine_rules: bool = false) -> void:
	var animated := animated_reason(source, field, wind)
	var entries := Projected.mesh_entries(source, false)
	var reasons: Array[String] = []
	var suppressible := not carries_people and animated.is_empty()
	for entry: Dictionary in entries:
		var mesh := entry.instance as MeshInstance3D
		visited[mesh] = true
		var reason := animated
		if reason.is_empty():
			reason = animated_reason(mesh, field, wind)
		if reason.is_empty():
			reason = admission_reason(mesh, false, shader_cache, engine_rules)
		if reason.is_empty() and not natives.has(mesh):
			reason = "not_a_native_caster"
		if reason.is_empty() and dropped_surfaces(mesh) > 0 and projects_above(mesh, entry.to_model):
			reason = "cue_draws_blended_surface"
		reasons.append(reason)
		if not reason.is_empty() and projects_above(mesh, entry.to_model):
			suppressible = false
	for index in entries.size():
		var mesh := entries[index].instance as MeshInstance3D
		if not reasons[index].is_empty():
			_refuse(result, field, mesh, reasons[index])
		else:
			result.candidates.append({"node": mesh, "ownership": Ownership.SHARED if suppressible else Ownership.EXCLUSIVE,
				"source": source if suppressible else null})
	if suppressible and not entries.is_empty():
		result.sources.append(source)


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
static func collect_batches(field: Node3D, natives: Array, wind: Array, shader_cache: Dictionary, result: Dictionary,
		engine_rules: bool = false) -> void:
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
		var reason := batch_reason(batch, field, owner_name, wind, native, shader_cache, engine_rules)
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
		if person:
			ownership = Ownership.TRACED_ONLY # nothing to own: no shadow-map shadow, and the contact patch stays
		elif native or (batch.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and MULTIMESH_DECAL_OWNERS.has(owner_name)):
			ownership = Ownership.EXCLUSIVE
		elif batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			ownership = Ownership.TRACED_ONLY
		var casting := batch_casting(batch, shader_cache, person)
		(result.multimesh as Array).append({"node": batch, "ownership": ownership,
			"path": str(field.get_path_to(batch)), "items": batch_items(batch.multimesh),
			"surfaces": int(casting.surfaces), "triangles_per_item": int(casting.triangles), "bounds": bounds,
			"people": person, "cue_drawn": person and people_cue_drawn(batch, field)})


## Why the MultiMesh `batch` (under the prop owner `owner`, "" for none) is not traced, or "". Class first (people,
## vegetation, birds, other owners, animation), then the mesh rules of `admission_reason` under engine rules, with
## `multimesh_` reasons: cast_shadow Off does not refuse (TRACED_ONLY), a far cut-off range does not, a LOD set does,
## flat items (mesh bounds x item scale lower than FLAT_M) and ground-overlay names do. People (VQ-RT-M1a) only under
## `engine_rules`, never as a field-policy native caster, with the people's shader exempt from the alpha-test and
## vertex-motion refusals (every other material still refuses).
static func batch_reason(batch: MultiMeshInstance3D, field: Node, owner: String = "", wind: Array = [],
		native: bool = false, shader_cache: Dictionary = {}, engine_rules: bool = false) -> String:
	var path := str(field.get_path_to(batch)) if field != null and field.is_ancestor_of(batch) else str(batch.name)
	if _vegetation == null:
		_vegetation = RegEx.create_from_string("(?i)vegetation|botanical|woodland|hedge|meadow|tree|grass|clover|flower"
			+ "|fern|shrub|bush|reed|lily|nymphaea|plant|corn|wheat|foliage")
	if owner.is_empty():
		if _under(batch, field, "Birds"):
			return "multimesh_birds"
		return "multimesh_vegetation" if _vegetation.search(path) != null else "multimesh_owner"
	var person := is_person(batch)
	if person and (not engine_rules or owner != "Population"):
		return "multimesh_population"
	if person and native:
		return "multimesh_population_native" # casts with its real alpha cut in the shadow maps under Native
	if not person and _vegetation.search(path) != null:
		return "multimesh_vegetation"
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
	return batch_surface_reason(batch, shader_cache, person)


## The surface rules for every triangle surface of the batch's mesh: blended surfaces are left out (the engine skips
## them), any other refusal (alpha test, vertex motion, unshaded, ...) refuses the batch; at least one must cast.
## `people`: surfaces drawn with the people's shader cast solid (people_material_reason).
static func batch_surface_reason(batch: MultiMeshInstance3D, shader_cache: Dictionary = {}, people: bool = false) -> String:
	var mesh := batch.multimesh.mesh
	var casting := 0
	for surface in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var material: Material = batch.material_override if batch.material_override != null else mesh.surface_get_material(surface)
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
## `people`: as batch_surface_reason.
static func batch_casting(batch: MultiMeshInstance3D, shader_cache: Dictionary = {}, people: bool = false) -> Dictionary:
	var mesh := batch.multimesh.mesh
	var surfaces := 0
	var triangles := 0
	for surface in mesh.get_surface_count():
		if mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var material: Material = batch.material_override if batch.material_override != null else mesh.surface_get_material(surface)
		var reason := people_material_reason(material, shader_cache) if people else material_reason(material, shader_cache)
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
## refused (`multimesh_cap`). Returns {batches: [{node, exclusive, path, items, surfaces, instances, triangles_per_item,
## triangles, bounds, transform, multimesh: WeakRef, mesh: WeakRef, instance_count, visible_count}], refused, items,
## instances, triangles}.
static func prepare_batches(candidates: Array, refused_in: Array, observer: Vector3, reach_m: float = WORLD_REACH_M,
		max_instances: int = MAX_MULTIMESH_INSTANCES) -> Dictionary:
	var refused: Array = refused_in.duplicate()
	var near: Array[Dictionary] = []
	for candidate: Dictionary in candidates:
		if box_within_reach(candidate.bounds, observer, reach_m):
			near.append(candidate)
		else:
			refused.append({"node": candidate.node, "path": candidate.path, "reason": "multimesh_out_of_reach"})
	var order: Array = range(near.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var da := ((near[a].bounds as AABB).get_center() - observer).length_squared()
		var db := ((near[b].bounds as AABB).get_center() - observer).length_squared()
		return da < db if da != db else a < b)
	var batches: Array[Dictionary] = []
	var items := 0
	var instances := 0
	var triangles := 0
	var capped := false
	for index: int in order:
		var candidate := near[index]
		var batch_instances := int(candidate.items) * int(candidate.surfaces)
		if batch_instances > max_instances or capped or instances + batch_instances > max_instances:
			capped = capped or batch_instances <= max_instances
			refused.append({"node": candidate.node, "path": candidate.path, "reason": "multimesh_cap"})
			continue
		var node := candidate.node as MultiMeshInstance3D
		var batch_triangles := int(candidate.triangles_per_item) * int(candidate.items)
		# A people batch a projected cue may draw is traced only (never owned) and marked with the exclusive state
		# (while the projected cues are off), as engine_scene.gd sync_exclusive marks `exclusive` entries.
		batches.append({"node": node, "exclusive": int(candidate.ownership) == Ownership.EXCLUSIVE
			or bool(candidate.get("cue_drawn", false)), "people": bool(candidate.get("people", false)),
			"traced_only": int(candidate.ownership) == Ownership.TRACED_ONLY, "path": candidate.path,
			"items": int(candidate.items), "surfaces": int(candidate.surfaces), "instances": batch_instances,
			"triangles_per_item": int(candidate.triangles_per_item), "triangles": batch_triangles,
			"bounds": candidate.bounds, "transform": node.global_transform, "multimesh": weakref(node.multimesh),
			"mesh": weakref(node.multimesh.mesh), "instance_count": node.multimesh.instance_count,
			"visible_count": node.multimesh.visible_instance_count})
		items += int(candidate.items)
		instances += batch_instances
		triangles += batch_triangles
	return {"batches": batches, "refused": refused, "items": items, "instances": instances, "triangles": triangles}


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
		result.multimesh = prepare_batches(collected.multimesh, collected.get("multimesh_refused", []), observer, reach_m)
	return result


## VQ-RT-E4 engine rules: the plan of `prepare` without chunks, spheres or triangle caps (the engine builds one BLAS
## per mesh surface and its own spheres). Units (a SHARED projector source's meshes together) within the reach are
## listed node by node with their class; `triangles` counts their casting surfaces. Nodes carry `traced_only`.
static func prepare_nodes(collected: Dictionary, observer: Vector3 = Vector3.ZERO, reach_m: float = WORLD_REACH_M) -> Dictionary:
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
		units.append({"nodes": [candidate.node], "ownership": int(candidate.ownership), "source": source})
	var nodes: Array[Dictionary] = []
	var paths: Array[String] = []
	var sources: Array[Node3D] = []
	var triangles := 0
	var counts := {"shared": 0, "exclusive": 0, "traced_only": 0}
	for unit: Dictionary in units:
		if not within_reach(unit.nodes, observer, reach_m):
			for node: Node in unit.nodes:
				refused.append({"node": node, "path": str(node.name), "reason": "out_of_reach"})
			continue
		var unit_triangles := 0
		for node: Node in unit.nodes:
			unit_triangles += casting_triangles(node as MeshInstance3D)
		if unit_triangles == 0:
			for node: Node in unit.nodes:
				refused.append({"node": node, "path": str(node.name), "reason": "no_casting_surface"})
			continue
		triangles += unit_triangles
		var ownership := int(unit.ownership)
		var label: String = ["shared", "exclusive", "traced_only"][ownership]
		for node: Node in unit.nodes:
			nodes.append({"node": node, "exclusive": ownership == Ownership.EXCLUSIVE,
				"traced_only": ownership == Ownership.TRACED_ONLY, "transform": (node as Node3D).global_transform,
				"triangles": casting_triangles(node as MeshInstance3D), "source": unit.source})
			paths.append(str(node.name) + ("" if ownership == Ownership.SHARED else " (%s)" % label))
			counts[label] = int(counts[label]) + 1
		if unit.source != null:
			sources.append(unit.source)
	var result := {"chunks": [], "nodes": nodes, "admitted_paths": paths, "sources": sources, "refused": refused,
		"triangles": triangles, "spheres_shared": [] as Array[Vector4], "spheres_all": [] as Array[Vector4],
		"observer": observer, "error": "", "engine_rules": true, "classes": counts}
	if collected.has("multimesh"):
		result.multimesh = prepare_batches(collected.multimesh, collected.get("multimesh_refused", []), observer, reach_m)
	return result


## Triangles of the natively casting (non-blended) triangle surfaces of `node`, from index counts (no copy).
static func casting_triangles(node: MeshInstance3D) -> int:
	if node == null or node.mesh == null:
		return 0
	var total := 0
	for surface in node.mesh.get_surface_count():
		if node.mesh is ArrayMesh and (node.mesh as ArrayMesh).surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		if surface_reason(node, surface).is_empty():
			total += surface_triangles(node.mesh, surface)
	return total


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
