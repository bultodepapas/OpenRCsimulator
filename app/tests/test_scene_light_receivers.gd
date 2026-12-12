extends SceneTree
## Nine physical spots over two meshes under a 12-world / 8-per-mesh trial envelope.

const Occupancy := preload("res://render/lighting/scene_light_occupancy.gd")
const Selector := preload("res://render/lighting/scene_light_selector.gd")

class Field extends Node3D:
	var _occupancy: Occupancy
	var refresh: Callable
	func owns_direct_light(light: Light3D) -> bool: return is_ancestor_of(light)
	func refresh_scene_lights() -> void:
		if refresh.is_valid(): refresh.call()

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		printerr("FAIL ", label)
		_failures += 1


func _select(field: Field, lights: Array[SpotLight3D], level: int) -> Dictionary:
	var groups := []
	for i in lights.size():
		# Two landing, two navigation and two threshold apertures each share one decision.
		if i < 6 and i % 2 == 1: continue
		var pair := i < 6
		var group := {"id": "fixture/%d" % i, "importance": 5 if i == 8 else 1,
			"minimum": 1 if i == 0 else (5 if i == 8 else 2),
			"costs": {"world/spot": 2 if pair else 1}, "bounds": Occupancy.light_bounds(lights[i])}
		if pair:
			group.bounds = group.bounds.merge(Occupancy.light_bounds(lights[i + 1]))
		else:
			group.light = lights[i]
		groups.append(group)
	var cap := 2 if level == 1 else 12
	var envelope := {"limits": {"world/spot": cap, "world/omni": cap}, "paired": 8,
		"fixed": {"world/spot": field._occupancy.counts.x, "world/omni": field._occupancy.counts.y}}
	field._occupancy.charge_receivers(groups, envelope)
	var receipt := Selector.select(groups, level, envelope.limits, envelope.fixed)
	for i in lights.size():
		var index := i - 1 if i < 6 and i % 2 == 1 else i
		lights[i].visible = receipt.grants.has("fixture/%d" % index)
	return receipt


