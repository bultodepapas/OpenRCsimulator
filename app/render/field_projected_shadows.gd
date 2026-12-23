## VQ-04a-F1: cached geometry shadows for flight cues and nearby static scenery.
## Uses the same projection as the aircraft, without changing scenery ownership.
extends Node

const CoreField = preload("res://render/shadow_core_field.gd")
const Projected = preload("res://render/projected_shadow.gd")
const WindsockProjected = preload("res://render/windsock_projected_shadow.gd")
const Atmosphere = preload("res://render/atmosphere.gd")
const Scenery = preload("res://scenery/scenery.gd")
const MAX_SCENERY_RANGE := 100.0 # artistic near-field budget, metres from pilot
const MAX_MAPS := 16
const MAX_TARGET_PIXELS := 8 * 1024 * 1024 # <=64 MiB nominal RGBA8 + 32-bit depth
const OPACITY := 0.40 # artistic direct-light reduction, before time-of-day strength
const MIN_STATIC_RESOLUTION := 256 # smallest static caster target chosen by add_caster()

var club_aircraft: MeshInstance3D
var club_map: Node
var club_profile: Dictionary
var projectors: Array[Node] = []
var skipped_collections := 0 # SA-12 diagnostics: candidate cells not collected because nothing more fits
var snapshot: Dictionary = {}
var target_pixels := 0
var _light_signature: Array = []
## VQ-RT-S5: projector -> its receiver's render layers, for cues hidden while the ray-traced scene owns their source.
var _suppressed: Dictionary = {}


static func attach(field_node: Node3D, field: Dictionary, lighting: Dictionary, materials: Array = []) -> void:
	if OS.get_cmdline_user_args().has("--field-shadows=off"):
		return # explicit evidence/recovery route keeps the legacy contact shadows
	var manager := new()
	manager.name = "ProjectedFieldShadows"
	field_node.add_child(manager)
	manager.snapshot = lighting.duplicate(true)
	var cues_complete := true
	for cue: Dictionary in field.get("flight_cues", []):
		var model := field_node.get_node_or_null(NodePath(str(cue.id))) as Node3D
		# The windsock keeps its static pole, and shares the visible GPU deformation
		# for the moving sleeve and swivelling hardware in the same coverage map.
		var shape: Dictionary = {}
		if model != null and cue.type == "windsock":
			var support := model.get_node_or_null("Support") as Node3D
			if support != null:
				shape = Projected.collect(support, 0.04)
		if model == null or not manager.add_caster(model, shape):
			cues_complete = false
	# Legacy cues share one mesh. Keep the complete old set if any new cue fails,
	# avoiding both missing contacts and overlapping old/new receivers.
	if not cues_complete:
		for projector in manager.projectors:
			projector.free()
		manager.projectors.clear()
		manager.target_pixels = 0
	var contacts := field_node.get_node_or_null("FlightCueShadows") as MeshInstance3D
	if contacts != null and not manager.projectors.is_empty():
		contacts.visible = false
	var scenery := field_node.get_node_or_null("Scenery") as Node3D
	if scenery != null:
		var pilot := Vector2(float(field.pilot.east), -float(field.pilot.north))
		var population := scenery.get_node_or_null("Population") as Node3D
		var candidate_cells: Array[MeshInstance3D] = []
		for node in scenery.get_children():
			if not node is MeshInstance3D or not str(node.name).begins_with("cell_"):
				continue
			var box: AABB = node.mesh.get_aabb()
			var centre := box.get_center()
			if box.size.y < 0.08 or Vector2(centre.x, centre.z).distance_to(pilot) > MAX_SCENERY_RANGE:
				continue
			candidate_cells.append(node)
		var owners := population_cell_owners(candidate_cells, population, pilot)
		# A pose mesh may serve several outfits and cells. Keep its faces only
		# for this assembly, so a later field build sees any mesh changes.
		var population_faces := {}
		for node in candidate_cells:
			# SA-12: no later cell can be admitted once every map slot or even the smallest target is taken,
			# so stop before collecting more faces. Accepted casters and their order are unchanged.
			if not manager.can_admit_more():
				manager.skipped_collections += 1
				continue
			var shape := collect_cell_shape(node, population, pilot, MAX_SCENERY_RANGE, 0.04, owners, population_faces)
			# An empty argument to add_caster would collect the same rejected cell again.
			if not shape.is_empty() and manager.add_caster(node, shape):
				var old := scenery.get_node_or_null(NodePath(str(node.name).replace("cell_", "shadows_"))) as MeshInstance3D
				if old != null:
					old.visible = false
	if manager.projectors.is_empty():
		manager.free()
		return
	# Bind only the admitted casters. Rejected cells must leave no live
	# cloud bindings. The field owns weather changes and cache publication.
	for projector in manager.projectors:
		var material := projector.receiver.material_override as ShaderMaterial
		material.shader = Atmosphere.FIELD_SHADOW_SHADER
		material.set_shader_parameter("mask", projector.viewport.get_texture())
		Atmosphere.update_ground_material(material, lighting)
		materials.append(material)
	manager.apply(lighting)


