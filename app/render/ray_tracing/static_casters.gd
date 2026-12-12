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
extends RefCounted

const Projected := preload("res://render/projected_shadow.gd")
const SceneGeometry := preload("res://render/ray_tracing/scene_geometry.gd")

enum Ownership { SHARED, EXCLUSIVE }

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

static var _vertex_write: RegEx = null
static var _include: RegEx = null
static var _comments: RegEx = null
static var _unshaded: RegEx = null


## Main thread, once per flight. Returns {candidates: [{node, ownership, source}], refused: [{node, path, reason}],
## sources: [Node3D]} where `sources` are the projector sources whose cue the controller hides while it owns them.
static func collect(field: Node3D) -> Dictionary:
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
				visited, shader_cache, result)
	# Native casters outside every projector (pit shelters, people batches).
	for caster: Variant in natives:
		if not is_instance_valid(caster) or visited.has(caster):
			continue
		visited[caster] = true
		if not caster is MeshInstance3D:
			_refuse(result, field, caster, "multimesh" if caster is MultiMeshInstance3D else "not_a_mesh")
			continue
		var reason := animated_reason(caster, field, wind)
		if reason.is_empty():
			reason = admission_reason(caster, false, shader_cache)
		if reason.is_empty():
			result.candidates.append({"node": caster, "ownership": Ownership.EXCLUSIVE, "source": null})
		else:
			_refuse(result, field, caster, reason)
	# Anything else under Scenery that casts natively in every technique.
	var scenery := field.get_node_or_null(SCENERY)
	if scenery != null:
		_walk_scenery(field, scenery, wind, visited, shader_cache, result)
	return result


## One projector source: SHARED when every mesh its cue draws is admitted and it draws no people, EXCLUSIVE otherwise.
static func _collect_source(field: Node3D, source: Node3D, carries_people: bool, natives: Array, wind: Array,
		visited: Dictionary, shader_cache: Dictionary, result: Dictionary) -> void:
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
			reason = admission_reason(mesh, false, shader_cache)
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
		result: Dictionary) -> void:
	for child: Node in node.get_children():
		if node.get_parent() == field and node.name == SCENERY:
			var child_name := str(child.name)
			if child_name in SCENERY_SKIP or SCENERY_SKIP_PREFIXES.any(func(p: String) -> bool: return child_name.begins_with(p)):
				continue
		if child is MeshInstance3D and not visited.has(child):
			var mesh := child as MeshInstance3D
			var reason := admission_reason(mesh, true, shader_cache)
			if reason.is_empty():
				reason = animated_reason(mesh, field, wind)
			if reason.is_empty():
				result.candidates.append({"node": mesh, "ownership": Ownership.SHARED, "source": null})
			else:
				_refuse(result, field, mesh, reason)
		elif child is MultiMeshInstance3D and not visited.has(child) \
				and (child as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			_refuse(result, field, child, "multimesh")
		_walk_scenery(field, child, wind, visited, shader_cache, result)


## Why `node` is not a static world caster, or "" when its geometry may be traced. `require_cast`: the mesh must cast
## natively now (cast_shadow not Off); field-policy casters are judged by material only.
static func admission_reason(node: MeshInstance3D, require_cast: bool = true, shader_cache: Dictionary = {}) -> String:
	if require_cast and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		return "cast_shadow_off"
	if node.mesh == null or node.mesh.get_surface_count() == 0:
		return "no_mesh"
	if not (node.is_visible_in_tree() if node.is_inside_tree() else node.visible):
		return "hidden"
	if node.visibility_range_begin > 0.0 or node.visibility_range_end > 0.0:
		return "visibility_range" # the shadow maps drop it with distance; a traced copy would not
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


## "" when the surface casts solid, "blended" when it casts nothing natively (dropped from the traced geometry), or
## the reason that keeps the whole mesh in the shadow maps.
static func surface_reason(node: MeshInstance3D, surface: int, shader_cache: Dictionary = {}) -> String:
	var material := node.get_active_material(surface)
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
	result.refused.append({"node": node, "path": str(field.get_path_to(node)) if field.is_ancestor_of(node) else str(node.name),
		"reason": reason})


## Main thread. Builds the traced geometry for `collected` (from `collect`): units (one per hidden projector source, or
## one per mesh), the reach filter and the total and per-chunk triangle caps around `observer` (the pilot camera at
## flight load), world-space chunks validated by SceneGeometry and the merged spheres, verified to contain every chunk.
## Returns {chunks: [{geometry, exclusive, triangles, bounds, units}], nodes: [{node, exclusive, transform}],
## sources: [Node3D], refused: [...], spheres_shared, spheres_all, triangles, error}. With a non-empty `error` nothing
## may be traced.
static func prepare(collected: Dictionary, observer: Vector3 = Vector3.ZERO, reach_m: float = WORLD_REACH_M) -> Dictionary:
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
	return {"chunks": chunks if error.is_empty() else [], "nodes": nodes if error.is_empty() else [],
		"admitted_paths": paths, "sources": sources if error.is_empty() else [], "refused": refused,
		"triangles": triangles if error.is_empty() else 0, "spheres_shared": spheres_shared, "spheres_all": spheres_all,
		"observer": observer, "error": error}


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
