# Disposable per-asset cost table for Home previews. Not part of the repository.
extends SceneTree

const OUT_DIR := "D:/OpenRC/scratch/home-switch-20261216/out"
## "uncapped" (VSync off, no cap), an integer FPS cap with VSync off, or "display" to keep the project's VSync.
const PACE := "uncapped"
const Roster := preload("res://app_state/vehicle_roster.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Resources := preload("res://ui/home_preview_resources.gd")
const VehiclePreview := preload("res://ui/home_vehicle_preview.gd")
const HomeScene := preload("res://ui/home_scene.gd")


func _initialize() -> void:
	_run.call_deferred()


func _ms(since: int) -> float:
	return float(Time.get_ticks_usec() - since) / 1000.0


func _threaded(path: String, sub: bool) -> Dictionary:
	var began := Time.get_ticks_usec()
	var frame := Engine.get_process_frames()
	if ResourceLoader.load_threaded_request(path, "PackedScene", sub) != OK:
		return {ms = -1.0, scene = null}
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await process_frame
	var scene: Resource = ResourceLoader.load_threaded_get(path)
	return {ms = _ms(began), scene = scene, frames = Engine.get_process_frames() - frame}


func _stats(root: Node) -> Dictionary:
	var nodes := 0
	var meshes := 0
	var surfaces := 0
	var vertices := 0
	var textures := {}
	var materials := {}
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		nodes += 1
		pending.append_array(node.get_children())
		var instance := node as MeshInstance3D
		if instance == null or instance.mesh == null:
			continue
		meshes += 1
		for index in instance.mesh.get_surface_count():
			surfaces += 1
			if instance.mesh is ArrayMesh:
				vertices += (instance.mesh as ArrayMesh).surface_get_array_len(index)
			var material: Material = instance.get_active_material(index)
			if material == null:
				continue
			materials[material.get_rid()] = true
			if material is BaseMaterial3D:
				for slot in [BaseMaterial3D.TEXTURE_ALBEDO, BaseMaterial3D.TEXTURE_NORMAL, BaseMaterial3D.TEXTURE_ROUGHNESS,
						BaseMaterial3D.TEXTURE_METALLIC, BaseMaterial3D.TEXTURE_EMISSION, BaseMaterial3D.TEXTURE_AMBIENT_OCCLUSION,
						BaseMaterial3D.TEXTURE_ORM, BaseMaterial3D.TEXTURE_CLEARCOAT]:
					var texture: Texture2D = (material as BaseMaterial3D).get_texture(slot)
					if texture != null:
						textures[texture.get_rid()] = texture.get_width() * texture.get_height()
	var pixels := 0
	var largest := 0
	for value: int in textures.values():
		pixels += value
		largest = maxi(largest, value)
	return {nodes = nodes, meshes = meshes, surfaces = surfaces, vertices = vertices, materials = materials.size(),
		textures = textures.size(), texture_megapixels = float(pixels) / 1e6, largest_texture_megapixels = float(largest) / 1e6}


func _build(id: String) -> Dictionary:
	var began := Time.get_ticks_usec()
	var built: Dictionary = HomeScene._build_model(id, "")
	var ms := _ms(began)
	var stats := {}
	if built.get("root") is Node:
		stats = _stats(built.root)
		built.root.free()
	return {ms = ms, ok = not stats.is_empty(), stats = stats}


func _run() -> void:
	var registry: Script = load("res://aircraft/model_registry.gd")
	var rows: Array[Dictionary] = []
	if PACE != "display":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0 if PACE == "uncapped" else int(PACE)
	for index in 3:
		await process_frame
	for id: String in Roster.ids():
		var row := {id = id, family = "", path = Resources.home_path_for(id, "")}
		var airplane := not VehiclePreview.handles(id) and not Catalog.is_rotorcraft(id)
		if airplane:
			row.family = Catalog.visual_family(id)
			var times := []
			for repeat in 3:
				var began := Time.get_ticks_usec()
				var described: Dictionary = registry.describe(row.family)
				times.append(_ms(began))
				row.describe_ok = described.get("ok", false)
			row.describe_ms = times
		var path: String = row.path
		var held: Resource
		if not path.is_empty():
			var source := FileAccess.open(path, FileAccess.READ)
			row.source_bytes = source.get_length() if source != null else -1
			row.cached_before = ResourceLoader.has_cached(path)
			var first: Dictionary = await _threaded(path, false)
			row.load_ms = first.ms
			row.load_frames = first.frames
			held = first.scene
			if held is PackedScene:
				var began := Time.get_ticks_usec()
				var raw: Node = (held as PackedScene).instantiate()
				row.instantiate_ms = _ms(began)
				raw.free()
		var builds := []
		for repeat in 3:
			var result: Dictionary = _build(id)
			builds.append(result.ms)
			row.build_ok = result.ok
			if repeat == 0: row.stats = result.stats
			await process_frame
		row.build_ms = builds
		if not path.is_empty():
			# Reload the same scene after releasing every reference: warm OS cache, no engine cache.
			held = null
			await process_frame
			await process_frame
			row.cached_after_release = ResourceLoader.has_cached(path)
			var sub: Dictionary = await _threaded(path, true)
			row.reload_sub_ms = sub.ms
			row.reload_sub_frames = sub.frames
			sub.clear()
			await process_frame
			await process_frame
			var plain: Dictionary = await _threaded(path, false)
			row.reload_plain_ms = plain.ms
			row.reload_plain_frames = plain.frames
			plain.clear()
			await process_frame
		rows.append(row)
		print("ASSET ", JSON.stringify(row))
	var report := {format = "openrc-home-assets v1", renderer = RenderingServer.get_current_rendering_method(),
		adapter = RenderingServer.get_video_adapter_name(), pace = PACE, cpu = OS.get_processor_name(), rows = rows}
	var file := FileAccess.open(OUT_DIR.path_join("assets-%s-%s-%d.json" % [report.renderer, PACE, int(Time.get_unix_time_from_system())]), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report, "\t"))
		file.close()
	print("BENCH DONE")
	quit(0)
