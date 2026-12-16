## AS-VF-OPT-02: a batched copy of an imported aircraft's rigid, opaque meshes for
## the views where the aircraft is small. Each batch holds the imported mesh LOD
## that Godot would itself accept at the switch size (meshes with an authored LOD
## bias above one stay separate), so only the instance and draw-call count changes.
##
## Presentation only. The batches are rendering-server instances, not nodes, and
## the separate meshes keep their node state (`visible`, `layers`, materials,
## names). Tree walkers, the wreck copy, the shadow mask and paint tools therefore
## see exactly the aircraft they saw before.
extends Node

const Detail := preload("res://render/aircraft_detail.gd")

const Reconstruction := preload("res://render/reconstruction.gd")

const NODE_NAME := &"FlightShell"
## Largest imported LOD error (mesh metres) batched into the shell.
const BASE_ERROR_M := 0.002
## Leave the shell only after the view needs clearly more than it holds.
const EXIT_RATIO := 0.8
## Never batch a group that saves fewer draws than this.
const MIN_SAVED_DRAWS := 2
## Cameras of other viewports that can frame the aircraft larger than the main view
## (the magnifier inset). The shell must suit the most demanding of them.
const VIEWER_GROUP := &"openrc_aircraft_close_view"
## Frames between checks that batched parts still use the materials they were built with.
const MATERIAL_CHECK_FRAMES := 120
## View error (metres per LOD-threshold pixel) from which untextured parts share
## vertex-coloured materials: same geometry and colours, a few gloss classes.
const FLAT_ERROR_M := {"low": 0.004, "balanced": 0.010}
enum {KIND_DETAIL, KIND_EXACT, KIND_FLAT, KIND_SHADOW}

var active := false
## The untextured parts currently draw from the vertex-coloured batches.
var flat := false
## Developer comparison: empty follows the view; "separate", "exact" or "flat" holds one form.
var forced := ""
var stats := {}
var _aircraft: Node3D
var _moving: Array[Node3D] = []
var _excluded: Array[Node3D] = []
## {kind, carrier, mesh, instance (RID), members: Array[MeshInstance3D], interior, range_end}.
## DETAIL holds textured surfaces; EXACT and FLAT are the two forms of the untextured
## ones; SHADOW is a carrier's whole casting silhouette.
var _batches: Array[Dictionary] = []
## Every separate mesh a batch replaces, with the materials it was batched with.
var _covered: Array[MeshInstance3D] = []
var _covered_materials: Array[Array] = []
var _centre := Vector3.ZERO
var _radius := 1.0
var _valid := false
var _bound := false
var _retired := false
var _resync := false
var _applied_layers := -1
var _material_frame := 0
var _scenario := RID()
static var _shadow_material: StandardMaterial3D


## Attach an unbuilt shell to `root`. `moving` lists every node whose local transform
## can change after build (hinges, wheels, linkages); a mesh keeps following the
## nearest such ancestor. `excluded` subtrees keep their own meshes (a rotor's blur
## rig shows and hides its blades). Nothing is batched until prepare(), so menus and
## previews that only show the aircraft up close pay nothing.
static func bind(root: Node3D, moving: Array[Node3D], excluded: Array[Node3D] = []) -> Node:
	if root == null or root.has_node(NodePath(NODE_NAME)): return null
	var controller: Node = new()
	controller.name = NODE_NAME
	controller.process_priority = 1000 # after the flight posed the aircraft, its camera and inset
	controller.process_mode = Node.PROCESS_MODE_ALWAYS # a paused flight still shows and hides its aircraft
	root.visibility_changed.connect(controller._on_aircraft_visibility)
	controller._aircraft = root
	controller._moving = moving.duplicate()
	controller._excluded = excluded.duplicate()
	controller._bound = true
	controller.set_process(false)
	root.add_child(controller)
	return controller


## The controller of a bound aircraft, or null.
static func of(root: Node3D) -> Node:
	return root.get_node_or_null(NodePath(NODE_NAME)) if is_instance_valid(root) else null


