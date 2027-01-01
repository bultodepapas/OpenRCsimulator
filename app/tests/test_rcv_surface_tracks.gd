## RCV-33. Exercise sweep continuity, isolation, retirement and the actual GPU map.
extends SceneTree

const Tracks := preload("res://vehicles/ground/surface_tracks.gd")
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		print("FAIL ", label)


func _material(path: String) -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = load(path)
	return finish


# Isolate two blades from the ground so a darkening of the lawn cannot
# satisfy this test. Compare the same root with and without the live map.
func _blade_pixels(field: Node3D, grass: ShaderMaterial) -> void:
	var camera := Camera3D.new()
	camera.cull_mask = 1 << 17
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.65
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.16
	camera.position = Vector3(-0.95, 0.05, -0.2)
	field.add_child(camera)
	camera.make_current()
	var blade := QuadMesh.new()
	blade.size = Vector2(0.025, 0.1)
	blade.center_offset.y = 0.05
	blade.material = grass
	var origin := Vector3(-1.0, 0.0, -0.5)
	var adjacent := origin + 0.1 * Vector3.RIGHT
	var blades: Array[MeshInstance3D] = []
	for pos: Vector3 in [origin, adjacent]:
		var instance := MeshInstance3D.new()
		instance.mesh = blade
		instance.layers = camera.cull_mask
		instance.position = pos
		field.add_child(instance)
		blades.append(instance)
	var region: Vector4 = grass.get_shader_parameter("wheel_region")
	grass.set_shader_parameter("wheel_region", Vector4.ZERO)
	for frame in 3:
		await RenderingServer.frame_post_draw
	var clean := root.get_texture().get_image()
	grass.set_shader_parameter("wheel_region", region)
	for frame in 3:
		await RenderingServer.frame_post_draw
	var stained := root.get_texture().get_image()
	var tip := Vector2i(camera.unproject_position(origin + 0.089 * Vector3.UP))
	var base := Vector2i(camera.unproject_position(origin + 0.01 * Vector3.UP))
	var untouched := Vector2i(camera.unproject_position(adjacent + 0.01 * Vector3.UP))
	var sky := stained.get_pixel(0, 0)
	_check(clean.get_pixelv(tip) != sky and stained.get_pixelv(tip) == sky, "marked blade folds below its old tip")
	_check(stained.get_pixelv(base) != sky and clean.get_pixelv(base).g > stained.get_pixelv(base).g, "blade retains visible mud")
	_check(clean.get_pixelv(untouched) != sky and clean.get_pixelv(untouched) == stained.get_pixelv(untouched),
		"neighbouring blade keeps its colour")
	for instance in blades:
		instance.free()
	camera.free()


