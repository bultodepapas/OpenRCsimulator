## Camera-local Club details. Share the aircraft/field receiver, but never
## redraw the static field because a companion moved or the camera turned.
extends Node

const Core = preload("res://render/shadow_core.gd")
const Wind := preload("res://render/shadow_core_wind.gd")
const Projected = preload("res://render/projected_shadow.gd")
const GRASS_RADIUS := 10.0
const GRASS_BOX := AABB(Vector3(-12, -0.4, -12), Vector3(24, 0.7, 24))
const SLOTS := ["traffic0", "traffic1", "traffic2"]

var wind: Dictionary = {}
var grass: SubViewport
var grass_redraw_count := 0
var traffic: Dictionary = {}
var _grass_source: Node3D
var _grass_material: ShaderMaterial
var _grass_cell := Vector3.INF
var _grass_rows := PackedVector4Array()
var _layers: Dictionary = {} # draws currently bound to the shared screen
var _traffic_profile: Dictionary
var _fit := Core.new()
var _profile: Dictionary
var _flight: Node
var _screen: ShaderMaterial
var _sun := Vector3.ZERO
var _strength := 0.0


func setup(field: Node3D, flight: Node, profile: Dictionary) -> void:
	set_profile(profile)
	_flight = flight
	_grass_source = field.get_node_or_null("NearGrass")
	if _grass_source != null and not _grass_source.get_meta("imported", false):
		_grass_source = null
	process_priority = 100 # after the flight camera and companion presentation


func add_flag(flags: Array) -> void:
	# One flag in the Club layout. Never borrow a companion's slot.
	for flag in flags:
		var cue := Wind.new()
		if is_instance_valid(flag) and flag is MeshInstance3D and cue.bind_flag(flag):
			wind["flag"] = cue
			break


func add_sock(projector: Node) -> bool:
	var cue := Wind.new()
	if wind.has("sock") or not cue.bind_sock(projector):
		return false
	wind["sock"] = cue
	return true


func set_profile(profile: Dictionary) -> void:
	_profile = profile
	_traffic_profile = {player = profile.traffic, soft = profile.soft, range_m = profile.range_m}
	for projector: Node in traffic.values():
		projector.core_profile = _traffic_profile


func has_layers() -> bool:
	return not _layers.is_empty()


func bind(screen: ShaderMaterial, direction: Vector3, strength: float) -> void:
	if _screen != screen:
		if _screen != null:
			for slot: String in _layers:
				_screen.set_shader_parameter(slot + "_opacity", 0.0)
				_screen.set_shader_parameter(slot + "_map", null)
		_screen = screen
		_layers.clear()
	elif screen != null and strength != _strength:
		for slot: String in _layers:
			screen.set_shader_parameter(slot + "_opacity", strength)
	if _sun != direction:
		_grass_cell = Vector3.INF
	_sun = direction
	_strength = strength
	if _screen != null:
		_process(0.0)


func _process(_delta: float) -> void:
	if _screen == null:
		return
	var camera := get_viewport().get_camera_3d()
	for slot: String in wind:
		var cue: Wind = wind[slot]
		if not cue.update(self, camera, _fit, _sun, _profile):
			_disable(slot)
		elif _layers.get(slot, -1) != cue.redraw_count:
			_layer(slot, cue.viewport, cue.source.global_position, cue.rows, cue.redraw_count)
	if _profile.grass > 0 and is_instance_valid(_grass_source):
		_update_grass(camera)
	if _profile.traffic > 0:
		_update_traffic(camera)


func _build_grass() -> void:
	grass = Core.depth_viewport(self, _profile.grass)
	_grass_material = ShaderMaterial.new()
	_grass_material.shader = Core.DepthShader
	_grass_material.set_shader_parameter("field_geometry", true)
	# NearGrass has opaque blades, already batched by species. The separate
	# wind-driven meadow and alpha-cut cards are not part of this pass.
	for source in _grass_source.get_children():
		if source is MultiMeshInstance3D:
			var copy := MultiMeshInstance3D.new()
			copy.multimesh = source.multimesh
			copy.transform = source.transform
			copy.material_override = _grass_material
			copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			grass.add_child(copy)
			copy.visible = source.is_visible_in_tree()
			source.visibility_changed.connect(_grass_visibility.bind(source, copy))


func _grass_visibility(source: Node3D, copy: MultiMeshInstance3D) -> void:
	copy.visible = source.is_visible_in_tree()
	_grass_cell = Vector3.INF


# A large box can intersect each individual frustum plane even when
# every viewing ray goes above all blades. The lowest corner ray suffices.
func _above_grass(camera: Camera3D, height: float) -> bool:
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL or height <= GRASS_BOX.end.y or camera.global_basis.z.y >= 0.0:
		return false
	var rect := camera.get_viewport().get_visible_rect()
	for point in [rect.position, rect.end, Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y)]:
		if camera.project_ray_normal(point).y <= 0.0:
			return false
	return true


