## DR-24-R5: paired CPU cost of the stock FPV forest and optional rendered equivalence.
## Export the old fpv_field_trees.gd with git show. Pass its absolute path after --.
## The timer covers update_focus only. Display-backed runs also compare fixed 1080p views.
extends SceneTree

const Forest := preload("res://render/fpv_field_trees.gd")
const Detail := preload("res://render/field_tree_detail.gd")
const Field := preload("res://data/field_loader.gd")
const Clock := preload("res://render/shader_clock.gd")
const REPEATS := 32
const PAIRS := 6


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Pass the absolute path to the baseline forest script after --")
		quit(2)
		return
	var before: Script = load(args[0])
	var field := Field.load_from()
	if before == null or not field.ok:
		quit(2)
		return
	var forests := [before.new(), Forest.new()]
	for forest: Node3D in forests:
		forest.build(field.field.objects[0], field.field.pilot, "high")
	var north := PackedVector3Array()
	var south := PackedVector3Array()
	for east in range(-440, -235, 4):
		north.append(Vector3(east, 10, -352))
	for east in range(215, 10, -4):
		south.append(Vector3(east, 10, 416))
	for index in range(north.size() - 2, 0, -1):
		north.append(north[index])
		south.append(south[index])
	var jumps := PackedVector3Array()
	var held := PackedVector3Array()
	for step in north.size():
		jumps.append(north[25] if step % 2 == 0 else south[24])
		held.append(north[25])
	print("FPV pair inputs ", JSON.stringify({"baseline": FileAccess.get_sha256(args[0]),
		"candidate": FileAccess.get_sha256("res://render/fpv_field_trees.gd"),
		"field": FileAccess.get_sha256(Field.DEFAULT_PATH), "display": DisplayServer.get_name(),
		"adapter": RenderingServer.get_video_adapter_name(), "version": Engine.get_version_info().string}))
	var ok := true
	var routes := {"north": north, "south": south, "teleport": jumps, "held": held}
	for route: String in routes:
		ok = _compare_membership(forests, routes[route], route) and ok
		for forest: Node3D in forests:
			_measure(forest, routes[route], 1)
		for pair in PAIRS:
			for side in [pair % 2, 1 - pair % 2]:
				var row := _measure(forests[side], routes[route], REPEATS)
				row.merge({"route": route, "pair": pair, "side": "baseline" if side == 0 else "candidate"})
				print("FPV CPU ", JSON.stringify(row))
	if DisplayServer.get_name() != "headless":
		ok = await _compare_views(forests) and ok
	for forest: Node3D in forests:
		forest.free()
	if ok:
		print("FPV tree pair passed")
	quit(0 if ok else 1)


func _compare_membership(forests: Array, route: PackedVector3Array, name_: String) -> bool:
	for forest: Node3D in forests:
		forest.update_focus(Vector3.UP * 300)
	var changes := 0
	for eye in route:
		var previous: Dictionary = forests[0]._near
		for forest: Node3D in forests:
			forest.update_focus(eye)
		if previous != forests[0]._near:
			changes += 1
		if forests[0]._near != forests[1]._near:
			return false
		for asset: String in forests[0]._parts:
			for index in forests[0]._parts[asset].size():
				var a: MultiMesh = forests[0]._parts[asset][index].node.multimesh
				var b: MultiMesh = forests[1]._parts[asset][index].node.multimesh
				if a.visible_instance_count != b.visible_instance_count:
					return false
	print("FPV membership ", name_, " changes=", changes, " poses=", route.size())
	return changes == 1 if name_ == "held" else changes > 1


func _measure(forest: Node3D, route: PackedVector3Array, repeats: int) -> Dictionary:
	var samples := PackedInt64Array()
	samples.resize(repeats * route.size())
	var index := 0
	var total := 0
	for rep in repeats:
		for eye in route:
			var start := Time.get_ticks_usec()
			forest.update_focus(eye)
			var us := Time.get_ticks_usec() - start
			samples[index] = us
			total += us
			index += 1
	samples.sort()
	return {"calls": index, "mean_us": float(total) / index, "p50_us": samples[index / 2],
		"p95_us": samples[ceili(index * 0.95) - 1], "p99_us": samples[ceili(index * 0.99) - 1]}


func _compare_views(forests: Array) -> bool:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	viewport.add_child(sun)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.current = true
	var ok := true
	var calm_models := PackedByteArray()
	var wind_changed_image := false
	for wind: Vector3 in [Vector3.ZERO, Vector3(6, 0, 2)]:
		Clock.update(9.25, wind)
		var reference := []
		for side in forests.size():
			var forest: Node3D = forests[side]
			viewport.add_child(forest)
			forest.set_process(false)
			forest.update_focus(Vector3.UP * 300)
			for east in [-380, -364, -348, -360]:
				var eye := Vector3(east, 10, -352)
				forest.update_focus(eye)
				camera.position = forest.position + eye
				camera.look_at(camera.position + Vector3(1, -0.04, -0.25))
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var img := viewport.get_texture().get_image()
				var primitives := viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,
					Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
				var draws := viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,
					Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
				var occupied := img.get_used_rect()
				var hash := HashingContext.new()
				hash.start(HashingContext.HASH_SHA256)
				hash.update(img.get_data())
				var shot := {"hash": hash.finish().hex_encode(), "draws": draws, "primitives": primitives}
				if occupied.size.x == 0 or forest._near.is_empty() or draws <= 0:
					ok = false
				if side == 0:
					reference.append(shot)
					if east == -348:
						var cards := forest.get_node("Cards") as Node3D
						cards.hide()
						await RenderingServer.frame_post_draw
						await RenderingServer.frame_post_draw
						var models_only := viewport.get_texture().get_image()
						ok = ok and models_only.get_used_rect().has_area()
						if wind == Vector3.ZERO:
							calm_models = models_only.get_data()
						else:
							wind_changed_image = models_only.get_data() != calm_models
						cards.show()
				else:
					var previous: Dictionary = reference.pop_front()
					print("FPV view ", JSON.stringify({"east": east, "wind": str(wind),
						"baseline": previous, "candidate": shot}))
					ok = ok and previous == shot
			viewport.remove_child(forest)
	viewport.free()
	return ok and wind_changed_image == Detail._tree_wind_enabled()
