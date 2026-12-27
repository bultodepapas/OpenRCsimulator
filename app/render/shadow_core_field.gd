## Reuse local meshes and instance buffers in one cached scenery depth
## pass. Keep the aircraft fit independent of the much larger scenery bounds.
extends Node

const Core = preload("res://render/shadow_core.gd")
const Detail = preload("res://render/shadow_core_detail.gd")
var detail: Node
var _sun := Vector3.UP
var profile: Dictionary
# Local metres around the Club pilot, through the trees behind the car park.
const AREA := AABB(Vector3(-62, -2, -10), Vector3(124, 28, 88))
const BATCHES := ["ParkedAircraft", "Population", "BuildingRoofs"]

var viewport: SubViewport
var receiver: MeshInstance3D
var replaced: Dictionary = {}
var _materials: Dictionary = {}
var _contacts: Dictionary = {}
var _copies: Dictionary = {}
var _scenery: Node3D
var _carrier: MeshInstance3D
var _layers: Layers
var _fit := Core.new()
var _rows := PackedVector4Array()
var _opacity := 0.0
var _screen: ShaderMaterial
var _fixtures: Dictionary = {}
var _slot := "field"
var _fit_area := AREA
var _bounds := AREA
var _pending_draw := false
var _in_view := false


# PopulationContacts is indivisible. Also, some static projectors already
# contain people. Keep their whole previous route for incompatible layouts.
static func supports_layout(scenery: Node3D, projectors: Array[Node]) -> bool:
	for item: Dictionary in scenery.get_meta("directional_population_shadow_groups", []):
		if not AREA.has_point(item.transform.origin):
			return false
		if item.has("owner_cell"):
			var key: Vector2i = item.owner_cell
			var cell := scenery.get_node_or_null("cell_%d_%d" % [key.x, key.y]) as MeshInstance3D
			if cell == null or not _local_mesh(cell):
				return false
	for projector in projectors:
		var source: Node3D = projector.source
		if not is_instance_valid(source):
			continue
		if source.get_parent() == scenery and int(projector.get_meta("population_placements", 0)) > 0:
			if not _local_mesh(source):
				return false
	return true


static func _local_mesh(source: MeshInstance3D) -> bool:
	# A fully destroyed caster may be empty. Its pristine bounds still
	# determine which route must retire the original, intact silhouette.
	var mesh: Mesh = source.get_meta("damage_pristine_mesh") if source.has_meta("damage_pristine_mesh") else source.mesh
	return mesh != null and AREA.encloses(source.transform * mesh.get_aabb())


func setup(scenery: Node3D, carrier: MeshInstance3D, options: Dictionary) -> void:
	_setup_map(scenery, carrier, options, options.field)
	detail = Detail.new()
	add_child(detail)
	detail.setup(scenery.get_parent(), carrier.get_parent(), profile)
	detail.add_flag(scenery.get_meta("flag_cues", []))
	_collect()


# The Home bench, including the equipment, is one opaque surface. Fit its
# local bounds, rotate its vertices once and keep the translation receiver-relative.
func setup_prop(prop: MeshInstance3D, carrier: MeshInstance3D, options: Dictionary) -> void:
	_slot = "bench"
	_setup_map(prop, carrier, options, options.player)
	_fit_area = prop.mesh.get_aabb()
	_proxy(prop, prop.mesh, Transform3D(prop.global_basis, Vector3.ZERO))
	_bounds = _fit_area


func _setup_map(scenery: Node3D, carrier: MeshInstance3D, options: Dictionary, pixels: int) -> void:
	profile = options
	process_mode = Node.PROCESS_MODE_ALWAYS # a paused preview may still move its camera
	process_priority = 101 # after the camera and detail maps
	name = "ShadowCoreField"
	_scenery = scenery
	_carrier = carrier
	viewport = Core.depth_viewport(self, pixels)
	receiver = MeshInstance3D.new()
	receiver.top_level = true
	receiver.visible = false
	receiver.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Core.install_screen(receiver)
	add_child(receiver)
	if not carrier.has_meta("club_shadow_map"):
		carrier.set_meta("club_shadow_map", Layers.new())
	_layers = carrier.get_meta("club_shadow_map")
	_layers.maps.append(self)
	var projector := carrier.get_node_or_null("ProjectedShadow")
	if projector != null and projector.shadow_core != null:
		_layers.bind_aircraft(projector.receiver)