## Build the batches, or rebuild them after load-time code replaced materials
## (paint, customization, lights). Call while loading a flight, not during one.
## Returns whether the aircraft now has a usable shell.
static func prepare(root: Node3D) -> bool:
	var controller := of(root)
	if controller == null or controller._retired or not requested(): return false
	if controller._valid and controller._materials_current(): return true
	controller.set_active(false)
	controller._clear()
	controller._valid = false
	if not controller._build():
		controller._retire()
		return false
	controller.set_process(true)
	return true


## Developer comparison switch (OPENRC_AIRCRAFT_FLIGHT_SHELL=off or
## --aircraft-flight-shell=off); it never changes saved graphics preferences.
static func requested() -> bool:
	var value := OS.get_environment("OPENRC_AIRCRAFT_FLIGHT_SHELL").strip_edges().to_lower()
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--aircraft-flight-shell="):
			value = argument.trim_prefix("--aircraft-flight-shell=").strip_edges().to_lower()
	return value not in ["off", "0", "false", "separate"]


## Draw the separate meshes again. `permanent` retires the shell for this aircraft.
static func release(root: Node3D, permanent := false) -> void:
	var controller := of(root)
	if controller == null: return
	controller.set_active(false)
	if permanent: controller._retire()


func _build() -> bool:
	var began := Time.get_ticks_usec()
	var carriers := {}
	for node: Node3D in _moving:
		if is_instance_valid(node): carriers[node] = true
	var skipped := {}
	for node: Node3D in _excluded:
		if is_instance_valid(node): skipped[node] = true
	# {carrier: {[interior, layers]: {material: [records]}}}
	var groups := {}
	var sources := 0
	for mi: MeshInstance3D in _aircraft.find_children("*", "MeshInstance3D", true, false):
		var carrier := _carrier(_aircraft, mi, carriers, skipped)
		if carrier == null or not _batchable(mi) or not _shown(_aircraft, mi): continue
		var to_carrier := _relative(carrier, mi)
		if not _proper(to_carrier.basis): continue
		var mesh := mi.mesh as ArrayMesh
		var records: Array[Dictionary] = []
		for surface in mesh.get_surface_count():
			var material := mi.get_active_material(surface) as BaseMaterial3D
			if material == null or not _supported(material) \
					or mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
				records.clear()
				break
			records.append({instance = mi, to_carrier = to_carrier, material = material, surface = surface})
		if records.is_empty(): continue
		var key := [mi.has_meta(Detail.INTERIOR), mi.layers]
		var by_material: Dictionary = groups.get_or_add(carrier, {}).get_or_add(key, {})
		for record: Dictionary in records:
			by_material.get_or_add(record.material, []).append(record)
			sources += 1
	var shell_surfaces := 0
	var triangles := 0
	var vertices := 0
	var shadow_triangles := 0
	var flat_surfaces := 0
	var bounds := AABB()
	var bounded := false
	for carrier: Node3D in groups:
		# One silhouette per carrier replaces every batched caster in shadow passes.
		var silhouette := PackedVector3Array()
		var probe: MeshInstance3D = null
		for key: Array in groups[carrier]:
			var by_material: Dictionary = groups[carrier][key]
			var count := 0
			for material: BaseMaterial3D in by_material: count += (by_material[material] as Array).size()
			if count - by_material.size() < MIN_SAVED_DRAWS: continue
			var detail := ArrayMesh.new()
			var exact := ArrayMesh.new()
			var members: Array[MeshInstance3D] = []
			var casting := PackedVector3Array()
			# {gloss class: {material, positions, normals, colors, roughness, metallic}}
			var classes := {}
			var failed := false
			for material: BaseMaterial3D in by_material:
				var merged := _merge(by_material[material], material, casting)
				if merged.is_empty():
					failed = true
					break
				var plain := _plain(material)
				var mesh := exact if plain else detail
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged.arrays)
				mesh.surface_set_material(mesh.get_surface_count() - 1, material)
				triangles += (merged.arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
				vertices += (merged.arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				for record: Dictionary in by_material[material]:
					if not members.has(record.instance): members.append(record.instance)
				if not plain: continue
				var gloss := [material.cull_mode, material.metallic >= 0.5,
					0 if material.roughness < 0.3 else (1 if material.roughness < 0.65 else 2),
					material.diffuse_mode, material.specular_mode, material.metallic_specular]
				if not classes.has(gloss):
					classes[gloss] = {material = material, positions = PackedVector3Array(), normals = PackedVector3Array(),
						colors = PackedColorArray(), roughness = 0.0, metallic = 0.0}
				var entry: Dictionary = classes[gloss]
				var corners := (merged.positions as PackedVector3Array).size()
				var colors := PackedColorArray()
				colors.resize(corners)
				colors.fill(material.albedo_color)
				entry.positions.append_array(merged.positions)
				entry.normals.append_array(merged.normals)
				entry.colors.append_array(colors)
				entry.roughness += material.roughness * corners
				entry.metallic += material.metallic * corners
			if failed: continue
			var flat_mesh := ArrayMesh.new()
			for gloss: Array in classes:
				var entry: Dictionary = classes[gloss]
				var corners := (entry.positions as PackedVector3Array).size()
				var source := []
				source.resize(Mesh.ARRAY_MAX)
				source[Mesh.ARRAY_VERTEX] = entry.positions
				source[Mesh.ARRAY_NORMAL] = entry.normals
				source[Mesh.ARRAY_COLOR] = entry.colors
				var indexer := SurfaceTool.new()
				indexer.create_from_arrays(source)
				indexer.index()
				flat_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, indexer.commit_to_arrays())
				var shared := (entry.material as BaseMaterial3D).duplicate() as BaseMaterial3D
				shared.resource_name = "flight_shell_flat"
				shared.albedo_color = Color.WHITE
				shared.vertex_color_use_as_albedo = true
				shared.vertex_color_is_srgb = true
				shared.roughness = entry.roughness / corners
				shared.metallic = entry.metallic / corners
				flat_mesh.surface_set_material(flat_mesh.get_surface_count() - 1, shared)
			silhouette.append_array(casting)
			if probe == null: probe = members[0]
			var off := RenderingServer.SHADOW_CASTING_SETTING_OFF
			if detail.get_surface_count() > 0: _add_batch(KIND_DETAIL, carrier, detail, members, key[0], off)
			if exact.get_surface_count() > 0:
				_add_batch(KIND_EXACT, carrier, exact, members, key[0], off)
				_add_batch(KIND_FLAT, carrier, flat_mesh, members, key[0], off)
			for mesh: ArrayMesh in [detail, exact]:
				if mesh.get_surface_count() == 0: continue
				var box := _relative(_aircraft, carrier) * mesh.get_aabb()
				bounds = box if not bounded else bounds.merge(box)
				bounded = true
			for mi: MeshInstance3D in members:
				_covered.append(mi)
				var materials := []
				for surface in mi.mesh.get_surface_count(): materials.append(mi.get_active_material(surface))
				_covered_materials.append(materials)
			shell_surfaces += detail.get_surface_count() + exact.get_surface_count()
			flat_surfaces += detail.get_surface_count() + flat_mesh.get_surface_count()
		if silhouette.is_empty(): continue
		var source := []
		source.resize(Mesh.ARRAY_MAX)
		source[Mesh.ARRAY_VERTEX] = silhouette
		var indexer := SurfaceTool.new()
		indexer.create_from_arrays(source)
		indexer.index()
		var shadow_mesh := ArrayMesh.new()
		shadow_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, indexer.commit_to_arrays())
		if _shadow_material == null:
			# Depth only, both faces: the airframe's own materials are two-sided.
			_shadow_material = StandardMaterial3D.new()
			_shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
			_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		shadow_mesh.surface_set_material(0, _shadow_material)
		shadow_triangles += silhouette.size() / 3
		var casters: Array[MeshInstance3D] = [probe]
		_add_batch(KIND_SHADOW, carrier, shadow_mesh, casters, false, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	if _batches.is_empty(): return false
	_centre = bounds.get_center()
	_radius = bounds.size.length() * 0.5
	for mi: MeshInstance3D in _covered:
		mi.visibility_changed.connect(_on_source_changed)
		mi.tree_exiting.connect(_on_source_changed)
	_valid = true
	_resync = true
	stats = {sources = sources, covered_meshes = _covered.size(), shell_meshes = _batches.size(),
		shell_surfaces = shell_surfaces, flat_surfaces = flat_surfaces, triangles = triangles, vertices = vertices,
		shadow_triangles = shadow_triangles, build_ms = (Time.get_ticks_usec() - began) / 1000.0}
	return true


func _add_batch(kind: int, carrier: Node3D, mesh: ArrayMesh, members: Array[MeshInstance3D], interior: bool,
		cast: RenderingServer.ShadowCastingSetting) -> void:
	var instance := RenderingServer.instance_create()
	RenderingServer.instance_set_base(instance, mesh.get_rid())
	RenderingServer.instance_set_visible(instance, false)
	RenderingServer.instance_geometry_set_cast_shadows_setting(instance, cast)
	_batches.append({kind = kind, carrier = carrier, mesh = mesh, instance = instance, members = members,
		interior = interior, range_end = -1.0})


static func _carrier(root: Node3D, mi: MeshInstance3D, carriers: Dictionary, skipped: Dictionary) -> Node3D:
	var node: Node = mi
	var carrier: Node3D = null
	while node != root:
		if node == null or skipped.has(node): return null
		if carrier == null and carriers.has(node): carrier = node
		node = node.get_parent()
	return carrier if carrier != null else root


static func _batchable(mi: MeshInstance3D) -> bool:
	var mesh := mi.mesh as ArrayMesh
	if mesh == null or mesh.get_blend_shape_count() != 0 or mi.skin != null: return false
	if mi.material_overlay != null or mi.material_override != null or mi.transparency != 0.0: return false
	if mi.visibility_range_begin != 0.0 or mi.get_child_count() != 0: return false
	# A mesh authored to hold finer LODs than the tier's factor keeps its own selection.
	if (mi.get_meta(Detail.ORIGINAL, Vector2(mi.lod_bias, 0.0)) as Vector2).x > 1.0: return false
	# Per-instance shader values cannot be shared by a batch.
	for property: Dictionary in mi.get_property_list():
		if str(property.name).begins_with("instance_shader_parameters/"): return false
	return true


## Visible along its own chain; the aircraft itself may not be in a tree yet.
static func _shown(root: Node3D, node: Node3D) -> bool:
	var current: Node = node
	while current != root:
		if current == null or (current is Node3D and not (current as Node3D).visible): return false
		current = current.get_parent()
	return true


static func _relative(ancestor: Node3D, node: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node = node
	while current != ancestor and current is Node3D:
		result = (current as Node3D).transform * result
		current = current.get_parent()
	return result


## Opaque materials whose look needs only position, normal, UV and tangent.
static func _supported(material: BaseMaterial3D) -> bool:
	return material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not material.vertex_color_use_as_albedo \
		and not material.detail_enabled and not material.ao_on_uv2 and not material.emission_on_uv2 \
		and not material.uv2_triplanar and material.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED \
		and not material.grow and not material.no_depth_test and not material.use_point_size \
		and not material.use_particle_trails


## An untextured, plainly lit material: its colour can ride on the vertices.
static func _plain(material: BaseMaterial3D) -> bool:
	for slot in BaseMaterial3D.TEXTURE_MAX:
		if material.get_texture(slot) != null: return false
	for feature in BaseMaterial3D.FEATURE_MAX:
		if material.get_feature(feature): return false
	return material.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and material.albedo_color.a == 1.0


## A mirrored frame would reverse triangle winding; such a part stays separate.
static func _proper(basis: Basis) -> bool:
	return basis.is_finite() and basis.determinant() > 0.000000001


## The coarsest imported LOD within BASE_ERROR_M, or empty for the full surface.
## These are the engine's own imported index buffers; values are not range-checked again.
static func _lod_indices(mesh: ArrayMesh, surface: int, vertex_count: int) -> PackedInt32Array:
	var data := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var raw := PackedByteArray()
	var best := 0.0
	for lod: Dictionary in data.get("lods", []):
		var error := float(lod.get("edge_length", 0.0))
		if error > best and error <= BASE_ERROR_M and lod.get("index_data") is PackedByteArray:
			best = error
			raw = lod.index_data
	if raw.is_empty(): return PackedInt32Array()
	if vertex_count > 65536: return raw.to_int32_array()
	var indices := PackedInt32Array()
	indices.resize(raw.size() / 2)
	# Two little-endian u16 values per native word.
	var words := raw.slice(0, raw.size() & ~3).to_int32_array()
	for pair in words.size():
		var word := words[pair]
		indices[pair * 2] = word & 0xffff
		indices[pair * 2 + 1] = (word >> 16) & 0xffff
	if indices.size() & 1: indices[indices.size() - 1] = raw.decode_u16(raw.size() - 2)
	return indices


## One indexed surface in the carrier frame from each source's selected LOD.
## Corners of casting sources are also appended to `casting`.
## Returns {arrays, positions, normals}; the last two are the unindexed corners.
static func _merge(records: Array, material: BaseMaterial3D, casting: PackedVector3Array) -> Dictionary:
	var textured := false
	for slot in BaseMaterial3D.TEXTURE_MAX:
		if material.get_texture(slot) != null: textured = true
	var tangents := material.normal_enabled or material.anisotropy_enabled or material.heightmap_enabled
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tangent_values := PackedFloat32Array()
	for record: Dictionary in records:
		var instance: MeshInstance3D = record.instance
		var mesh := instance.mesh as ArrayMesh
		var arrays := mesh.surface_get_arrays(record.surface)
		if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array \
				or not arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
			return {}
		var selected := _lod_indices(mesh, record.surface, (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		var source := []
		source.resize(Mesh.ARRAY_MAX)
		source[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
		source[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
		if textured:
			if not arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array: return {}
			source[Mesh.ARRAY_TEX_UV] = arrays[Mesh.ARRAY_TEX_UV]
		if tangents:
			if not arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array: return {}
			source[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
		source[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX] if selected.is_empty() else selected
		# Native expansion keeps only the corners the selected LOD references.
		var tool := SurfaceTool.new()
		tool.create_from_arrays(source)
		tool.deindex()
		var corners := tool.commit_to_arrays()
		var to_carrier: Transform3D = record.to_carrier
		var placed := to_carrier * (corners[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		positions.append_array(placed)
		if instance.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: casting.append_array(placed)
		# Normals take the inverse transpose; the renderer's encoding keeps only their direction.
		var normal_frame := Transform3D(to_carrier.basis.inverse().transposed(), Vector3.ZERO)
		normals.append_array(normal_frame * (corners[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		if textured: uvs.append_array(corners[Mesh.ARRAY_TEX_UV])
		if tangents:
			# xyz follow the surface; w (handedness) is unchanged.
			var packed: PackedFloat32Array = corners[Mesh.ARRAY_TANGENT]
			var basis := to_carrier.basis
			for i in range(0, packed.size(), 4):
				var t := (basis * Vector3(packed[i], packed[i + 1], packed[i + 2])).normalized()
				packed[i] = t.x
				packed[i + 1] = t.y
				packed[i + 2] = t.z
			tangent_values.append_array(packed)
	if positions.is_empty(): return {}
	var merged := []
	merged.resize(Mesh.ARRAY_MAX)
	merged[Mesh.ARRAY_VERTEX] = positions
	merged[Mesh.ARRAY_NORMAL] = normals
	if textured: merged[Mesh.ARRAY_TEX_UV] = uvs
	if tangents: merged[Mesh.ARRAY_TANGENT] = tangent_values
	var indexer := SurfaceTool.new()
	indexer.create_from_arrays(merged)
	indexer.index()
	return {arrays = indexer.commit_to_arrays(), positions = positions, normals = normals}


func _ready() -> void:
	# A duplicated aircraft (the wreck copy) carries an unbound copy of this node.
	if not _bound: queue_free()


func _enter_tree() -> void:
	_resync = true


func _exit_tree() -> void:
	if _valid: set_active(false)
	_set_scenario(RID())


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE: _clear()


func _process(_delta: float) -> void:
	if not _valid: return
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d() if viewport != null else null
	if camera == null or not _aircraft.is_visible_in_tree():
		set_active(false)
		return
	if _resync and not _sources_presented():
		_retire()
		return
	if active:
		# Partition a complete sweep over the same 120 active calls, including
		# any remainder. Entry still checks the whole aircraft before display.
		@warning_ignore("integer_division")
		var first := _covered.size() * _material_frame / MATERIAL_CHECK_FRAMES
		_material_frame += 1
		@warning_ignore("integer_division")
		var end := _covered.size() * _material_frame / MATERIAL_CHECK_FRAMES
		_material_frame %= MATERIAL_CHECK_FRAMES
		if not _materials_current(first, end):
			_retire()
			return
	else:
		_material_frame = 0
	var layers := _covered[0].layers
	var want_on := forced != "separate"
	var want_flat := forced == "flat"
	if forced.is_empty():
		var error := view_error(camera, viewport)
		for viewer: Node in get_tree().get_nodes_in_group(VIEWER_GROUP):
			var other := viewer as Camera3D
			# An inset counts while its cull mask reaches the aircraft's current layers.
			if other == null or other == camera or not other.current or other.cull_mask & layers == 0: continue
			error = minf(error, view_error(other, other.get_viewport()))
		var allowed := error / Detail.lod_factor()
		want_on = allowed >= BASE_ERROR_M * (EXIT_RATIO if active else 1.0)
		want_flat = error >= float(FLAT_ERROR_M.get(Detail.level(), INF)) * (EXIT_RATIO if flat else 1.0)
	if want_on and not active and not _materials_current():
		_retire()
		return
	if not want_on:
		set_active(false)
		if _resync: _apply(false)
		return
	# Place the batches before they are shown.
	_set_scenario(_aircraft.get_world_3d().scenario)
	for batch: Dictionary in _batches:
		RenderingServer.instance_set_transform(batch.instance, (batch.carrier as Node3D).global_transform)
		if batch.interior:
			# Enclosed structure keeps the player's distance policy.
			var range_end := (batch.members[0] as MeshInstance3D).visibility_range_end
			if range_end != batch.range_end:
				batch.range_end = range_end
				RenderingServer.instance_geometry_set_visibility_range(batch.instance, 0.0, range_end, 0.0, 0.0,
					RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
	if not active or _resync or want_flat != flat or layers != _applied_layers:
		active = true
		flat = want_flat
		_apply(true)


## Mesh metres spanned by one LOD-threshold pixel at the aircraft's nearest point:
## the error Godot's own mesh LOD selection tolerates there at an LOD bias of one.
func view_error(camera: Camera3D, viewport: Viewport) -> float:
	var scale := maxf(_aircraft.global_basis.get_scale().x, 0.000001)
	var pixels := Reconstruction.nominal_input_size(Reconstruction.viewport_output_size(viewport), viewport.scaling_3d_scale)
	var extent := float(pixels.y if camera.keep_aspect == Camera3D.KEEP_HEIGHT else pixels.x)
	if extent <= 0.0:
		return 0.0 # Unknown embedder size: preserve the separate meshes.
	var metres_per_pixel := camera.size / extent
	if camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		var distance := maxf(camera.near, camera.global_position.distance_to(_aircraft.global_transform * _centre) - _radius * scale)
		if camera.projection == Camera3D.PROJECTION_FRUSTUM:
			metres_per_pixel *= distance / camera.near
		else:
			metres_per_pixel = 2.0 * distance * tan(deg_to_rad(camera.fov) * 0.5) / extent
	return metres_per_pixel * viewport.mesh_lod_threshold / scale


func set_active(on: bool) -> void:
	on = on and _valid
	if on == active: return
	active = on
	if not on: flat = false
	_apply(on)


## Write the rendering-server state for the current mode. Only the separate meshes'
## server visibility is overridden; their node properties are never changed.
func _apply(on: bool) -> void:
	_resync = false
	_applied_layers = _covered[0].layers if not _covered.is_empty() and is_instance_valid(_covered[0]) else 0
	for mi: MeshInstance3D in _covered:
		if is_instance_valid(mi):
			RenderingServer.instance_set_visible(mi.get_instance(), not on and mi.is_visible_in_tree())
	for batch: Dictionary in _batches:
		RenderingServer.instance_set_visible(batch.instance, on and batch.kind != (KIND_EXACT if flat else KIND_FLAT))
		RenderingServer.instance_set_layer_mask(batch.instance, (batch.members[0] as MeshInstance3D).layers)


func _set_scenario(scenario: RID) -> void:
	if scenario == _scenario: return
	_scenario = scenario
	for batch: Dictionary in _batches:
		RenderingServer.instance_set_scenario(batch.instance, scenario)


## Other code showed, hid, moved or re-entered part of the aircraft; a node then
## wrote its own state to the renderer again.
func _on_source_changed() -> void:
	_resync = true


## Batches are not nodes: hide them at once with the aircraft, also while paused.
func _on_aircraft_visibility() -> void:
	if not _aircraft.is_visible_in_tree(): set_active(false)


func _sources_presented() -> bool:
	for mi: MeshInstance3D in _covered:
		if not is_instance_valid(mi) or not _aircraft.is_ancestor_of(mi) or not _shown(_aircraft, mi): return false
	return true


func _materials_current(first := 0, end := -1) -> bool:
	for index in range(first, _covered.size() if end < 0 else end):
		var mi := _covered[index]
		if not is_instance_valid(mi) or mi.mesh == null or mi.material_override != null \
				or mi.mesh.get_surface_count() != _covered_materials[index].size():
			return false
		for surface in _covered_materials[index].size():
			if mi.get_active_material(surface) != _covered_materials[index][surface]: return false
	return true


## A covered part was hidden, freed or repainted by other code: its batch is stale.
## VQ-RT-E4: the shell's shadow-only silhouettes for the ray-traced caster scene (render/ray_tracing/engine_scene.gd):
## one record per silhouette batch with its server instance, mesh, carrier and the source meshes of that carrier's
## drawn batches. Read-only; empty while the shell is not built.
func casting_batches() -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	if not _valid:
		return records
	for batch: Dictionary in _batches:
		if int(batch.kind) != KIND_SHADOW:
			continue
		var members: Array[MeshInstance3D] = []
		for other: Dictionary in _batches:
			if other.carrier != batch.carrier or int(other.kind) == KIND_SHADOW:
				continue
			for member: MeshInstance3D in other.members:
				if not members.has(member):
					members.append(member)
		records.append({"instance": batch.instance, "mesh": batch.mesh, "carrier": batch.carrier, "members": members})
	return records


func _retire() -> void:
	if _retired: return
	_retired = true
	if _valid: set_active(false)
	_valid = false
	_clear()
	set_process(false)


func _clear() -> void:
	for mi: MeshInstance3D in _covered:
		if not is_instance_valid(mi): continue
		if mi.visibility_changed.is_connected(_on_source_changed): mi.visibility_changed.disconnect(_on_source_changed)
		if mi.tree_exiting.is_connected(_on_source_changed): mi.tree_exiting.disconnect(_on_source_changed)
	for batch: Dictionary in _batches:
		RenderingServer.free_rid(batch.instance)
	_batches.clear()
	_covered.clear()
	_covered_materials.clear()
	_scenario = RID()