static func apply_lighting(field_node: Node3D, lighting: Dictionary) -> void:
	var manager := field_node.get_node_or_null("ProjectedFieldShadows")
	if manager != null:
		manager.apply(lighting)


## VQ-RT-S5: hides the cue of every projector whose source is in `sources` and shows the others again; an empty list
## shows them all. The receiver's render layers are cleared, which no refresh writes, so the shadow policy's own
## show/hide state is untouched and comes back as it was. Returns the number of hidden cues.
func suppress_sources(sources: Array) -> int:
	for projector: Variant in _suppressed.keys():
		if not is_instance_valid(projector):
			_suppressed.erase(projector)
	for item: Variant in projectors:
		if not is_instance_valid(item):
			continue # a freed projector must not reach a typed variable
		var projector := item as Node
		var receiver_value: Variant = projector.get("receiver")
		var receiver := receiver_value as MeshInstance3D if is_instance_valid(receiver_value) else null
		if receiver == null:
			continue
		var hide := sources.has(projector.get("source"))
		if hide and not _suppressed.has(projector):
			_suppressed[projector] = receiver.layers
			receiver.layers = 0
			if projector is WindsockProjected:
				projector.set_cue_suppressed(true)
		elif not hide and _suppressed.has(projector):
			if projector is WindsockProjected:
				projector.set_cue_suppressed(false)
			receiver.layers = int(_suppressed[projector])
			_suppressed.erase(projector)
	return _suppressed.size()


## Conservative preflight: false only when add_caster() must reject every possible static cell (all slots used, or
## less room than the smallest 256² target). Pixel rejection of one large cell is not a reason to stop.
func can_admit_more() -> bool:
	return projectors.size() < MAX_MAPS and target_pixels + MIN_STATIC_RESOLUTION * MIN_STATIC_RESOLUTION <= MAX_TARGET_PIXELS


func add_caster(model: Node3D, collected_shape: Dictionary = {}) -> bool:
	if projectors.size() >= MAX_MAPS:
		return false
	var shape: Dictionary = collected_shape if not collected_shape.is_empty() else Projected.collect(model, 0.04)
	if shape.is_empty():
		return false
	var longest := maxf(shape.bounds.size.x, shape.bounds.size.z)
	# At most 1024² per static batch, without an MSAA depth/color target. Small cues
	# use 256². This preserves the narrow fence slats within the bounded memory cap.
	var moving_sock := model.has_meta("windsock_motion")
	var resolution := 512 if moving_sock else (256 if longest < 8.0 else (512 if longest < 20.0 else 1024))
	if target_pixels + resolution * resolution > MAX_TARGET_PIXELS:
		return false
	var projector: Node = WindsockProjected.new() if moving_sock else Projected.new()
	projector.name = "Caster_" + str(model.name)
	projector.set("release_when_hidden", true) # SA-11: Off/Native and night keep no field render targets
	add_child(projector)
	projector.setup(model, shape, resolution, Viewport.MSAA_DISABLED)
	if not moving_sock and not str(model.name).begins_with("cell_"):
		projector.set_meta("static_cue_mesh", shape.mesh)
	projector.set_meta("soft_height", maxf(shape.bounds.size.y * 0.5, 0.0))
	projector.set_meta("population_placements", int(shape.get("population_placements", 0)))
	projector.set_meta("population_triangles", int(shape.get("population_triangles", 0)))
	projectors.append(projector)
	target_pixels += resolution * resolution
	return true


