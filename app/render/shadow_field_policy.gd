## Own the existing field projections and the bounded Native comparison casters.
## Discover source geometry once at attachment or manager replacement, never per frame.
extends Node

const ShadowSettings = preload("res://render/shadow_settings.gd")
const FieldShadows = preload("res://render/field_projected_shadows.gd")
const ProjectedShadow = preload("res://render/projected_shadow.gd")
const SkyLight := preload("res://render/world/sky_light.gd")
const Scenery := preload("res://scenery/scenery.gd")
const OPAQUE_SHELTER_SHADER := "res://scenery/pit_shelter_roof.gdshader"
const MAX_SHELTER_MESHES := 2
const OPAQUE_CUE_SHADERS := [
	"res://render/pilot_station.gdshader", "res://render/flightline_barrier.gdshader",
	"res://render/windsock_support.gdshader", "res://render/windsock_fabric.gdshader",
]
## VQ-RT-S5: a ray-traced world owner (render/ray_tracing/controller.gd) joins this group. It hands its field casters
## back before this policy snapshots or restores their cast settings and takes them again afterwards, so a saved prior
## never records the temporary Off of a ray-traced caster.
const RT_WORLD_OWNERS := &"ray_tracing_world_owners"

var _manager: Node
var _club_aircraft: MeshInstance3D
var _pilot: Dictionary = {}
var _planes: Array[MeshInstance3D] = []
var _prior_visibility: Array[bool] = []
var _enabled := true
var _revision := -1
var _native_casters: Array[GeometryInstance3D] = []
var _native_active := false
## LGT-41: open shelters have no projected cue, so without a cast their floor lay in full sun under a closed roof. With
## natural light they cast wherever the sun has native maps, in Automatic too. A subset of _native_casters.
var _shelters: Array[GeometryInstance3D] = []
var _shelters_active := false
var _diagnostics: Dictionary = {}


static func attach(field: Node3D, field_data: Dictionary = {}) -> void:
	var policy := new()
	policy.name = "ShadowFieldPolicy"
	policy._pilot = (field_data.get("pilot", {}) as Dictionary).duplicate(true)
	policy._capture(field, field.get_node_or_null("ProjectedFieldShadows"))
	if policy._manager == null and policy._planes.is_empty() and policy._native_casters.is_empty():
		policy.free()
		return
	field.add_child(policy)
	field.set_meta("shadow_field_policy", policy)
	policy.apply_shadow_policy()


func _ready() -> void:
	add_to_group("shadow_policy_consumers")
	process_priority = -100
	# The manager's own _ready may have reapplied lighting as a detached field entered the tree.
	apply_shadow_policy(true)


func _process(_delta: float) -> void:
	if _revision != ShadowSettings.revision:
		apply_shadow_policy()


func bind_club_aircraft(carrier: MeshInstance3D) -> void:
	_club_aircraft = carrier
	apply_shadow_policy(true)


func refresh_club_geometry() -> void:
	if is_instance_valid(_manager) and is_instance_valid(_club_aircraft) and ShadowSettings.shadow_core_enabled():
		_manager.clear_club_map()
		_manager.apply(_manager.snapshot)


func apply_shadow_policy(force: bool = false) -> void:
	var enabled := ShadowSettings.projected_enabled()
	if not force and _revision == ShadowSettings.revision:
		return
	_revision = ShadowSettings.revision
	# VQ-RT-S5: the hand-over spans the whole application, so the world owner takes its casters back only once the
	# cues' new state below is in force (projected_cues_shown).
	_notify_world_owners(&"yield_world_casters")
	var effective := ShadowSettings.effective()
	_set_native_casters(str(effective.technique) == "native" and bool(effective.native))
	_set_shelter_casters(bool(effective.native) and SkyLight.enabled)
	var changed := false
	if is_instance_valid(_manager) and is_instance_valid(_club_aircraft):
		var carrier := _club_aircraft if enabled and ShadowSettings.shadow_core_enabled() else null
		var profile: Dictionary = effective.get("core", {})
		changed = _manager.club_aircraft != carrier or _manager.club_profile != profile
		_manager.club_profile = profile
		if changed and carrier != null and carrier == _manager.club_aircraft and _manager.club_map != null \
				and _manager.club_map.reuse_maps(profile):
			changed = false
		if changed:
			_manager.clear_club_map()
			_manager.club_aircraft = carrier
	if not enabled:
		if _enabled:
			_prior_visibility.clear()
			for plane in _planes:
				_prior_visibility.append(plane.visible if is_instance_valid(plane) else false)
		for plane in _planes:
			if is_instance_valid(plane):
				plane.visible = false
		_disable_projectors()
	elif not _enabled or changed:
		if not _enabled:
			_restore_planes()
		if is_instance_valid(_manager):
			_manager.apply(_manager.snapshot)
	_enabled = enabled
	Scenery.apply_shadow_policy(get_parent() as Node3D, _shelters.filter(is_instance_valid).map(
		func(shelter: Node) -> String: return str(shelter.name)) if _shelters_active else [])
	_notify_world_owners(&"resume_world_casters")


