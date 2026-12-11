## Render both representations of the shared field from identical cameras, without a frame cap.
extends SceneTree

const Horizon := preload("res://render/horizon.gd")
const Ground := preload("res://render/ground.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const Detail := preload("res://render/field_detail_preferences.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const SIZE := Vector2i(1920, 1080)
var camera := Camera3D.new()
var instances: Array[MeshInstance3D] = []
var original: Array = []
var cooked: Array = []
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(2)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.scaling_3d_scale = 1.0
	var base := Horizon.build_split(Horizon.COOKED_RADIUS, Horizon.COOKED_SECTORS)
	if base.is_empty():
		quit(1)
		return
	var candidate := Horizon.split_far(Horizon.COOKED_RADIUS, Horizon.COOKED_SECTORS)
	if candidate.sectors.size() != base.sectors.size() or not candidate.sectors.all(_has_lods):
		quit(1)
		return
	original = [base.inner] + base.sectors
	cooked = [candidate.inner] + candidate.sectors
	var mat := Ground.grass_material()
	var field := FieldLoader.load_from()
	if not field.ok or not Ground.configure_surfaces(mat, field.field.surfaces):
		quit(1)
		return
	for mesh: ArrayMesh in original:
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.material_override = mat
		root.add_child(instance)
		instances.append(instance)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, -25, 0)
	root.add_child(light)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.71, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.5
	camera.far = 21000.0
	camera.near = 0.1
	camera.environment = env
	root.add_child(camera)
	camera.current = true
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("Setup ", RenderingServer.get_video_adapter_name(), " ", RenderingServer.get_current_rendering_method(),
		" size=", root.size, " max_fps=", Engine.max_fps, " vsync=", DisplayServer.window_get_vsync_mode())
	var frames := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile-frames="):
			frames = arg.trim_prefix("--profile-frames=").to_int()
	if frames < 0 or frames > 600:
		quit(2)
		return
	if Engine.max_fps != 0 or DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		quit(1)
		return
	for simple in [true, false]:
		root.mesh_lod_threshold = SceneDetail.PROFILES["low" if simple else "high"].mesh_lod_threshold_px
		Detail.apply(self, {ground_detail = "simple" if simple else "full"})
		for view in ["pilot", "elevated", "zoom", "ridge", "seam_left", "seam_right"]:
			camera.position = Vector3(0, 1.7, 0)
			camera.fov = 65
			var direction := Vector3(0.35, 0.0, -1)
			if view == "elevated":
				camera.position = Vector3(120, 160, 130)
				direction = Vector3(-1, -0.09, -0.4)
			elif view == "zoom":
				camera.fov = 7
			elif view == "ridge":
				camera.position = Vector3(-340, 145, -2300)
				direction = Vector3(1, -0.04, -1)
			if view.begins_with("seam"):
				var azimuth := TAU / Horizon.COOKED_SECTORS + (-0.002 if view == "seam_left" else 0.002)
				direction = Vector3(sin(azimuth), 0.0, -cos(azimuth))
			camera.look_at(camera.position + direction)
			var a := await _capture(original)
			var base_primitives := _primitives()
			var b := await _capture(cooked)
			if view == "pilot" and (_primitives() <= 0 or _primitives() >= base_primitives):
				printerr("Expected fewer submitted triangles in the pilot view")
				failed = true
			if a == null or b == null:
				quit(1)
				return
			var diff := _compare(a, b)
			print("Image ", simple, " ", view, " ", JSON.stringify(diff))
			if diff.within_four < 0.99 or diff.mean > 1.0 or diff.skyline_px > ceili(root.mesh_lod_threshold) + 1:
				failed = true
			if frames > 0 and view == "pilot":
				for pair in 4:
					for optimized: bool in ([false, true] if pair % 2 == 0 else [true, false]):
						await _profile(simple, optimized, pair, frames)
	print("Horizon LOD check: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)

func _has_lods(mesh: ArrayMesh) -> bool:
	var surfaces: Array = mesh.get("_surfaces")
	return surfaces.size() == 1 and not surfaces[0].get("lods", []).is_empty()

func _primitives() -> int:
	return root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)

func _bind(meshes: Array) -> void:
	for i in instances.size():
		instances[i].mesh = meshes[i]

func _capture(meshes: Array) -> Image:
	_bind(meshes)
	for i in 5:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != SIZE: return null
	image.convert(Image.FORMAT_RGB8)
	return image

func _compare(a: Image, b: Image) -> Dictionary:
	var skyline_error := 0
	var ref := a.get_data()
	var test := b.get_data()
	var within := 0
	var total := 0
	var peak := 0
	for i in range(0, ref.size(), 3):
		var r := absi(ref[i] - test[i])
		var g := absi(ref[i + 1] - test[i + 1])
		var blue := absi(ref[i + 2] - test[i + 2])
		total += r + g + blue
		var worst := maxi(r, maxi(g, blue))
		peak = maxi(peak, worst)
		within += int(worst <= 4)
	# The fixture has a solid sky. Compare the first terrain pixel on every column:
	# a missing ridge can be invisible to a whole-image mean.
	for x in SIZE.x:
		skyline_error = maxi(skyline_error, absi(_skyline(ref, x) - _skyline(test, x)))
	return {skyline_px = skyline_error, mean = float(total) / ref.size(), within_four = 3.0 * within / ref.size(), peak = peak}

func _skyline(rgb: PackedByteArray, x: int) -> int:
	var i := x * 3
	for y in SIZE.y:
		if rgb[i] != rgb[0] or rgb[i + 1] != rgb[1] or rgb[i + 2] != rgb[2]:
			return y
		i += SIZE.x * 3
	return SIZE.y

func _profile(simple: bool, optimized: bool, pair: int, frames: int) -> void:
	_bind(cooked if optimized else original)
	for i in 30: await RenderingServer.frame_post_draw
	var wall := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var tick := Time.get_ticks_usec()
	for i in frames:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		wall.append((now - tick) / 1000.0)
		tick = now
		var duration := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		if duration > 0: gpu.append(duration)
	wall.sort()
	gpu.sort()
	print("Timing ", JSON.stringify({simple = simple, optimized = optimized, pair = pair,
		wall_ms = wall[frames / 2], p95_ms = wall[ceili(frames * 0.95) - 1],
		gpu_ms = gpu[gpu.size() / 2] if not gpu.is_empty() else null, gpu_samples = gpu.size(),
		primitives = _primitives()}))
