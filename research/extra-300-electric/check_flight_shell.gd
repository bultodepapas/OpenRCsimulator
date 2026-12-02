# AS-VF-OPT-02: render the Extra 300 EP as separate meshes and as each flight-shell
# form from the same camera, and report how far the images differ. Run rendered
# (not --headless) with --out=<new directory>. Each case holds the view size at
# which the automatic switch would already use that form.
extends SceneTree

const Builder := preload("res://render/airplane.gd")
const Detail := preload("res://render/aircraft_detail.gd")
const Shell := preload("res://render/aircraft_flight_shell.gd")
## [distance m, form, largest mean channel difference accepted (0..255)]
const CASES := [[3.0, "exact", 0.35], [8.0, "exact", 0.2], [25.0, "exact", 0.1],
	[12.0, "flat", 0.35], [25.0, "flat", 0.2], [60.0, "flat", 0.1]]


func _initialize() -> void:
	_run.call_deferred()


func _shot(shell: Node, form: String) -> Image:
	shell.forced = form
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _run() -> void:
	var out := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if out.is_empty() or DirAccess.dir_exists_absolute(out) or DisplayServer.get_name() == "headless":
		push_error("Run rendered with --out=<new directory>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1920, 1080)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.45, 0.6, 0.8)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.6, 0.65, 0.7)
	world.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane_mesh := PlaneMesh.new()
	plane_mesh.size = Vector2(400.0, 400.0)
	ground.mesh = plane_mesh
	ground.position.y = -0.6
	world.add_child(ground)
	var camera := Camera3D.new()
	camera.fov = 60.0
	camera.near = 0.05
	world.add_child(camera)
	camera.make_current()
	var model := Builder.build("extra-300-electric")
	var shell: Node = Shell.of(model.root) if not model.is_empty() else null
	if shell != null: Builder.prepare_flight_view(model)
	if shell == null or not shell.is_processing():
		push_error("The Extra has no flight shell")
		quit(1)
		return
	var plane: Node3D = model.root
	plane.rotation = Vector3(0.25, 0.6, 0.35)
	world.add_child(plane)
	Detail.apply(self, {"aircraft_detail": "balanced"})
	var failures := 0
	var report := {tool = "research/extra-300-electric/check_flight_shell.gd", engine = Engine.get_version_info().hash,
		renderer = RenderingServer.get_current_rendering_method(), adapter = RenderingServer.get_video_adapter_name(),
		window = [root.size.x, root.size.y], cases = []}
	for case: Array in CASES:
		var distance: float = case[0]
		camera.position = Vector3(0.55, 0.25, 0.8).normalized() * distance
		camera.look_at(Vector3.ZERO)
		var error: float = shell.view_error(camera, root)
		var separate: Image = await _shot(shell, "separate")
		var batched: Image = await _shot(shell, case[1])
		var active: bool = shell.active and shell.flat == (case[1] == "flat")
		separate.convert(Image.FORMAT_RGB8)
		batched.convert(Image.FORMAT_RGB8)
		var a := separate.get_data()
		var b := batched.get_data()
		var total := 0
		var largest := 0
		var changed := 0
		for i in a.size():
			var d := absi(a[i] - b[i])
			if d == 0: continue
			total += d
			changed += 1
			if d > largest: largest = d
		var mean := float(total) / maxi(a.size(), 1)
		var ok: bool = active and a.size() == b.size() and mean <= float(case[2])
		if not ok: failures += 1
		var label := "%s-%dm" % [case[1], int(distance)]
		separate.save_png(out.path_join(label + "-separate.png"))
		batched.save_png(out.path_join(label + "-shell.png"))
		report.cases.append({form = case[1], distance_m = distance, view_error_m = error, shell_active = active,
			mean_channel_difference = mean, largest_channel_difference = largest,
			changed_channel_share = float(changed) / maxi(a.size(), 1), limit = case[2], ok = ok})
		print("SHELL_IMAGE %s: mean %.4f, largest %d, changed %.4f%%%s" % [label, mean, largest,
			100.0 * changed / maxi(a.size(), 1), "" if ok else "  FAIL"])
	var file := FileAccess.open(out.path_join("report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.close()
	print("CHECK_FLIGHT_SHELL %d cases, %d failures" % [CASES.size(), failures])
	quit(1 if failures else 0)