## VQ-RT-S5: the field meshes and batches this policy casts natively under the Native technique (a copy).
func native_casters() -> Array[GeometryInstance3D]:
	return _native_casters.duplicate()


## VQ-RT-S5: whether the projected field cues and contact decals are drawn under the state applied now.
func projected_cues_shown() -> bool:
	return _enabled


## Replace a retired manager only on a lighting commit; the normal revision poll is constant work.
func apply_lighting(lighting: Dictionary) -> void:
	var field := get_parent() as Node3D
	var current := field.get_node_or_null("ProjectedFieldShadows")
	if current != _manager:
		_notify_world_owners(&"yield_world_casters") # the old manager's hidden cues and saved casts go back first
		_set_native_casters(false)
		_set_shelter_casters(false)
		var was_suppressed := not _enabled
		if was_suppressed:
			_restore_planes()
		_enabled = true
		_capture(field, current)
		if was_suppressed:
			_hide_managed_fallbacks(field)
		_revision = -1
		apply_shadow_policy(true)
		_notify_world_owners(&"resume_world_casters")
	else:
		apply_shadow_policy()
	if not is_instance_valid(_manager):
		return
	if _enabled:
		_manager.apply(lighting)
	else:
		_manager.snapshot = lighting.duplicate(true)


func _restore_planes() -> void:
	for index in mini(_planes.size(), _prior_visibility.size()):
		if is_instance_valid(_planes[index]):
			_planes[index].visible = _prior_visibility[index]


func _capture(field: Node3D, manager: Node) -> void:
	_manager = manager
	_planes.clear()
	_native_casters.clear()
	_shelters.clear()
	_diagnostics = {"active": false, "source_meshes": 0, "population_batches": 0,
		"skipped_material": 0, "skipped_population_range": 0, "selected_cells": 0,
		"shelter_meshes": 0, "skipped_shelter_range": 0, "skipped_shelter_budget": 0,
		"enabled_from_off": 0, "already_casting": 0,
		"skipped_reasons": {}, "skipped_examples": [],
		"max_shelter_meshes": MAX_SHELTER_MESHES,
		"max_scenery_range_m": FieldShadows.MAX_SCENERY_RANGE}
	var cues := field.get_node_or_null("FlightCueShadows") as MeshInstance3D
	if cues != null:
		_planes.append(cues)
	var scenery := field.get_node_or_null("Scenery") as Node3D
	if scenery != null:
		for child: Node in scenery.get_children():
			if child is MeshInstance3D and (str(child.name).begins_with("shadows_") or child.name == "PopulationContacts"):
				_planes.append(child as MeshInstance3D)
	if is_instance_valid(_manager):
		var selected_cells: Dictionary = {}
		for projector: Node in _manager.projectors:
			var source := projector.get("source") as Node3D
			if not is_instance_valid(source):
				continue
			_collect_source(source, source)
			if scenery != null and source.get_parent() == scenery and str(source.name).begins_with("cell_"):
				var parts := str(source.name).split("_")
				if parts.size() == 3:
					selected_cells[Vector2i(int(parts[1]), int(parts[2]))] = projector
		_diagnostics.selected_cells = selected_cells.size()
		_collect_population(scenery, selected_cells)
	_collect_shelters(scenery)
	if _manager != null or not _planes.is_empty() or not _native_casters.is_empty():
		field.set_meta("shadow_native_casters", _diagnostics)


