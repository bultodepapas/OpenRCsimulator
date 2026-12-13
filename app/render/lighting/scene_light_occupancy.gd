extends RefCounted
## Tracks positional sources outside the field allocator, including internal and zero-energy nodes.
## The field reads the two counts without enumerating the scene on steady frames.

var _field: WeakRef
var _tree: SceneTree
# Large scenes use one conservative overlap group. Small sets can price every receiver.
const FlightShell := preload("res://render/aircraft_flight_shell.gd")
const MAX_EXACT_RECEIVERS := 96
var _receivers := {}
var _shells := {}
var _last_bounds := {}
var _watched_lights := {}
var _bounds_frame := -1
var exact_pairing := false:
	set(value):
		if value == exact_pairing: return
		exact_pairing = value
		if DisplayServer.get_name() != "headless":
			if value: RenderingServer.frame_pre_draw.connect(_finish_pairing)
			else: RenderingServer.frame_pre_draw.disconnect(_finish_pairing)
var _cameras := {}
var _patches := {}
var _peers := {}
var counts := Vector2i.ZERO
var revision := 0
var _queued := false
var _attaching := false


func attach(field: Node3D) -> void:
	_attaching = true
	_field = weakref(field)
	_tree = field.get_tree()
	_tree.node_added.connect(_added)
	_tree.node_removed.connect(_removed)
	var pending: Array[Node] = [_tree.root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		_added(node)
		pending.append_array(node.get_children(true))
	_attaching = false


func detach() -> void:
	if is_instance_valid(_tree):
		_tree.node_added.disconnect(_added)
		_tree.node_removed.disconnect(_removed)
	for entry: Dictionary in _peers.values():
		var light := (entry.light as WeakRef).get_ref() as Light3D
		if is_instance_valid(light):
			light.visibility_changed.disconnect(entry.callback)
	_peers.clear()
	_receivers.clear()
	_shells.clear()
	_last_bounds.clear()
	_watched_lights.clear()
	_cameras.clear()
	_patches.clear()
	exact_pairing = false
	_tree = null
	_field = null
	counts = Vector2i.ZERO


func _added(node: Node) -> void:
	if node is Camera3D:
		_cameras[node.get_instance_id()] = weakref(node)
		return
	if node is FlightShell:
		var parent := node.get_parent() as Node3D
		if parent != null and parent.get_world_3d() == (_field.get_ref() as Node3D).get_world_3d():
			_shells[node.get_instance_id()] = true
			_changed()
		return
	if node is GeometryInstance3D:
		var field := _field.get_ref() as Node3D
		if node.get_world_3d() == field.get_world_3d():
			_receivers[node.get_instance_id()] = weakref(node)
			if _receivers.size() <= MAX_EXACT_RECEIVERS + 1: _changed()
		return
	if not (node is OmniLight3D or node is SpotLight3D):
		return
	var light := node as Light3D
	var field := _field.get_ref() as Node3D
	if not is_instance_valid(field) or light.get_world_3d() != field.get_world_3d():
		return
	if field.owns_direct_light(light):
		return
	var id := light.get_instance_id()
	var callback := _visibility_changed.bind(id)
	_peers[id] = {"light": weakref(light), "callback": callback, "charge": Vector2i.ZERO}
	light.visibility_changed.connect(callback)
	_visibility_changed(id)


func _visibility_changed(id: int) -> void:
	var entry: Dictionary = _peers[id]
	var light := (entry.light as WeakRef).get_ref() as Light3D
	var charge := Vector2i.ZERO
	if is_instance_valid(light) and light.is_visible_in_tree():
		charge = Vector2i(1, 0) if light is SpotLight3D else Vector2i(0, 1)
	if charge != entry.charge:
		counts += charge - Vector2i(entry.charge)
		entry.charge = charge
		_changed()


func _removed(node: Node) -> void:
	var id := node.get_instance_id()
	if _shells.erase(id):
		_changed()
		return
	if _cameras.erase(id): return
	if _receivers.erase(id):
		if _receivers.size() <= MAX_EXACT_RECEIVERS: _changed()
		return
	if not _peers.has(id):
		return
	var entry: Dictionary = _peers[id]
	node.disconnect("visibility_changed", entry.callback)
	counts -= Vector2i(entry.charge)
	_peers.erase(id)
	_changed()


func _changed() -> void:
	revision += 1
	if _attaching or _queued or _field == null:
		return
	_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_queued = false
	var field := _field.get_ref() as Node3D if _field != null else null
	if is_instance_valid(field) and field.is_inside_tree() and field._occupancy == self:
		field.refresh_scene_lights()


## Each native light costs one world slot. Charge its receiver slot only where
## its pairing box can reach the mesh. Interpolated lights retain a shared charge.
func charge_receivers(groups: Array, envelope: Dictionary) -> void:
	_watched_lights.clear()
	if envelope.paired <= 0 or envelope.limits["world/spot"] <= envelope.paired:
		exact_pairing = false
		return
	var demand := Vector2i(envelope.fixed["world/spot"], envelope.fixed["world/omni"])
	for group: Dictionary in groups:
		if group.get("enabled", true) and group.minimum <= envelope.get("level", 5):
			demand += Vector2i(group.costs.get("world/spot", 0), group.costs.get("world/omni", 0))
	_last_bounds.clear()
	if demand.x <= envelope.paired and demand.y <= envelope.paired:
		exact_pairing = false
		return
	var bounds: Array[AABB] = []
	var labels: Array[String] = []
	if _shells.is_empty() and _receivers.size() <= MAX_EXACT_RECEIVERS:
		for ref: WeakRef in _receivers.values():
			var receiver := ref.get_ref() as GeometryInstance3D
			if not is_instance_valid(receiver):
				continue
			# Skins, procedural particles and shader displacement need owner bounds.
			if not (receiver is MeshInstance3D and receiver.skin == null and receiver.mesh != null) or receiver.is_physics_interpolated_and_enabled():
				bounds.clear()
				break
			var box := _receiver_bounds(receiver)
			if not box.is_finite():
				bounds.clear()
				break
			bounds.append(box)
			_last_bounds[receiver.get_instance_id()] = box
			labels.append(str(receiver.get_path()).sha256_text().left(16))
	exact_pairing = not bounds.is_empty()
	var occupied: Array[Vector2i] = []
	if not exact_pairing:
		bounds.append(AABB())
		occupied.append(counts)
	else:
		occupied.resize(bounds.size())
		occupied.fill(Vector2i.ZERO)
		for id: int in _peers:
			var entry: Dictionary = _peers[id]
			if entry.charge == Vector2i.ZERO: continue
			var light := (entry.light as WeakRef).get_ref() as Light3D
			var box := _native_pairing_box(light)
			_watched_lights[id] = {"source": entry.light, "box": box}
			for i in bounds.size():
				if box == AABB() or bounds[i].intersects(box):
					occupied[i] += Vector2i(entry.charge)
	for group: Dictionary in groups:
		if exact_pairing and group.has("light"):
			var light: Light3D = group.light
			var box := _native_pairing_box(light)
			_watched_lights[light.get_instance_id()] = {"source": weakref(light), "box": box}
			if box == AABB(): group.erase("bounds")
			else: group.bounds = box
		for i in bounds.size():
			if exact_pairing and group.has("bounds") and not bounds[i].intersects(group.bounds):
				continue
			for kind: String in ["spot", "omni"]:
				var world_scope := "world/" + kind
				if not group.costs.has(world_scope): continue
				var scope := "receiver/%s/%s" % [labels[i], kind] if exact_pairing else "receiver/field/" + kind
				group.costs[scope] = group.costs[world_scope]
				envelope.limits[scope] = envelope.paired
				envelope.fixed[scope] = occupied[i].x if kind == "spot" else occupied[i].y


static func _receiver_bounds(receiver: GeometryInstance3D) -> AABB:
	var box := receiver.custom_aabb
	if box == AABB(): box = receiver.get_aabb()
	return receiver.global_transform * box.grow(receiver.extra_cull_margin + 0.001)


func poll_receiver_changes() -> void:
	var frame := Engine.get_process_frames()
	if not exact_pairing or _bounds_frame == frame: return
	_bounds_frame = frame
	if _pairing_changed(): _changed()


## Owners can move a pooled lamp after the field's regular update. Recheck once
## all scene processing for this draw is complete, including while flight is paused.
func _finish_pairing() -> void:
	var field := _field.get_ref() as Node3D if _field != null else null
	if not is_instance_valid(field) or not field.is_inside_tree() or field._occupancy != self: return
	if _pairing_changed():
		revision += 1
		field.refresh_scene_lights()
	elif _queued:
		field.refresh_scene_lights()


func _pairing_changed() -> bool:
	for id: int in _watched_lights:
		var entry: Dictionary = _watched_lights[id]
		var light := (entry.source as WeakRef).get_ref() as Light3D
		if _native_pairing_box(light) != entry.box:
			return true
	for id: int in _last_bounds:
		var ref := _receivers.get(id) as WeakRef
		var receiver := ref.get_ref() as MeshInstance3D if ref != null else null
		if receiver == null or receiver.skin != null or receiver.mesh == null or receiver.is_physics_interpolated_and_enabled() \
				or _receiver_bounds(receiver) != _last_bounds[id]:
			return true
	return false


static func _native_pairing_box(light: Light3D) -> AABB:
	if not is_instance_valid(light) or light.is_physics_interpolated_and_enabled():
		return AABB()
	var box := light_bounds(light)
	return box if box.is_finite() else AABB()


static func light_bounds(light: Light3D) -> AABB:
	# Pairing uses the transformed native AABB. A rotated wide cone can pair beyond
	# the physical range along a world axis even though its irradiance there is zero.
	var pose := light.global_transform if light.is_inside_tree() else light.transform
	return (pose * light.get_aabb()).grow(0.001)


func active_views() -> Array[Camera3D]:
	var result: Array[Camera3D] = []
	var field: Node3D = _field.get_ref()
	for ref: WeakRef in _cameras.values():
		var camera := ref.get_ref() as Camera3D
		if not is_instance_valid(camera) or not camera.current or camera.get_world_3d() != field.get_world_3d():
			continue
		var viewport := camera.get_viewport()
		if viewport is SubViewport and viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED:
			continue
		result.append(camera)
	return result


## The flood's cone intersects the runway datum in a convex patch. Sample its range-limited
## outline once for static fixtures; the lamp itself may lie entirely outside the viewport.
static func ground_patch(spot: SpotLight3D, height: float) -> PackedVector3Array:
	var pose := spot.global_transform if spot.is_inside_tree() else spot.transform
	var axis := -pose.basis.z.normalized()
	var patch := PackedVector3Array()
	var dy := height - pose.origin.y
	if absf(dy) >= spot.spot_range: return patch
	var along := Vector3(axis.x, 0.0, axis.z)
	var disc_radius := sqrt(spot.spot_range * spot.spot_range - dy * dy)
	var radial := disc_radius
	if not is_zero_approx(axis.y) and dy / axis.y >= 0.0:
		radial = minf(disc_radius, along.length() * dy / axis.y)
	var center := pose.origin + Vector3.UP * dy + along.normalized() * radial
	var cosine := cos(deg_to_rad(spot.spot_angle))
	if axis.dot((center - pose.origin).normalized()) < cosine: return patch
	for i in 12:
		var angle := TAU * i / 12.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var lo := 0.0
		var hi := spot.spot_range * 2.0
		for step in 7:
			var mid := (lo + hi) * 0.5
			var offset := center + direction * mid - pose.origin
			var length := offset.length()
			if length <= spot.spot_range and axis.dot(offset) >= cosine * length:
				lo = mid
			else:
				hi = mid
		patch.append(center + direction * lo)
	return patch


func rank_light(group: Dictionary, target: Vector3, datum: float, views: Array[Camera3D]) -> void:
	var light: Light3D = group.light
	var pose := light.global_transform if light.is_inside_tree() else light.transform
	var offset := target - pose.origin
	var spot := light as SpotLight3D
	var reach: float = spot.spot_range if spot != null else (light as OmniLight3D).omni_range
	var cone := spot.spot_angle if spot != null else 180.0
	group.target = offset.length_squared() <= reach * reach and (spot == null or \
		-pose.basis.z.normalized().dot(offset.normalized()) >= cos(deg_to_rad(cone)))
	group.bounds = light_bounds(light)
	if views.is_empty(): return
	var cached: Dictionary = _patches.get(group.id, {})
	if cached.is_empty() or cached.pose != pose or cached.range != reach or cached.angle != cone or cached.datum != datum:
		var patch := PackedVector3Array()
		if spot != null:
			patch = ground_patch(spot, datum)
		else:
			var h := pose.origin.y - datum
			if absf(h) < reach:
				var radius := sqrt(reach * reach - h * h)
				for i in 12:
					var a := TAU * i / 12.0
					patch.append(Vector3(pose.origin.x + cos(a) * radius, datum, pose.origin.z + sin(a) * radius))
		cached = {"pose": pose, "range": reach, "angle": cone, "datum": datum, "patch": patch}
		_patches[group.id] = cached
	group.coverage = coverage(cached.patch, views)


static func coverage(patch: PackedVector3Array, views: Array[Camera3D]) -> float:
	var best := 0.0
	for camera in views:
		var clipped := patch
		for plane in camera.get_frustum():
			if clipped.size() < 3: break
			clipped = Geometry3D.clip_polygon(clipped, plane)
		if clipped.size() < 3: continue
		var area := 0.0
		var previous := camera.unproject_position(clipped[-1])
		for point in clipped:
			var pixel := camera.unproject_position(point)
			area += previous.cross(pixel)
			previous = pixel
		var viewport_area := camera.get_viewport().get_visible_rect().get_area()
		if viewport_area > 0.0:
			best = maxf(best, minf(1.0, absf(area) * 0.5 / viewport_area))
	return best
