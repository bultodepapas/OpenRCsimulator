extends SceneTree
## GTP-01: check this source-derived local candidate through the real Creator boundary.
## Invoke through run_checked.py with -- --glb=ABSOLUTE_CANDIDATE_PATH.
const Importer := preload("res://workshop/creator/source_importer.gd")
const Visual := preload("res://workshop/creator/visual_builder.gd")
const EXPECTED_SHA := "9378c5e1b312b1032f8dc646d212a3a4ac10d6b2c984c6d8890688f728ae2da1"
const EXPECTED_TRIANGLES := 154037


func _initialize() -> void:
	var path := ""
	var capture_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--glb="):
			path = arg.trim_prefix("--glb=")
		elif arg.begins_with("--capture="):
			capture_path = arg.trim_prefix("--capture=")
	if path.is_empty():
		push_error("Supply --glb= with the generated local inspection candidate")
		quit(1)
		return
	var result: Dictionary = Importer.capture_and_inspect(path)
	if not result.ok:
		push_error("Creator refused candidate: " + str(result))
		quit(1)
		return
	var source = result.value
	if source.sha256() != EXPECTED_SHA or source.triangle_count() != EXPECTED_TRIANGLES:
		push_error("Candidate identity/count changed; review the source conversion")
		quit(1)
		return
	var built: Dictionary = Visual.build_preview(source)
	if not built.ok:
		push_error("Creator preview build refused candidate: " + str(built))
		quit(1)
		return
	var root: Node3D = built.value.root
	if root.name != "airplane" or built.value.articulated:
		root.free()
		push_error("Inspection must be a static airplane preview")
		quit(1)
		return
	if not capture_path.is_empty():
		if FileAccess.file_exists(capture_path):
			root.free()
			push_error("Capture destination exists; preserve previous evidence")
			quit(1)
			return
		get_root().size = Vector2i(1920, 1080)
		get_root().add_child.call_deferred(root)
		await process_frame
		var environment := WorldEnvironment.new()
		environment.environment = Environment.new()
		environment.environment.background_mode = Environment.BG_COLOR
		environment.environment.background_color = Color(0.15, 0.17, 0.2)
		environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.environment.ambient_light_color = Color(0.85, 0.9, 1.0)
		environment.environment.ambient_light_energy = 0.65
		root.add_child(environment)
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-40, -30, 0)
		light.light_energy = 1.5
		root.add_child(light)
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 1.2
		camera.position = Vector3(1.6, 1.0, -1.8)
		root.add_child(camera)
		camera.look_at(Vector3(0, 0.22, 0.035))
		camera.make_current()
		for frame in range(8):
			await process_frame
		await RenderingServer.frame_post_draw
		var picture := get_root().get_texture().get_image()
		if picture.get_size() != Vector2i(1920, 1080) or picture.save_png(capture_path) != OK:
			push_error("1920x1080 Creator preview capture failed")
			quit(1)
			return
		print("TWIN_PORTER_CREATOR_CAPTURE_OK pixels=1920x1080")
		root.queue_free()
		await process_frame
	else:
		root.free()
	print("TWIN_PORTER_CREATOR_IMPORT_OK sha256=%s triangles=%d" % [source.sha256(), source.triangle_count()])
	quit(0)
