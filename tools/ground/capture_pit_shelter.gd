## Fixed production views of the two open RC pit shelters, including roof and underside.
extends SceneTree
const Field = preload("res://render/field.gd")
const Loader = preload("res://data/field_loader.gd")
const SceneryLoader = preload("res://scenery/scenery_loader.gd")
const Atmosphere = preload("res://render/atmosphere.gd")
const Clock = preload("res://render/shader_clock.gd")
const Frames = preload("res://render/frames.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := ""
	var selected := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--views="):
			selected = arg.trim_prefix("--views=").split(",", false)
	if out.is_empty() or DirAccess.dir_exists_absolute(out):
		push_error("--out must name a new directory")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	OS.set_environment("OPENRC_SCENERY", "on")
	OS.set_environment("OPENRC_SCENERY_AUDIO", "off")
	OS.set_environment("OPENRC_SCENERY_BIRDS", "off")
	Clock.register()
	Clock.update(0.0)
	RenderingServer.render_loop_enabled = false
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var loaded := Loader.load_from()
	if not loaded.ok:
		push_error(str(loaded.errors))
		quit(1)
		return
	var layout := SceneryLoader.load_from(SceneryLoader.DEFAULT_PATH, loaded.field)
	if not layout.ok:
		push_error(str(layout.errors))
		quit(1)
		return
	var placements: Array = []
	for group: Dictionary in layout.scenery.groups:
		if group.id == "pit-shelters":
			placements = group.placements.duplicate()
	if placements.size() != 2:
		push_error("Expected two club pit shelter placements")
		quit(1)
		return
	placements.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.east < b.east)
	var west_shelter: Dictionary = placements[0]
	var east_shelter: Dictionary = placements[1]
	var origin := Frames.ned_to_render([west_shelter.north, west_shelter.east, 0.0])
	var east_origin := Frames.ned_to_render([east_shelter.north, east_shelter.east, 0.0])
	var world := Field.build(loaded.field)
	viewport.add_child(world)
	var environment := WorldEnvironment.new()
	environment.environment = Atmosphere.environment()
	world.add_child(environment)
	Atmosphere.create_sun(world)
	var camera := Camera3D.new()
	camera.near = 0.03
	camera.far = 21000.0
	camera.current = true
	world.add_child(camera)
	var views := [
		["west_aisle", origin + Vector3(-12.1, 1.62, -1.65), origin + Vector3(0.9, 1.75, 0.35), 60.0],
		["east_aisle", east_origin + Vector3(12.1, 1.62, -1.65), east_origin + Vector3(-0.9, 1.75, 0.35), 60.0],
		["west_exterior", origin + Vector3(-19, 2.85, -9), origin + Vector3(-1.5, 1.5, 0), 54.0],
		["east_exterior", east_origin + Vector3(19, 2.85, -9), east_origin + Vector3(1.5, 1.5, 0), 54.0],
		["east_eave", east_origin + Vector3(3.0, 2.35, -4.2), east_origin + Vector3(3.5, 3.1, -2.4), 48.0],
		["east_foot", east_origin + Vector3(3.05, 0.57, -3.65), east_origin + Vector3(3.5, 0.23, -2.4), 46.0],
		["east_bench", east_origin + Vector3(-9.4, 1.46, 0.0), east_origin + Vector3(-11.2, 0.91, 1.45), 54.0],
		["west_chair", origin + Vector3(-9.02, 1.13, -1.40), origin + Vector3(-10.0, 0.56, 0.36), 45.0],
		["east_chair", east_origin + Vector3(2.05, 1.12, 0.85), east_origin + Vector3(1.02, 0.55, -0.27), 48.0],
		["service_cradle", origin + Vector3(10.25, 1.31, -0.1), origin + Vector3(11.4, 1.18, 1.4), 45.0],
		["front", origin + Vector3(1.8, 2.2, -9.0), origin + Vector3(0, 1.95, 0), 66.0],
		["roof", origin + Vector3(2.0, 8.0, -4.5), origin + Vector3(0, 3.1, 0), 62.0],
		["east_roof", east_origin + Vector3(-2.0, 8.0, -4.5), east_origin + Vector3(0, 3.1, 0), 62.0],
		["underside", origin + Vector3(1.0, 1.55, -1.7), origin + Vector3(0, 3.0, 0), 74.0],
		["eave_detail", origin + Vector3(-3.0, 2.35, -4.2), origin + Vector3(-3.5, 3.1, -2.4), 48.0],
		["post_foot", origin + Vector3(-3.05, 0.57, -3.65), origin + Vector3(-3.5, 0.23, -2.4), 46.0],
		["gutter_detail", origin + Vector3(11.5, 4.25, 4.7), origin + Vector3(13.6, 2.80, 2.84), 46.0],
		["downpipe", origin + Vector3(11.7, 1.55, 4.9), origin + Vector3(13.95, 1.45, 2.54), 48.0],
		["end", origin + Vector3(-18.0, 4.5, -7.0), origin + Vector3(0, 2.3, 0), 60.0],
		["context", origin + Vector3(19.0, 5.0, -17.0), origin + Vector3(0, 2.0, 0), 65.0]]
	var records := []
	var rid := viewport.get_viewport_rid()
	for view in views:
		if not selected.is_empty() and not selected.has(view[0]):
			continue
		camera.position = view[1]
		camera.look_at(view[2])
		camera.fov = view[3]
		for frame in 4:
			await process_frame
			RenderingServer.force_draw(false)
		var path := out.path_join(str(view[0]) + ".png")
		if viewport.get_texture().get_image().save_png(path) != OK:
			quit(1)
			return
		var target: Vector3 = view[2]
		records.append({view = view[0], sha256 = FileAccess.get_sha256(path), at = [target.x, target.y, target.z],
			eye = [camera.position.x, camera.position.y, camera.position.z], fov = camera.fov,
			draws = RenderingServer.viewport_get_render_info(rid,
				RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)})
	if not selected.is_empty() and selected.size() != records.size():
		push_error("Unknown or repeated shelter view")
		quit(1)
		return
	var shelters := []
	for child in world.get_node("Scenery").get_children():
		if child is MeshInstance3D and str(child.name).begins_with("PitShelter_"):
			var mesh: Mesh = child.mesh
			var material := mesh.surface_get_material(0) as ShaderMaterial
			var frame: Vector4 = material.get_shader_parameter("shelter_frame")
			shelters.append({id = str(child.name), world_xz = [frame.x, frame.y],
				surfaces = mesh.get_surface_count(), triangles = mesh.surface_get_array_len(0) / 3,
				timber = material.get_shader_parameter("wood_albedo").resource_path})
	if shelters.size() != 2:
		push_error("The field capture requires both rendered pit shelters")
		quit(1)
		return
	var report := {complete = true, adapter = RenderingServer.get_video_adapter_name(), shelters = shelters,
		viewport = [viewport.size.x, viewport.size.y],
		method = RenderingServer.get_current_rendering_method(), records = records,
		scenery_stats = world.get_node("Scenery").get_meta("stats"),
		builder_sha256 = FileAccess.get_sha256("res://scenery/prefabs.gd")}
	var file := FileAccess.open(out.path_join("capture.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  ") + "\n")
	file.close()
	world.queue_free()
	await process_frame
	viewport.queue_free()
	await process_frame
	quit()
