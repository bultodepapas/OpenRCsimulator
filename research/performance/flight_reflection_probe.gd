extends SceneTree
## Compatibility rendered control. Only the probe sees the colored card.
## A successful covered capture must retain its old color until refreshed.
const Lake := preload("res://render/lake/lake_reflection.gd")
const Warmup := preload("res://render/flight_draw_warmup.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		printerr("Requires a rendered Compatibility viewport")
		quit(1)
		return
	var candidate := Node3D.new()
	candidate.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(candidate)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	candidate.add_child(world)
	var field := Node3D.new()
	field.name = "Field"
	candidate.add_child(field)
	var lake := Node3D.new()
	lake.name = "Lake"
	field.add_child(lake)
	var camera := Camera3D.new()
	camera.cull_mask = 16
	candidate.add_child(camera)
	camera.make_current()
	var probe := Lake.new()
	probe.name = "Reflection"
	probe.cull_mask = 8
	probe.reflection_mask = 2
	probe.size = Vector3.ONE * 16.0
	probe.blend_distance = 0.0
	probe.max_distance = 30.0
	probe.water_material = ShaderMaterial.new()
	probe.water_material.shader = preload("res://render/lake/water.gdshader")
	lake.add_child(probe)
	# A flat mirror replaces the water shader to make the pixel unambiguous.
	var mirror := StandardMaterial3D.new()
	mirror.metallic = 1.0
	mirror.roughness = 0.0
	_card(lake, "Water", -2.0, 2, mirror)
	var color := StandardMaterial3D.new()
	color.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	color.cull_mode = BaseMaterial3D.CULL_DISABLED
	color.albedo_color = Color.RED
	var target := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 12.0
	target.mesh = box
	target.material_override = color
	target.layers = 8
	field.add_child(target)
	root.scaling_3d_scale = 0.75
	var marker := MeshInstance3D.new()
	var patch := QuadMesh.new()
	patch.size = Vector2(0.2, 0.2)
	marker.mesh = patch
	var blue := StandardMaterial3D.new()
	blue.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blue.albedo_color = Color.BLUE
	marker.material_override = blue
	marker.layers = 2
	candidate.add_child(marker)
	marker.global_position = camera.project_position(root.get_visible_rect().size * Vector2(0.25, 0.5), 1.0)
	var result := await Warmup.prepare(candidate, candidate.is_inside_tree, false)
	color.albedo_color = Color.GREEN
	camera.cull_mask = 3
	var first := await _center()
	for i in 2:
		print("look ", i+2, " ", await _center())
	probe.request_refresh()
	probe._process(0.0)
	for i in 16:
		await RenderingServer.frame_post_draw
	var refreshed := await _center()
	var ok: bool = result.get("passes") == 3 and root.get_camera_3d() == camera \
		and root.scaling_3d_scale == 0.75 and probe.get_meta("refreshes") == 2 \
		and first.r > 0.5 and first.g < 0.1 and refreshed.g > 0.5 and refreshed.r < 0.1
	print("Covered reflection ", first, " refreshed ", refreshed, " ", result, " passed=", ok)
	candidate.queue_free()
	quit(0 if ok else 1)


func _card(parent: Node, label: String, z: float, layers: int, material: Material) -> void:
	var card := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = Vector2(10, 10)
	card.name = label
	card.mesh = mesh
	card.material_override = material
	card.layers = layers
	card.position.z = z
	parent.add_child(card)


func _center() -> Color:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	print("marker ", image.get_pixel(image.get_width()/4,image.get_height()/2), " mirror ",image.get_pixelv(image.get_size()/2))
	return image.get_pixelv(image.get_size() / 2)