func _run() -> void:
	preload("res://render/shader_clock.gd").register()
	preload("res://render/field_detail_preferences.gd").apply(self, {ground_detail = "ultra"})
	var field := Node3D.new()
	root.add_child(field)
	var ground := preload("res://render/ground.gd").grass_material()
	preload("res://render/grass_ground_material.gd").configure(ground)
	ground.set_shader_parameter("club_field_detail", true)
	var grass := _material("res://render/near_grass.gdshader")
	grass.set_shader_parameter("grass", ground.get_shader_parameter("grass"))
	var other := _material("res://render/ground.gdshader")
	field.set_meta("lighting_materials", [ground, grass])
	var bridge := MeshInstance3D.new()
	bridge.mesh = BoxMesh.new()
	var deck := _material("res://vehicles/ground/track_bridge.gdshader")
	bridge.material_override = deck
	field.add_child(bridge)
	var meadow := Node3D.new()
	meadow.name = "RunwayMeadow"
	field.add_child(meadow)
	var plant := _material("res://scenery/imported_vegetation_wind.gdshader")
	plant.set_shader_parameter("meadow_grass", true)
	var clump := _material("res://scenery/imported_grass.gdshader")
	for finish: ShaderMaterial in [plant, clump]:
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = MultiMesh.new()
		var quad := QuadMesh.new()
		quad.material = finish
		batch.multimesh.mesh = quad
		meadow.add_child(batch)
	var pristine: Image
	if DisplayServer.get_name() != "headless":
		bridge.visible = false
		var camera := Camera3D.new()
		field.add_child(camera)
		camera.look_at_from_position(Vector3(-1.0, 1.1, -0.50), Vector3(-1.0, 0.0, -0.50), Vector3.FORWARD)
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-70.0, 0.0, 0.0)
		field.add_child(light)
		var plane := MeshInstance3D.new()
		plane.position = Vector3(-1.0, 0.0, -0.50)
		plane.mesh = PlaneMesh.new()
		plane.material_override = ground
		field.add_child(plane)
		for frame in 3:
			await RenderingServer.frame_post_draw
		pristine = root.get_texture().get_image()
	var loaded := preload("res://data/field_loader.gd").load_from()
	var near := preload("res://scenery/imported_near_grass.gd").build(loaded.field, "low")
	field.add_child(near)
	var static_batch := near.get_child(0) as MultiMeshInstance3D
	var original_mesh := static_batch.multimesh.mesh
	var marks := Tracks.new()
	field.add_child(marks)
	marks.setup(field, field, 1)
	marks.stamp(0, Vector3.ZERO, Vector3.FORWARD, 0.1, 12.0, 0.0, 0.9, 0.0, "rough", 0.0)
	_check(marks._soil.viewport == null, "first point does not allocate a map")
	marks.separate(0)
	marks.prepare_maps()
	_check(marks._soil.viewport != null and marks._deck.viewport == null
		and ground.get_shader_parameter("wheel_marks") == null, "prefetch only prepares main storage")
	for step in 11:
		var surface := "mud" if step < 3 else "rough"
		marks.stamp(0, Vector3(-1.0, 0.0, -0.10 * step), Vector3.FORWARD, 0.1, 12.0, 0.0, 0.9, 0.1, surface, step * 1.0)
	marks.draw(0.04)
	_check(marks._soil.writes == 11, "unload breaks the join and the shoulder splits one segment")
	var imported := static_batch.multimesh.mesh.surface_get_material(0) as ShaderMaterial
	_check(imported != null, "production clumps can receive impressions")
	for material: ShaderMaterial in [ground, grass, plant, clump, imported]:
		_check(material.get_shader_parameter("wheel_marks") == marks._soil.viewport.get_texture(), "same map on all grass paths")
	_check(other.get_shader_parameter("wheel_marks") == null, "unrelated field is isolated")
	_check(deck.get_shader_parameter("wheel_marks") == null, "no marks above the lower road")
	if DisplayServer.get_name() != "headless":
		for frame in 3:
			await RenderingServer.frame_post_draw
		var image := marks._soil.viewport.get_texture().get_image()
		var box := marks._soil.region
		var x := roundi((-1.0 - box.x) / box.w)
		var y := roundi((-0.5 - box.y) / box.w)
		var center := image.get_pixel(x, y)
		print("Trail sample ", center)
		_check(center.a > 0.2 and center.b > 0.1, "deposited mud appears at the field location")
		_check(image.get_pixel(x + 15, y).a == 0.0, "unrelated turf stays clear")
		_check(center.r > center.g, "bend points in the direction of travel")
		var marked := root.get_texture().get_image()
		var mid := marked.get_size() / 2
		_check(pristine.get_pixelv(mid) != marked.get_pixelv(mid), "the Club ground shader receives the imprint")
		var clear := mid + Vector2i(marked.get_width() / 8, 0)
		_check(pristine.get_pixelv(clear) == marked.get_pixelv(clear), "unchanged Club turf outside tread")
		await _blade_pixels(field, grass)
	marks.stamp(0, Vector3.ZERO, Vector3.FORWARD, 0.1, 12.0, 0.0, 0.0, 0.0, "bridge_deck", 0.0)
	marks.stamp(0, Vector3.FORWARD * 0.1, Vector3.FORWARD, 0.1, 12.0, 0.0, 0.0, 0.0, "bridge_deck", 1.0)
	_check(marks._deck.viewport == null, "dry free rolling cannot paint a hard deck")
	marks.stamp(0, Vector3.FORWARD * 0.2, Vector3.FORWARD, 0.1, 12.0, 3.0, 0.0, 0.0, "bridge_deck", 1.0)
	marks.draw(0.01)
	_check(marks._deck.writes == 1 and marks._soil.writes == 11, "a locked skid stays on its deck")
	_check(deck.get_shader_parameter("wheel_marks") != ground.get_shader_parameter("wheel_marks"), "layers retain independent textures")
	marks.set_quality(2)
	marks.draw(0.0)
	_check(marks._soil.viewport.size.x == 1024 and marks._soil.writes == 11, "quality retains history")
	marks.set_quality(3)
	marks.draw(0.0)
	_check(marks._soil.viewport.size.x == 2048 and marks._deck.viewport.size.x == 1024, "High bounds deck resolution separately")
	if DisplayServer.get_name() != "headless":
		for frame in 3:
			await RenderingServer.frame_post_draw
		var image := marks._deck.viewport.get_texture().get_image()
		var box := marks._deck.region
		var skid := image.get_pixel(roundi(-box.x / box.w), roundi((-0.15 - box.y) / box.w))
		_check(skid.a > 0.2 and skid.b < 0.05, "dry locked skid draws without a mud stain")
		image = marks._soil.viewport.get_texture().get_image()
		box = marks._soil.region
		var stain := image.get_pixel(roundi((-1.0 - box.x) / box.w), roundi((-0.5 - box.y) / box.w))
		_check(stain.b > 0.1, "quality change replays deposited mud at the same location")
	marks.set_quality(1)
	marks.draw(0.0)
	_check(marks._soil.viewport.size.x == 512 and marks._deck.writes == 1, "return to Low retains the upper road")
	# Stay in view and keep the early, isolated mark in the middle of the
	# first 256 slots. The next write after a full ring must retire only slot 0.
	for step in 1299:
		if step == 100:
			marks.stamp(2, Vector3(0.4, 0, 0), Vector3.RIGHT, 0.1, 12.0, 0.0, 0.9, 0, "mud", 0)
			marks.stamp(2, Vector3(0.6, 0, 0), Vector3.RIGHT, 0.1, 12.0, 0.0, 0.9, 0, "mud", 2)
		var step_x := 0.05 * (step % 2)
		marks.stamp(1, Vector3.RIGHT * step_x, Vector3.RIGHT, 0.09, 11.0, 0.4, 0.7, 0.1, "mud", step * 0.5)
		if step == 1013:
			marks.draw(0.0)
			_check(marks._soil.writes == 1025 and marks._soil.stamps.visible_instance_count == 1024,
				"writing the first slot again retains the other 1023")
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var wrapped := marks._soil.viewport.get_texture().get_image()
				var clip := marks._soil.region
				var early := wrapped.get_pixel(roundi((0.5 - clip.x) / clip.w), roundi(-clip.y / clip.w))
				_check(early.b > 0.1, "the first wrap still renders a surviving early stamp")
	marks.draw(0.0)
	_check(marks._soil.stamps.visible_instance_count == 1024, "the full ring survives a block crossing")
	_check(marks._soil.writes == 1310, "continuous motion wraps the pool")
	_check(marks._soil.previous.visible and marks._soil.previous.multimesh == marks._soil.recent.multimesh
		and marks._soil.previous.material.get_shader_parameter("split") == 286, "chronological ranges share storage")
	marks.draw(31.0)
	_check(marks._soil.writes == 0 and marks._deck.writes == 0, "advance in accepted time expires both layers")
	marks.set_quality(2)
	marks.stamp(2, Vector3.ZERO, Vector3.RIGHT, 0.1, 9.0, 0.1, 1.0, 0.0, "mud", 0.0)
	marks.stamp(2, Vector3.RIGHT * 0.1, Vector3.RIGHT, 0.1, 9.0, 0.1, 1.0, 0.0, "mud", 1.0)
	var aim := marks._soil.focus
	marks.splatter(Vector3(0.5, 0.0, 0.0), Vector3.DOWN, 0.018)
	marks.splatter(Vector3.ZERO, Vector3.DOWN, 0.018)
	marks.draw(0.01)
	_check(marks._soil.writes == 2 and marks._soil.focus == aim, "bounded secondary stain preserves tire focus")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var map := marks._soil.viewport.get_texture().get_image()
		var region := marks._soil.region
		var spot := map.get_pixel(roundi((0.5 - region.x) / region.w), roundi(-region.y / region.w))
		_check(spot.b > 0.1 and absf(2 * spot.g - spot.a) < 0.05, "stain without a second tire imprint")
	marks.stamp(3, Vector3(-0.5, 0.0, 0.0), Vector3.BACK, 0.1, 15.0, 2.0, 0, 0, "rough", 0)
	marks.stamp(3, Vector3(-0.5, 0.0, 0.2), Vector3.BACK, 0.1, 15.0, 2.0, 0, 0, "rough", 0)
	marks.draw(7.0)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var worn := marks._soil.viewport.get_texture().get_image()
		var rect := marks._soil.region
		var scar := worn.get_pixel(roundi((-0.5 - rect.x) / rect.w), roundi((0.1 - rect.y) / rect.w))
		_check(scar.b > 0.05 and absf(2 * scar.g - scar.a) < 0.05, "scrub exposes soil after grass rises")
	marks.clear()
	marks.advance(0.125)
	marks.stamp(0, Vector3.ZERO, Vector3.RIGHT, 0.1, 12.0, 0.0, 0.9, 0.0, "mud", 0, 0)
	marks.stamp(0, Vector3.RIGHT * 0.012, Vector3.RIGHT, 0.1, 12.0, 0.0, 0.9, 0.0, "mud", 0.1, 0.001)
	marks.stamp(0, Vector3.RIGHT * 0.020, Vector3.RIGHT, 0.1, 12.0, 0.0, 0.9, 0.0, "mud", 0.2, 0.003)
	_check(marks._soil.writes == 0 and is_equal_approx(marks._strokes[0].wiped, 0.004),
		"coalescing retains all material debited from the tread")
	marks.stamp(0, Vector3.RIGHT * 0.030, Vector3.RIGHT, 0.1, 12.0, 0.0, 0.9, 0.0, "grass", 0.3, 0.002)
	var segment := marks._strokes[0]
	_check(marks._soil.writes == 1 and is_equal_approx(segment.start.x, 0.025)
		and is_equal_approx(segment.start_phase, 0.25) and is_equal_approx(segment.wiped, 0.001),
		"only the crossing interval splits its length, phase and pigment")
	marks.separate(0)
	_check(marks._soil.writes == 2 and marks._soil.last_stamp == 0.125, "lift flushes the short end of a stroke")
	for i in 2:
		var spin := 1.0 if i == 0 else -1.0
		var hub := Vector3(spin * 0.5, 0, 0)
		marks.stamp(i, hub, Vector3.FORWARD, 0.12, 12.0, 1.0, 0, 0, "grass", 0, 0)
		marks.stamp(i, hub, Vector3.FORWARD, 0.12, 12.0, 1.0, 0, 0, "grass", spin, 0.01)
	_check(marks._soil.writes == 4, "stationary wheelspin stamps each direction")
	marks.draw(0.0)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var scrub := marks._soil.viewport.get_texture().get_image()
		var box := marks._soil.region
		var fwd := scrub.get_pixel(roundi((0.5 - box.x) / box.w), roundi(-box.y / box.w))
		var rev := scrub.get_pixel(roundi((-0.5 - box.x) / box.w), roundi(-box.y / box.w))
		_check(fwd.g > fwd.r and rev.g < rev.r, "opposite stationary spins brush grass in opposite directions")
		var mesh := marks._soil.stamps
		var left := mesh.get_instance_custom_data(0)
		var right := mesh.get_instance_custom_data(1)
		# Compatibility rounds per-instance channels to half precision (0.43994).
		_check(absf(left.a - 0.44) < 0.0003 and absf(right.a - 0.44) < 0.0003, "wiped solids per area determine stain")
	await _grass_transfer(marks)
	_parked(marks, ground)
	marks.free()
	_check(static_batch.multimesh.mesh == original_mesh, "exit restores the original clump material")
	_check(ground.get_shader_parameter("wheel_marks") == null, "exit unbinds the map")
	_check(grass.get_shader_parameter("wheel_region") == Vector4.ZERO, "exit stops samples")
	field.free()
	print("RCV surface tracks: ", _failures, " failures")
	quit(1 if _failures else 0)


