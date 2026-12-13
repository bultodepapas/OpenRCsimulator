## Isolated SC-BAL comparison. Run the pinned, windowed Godot editor with
## --path app --resolution 1920x1080 --script <absolute path to this script>
## -- --out=<fresh directory> [--night]. Each pass uses one fixed camera and one visible balloon.
extends SceneTree

const Balloon := preload("res://scenery/ambient/balloon.gd")
const Layers := preload("res://scenery/ambient/layers.gd")
const DisplayColor := preload("res://render/viewport_color.gd")
const RASTER := Vector2i(1920, 1080)
const FRAMES := 90
const WARMUP := 30

var _night := "--night" in OS.get_cmdline_user_args()
var _out := ""
var _models: Array[Node3D] = []
var _camera: Camera3D
var _passes: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var check_root := OS.get_environment("OPENRC_CHECK_OUT")
	if check_root.is_absolute_path():
		_out = check_root.path_join("balloon-comparison")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	if DisplayServer.get_name() == "headless" or not _out.is_absolute_path() \
			or DirAccess.dir_exists_absolute(_out) or DirAccess.make_dir_recursive_absolute(_out) != OK:
		printerr("SC-BAL comparison requires a rendered window and a fresh absolute output directory")
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = RASTER
	root.scaling_3d_scale = 1.0
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayColor.configure(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#091021") if _night else Color(0.54, 0.72, 0.87)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.91, 0.93, 0.98)
	env.ambient_light_energy = 0.035 if _night else 0.72
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	root.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, 40, 0)
	sun.light_energy = 0.018 if _night else 1.15
	root.add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_camera.cull_mask = Layers.PRIMARY
	root.add_child(_camera)
	_camera.current = true
	for detailed: bool in [false, true]:
		var model: Node3D = Balloon.new(3 if detailed else 1, detailed)
		root.add_child(model)
		model.configure(Layers.PRIMARY)
		_models.append(model)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for view: Dictionary in [{name = "flight-line", distance = 580.0, lod = 1},
			{name = "close", distance = 32.0, lod = 3}]:
		var center := Vector3(0, -2.8, 0)
		var eye := center + Vector3(0.39, -0.16, 0.91).normalized() * float(view.distance)
		_camera.look_at_from_position(eye, center, Vector3.UP)
		# Reverse the second pair to balance warm-cache and run-order effects.
		for phase: int in [0, 1, 1, 0]:
			if not await _measure(view, phase):
				quit(1)
				return
	var report := {
		engine = Engine.get_version_info().string, adapter = RenderingServer.get_video_adapter_name(),
		renderer = RenderingServer.get_current_rendering_method(), driver = RenderingServer.get_current_rendering_driver_name(),
		night = _night, os = OS.get_name(), viewport_px = [root.size.x, root.size.y], scale_3d = root.scaling_3d_scale,
		msaa = root.msaa_3d, vsync = DisplayServer.window_get_vsync_mode(), max_fps = Engine.max_fps,
		samples_per_pass = FRAMES, warmup_per_pass = WARMUP, passes = _passes
	}
	var file := FileAccess.open(_out.path_join("comparison.json"), FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("SC-BAL comparison passed ", JSON.stringify(report))
	quit()


func _measure(view: Dictionary, index: int) -> bool:
	var label := "classic" if index == 0 else "detailed"
	_models[1 - index].hide()
	var lod := int(view.lod) if index == 1 else 1
	_models[index].publish(Vector3.ZERO, Vector2(0.02, -0.025), 1.0 if _night else 0.25, 0.94 if _night else 0.75, 1.0, 0, lod)
	for frame in WARMUP:
		await RenderingServer.frame_post_draw
	var rid := root.get_viewport_rid()
	var started := Time.get_ticks_usec()
	var elapsed := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	for frame in FRAMES:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		elapsed.append((now - started) / 1000.0)
		started = now
		var ms := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if ms > 0.0:
			gpu.append(ms)
	var triangles := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	var draws := root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	if not _models[index].is_visible_in_tree() or draws < 1 or triangles < 1:
		printerr("SC-BAL empty model ", label, " ", view.name)
		return false
	var path := _out.path_join("%s-%s.png" % [view.name, label])
	if not FileAccess.file_exists(path):
		var image := DisplayColor.display_image(root.get_texture().get_image(), root.use_hdr_2d)
		if image == null or image.get_size() != RASTER or image.save_png(path) != OK:
			printerr("SC-BAL capture size or write failed")
			return false
	elapsed.sort()
	gpu.sort()
	_passes.append({view = view.name, distance_m = view.distance, model = label, lod = lod,
		draws = draws, triangles = triangles, wall_median_ms = elapsed[FRAMES / 2],
		wall_p95_ms = elapsed[ceili(0.95 * FRAMES) - 1],
		viewport_gpu_median_ms = gpu[gpu.size() / 2] if not gpu.is_empty() else null})
	return true