func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(256, 128)
	view.own_world_3d = true
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var field := Field.new()
	view.add_child(field)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.0
	field.add_child(camera)
	camera.look_at_from_position(Vector3(0, 5, 0), Vector3.ZERO, Vector3.FORWARD)
	camera.current = true
	for x: float in [-2.0, 2.0]:
		var card := MeshInstance3D.new()
		card.mesh = PlaneMesh.new()
		card.position.x = x
		field.add_child(card)
	var lights: Array[SpotLight3D] = []
	for i in 9:
		var light := SpotLight3D.new()
		light.rotation.x = -PI / 2
		light.position = Vector3(2.0 if i == 8 else -2.0, 0.75, 0)
		light.spot_range = 1.25
		light.light_energy = 1.0
		field.add_child(light)
		lights.append(light)
	field._occupancy = Occupancy.new()
	field._occupancy.attach(field)
	var patch := Occupancy.ground_patch(lights[8], 0.0)
	var views: Array[Camera3D] = [camera]
	var fraction := Occupancy.coverage(patch, views)
	_check(fraction > 0.0 and fraction < 0.3, "visible ground patch projects to a fraction of the view")
	camera.position.x = 50
	_check(Occupancy.coverage(patch, views) == 0.0, "offscreen patch consumes no projected area")
	camera.position.x = 0
	var grazing := SpotLight3D.new()
	grazing.position.y = 5
	grazing.rotation.x = deg_to_rad(-5.0)
	grazing.spot_range = 20
	grazing.spot_angle = 35
	_check(Occupancy.ground_patch(grazing, 0.0).size() >= 3, "grazing cone reaches the ground before its axis does")
	grazing.rotation = Vector3(0, PI / 4, 0)
	grazing.spot_range = 1
	grazing.spot_angle = 83
	var volume := Occupancy.light_bounds(grazing)
	_check(volume.size.x > 1.8 and volume.position.x < -1.3,
		"rotated wide spot preserves the renderer pairing box beyond its range")
	grazing.free()
	var low := _select(field, lights, 1)
	_check(low.ok and low.used["world/spot"] == 2, "Essential admits the powered landing pair")
	var rendered := DisplayServer.get_name() != "headless"
	var dark := 0.0
	if rendered: dark = await _sample(view, camera)
	var maximum := _select(field, lights, 5)
	_check(maximum.ok and maximum.used["world/spot"] == 9 and lights[8].visible,
		"Maximum admits the ninth source over the independent receiver")
	if rendered:
		var bright := await _sample(view, camera)
		print("Independent receiver red increment ", bright - dark)
		_check(bright - dark > 0.01, "ninth spot lights the independent card")
	lights[8].position.x = -2.0
	var overlap := _select(field, lights, 5)
	_check(overlap.ok and overlap.used["world/spot"] == 8 and not lights[8].visible
		and str(overlap.denied.get("fixture/8", "")).begins_with("receiver/"),
		"moving the accent onto the busy receiver denies only its spill")
	lights[8].position.x = 2.0
	var peer := SpotLight3D.new()
	peer.spot_range = lights[8].spot_range
	peer.transform = lights[8].transform
	peer.light_energy = 0.0
	view.add_child(peer)
	var disjoint := _select(field, lights, 5)
	_check(disjoint.ok and disjoint.used["world/spot"] == 10 and disjoint.grants.size() == 6,
		"a zero-energy peer on the second mesh leaves eight slots on the first")
	await process_frame
	var before := field._occupancy.revision
	peer.position.x = -2.0
	field._occupancy.poll_receiver_changes()
	_check(field._occupancy.revision > before, "moving a visible peer invalidates receiver accounting")
	var busy := _select(field, lights, 5)
	_check(busy.ok and busy.used["world/spot"] == 9 and busy.grants.has("fixture/8")
		and busy.denied.size() == 1, "peer crossing costs only the overlapping card one spot")
	peer.position.x = 2.0
	_check(_select(field, lights, 5).used["world/spot"] == 10, "moving back releases the first card")
	if rendered:
		field.refresh = func() -> void: _select(field, lights, 5)
		for i in 8: lights[i].light_color = Color.GREEN if i == 7 else Color.RED
		await RenderingServer.frame_post_draw
		var first_card := Vector2i(camera.unproject_position(Vector3(-2, 0, 0)))
		var before_green := view.get_texture().get_image().get_pixelv(first_card).g
		field._occupancy.poll_receiver_changes()
		peer.position.x = -2.0
		await RenderingServer.frame_post_draw
		var blocked_green := view.get_texture().get_image().get_pixelv(first_card).g
		_check(not lights[7].visible and lights[8].visible and before_green - blocked_green > 0.01,
			"the first draw after a late peer move withdraws the overlapping green spot")
		peer.position.x = 2.0
		await RenderingServer.frame_post_draw
		var restored_green := view.get_texture().get_image().get_pixelv(first_card).g
		_check(lights[7].visible and restored_green - blocked_green > 0.01, "the next draw restores the released green spot")
		print("First-card green before, blocked, restored: ", [before_green, blocked_green, restored_green])
		lights[8].position.x = -2.0
		await RenderingServer.frame_post_draw
		_check(not lights[8].visible, "a managed lamp moving onto full turf loses its spill before draw")
		lights[8].position.x = 2.0
		await RenderingServer.frame_post_draw
		_check(lights[8].visible, "a denied lamp moving back regains its spill before draw")
		field.refresh = Callable()
	peer.free()
	for kind: String in ["omni", "spot"]:
		var full := {"id": "full", "importance": 1, "minimum": 1, "costs": {}}
		full.costs["world/" + kind] = 8
		var mixed := {"id": "mixed", "importance": 2, "minimum": 1, "costs": {"world/omni": 1, "world/spot": 1}}
		var envelope := {"limits": {"world/omni": 12, "world/spot": 12}, "fixed": {"world/omni": 0, "world/spot": 0}, "paired": 8}
		field._occupancy.charge_receivers([full, mixed], envelope)
		var receipt := Selector.select([full, mixed], 5, envelope.limits, envelope.fixed)
		_check(receipt.ok and receipt.grants.size() == 1 and str(receipt.denied.get("mixed", "")).ends_with("/" + kind),
			"a full %s receiver rejects the entire mixed group" % kind)
	field._occupancy.detach()
	field._occupancy = null
	view.free()
	print("Scene light receivers: failures=", _failures)
	quit(int(_failures > 0))


func _sample(view: SubViewport, camera: Camera3D) -> float:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	var px := Vector2i(camera.unproject_position(Vector3(2, 0, 0)))
	return image.get_pixelv(px).r