func _hide_managed_fallbacks(field: Node3D) -> void:
	if not is_instance_valid(_manager):
		return
	var scenery := field.get_node_or_null("Scenery") as Node3D
	for projector: Node in _manager.projectors:
		var source := projector.get("source") as Node3D
		if not is_instance_valid(source):
			continue
		if source.get_parent() == field:
			var cues := field.get_node_or_null("FlightCueShadows") as MeshInstance3D
			if cues != null:
				cues.visible = false
		elif scenery != null and source.get_parent() == scenery and str(source.name).begins_with("cell_"):
			var old := scenery.get_node_or_null(NodePath(str(source.name).replace("cell_", "shadows_"))) as MeshInstance3D
			if old != null:
				old.visible = false


func _collect_source(node: Node, source: Node3D) -> void:
	if node != source:
		if node is Node3D and not (node as Node3D).visible:
			return
		var node_name := str(node.name).to_lower()
		if node_name == "propeller" or node_name.contains("shadow") or node_name == "soilcollars":
			return
	if node is MeshInstance3D:
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh != null and mesh_node.mesh.get_surface_count() > 0:
			var reason := _rejection(mesh_node, mesh_node.mesh)
			if reason.is_empty():
				_add_caster(mesh_node, false)
			else:
				_skip(mesh_node, reason)
	for child: Node in node.get_children():
		if not child is MultiMeshInstance3D:
			_collect_source(child, source)


## A MultiMesh casts every instance together. Admit only complete, in-range batches whose
## placements all belong to selected projected cells; mixed batches remain off. SA-18: alpha-cut people cast natively.
func _collect_population(scenery: Node3D, selected_cells: Dictionary) -> void:
	if scenery == null or selected_cells.is_empty() or _pilot.is_empty():
		return
	var population := scenery.get_node_or_null("Population") as Node3D
	if population == null:
		return
	var eligible_batches: Array[MultiMeshInstance3D] = []
	for child: Node in population.get_children():
		if not child is MultiMeshInstance3D or not (child as MultiMeshInstance3D).visible:
			continue
		var batch := child as MultiMeshInstance3D
		var asset := str(batch.get_meta("source_asset", ""))
		if asset not in ["standing", "sitting", "pilot"] or batch.multimesh == null or batch.multimesh.mesh == null:
			continue
		var count := batch.multimesh.instance_count
		var placements: Array = batch.get_meta("placements", [])
		var transforms: Array = batch.get_meta("instance_transforms", [])
		if count == 0 or placements.size() < count or transforms.size() < count:
			continue
		var batch_reason := _rejection(batch, batch.multimesh.mesh)
		if not batch_reason.is_empty():
			_skip(batch, batch_reason)
			continue
		eligible_batches.append(batch)
	if eligible_batches.is_empty():
		return
	var pilot := Vector2(float(_pilot.east), -float(_pilot.north))
	var candidates: Array[MeshInstance3D] = []
	for child: Node in scenery.get_children():
		if not child is MeshInstance3D or not str(child.name).begins_with("cell_"):
			continue
		var cell := child as MeshInstance3D
		if cell.mesh == null:
			continue
		var box := cell.mesh.get_aabb()
		var center := box.get_center()
		if box.size.y >= 0.08 and Vector2(center.x, center.z).distance_to(pilot) <= FieldShadows.MAX_SCENERY_RANGE:
			candidates.append(cell)
	var owners: Dictionary = FieldShadows.population_cell_owners(candidates, population, pilot)
	for batch in eligible_batches:
		var asset := str(batch.get_meta("source_asset", ""))
		var mesh := batch.multimesh.mesh
		var placements: Array = batch.get_meta("placements", [])
		var transforms: Array = batch.get_meta("instance_transforms", [])
		var count := batch.multimesh.instance_count
		var faces := mesh.get_faces()
		if faces.is_empty():
			continue
		var eligible := true
		for index in count:
			var placement: Dictionary = placements[index]
			var pos: Vector3 = (placement.get("transform", Transform3D.IDENTITY) as Transform3D).origin
			var id := "%s:%d" % [str(batch.get_meta("asset_key", asset)), index]
			if not owners.has(id) or not selected_cells.has(owners[id]) \
					or Vector2(pos.x, pos.z).distance_to(pilot) > FieldShadows.MAX_SCENERY_RANGE \
					or int((selected_cells[owners[id]] as Node).get_meta("population_triangles", 0)) <= 0:
				eligible = false
				break
			var cell: Node3D = (selected_cells[owners[id]] as Node).get("source")
			var to_cell: Transform3D = cell.transform.affine_inverse() * population.transform * batch.transform * transforms[index]
			var has_projected_face := false
			for point: Vector3 in faces:
				if (to_cell * point).y > 0.04:
					has_projected_face = true
					break
			if not has_projected_face:
				eligible = false
				break
		if not eligible:
			_diagnostics.skipped_population_range += 1
		else:
			_add_caster(batch, true)