## Add only nearby human MultiMesh instances to their existing static cell caster.
## This runs once during field assembly; it does not expand vehicle meshes or rebuild per frame.
static func population_cell_owners(cells: Array[MeshInstance3D], population: Node3D,
		pilot_xz: Vector2, max_range_m: float = MAX_SCENERY_RANGE) -> Dictionary:
	var owners: Dictionary = {}
	if population == null or cells.is_empty():
		return owners
	var cells_by_key: Dictionary = {}
	for cell in cells:
		var parts := str(cell.name).split("_")
		if parts.size() == 3:
			cells_by_key[Vector2i(int(parts[1]), int(parts[2]))] = cell
	var seen: Dictionary = {}
	for child in population.get_children():
		if not child is MultiMeshInstance3D:
			continue
		var asset := str(child.get_meta("source_asset", ""))
		if asset not in ["standing", "sitting", "pilot"]:
			continue
		var placements: Array = child.get_meta("placements", [])
		for i in placements.size():
			# SC-HUM-07: outfit variants share a pose; the asset key keeps each person unique.
			var id := "%s:%d" % [str(child.get_meta("asset_key", asset)), i]
			if seen.has(id):
				continue
			seen[id] = true
			var placement: Dictionary = placements[i]
			var placement_xf: Transform3D = placement.get("transform", Transform3D.IDENTITY)
			var pos := placement_xf.origin
			if Vector2(pos.x, pos.z).distance_to(pilot_xz) > max_range_m:
				continue
			var native_key := Scenery._cell(-pos.z, pos.x)
			if cells_by_key.has(native_key):
				owners[id] = native_key
				continue
			var best_key := Vector2i.ZERO
			var best_distance := INF
			for key: Vector2i in cells_by_key:
				var cell := cells_by_key[key] as MeshInstance3D
				var centre := cell.mesh.get_aabb().get_center()
				var distance := Vector2(centre.x - pos.x, centre.z - pos.z).length_squared()
				if distance < best_distance:
					best_distance = distance
					best_key = key
			owners[id] = best_key
	return owners


static func collect_cell_shape(cell: MeshInstance3D, population: Node3D, pilot_xz: Vector2,
		max_range_m: float = MAX_SCENERY_RANGE, min_height_m: float = 0.04,
		owner_by_placement: Dictionary = {}, population_faces: Dictionary = {}) -> Dictionary:
	# Append to the original position stream without reading back the new static mesh.
	var shape := Projected.collect(cell, min_height_m, Callable(), population != null)
	if shape.is_empty() or population == null:
		return shape
	var vertices: PackedVector3Array = shape.vertices
	shape.erase("vertices")
	var cell_parts := str(cell.name).split("_")
	if cell_parts.size() != 3:
		return shape
	var cell_key := Vector2i(int(cell_parts[1]), int(cell_parts[2]))
	var static_vertex_count := vertices.size()
	var selected: Dictionary = {}
	var elevated: Dictionary = {}
	var extra_triangles := 0
	for child in population.get_children():
		if not child is MultiMeshInstance3D or not child.visible:
			continue
		var source_asset := str(child.get_meta("source_asset", ""))
		if source_asset not in ["standing", "sitting", "pilot"]:
			continue
		var mm := (child as MultiMeshInstance3D).multimesh
		if mm == null or mm.mesh == null:
			continue
		var placements: Array = child.get_meta("placements", [])
		var transforms: Array = child.get_meta("instance_transforms", [])
		var count: int = mini(mm.instance_count, mini(placements.size(), transforms.size()))
		if count == 0:
			continue
		var asset_key := str(child.get_meta("asset_key", source_asset))
		var faces := PackedVector3Array()
		var relative_to_cell: Transform3D
		for i in count:
			var placement: Dictionary = placements[i]
			var placement_xf: Transform3D = placement.get("transform", Transform3D.IDENTITY)
			var pos := placement_xf.origin
			var placement_id := "%s:%d" % [asset_key, i]
			var owner: Vector2i = owner_by_placement.get(placement_id, Scenery._cell(-pos.z, pos.x))
			if owner != cell_key or Vector2(pos.x, pos.z).distance_to(pilot_xz) > max_range_m:
				continue
			# Most batches contribute nothing to this cell. Defer all mesh work
			# until a placement survives both tests, preserving submission order.
			if faces.is_empty():
				if not population_faces.has(mm.mesh):
					population_faces[mm.mesh] = mm.mesh.get_faces()
				faces = population_faces[mm.mesh]
				if faces.is_empty():
					break
				relative_to_cell = cell.transform.affine_inverse() * population.transform * child.transform
			selected[placement_id] = true
			if float(placement.get("foot_height", 0.0)) > 0.001:
				elevated[placement_id] = true
			var instance_to_cell: Transform3D = relative_to_cell * transforms[i]
			# Transform the selected instance in native code; retain triangle order and cutoff.
			var placed_faces: PackedVector3Array = instance_to_cell * faces
			extra_triangles += Projected.append_above(vertices, placed_faces, min_height_m)
	if extra_triangles == 0:
		shape["population_placements"] = 0
		shape["population_elevated_placements"] = 0
		shape["population_triangles"] = 0
		return shape
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var merged := ArrayMesh.new()
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Continue the ordered static scan with only the appended population vertices.
	var bounds: AABB = shape.bounds
	for i in range(static_vertex_count, vertices.size()):
		bounds = bounds.expand(vertices[i])
	return {
		mesh = merged,
		bounds = bounds,
		triangles = vertices.size() / 3,
		population_placements = selected.size(),
		population_elevated_placements = elevated.size(),
		population_triangles = extra_triangles,
	}