func _exit_tree() -> void:
	if detail != null:
		detail.bind(null, _sun, 0.0)
		detail = null
	_unbind_screen()
	_layers.maps.erase(self)
	if _layers.maps.is_empty():
		_layers.bind_aircraft(null)
		if is_instance_valid(_carrier):
			_carrier.remove_meta("club_shadow_map")
	else:
		_layers.sync()
	for contact in _contacts:
		if is_instance_valid(contact):
			contact.layers = _contacts[contact]


# Home has two independent fits, while flight only has the field. All maps
# follow one screen, including when a preview swap retires the aircraft.
class Layers:
	var maps: Array[Node] = []
	var aircraft: MeshInstance3D
	var fallback: MeshInstance3D

	func bind_aircraft(target: MeshInstance3D) -> void:
		if is_instance_valid(aircraft):
			if aircraft == target:
				return
			aircraft.visibility_changed.disconnect(sync)
			aircraft.tree_exiting.disconnect(bind_aircraft.bind(null))
		aircraft = target
		if target != null:
			target.visibility_changed.connect(sync)
			target.tree_exiting.connect(bind_aircraft.bind(null))
		sync()

	func sync() -> void:
		if maps.is_empty():
			return
		var use_aircraft := is_instance_valid(aircraft) and aircraft.is_visible_in_tree()
		fallback = null if use_aircraft else maps[0].receiver
		var target := aircraft if use_aircraft else fallback
		for layer in maps:
			if layer.receiver != fallback:
				layer.receiver.visible = false
			layer._sync_receiver(target.material_override)

	func update_visibility() -> void:
		if fallback == null:
			return
		for layer in maps:
			if layer._in_view or (layer.detail != null and layer.detail.has_layers()):
				fallback.visible = true
				return
		fallback.visible = false


func _unbind_screen() -> void:
	if _screen != null:
		_screen.set_shader_parameter(_slot + "_opacity", 0.0)
		_screen.set_shader_parameter(_slot + "_map", null)
		_screen = null


func _sync_receiver(screen: ShaderMaterial) -> void:
	if _rows.is_empty():
		return
	if screen != _screen:
		_unbind_screen()
		_screen = screen
	Core.configure_screen(screen, profile)
	screen.set_shader_parameter(_slot + "_map", viewport.get_texture())
	screen.set_shader_parameter(_slot + "_origin", _scenery.global_position)
	screen.set_shader_parameter(_slot + "_u", _rows[0])
	screen.set_shader_parameter(_slot + "_v", _rows[1])
	screen.set_shader_parameter(_slot + "_z", _rows[2])
	if detail != null:
		detail.bind(screen, _sun, _opacity)
	_update_view(true)


# Distance and filtering change the receiver only. A different allocation
# still goes through the normal rebuild, including contact ownership.
func reuse_maps(options: Dictionary) -> bool:
	if profile.field != options.field or profile.wind != options.wind or profile.traffic != options.traffic or profile.grass != options.grass:
		return false
	profile = options
	if detail != null:
		detail.set_profile(options)
	_layers.sync()
	return true


func update(direction: Vector3, opacity: float) -> bool:
	# Snap and reserve filter taps on the actual grid, including smaller Home maps.
	var rows := _fit.fit(_scenery.global_transform, _fit_area, direction, viewport.size.x)
	if rows.size() != 3 or _materials.is_empty():
		return false
	_sun = direction
	if rows != _rows:
		_rows = rows
		for material: ShaderMaterial in _materials.values():
			material.set_shader_parameter("light_u", rows[0])
			material.set_shader_parameter("light_v", rows[1])
			material.set_shader_parameter("light_z", rows[2])
		_pending_draw = true
	_opacity = opacity
	_layers.sync()
	return true


func _process(_delta: float) -> void:
	_update_view()