func _update_grass(camera: Camera3D) -> void:
	var position := _grass_source.to_local(camera.get_camera_transform().origin) if camera != null else Vector3.INF
	var radius := GRASS_RADIUS if _profile.grass == 1024 else 15.0
	var cell := Vector3(position.x, 0, position.z).snapped(Vector3.ONE * 2.0)
	var scale := Vector3(radius / GRASS_RADIUS, 1, radius / GRASS_RADIUS)
	var box := AABB(cell + GRASS_BOX.position * scale, GRASS_BOX.size * scale)
	# Plants are confined to the 30 m pilot area. Keep the target small
	# outside its reach and avoid allocating it for distant fly-by cameras.
	if camera == null or not _grass_source.is_visible_in_tree() or absf(position.y) > radius + 1.0 \
			or Vector2(position.x, position.z).length() > 31.0 + radius \
			or _above_grass(camera, position.y) \
			or not Core.relevant(camera, _grass_source.global_transform * box, _sun, radius):
		if grass != null and grass.size.x > 2:
			grass.render_target_update_mode = SubViewport.UPDATE_DISABLED
			grass.size = Vector2i(2, 2)
		_grass_cell = Vector3.INF
		_disable("grass")
		return
	if cell != _grass_cell:
		if grass == null:
			_build_grass()
		var rows := _fit.fit(_grass_source.global_transform, box, _sun, _profile.grass)
		if rows.size() != 3:
			_grass_cell = Vector3.INF
			_disable("grass")
			return
		grass.size = Vector2i(_profile.grass, _profile.grass)
		for index in 3:
			_grass_material.set_shader_parameter(["light_u", "light_v", "light_z"][index], rows[index])
		grass.render_target_update_mode = SubViewport.UPDATE_ONCE
		grass_redraw_count += 1
		_grass_cell = cell
		_grass_rows = rows
		_layers.erase("grass")
	if not _layers.has("grass"):
		_layer("grass", grass, _grass_source.global_position, _grass_rows)
		_screen.set_shader_parameter("grass_radius", radius)


func _disable(slot: String) -> void:
	if _layers.erase(slot):
		_screen.set_shader_parameter(slot + "_opacity", 0.0)
		_screen.set_shader_parameter(slot + "_map", null)


func _layer(slot: String, viewport: SubViewport, origin: Vector3, rows: PackedVector4Array, draw := 0) -> void:
	_layers[slot] = draw
	_screen.set_shader_parameter(slot + "_map", viewport.get_texture())
	_screen.set_shader_parameter(slot + "_origin", origin)
	_screen.set_shader_parameter(slot + "_fit", Projection(rows[0], rows[1], rows[2], Vector4.ZERO))
	_screen.set_shader_parameter(slot + "_opacity", _strength)


func _update_traffic(camera: Camera3D) -> void:
	var fleet := _flight.get_node_or_null("FlightCompanions")
	if fleet == null and traffic.is_empty():
		return
	for index in SLOTS.size():
		var model: Node3D
		if fleet != null and index < fleet.agents.size():
			model = fleet.agents[index].view.get("root")
		var projector: Node = traffic.get(index)
		var slot: String = SLOTS[index]
		if projector != null and (not is_instance_valid(projector.source) or projector.source != model):
			projector.free()
			traffic.erase(index)
			projector = null
			_disable(slot)
			_screen.set_shader_parameter(slot + "_map", null)
		if model == null or not model.is_visible_in_tree() or camera == null:
			_disable(slot)
			continue
		# The admitted fleet uses the Stik. Bound its initial collection
		# conservatively. The projector tests the actual mesh on each refresh.
		if projector == null:
			var box := AABB(model.global_position - Vector3.ONE * 2.0, Vector3.ONE * 4.0)
			if not Core.relevant(camera, box, _sun, _profile.range_m):
				continue
			var shape := Projected.collect(model)
			if shape.is_empty():
				continue
			projector = Projected.new()
			projector.release_when_hidden = true
			projector.depth_shadow = true
			projector.core_profile = _traffic_profile
			add_child(projector)
			projector.setup(model, shape, _profile.traffic, Viewport.MSAA_DISABLED)
			projector.receiver.layers = 0 # composition belongs to the shared receiver
			traffic[index] = projector
		projector.refresh(0.0, _sun, _strength, true)
		if projector.receiver.visible and projector.shadow_core != null:
			if _layers.get(slot, -1) != projector.redraw_count:
				_layer(slot, projector.viewport, model.global_position, projector.shadow_core.rows, projector.redraw_count)
		else:
			_disable(slot)