func _ready() -> void:
	# Field and Home are assembled outside the tree; now every source has its final
	# global transform. No new animation clock.
	apply(snapshot)


func _process(_delta: float) -> void:
	# FW flowing time changes its shared visual state; read it, never advance it.
	var signature := [Atmosphere.shadow_direction(), Atmosphere.light_energy(), Atmosphere.shadow_strength()]
	if signature != _light_signature:
		apply(snapshot)


func clear_club_map() -> void:
	if is_instance_valid(club_map):
		club_map.free()
	club_map = null


func _update_club_map(direction: Vector3, opacity: float) -> void:
	if not is_instance_valid(club_aircraft) or opacity <= 0.0 or not is_inside_tree():
		clear_club_map()
		return
	if club_map == null:
		var scenery := get_parent().get_node_or_null("Scenery") as Node3D
		if scenery == null or not CoreField.supports_layout(scenery, projectors):
			return
		club_map = CoreField.new()
		add_child(club_map)
		club_map.setup(scenery, club_aircraft, club_profile)
	if not club_map.update(direction, opacity):
		clear_club_map()


func apply(lighting: Dictionary) -> void:
	snapshot = lighting.duplicate(true)
	var direction := Atmosphere.shadow_direction(lighting)
	var strength: float = Atmosphere.shadow_strength(lighting)
	var flowing := Atmosphere._uses_flow_state(lighting)
	set_process(flowing)
	var natural := Atmosphere.natural_light()
	if flowing:
		# Under natural light the strength already carries the clouds, and the gain on the sun is not brighter daylight.
		var energy: float = Atmosphere.state.light_energy if natural else Atmosphere.light_energy()
		strength *= clampf(energy / float(Atmosphere.Spec.ATMOSPHERE.sun_energy), 0.0, 1.0)
	if natural:
		strength *= Atmosphere.SkyLight.SHADE_DEPTH # LGT-21: the sun has more of the light, so its shadow is deeper
	_light_signature = [direction, Atmosphere.light_energy(lighting), Atmosphere.shadow_strength(lighting)]
	_update_club_map(direction, OPACITY * strength)
	var sun := Atmosphere.sun_direction(lighting)
	for projector in projectors:
		var material := projector.receiver.material_override as ShaderMaterial
		if material != null and material.shader == Atmosphere.FIELD_SHADOW_SHADER:
			material.set_shader_parameter("sun_dir", sun)
		var covered: bool = club_map != null and club_map.replaced.has(projector)
		projector.refresh(float(projector.get_meta("soft_height")), direction,
			OPACITY * strength, strength > 0.0 and not covered)