## Separate shelter meshes are baked in scenery coordinates. Admit at most two whose
## complete transformed horizontal bounds fit within the existing near-field radius.
func _collect_shelters(scenery: Node3D) -> void:
	if scenery == null or _pilot.is_empty():
		return
	var pilot := Vector2(float(_pilot.east), -float(_pilot.north))
	var candidates: Array[Dictionary] = []
	for child: Node in scenery.get_children():
		if not child is MeshInstance3D or not str(child.name).begins_with("PitShelter_"):
			continue
		var shelter := child as MeshInstance3D
		if not shelter.visible:
			continue
		if shelter.mesh == null or shelter.mesh.get_surface_count() != 1:
			_skip(shelter, "shelter_surfaces")
			continue
		var material: Material = shelter.material_override if shelter.material_override != null else shelter.get_active_material(0)
		var shader: Shader = (material as ShaderMaterial).shader if material is ShaderMaterial else null
		if shader == null or shader.resource_path != OPAQUE_SHELTER_SHADER:
			_skip(shelter, "shelter_shader")
			continue
		var shelter_reason := _rejection(shelter, shelter.mesh, true)
		if not shelter_reason.is_empty():
			_skip(shelter, shelter_reason)
			continue
		var bounds: AABB = (scenery.transform * shelter.transform) * shelter.mesh.get_aabb()
		var center := bounds.get_center()
		var furthest := Vector2(absf(center.x - pilot.x) + bounds.size.x * 0.5,
			absf(center.z - pilot.y) + bounds.size.z * 0.5)
		if not is_finite(furthest.x) or not is_finite(furthest.y) \
				or furthest.length_squared() > FieldShadows.MAX_SCENERY_RANGE * FieldShadows.MAX_SCENERY_RANGE:
			_diagnostics.skipped_shelter_range += 1
			continue
		candidates.append({"node": shelter, "distance_squared": Vector2(center.x, center.z).distance_squared_to(pilot)})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.distance_squared != b.distance_squared:
			return float(a.distance_squared) < float(b.distance_squared)
		return str((a.node as Node).name) < str((b.node as Node).name))
	for index in candidates.size():
		if index >= MAX_SHELTER_MESHES:
			_diagnostics.skipped_shelter_budget += 1
			continue
		var shelter := candidates[index].node as MeshInstance3D
		if not _native_casters.has(shelter):
			_add_caster(shelter, false)
			_shelters.append(shelter)
			_diagnostics.shelter_meshes += 1


func _opaque_mesh(node: GeometryInstance3D, mesh: Mesh, allow_shelter_shader: bool = false) -> bool:
	return _rejection(node, mesh, allow_shelter_shader).is_empty()


## SA-18: why a candidate is not a native caster ("" when it is admitted). Reasons are reported, not guessed later.
## Admission follows what the engine actually casts (SA-05, measured on Forward+ and Compatibility): opaque, depth
## pre-pass and alpha-tested (scissor/hash) materials cast with their real coverage, including a shader's vertex
## animation; blended materials cast nothing and stay out. Unshaded lamps/emitters stay out by policy.
func _rejection(node: GeometryInstance3D, mesh: Mesh, allow_shelter_shader: bool = false) -> String:
	if node.material_overlay != null:
		return "material_overlay"
	for index in mesh.get_surface_count():
		var material: Material = node.material_override
		if material == null:
			material = (node as MeshInstance3D).get_active_material(index) if node is MeshInstance3D else mesh.surface_get_material(index)
		if material == null:
			continue # Godot's default surface material is opaque.
		if material.next_pass != null:
			return "next_pass"
		if material is BaseMaterial3D:
			if material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				return "unshaded"
			if material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
				return "blended"
		elif material is ShaderMaterial:
			if material.shader == null:
				return "shader_missing"
			var shader_path: String = material.shader.resource_path
			if shader_path in OPAQUE_CUE_SHADERS or (allow_shelter_shader and shader_path == OPAQUE_SHELTER_SHADER):
				continue
			if ProjectedShadow._shader_blends(material.shader):
				return "blended_shader:" + (shader_path.get_file() if not shader_path.is_empty() else "inline")
			if _unshaded_shader(material.shader):
				return "unshaded"
		else:
			return "material_class:" + material.get_class()
	return "" if mesh.get_surface_count() > 0 else "no_surfaces"