# A camera cut can wake a pending draw even while the flight is paused.
# Keep a companion-only receiver alive when the field itself is out of view.
func _update_view(force := false) -> void:
	if _screen == null:
		return
	var camera := get_viewport().get_camera_3d()
	var box := _scenery.global_transform * _bounds
	var visible := camera == null or box.has_point(camera.get_camera_transform().origin) \
			or Core.relevant(camera, box.grow(1.0), _sun, profile.range_m)
	if visible and not _fixtures.is_empty():
		_update_fixtures(camera)
	if _pending_draw:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if visible else SubViewport.UPDATE_DISABLED
		_pending_draw = not visible
	if force or visible != _in_view:
		_in_view = visible
		_screen.set_shader_parameter(_slot + "_opacity", _opacity if visible else 0.0)
	_layers.update_visibility()


func _hide(contact: MeshInstance3D) -> void:
	if contact != null and not _contacts.has(contact):
		_contacts[contact] = contact.layers
		contact.layers = 0


func _collect() -> void:
	for source in _scenery.get_children():
		if source.name in BATCHES:
			for child in source.get_children():
				if child is MultiMeshInstance3D:
					_batch(child)
				elif child is MeshInstance3D:
					_mesh(child)
		elif source is MeshInstance3D and (str(source.name).begins_with("PitShelter_")
				or str(source.name).begins_with("ClubPit_") or str(source.name).begins_with("cell_")):
			_mesh(source)
		elif source.name in ["ImportedVegetationBatches", "PropertyTrees"]:
			_vegetation(source)
	_collect_hardware(_carrier.get_parent())
	# Each contact mesh has a shared owner. Retire complete near groups only.
	if not _materials.is_empty():
		_hide(_scenery.get_node_or_null("PopulationContacts"))
		var groups: Dictionary = _scenery.get_meta("directional_shadow_groups", {})
		var nodes: Dictionary = _scenery.get_meta("directional_shadow_nodes", {})
		for key in groups:
			var cell := _scenery.get_node_or_null("cell_%d_%d" % [key.x, key.y])
			if cell != null and not replaced.has(cell):
				continue
			if groups[key].all(func(item: Dictionary) -> bool: return AREA.has_point(item.transform.origin)):
				_hide(nodes.get(key))
	for projector: Node in get_parent().projectors:
		var source: Node3D = projector.source
		if not is_instance_valid(source):
			continue
		if source.has_meta("windsock_motion"):
			if detail.add_sock(projector):
				replaced[projector] = true
		elif source.get_parent() == _scenery:
			if replaced.has(source):
				replaced[projector] = true
		elif projector.has_meta("static_cue_mesh"):
			var local := _scenery.global_transform.affine_inverse() * source.global_transform
			var mesh: Mesh = projector.get_meta("static_cue_mesh")
			if AREA.encloses(local * mesh.get_aabb()):
				_proxy(source, mesh, local)
				replaced[projector] = true


# These solids live beside the field. Exclude luminous cards, light cones,
# ground spills, flames and particles. Field-only previews may have none.
func _collect_hardware(world: Node) -> void:
	var lights := world.get_node_or_null("FieldLights")
	if lights != null:
		for pole in lights.get_children():
			if pole is MeshInstance3D and pole.get_meta("physical_structure", false):
				_fixture(pole, "lights")
	var lighting := world.get_node_or_null("AirfieldLighting")
	if lighting != null:
		for head in lighting.get_children():
			if str(head.name).ends_with("_housing"):
				var housing := head.get_node_or_null("LampHead/HousingAndArm") as MeshInstance3D
				if housing != null:
					_fixture(housing, "lights")
		# The crossarm and runway edge posts share one indivisible batch.
		# Extend only its light fit, never admission of more scenery cells.
		var posts := lighting.get_node_or_null("RunwayFixtureHardware") as MeshInstance3D
		if posts != null:
			_fixture(posts, "posts", AREA.expand(Vector3(0, 0, -22)))
	var pit := world.get_node_or_null("Campfire/ScaledVisuals/CampfireBase")
	if pit != null:
		for solid in pit.find_children("*", "MeshInstance3D", true, false):
			_fixture(solid, "firepit")


func _fixture(source: MeshInstance3D, group: String, region := AREA) -> void:
	if source.mesh == null:
		return
	var local := _scenery.global_transform.affine_inverse() * source.global_transform
	var box := local * source.mesh.get_aabb()
	if not region.encloses(box):
		return
	_fit_area = _fit_area.merge(box)
	_proxy(source, source.mesh, local)
	if not _fixtures.has(group):
		_fixtures[group] = {bounds = box, sources = [], cached = false}
	var batch: Dictionary = _fixtures[group]
	batch.bounds = batch.bounds.merge(box)
	batch.sources.append(source)


