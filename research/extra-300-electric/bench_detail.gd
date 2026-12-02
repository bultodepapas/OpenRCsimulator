# AS-VF: measure what the isolated Extra 300 EP costs the renderer at each
# aircraft-detail tier and camera distance. Run rendered (not --headless) at
# 1920x1080 with --out=<new.json>; optional --shadows=0 and --frames=<n>.
# The aircraft turns every frame, as in flight, so instance updates are included.
# Timings qualify only the measured host, renderer and window size.
extends SceneTree

const Builder := preload("res://render/airplane.gd")
const Detail := preload("res://render/aircraft_detail.gd")
const Shell := preload("res://render/aircraft_flight_shell.gd")
const DISTANCES := [1.2, 8.0, 25.0, 60.0, 150.0]
const LEVELS := ["low", "balanced", "full"]
var _frames := 240


func _initialize() -> void:
	_run.call_deferred()


func _info(what: RenderingServer.RenderingInfo) -> int:
	return RenderingServer.get_rendering_info(what)


func _median(values: Array[float]) -> float:
	values.sort()
	return values[values.size() / 2] if not values.is_empty() else NAN


func _census(plane: Node3D) -> Dictionary:
	var result := {mesh_instances = 0, surfaces = 0, lod_surfaces = 0, full_triangles = 0, vertices = 0,
		shadow_casters = 0, interior = 0, materials = {}, textures = {}, texture_bytes = 0}
	for mi: MeshInstance3D in plane.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null: continue
		result.mesh_instances += 1
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: result.shadow_casters += 1
		if mi.has_meta(Detail.INTERIOR): result.interior += 1
		for surface in mi.mesh.get_surface_count():
			result.surfaces += 1
			var mesh := mi.mesh as ArrayMesh
			var indices := mesh.surface_get_array_index_len(surface)
			result.full_triangles += indices / 3
			result.vertices += mesh.surface_get_array_len(surface)
			var material := mi.get_active_material(surface)
			if material == null: continue
			result.materials[material.get_rid().get_id()] = true
			if material is BaseMaterial3D:
				for slot in BaseMaterial3D.TEXTURE_MAX:
					var texture: Texture2D = material.get_texture(slot)
					if texture == null or result.textures.has(texture.get_rid().get_id()): continue
					var image := texture.get_image()
					result.textures[texture.get_rid().get_id()] = "%s %dx%d format %d mips %s" % [
						texture.get_class(), texture.get_width(), texture.get_height(), image.get_format(), image.has_mipmaps()]
					result.texture_bytes += image.get_data().size()
	result.materials = result.materials.size()
	result.textures = result.textures.values()
	return result


func _run() -> void:
	var out := ""
	var shadows := true
	var use_shell := true
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg.begins_with("--shadows="): shadows = arg.trim_prefix("--shadows=") != "0"
		if arg == "--shell=0": use_shell = false
		if arg.begins_with("--frames="): _frames = maxi(30, int(arg.trim_prefix("--frames=")))
	if out.is_empty() or FileAccess.file_exists(out) or DisplayServer.get_name() == "headless":
		push_error("Run rendered with --out=<new.json>")
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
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
	sun.shadow_enabled = shadows
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane_mesh := PlaneMesh.new()
	plane_mesh.size = Vector2(400.0, 400.0)
	ground.mesh = plane_mesh
	ground.position.y = -1.5
	world.add_child(ground)
	var camera := Camera3D.new()
	camera.fov = 60.0
	camera.near = 0.05
	world.add_child(camera)
	camera.make_current()
	for i in 10: await process_frame
	var texture_before := _info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	var buffer_before := _info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)
	var began := Time.get_ticks_usec()
	var model := Builder.build("extra-300-electric")
	if model.is_empty():
		push_error("Extra aircraft could not be built")
		quit(1)
		return
	var build_ms := (Time.get_ticks_usec() - began) / 1000.0
	var plane: Node3D = model.root
	var shell := Shell.of(plane)
	# As a flight loads it; --shell=0 measures the aircraft as built, before AS-VF-OPT-02.
	if use_shell: Builder.prepare_flight_view(model)
	if shell != null and not shell.is_processing(): Shell.release(plane, true)
	world.add_child(plane)
	for i in 30: await process_frame
	var viewport_rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport_rid, true)
	var result := {tool = "research/extra-300-electric/bench_detail.gd",
		engine = Engine.get_version_info().hash, renderer = RenderingServer.get_current_rendering_method(),
		adapter = RenderingServer.get_video_adapter_name(), driver = OS.get_video_adapter_driver_info(),
		window = [root.size.x, root.size.y], shadows = shadows, frames = _frames, build_ms = build_ms,
		asset_sha256 = str(plane.get_meta("asset_sha256", "")), manifest_sha256 = str(model.model_manifest_sha256),
		texture_mem_bytes = _info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) - texture_before,
		buffer_mem_bytes = _info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) - buffer_before,
		census = _census(plane), flight_shell = shell.stats if shell != null and use_shell else {}, cases = []}
	# "hidden" is the same scene without the aircraft: the floor for any saving.
	for level: String in LEVELS + ["hidden"]:
		plane.visible = level != "hidden"
		if plane.visible: Detail.apply(self, {"aircraft_detail": level})
		for distance: float in DISTANCES:
			camera.position = Vector3(distance * 0.55, distance * 0.25, distance * 0.8).normalized() * distance
			camera.look_at(Vector3.ZERO)
			for i in 20: await process_frame
			var frame_us: Array[float] = []
			var cpu_ms: Array[float] = []
			var gpu_ms: Array[float] = []
			var last := Time.get_ticks_usec()
			var draws := 0
			var primitives := 0
			for i in _frames:
				plane.rotation = Vector3(0.2 * sin(i * 0.05), i * 0.01, 0.3 * sin(i * 0.031))
				await process_frame
				var now := Time.get_ticks_usec()
				frame_us.append(float(now - last))
				last = now
				cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid)
					+ RenderingServer.get_frame_setup_time_cpu())
				gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid))
				draws = maxi(draws, _info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
				primitives = maxi(primitives, _info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			result.cases.append({shell_active = shell != null and shell.active, level = level, distance_m = distance, draw_calls = draws, primitives = primitives,
				objects = _info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
				frame_us_median = _median(frame_us), render_cpu_ms_median = _median(cpu_ms),
				render_gpu_ms_median = _median(gpu_ms)})
			print("DETAIL %s%s %.1f m: %d draws, %d primitives, frame %.0f us, cpu %.3f ms, gpu %.3f ms" % [
				level, " shell" if shell != null and shell.active else "", distance, draws, primitives, _median(frame_us), _median(cpu_ms), _median(gpu_ms)])
	Detail.apply(self, {"aircraft_detail": "balanced"})
	var file := FileAccess.open(out, FileAccess.WRITE)
	if file == null:
		push_error("Could not write " + out)
		quit(1)
		return
	file.store_string(JSON.stringify(result, "  ") + "\n")
	file.close()
	print("BENCH_DETAIL %d cases, 0 failures" % result.cases.size())
	quit(0)