static var _unshaded_mode: RegEx = null


static func _unshaded_shader(shader: Shader) -> bool:
	if _unshaded_mode == null:
		_unshaded_mode = RegEx.create_from_string("\\brender_mode\\b[^;]*\\bunshaded\\b")
	return _unshaded_mode.search(shader.code) != null


func _skip(node: Node, reason: String) -> void:
	_diagnostics.skipped_material += 1
	var reasons: Dictionary = _diagnostics.skipped_reasons
	reasons[reason] = int(reasons.get(reason, 0)) + 1
	var examples: Array = _diagnostics.skipped_examples
	if examples.size() < 16:
		examples.append("%s: %s" % [str(node.name), reason])


func _add_caster(caster: GeometryInstance3D, population: bool) -> void:
	if _native_casters.has(caster):
		return
	_native_casters.append(caster)
	_diagnostics.population_batches += 1 if population else 0
	_diagnostics.source_meshes += 0 if population else 1


func _set_native_casters(active: bool) -> void:
	if active == _native_active:
		return
	_notify_world_owners(&"yield_world_casters")
	_diagnostics.enabled_from_off = 0
	_diagnostics.already_casting = 0
	for caster in _native_casters:
		if not is_instance_valid(caster):
			continue
		if active:
			if caster.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				_diagnostics.enabled_from_off += 1
			else:
				_diagnostics.already_casting += 1
		_request_cast(caster, &"field", active)
	_native_active = active
	_diagnostics.active = active
	_notify_world_owners(&"resume_world_casters")


func _set_shelter_casters(active: bool) -> void:
	if active == _shelters_active:
		return
	_shelters_active = active
	_notify_world_owners(&"yield_world_casters")
	for shelter in _shelters:
		if is_instance_valid(shelter):
			_request_cast(shelter, &"shelter", active)
	_notify_world_owners(&"resume_world_casters")


## A shelter can serve both the directional field policy and a night work light.
## Release the original cast setting only after the final source relinquishes it.
static func apply_fixture_casters(previous: Array[GeometryInstance3D], requested: Array[GeometryInstance3D]) -> void:
	if previous == requested: return
	_notify_world_owners(&"yield_world_casters")
	for caster in previous:
		if is_instance_valid(caster) and caster not in requested:
			_request_cast(caster, &"fixtures", false)
	for caster in requested:
		if is_instance_valid(caster) and caster not in previous:
			_request_cast(caster, &"fixtures", true)
	_notify_world_owners(&"resume_world_casters")


static func _request_cast(caster: GeometryInstance3D, owner_id: StringName, wants_cast: bool) -> void:
	const KEY := &"field_cast_owners"
	var owners: Dictionary = caster.get_meta(KEY, {})
	if wants_cast:
		if owners.is_empty():
			owners["original"] = caster.cast_shadow
		owners[owner_id] = true
		caster.set_meta(KEY, owners)
		if caster.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			# Cloth is one deformed sheet; both faces must cast toward the nearby lamp.
			caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if caster.get_meta("wind_cue_kind", "") == "flag" \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	elif owners.erase(owner_id) and owners.size() == 1:
		caster.cast_shadow = owners.original
		caster.remove_meta(KEY)


static func _notify_world_owners(method: StringName) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.call_group(RT_WORLD_OWNERS, method)


func _disable_projectors() -> void:
	if not is_instance_valid(_manager):
		return
	_manager.set_process(false)
	for projector: Node in _manager.projectors:
		var request: Array = projector.get("_last_request")
		if request.size() == 4:
			projector.refresh(request[0], request[1], request[2], false)
		else:
			projector.refresh(float(projector.get_meta("soft_height", 0.0)), Vector3.UP, 0.0, false)
