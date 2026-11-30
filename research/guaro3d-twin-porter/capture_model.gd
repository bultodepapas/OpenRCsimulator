extends SceneTree
## Source-model visual QA at an explicit 1920 x 1080 output. No simulation writes.
const Airplane := preload("res://render/airplane.gd")
const Blur := preload("res://render/propeller_blur.gd")
const Surfaces := preload("res://physics/control_surfaces.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var output := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if output.is_empty() or DirAccess.dir_exists_absolute(output):
		push_error("Supply a new --out= directory")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1920, 1080)
	var airplane := Airplane.build("guaro3d-twin-porter")
	if airplane.is_empty():
		push_error("Experimental model rejected")
		quit(1)
		return
	root.add_child(airplane.root)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(.13,.16,.19)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(.85,.90,1)
	environment.environment.ambient_light_energy = .7
	root.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40,-30,0)
	light.light_energy = 1.6
	root.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.2
	root.add_child(camera)
	camera.position = Vector3(1.5,.9,-1.6)
	camera.look_at(Vector3(0,-.05,.20))
	camera.make_current()
	var blur := Blur.attach(airplane,null,root)
	for pose: String in ["neutral", "full-controls", "spinning", "top"]:
		if pose == "full-controls":
			Airplane.apply_surfaces(airplane, Surfaces.hinge_rotations_from_surfaces({aileron_left=-18,aileron_right=18,elevator=22,rudder=25}))
		elif pose == "spinning":
			Airplane.apply_surfaces(airplane, Surfaces.hinge_rotations_from_surfaces({aileron_left=0,aileron_right=0,elevator=0,rudder=0}))
			airplane.propeller.rotation.z = .75
			blur.update(6000)
		elif pose == "top":
			blur.update(0)
			camera.position = Vector3(0,2,.20)
			camera.look_at(Vector3(0,0,.20),Vector3.FORWARD)
		for frame in 6: await process_frame
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		if picture.get_size() != Vector2i(1920,1080) or picture.save_png(output.path_join(pose+".png")) != OK:
			push_error("Capture failed")
			quit(1)
			return
	print("GTP_CAPTURE_OK pixels=1920x1080 poses=4")
	airplane.root.free()
	quit(0)
