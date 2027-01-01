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


func _run() -> void:
	preload("res://render/shader_clock.gd").register()
	preload("res://render/field_detail_preferences.gd").apply(self, {ground_detail = "ultra"})
	var field := Node3D.new()
	root.add_child(field)
	var ground := preload("res://render/ground.gd").grass_material()
	preload("res://render/grass_ground_material.gd").configure(ground)
	ground.set_shader_parameter("club_field_detail", true)
	var grass := _material("res://render/near_grass.gdshader")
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
	for step in 11:
		var surface := "mud" if step < 3 else "rough"
		marks.stamp(0, Vector3(-1.0, 0.0, -0.10 * step), Vector3.FORWARD, 0.1, 12.0, 0.0, 0.9, 0.1, surface, step * 1.0)
	marks.draw(0.04)
	_check(marks._soil.writes == 10, "unload breaks the join while a mud-to-grass transition stays continuous")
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
	marks.stamp(0, Vector3.ZERO, Vector3.FORWARD, 0.1, 12.0, 0.0, 0.0, 0.0, "bridge_deck", 0.0)
	marks.stamp(0, Vector3.FORWARD * 0.1, Vector3.FORWARD, 0.1, 12.0, 0.0, 0.0, 0.0, "bridge_deck", 1.0)
	_check(marks._deck.viewport == null, "dry free rolling cannot paint a hard deck")
	marks.stamp(0, Vector3.FORWARD * 0.2, Vector3.FORWARD, 0.1, 12.0, 3.0, 0.0, 0.0, "bridge_deck", 1.0)
	marks.draw(0.01)
	_check(marks._deck.writes == 1 and marks._soil.writes == 10, "a locked skid stays on its deck")
	_check(deck.get_shader_parameter("wheel_marks") != ground.get_shader_parameter("wheel_marks"), "layers retain independent textures")
	marks.set_quality(2)
	marks.draw(0.0)
	_check(marks._soil.viewport.size.x == 1024 and marks._soil.writes == 10, "quality retains history")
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
	for step in 1300:
		marks.stamp(1, Vector3.RIGHT * 0.05 * step, Vector3.RIGHT, 0.09, 11.0, 0.4, 0.7, 0.1, "mud", step * 0.5)
	marks.draw(0.0)
	var visible := 0
	for batch in marks._soil.batches:
		visible += batch.multimesh.visible_instance_count
	_check(visible > 0 and visible <= 1024, "bounded low-tier pool")
	_check(marks._soil.writes == 1309, "continuous motion wraps the pool")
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
	marks.free()
	_check(static_batch.multimesh.mesh == original_mesh, "exit restores the original clump material")
	_check(ground.get_shader_parameter("wheel_marks") == null, "exit unbinds the map")
	_check(grass.get_shader_parameter("wheel_region") == Vector4.ZERO, "exit stops samples")
	field.free()
	print("RCV surface tracks: ", _failures, " failures")
	quit(1 if _failures else 0)