func _grass_transfer(marks: Tracks) -> void:
	marks.clear()
	# The wheel reverses before the usual 28 mm coalescing threshold.
	for distance: float in [0.0, 0.019, 0.0]:
		marks.stamp(0, Vector3.RIGHT * distance, Vector3.RIGHT, 0.08, 12, 0, 0, 0, "runway", distance * 10, 0.002)
	marks.separate(0)
	_check(marks._soil.writes == 2, "short reversals keep both legs")
	marks.clear()
	var pivot := Vector3.RIGHT * 0.018
	marks.stamp(0, Vector3.ZERO, Vector3.RIGHT, 0.08, 12, 0, 0, 0, "runway", 0, 0)
	marks.stamp(0, pivot, Vector3.RIGHT, 0.08, 12, 0, 0, 0, "runway", 0.2, 0.003)
	marks.stamp(0, pivot + Vector3.BACK * 0.016, Vector3.BACK, 0.08, 12, 0, 0, 0, "runway", 0.4, 0.001)
	_check(marks._soil.writes == 1 and marks._strokes[0].start.is_equal_approx(Vector2(pivot.x, pivot.z))
		and is_equal_approx(marks._strokes[0].wiped, 0.001), "tight pivot preserves the corner and splits transferred soil")
	marks.separate(0)
	_check(marks._soil.writes == 2, "both legs of a pivot shorter than one section survive")
	if DisplayServer.get_name() == "headless":
		return
	marks.clear()
	# Equal pressure and tread phase. Only the carried material differs.
	for i in 3:
		for z: float in [-0.1, 0.1]:
			marks.stamp(i, Vector3((i - 1) * 0.375, 0, z), Vector3.BACK, 0.12, 6, 0,
				0.95 if i == 1 else 0.0, 1.0 if i == 2 else 0.0, "runway", 0.0)
	marks.draw(0.0)
	var mark := marks._soil
	var region: Vector4 = mark.region
	var samples: Array[Color] = []
	for dt: float in [0.0, 7.0]:
		marks.draw(dt)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image: Image = mark.viewport.get_texture().get_image()
		for x: float in [-0.375, 0.0, 0.375]:
			samples.append(image.get_pixel(floori((x - region.x) / region.w), floori(-region.y / region.w)))
	var clean := samples[0]
	var bend := 2.0 * clean.g - clean.a
	_check(bend > 0.12 and clean.b < 0.01 and samples[2].b < 0.01, "dry and clean wet tracks carry no solids")
	for i in [1, 2]:
		_check(absf(2.0 * samples[i].g - samples[i].a - bend) < 0.022, "same load presses equally with mud or water")
	_check(samples[3].a < 0.01 and absf(2.0 * samples[4].g - samples[4].a) < 0.015,
		"grass recovers independently of the deposited mud")
	_check(samples[1].b > 0.25 and absf(samples[1].b - samples[4].b) < 0.015,
		"standing tips keep the deposited pigment")


