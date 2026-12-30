## SC-09-R7. Isolate a parked finish from the field, with repeatable viewpoints
## and the same per-instance paint data as Scenery._advance_fleet.
extends SceneTree

const Models := preload("res://scenery/club_parked_models.gd")
const TIERS := {"lightweight": 1.0, "standard": 1.5, "detailed": 3.0}
const ANGLES := {
	"three": Vector3(1.08, 0.79, -1.05),
	"tail": Vector3(-0.70, 0.50, 1.27),
	"side": Vector3(-1.6, 0.3, -0.25),
	"belly": Vector3(1, -1.17, -0.55),
	"top": Vector3(0.08, 1.6, -0.12),
}

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() not in [1, 2] or not args[0].is_absolute_path() \
			or not DirAccess.dir_exists_absolute(args[0]) or not DirAccess.get_files_at(args[0]).is_empty():
		printerr("Use a real renderer and pass the absolute path of an empty output directory.")
		quit(1)
		return
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("809397")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.65
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	root.add_child(sun)
	var camera := Camera3D.new()
	root.add_child(camera)
	var item := MultiMeshInstance3D.new()
	root.add_child(item)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("Club prints ", root.size, " scale ", root.scaling_3d_scale, " ", RenderingServer.get_video_adapter_name())
	var count := 0
	for entry: Dictionary in Models.Catalog.player_entries():
		var id := str(entry.id)
		if not Models.supports(id) or (args.size() == 2 and args[1] != "--aircraft=" + id): continue
		for tier: String in TIERS:
			item.lod_bias = TIERS[tier]
			for paint: String in Models.paints(id):
				item.multimesh = _aircraft(id, tier, paint)
				if not item.multimesh.mesh:
					printerr("Missing parked mesh ", id, " ", tier, " ", paint)
					quit(1)
					return
				var box := item.multimesh.mesh.get_aabb()
				for angle: String in ANGLES:
					if not paint.is_empty() and angle != "three": continue
					var name := "%s_%s_%s_%s.jpg" % [id, tier, paint if paint else "factory", angle]
					if not await _capture(camera, box, angle, args[0].path_join(name)):
						printerr("Could not save ", name)
						quit(1)
						return
					count += 1
	print("CLUB PAINTS COMPLETE ", count)
	quit()


func _aircraft(id: String, tier: String, paint: String) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.use_colors = true
	batch.mesh = Models.mesh(id, "assembled", tier, paint)
	batch.instance_count = 1
	batch.set_instance_color(0, Color.WHITE)
	batch.set_instance_transform(0, Transform3D.IDENTITY)
	batch.set_instance_custom_data(0, Color(Models.paint_index(paint), 0, 0, 1))
	return batch


func _capture(camera: Camera3D, box: AABB, angle: String, path: String) -> bool:
	var center := box.get_center()
	var span := maxf(box.size.x, box.size.z)
	var direction: Vector3 = ANGLES[angle]
	camera.look_at_from_position(center + direction.normalized() * span * 2.7, center)
	camera.fov = 22.0 if angle == "top" else (12.5 if angle == "side" else 17.5)
	for frame in 2: await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_jpg(path, 0.96) == OK