# On a light or geometry change, admit only groups that could shade this
# view. A camera cut can add a missing group. Never redraw to evict one.
func _update_fixtures(camera: Camera3D) -> void:
	var reset := _pending_draw
	for key in _fixtures:
		var batch: Dictionary = _fixtures[key]
		if batch.cached and not reset:
			continue
		var box: AABB = _scenery.global_transform * (batch.bounds as AABB)
		var needed := Core.relevant(camera, box.grow(0.4), _sun, profile.range_m)
		if not reset and not needed:
			continue
		for source: MeshInstance3D in batch.sources:
			var proxy: GeometryInstance3D = _copies[source][0]
			proxy.visible = needed and source.is_visible_in_tree()
		batch.cached = needed
		_pending_draw = _pending_draw or needed


func _mesh(source: MeshInstance3D) -> void:
	if str(source.name).begins_with("cell_") and _local_mesh(source):
		replaced[source] = true
	if source.mesh == null:
		return
	var local := _scenery.global_transform.affine_inverse() * source.global_transform
	var box := local * source.mesh.get_aabb()
	if box.size.y > 0.04 and AREA.encloses(box):
		_proxy(source, source.mesh, local)


func _batch(source: MultiMeshInstance3D) -> void:
	var batch := source.multimesh
	if batch == null or batch.mesh == null or batch.instance_count == 0:
		return
	var proxy := MultiMeshInstance3D.new()
	proxy.multimesh = batch
	proxy.material_override = _material(null)
	_attach(source, proxy, _scenery.global_transform.affine_inverse() * source.global_transform)


func _vegetation(root: Node3D) -> void:
	var state: Dictionary = root.get_meta("_imported_vegetation_state", {})
	for source in root.get_children():
		if not source is MultiMeshInstance3D:
			continue
		for index in source.get_meta("vegetation_bounds_indices", []):
			var record: Dictionary = state.bounds[index]
			if record.hidden or not AREA.has_point(record.transform.origin):
				continue
			_proxy(source, source.multimesh.mesh, record.transform, true)


func _proxy(source: Node3D, mesh: Mesh, local: Transform3D, foliage := false) -> void:
	var proxy := MeshInstance3D.new()
	proxy.mesh = mesh
	if foliage:
		for surface in mesh.get_surface_count():
			proxy.set_surface_override_material(surface, _material(mesh.surface_get_material(surface)))
	else:
		proxy.material_override = _material(null)
	_attach(source, proxy, local)


func _attach(source: Node3D, proxy: GeometryInstance3D, local: Transform3D) -> void:
	# Whole batches and tree crowns can extend past the placement rectangle.
	_bounds = _bounds.merge(local * proxy.get_aabb())
	proxy.name = source.name
	proxy.transform = local
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viewport.add_child(proxy, true)
	proxy.visible = source.is_visible_in_tree()
	if not _copies.has(source):
		_copies[source] = []
		source.visibility_changed.connect(_visibility.bind(source))
	_copies[source].append(proxy)


func _visibility(source: Node3D) -> void:
	for proxy: GeometryInstance3D in _copies[source]:
		proxy.visible = source.is_visible_in_tree()
	if is_inside_tree() and _scenery.is_inside_tree():
		_pending_draw = true
		_update_view()


func _material(base: Material) -> ShaderMaterial:
	if _materials.has(base):
		return _materials[base]
	var material := ShaderMaterial.new()
	material.shader = Core.DepthShader
	material.set_shader_parameter("field_geometry", true)
	if base is BaseMaterial3D and base.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		material.set_shader_parameter("leaf_texture", base.albedo_texture)
		material.set_shader_parameter("leaf_cutoff", base.alpha_scissor_threshold)
	elif base is ShaderMaterial and base.get_shader_parameter("use_alpha_scissor"):
		material.set_shader_parameter("leaf_texture", base.get_shader_parameter("albedo_texture"))
		material.set_shader_parameter("leaf_cutoff", base.get_shader_parameter("alpha_scissor_threshold"))
	_materials[base] = material
	return material