func _parked(marks: Tracks, ground: ShaderMaterial) -> void:
	marks.clear()
	var map := marks._soil
	# Stop 19 mm beyond a stamp. No new movement, lift or reversal follows.
	for distance: float in [0.0, 0.019]:
		marks.stamp(0, Vector3.RIGHT * distance, Vector3.RIGHT, 0.08, 12, 0, 0, 0, "runway", distance * 10)
	marks.draw(0.0)
	_check(map.writes == 0, "pause cannot age a pending sweep")
	for i in 60:
		marks.advance(1.0 / 240.0)
		marks.stamp(0, Vector3.RIGHT * 0.019, Vector3.RIGHT, 0.08, 12, 0, 0, 0, "runway", 0.19)
	marks.draw(0.0)
	_check(map.writes == 1 and map.region.z > 0.0, "stop closes the short dry sweep exactly once")
	marks.draw(6.0)
	_check(map.writes == 0 and ground.get_shader_parameter("wheel_marks") == null,
		"dry grass releases the sampler after recovery")

	marks.clear()
	for x: float in [0.0, 0.08]:
		marks.stamp(0, Vector3.RIGHT * x, Vector3.RIGHT, 0.08, 12, 0, 0.75, 1, "runway", x * 10)
	marks.draw(0.0)
	marks.draw(7.0)
	_check(map.last_draw == 7.0, "water film continues after the blades rise")
	marks.draw(3.0)
	marks.draw(4.0)
	_check(map.last_draw == 10.0 and map.region.z > 0.0, "settled mud stays visible without redraws")
	marks.set_quality(3)
	marks.draw(0.0)
	_check(map.last_draw == 14.0 and map.viewport.size.x == 2048, "quality change redraws dormant mud")
	marks.draw(1.0)
	marks.splatter(Vector3.RIGHT, Vector3.DOWN, 0.012)
	marks.draw(0.0)
	_check(map.last_draw == 15.0 and map.writes == 2, "new clod wakes a dormant stain")
	marks.draw(3.0)
	_check(map.last_draw == 15.0, "splatter alone does not restart grass recovery")
	marks.draw(3.0)
	_check(map.last_draw == 21.0, "first fade wakes both stamps")
	marks.draw(10.0)
	_check(map.writes == 2 and map.last_draw == 31.0, "remove the expired stain and retain the clod")
	marks.draw(3.0)
	_check(map.last_draw == 31.0, "expired stain cannot keep the clod redrawing")
	marks.draw(2.0)
	_check(map.last_draw == 36.0, "remaining clod starts its own fade")
	marks.draw(9.0)
	_check(map.writes == 0 and map.region == Vector4.ZERO, "last stain retires the map")

	marks.clear()
	marks.stamp(0, Vector3.ZERO, Vector3.RIGHT, 0.08, 12, 0, 1, 0, "mud", 0)
	marks.stamp(0, Vector3.RIGHT * 0.05, Vector3.RIGHT, 0.08, 12, 0, 1, 0, "mud", 1)
	marks.draw(15.0)
	for step in map.CAPACITY:
		var point := Vector3.RIGHT * (0.05 * (step % 2))
		marks.stamp(0, point, Vector3.RIGHT, 0.08, 12, 0, 1, 0, "mud", step)
	marks.draw(0.0)
	marks.draw(8.0)
	_check(map.writes == map.CAPACITY + 1 and map.last_draw == 15.0,
		"overwritten stain cannot wake a parked full ring")
	marks.draw(13.0)
	_check(map.last_draw == 36.0, "wrapped stains still fade on schedule")

	marks.clear()
	for x: float in [0.0, 0.08]:
		marks.stamp(0, Vector3.RIGHT * x, Vector3.RIGHT, 0.08, 12, 2, 0, 0, "grass", 0)
	marks.draw(7.0)
	_check(map.writes == 1 and map.region.z > 0.0, "a dry scrub retains exposed soil")
	marks.draw(1.0)
	marks.stamp(0, Vector3.RIGHT * 0.16, Vector3.RIGHT, 0.08, 12, 0, 0, 0, "grass", 0)
	marks.draw(0.0)
	_check(map.writes == 2 and map.last_draw == 8.0, "returning wheel wakes the existing map")
	marks.draw(0.25)
	_check(map.last_draw == 8.25, "new dry pass restarts blade recovery")
