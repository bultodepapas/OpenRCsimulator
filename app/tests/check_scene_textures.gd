extends SceneTree
## Package size guard, run by export.sh after the import: no imported scene may store the same embedded texture twice.
## A cache made before addons/scene_texture_dedup existed fails here. Delete the named files' .scn and .md5 in
## app/.godot/imported and import again.

const Dedup := preload("res://addons/scene_texture_dedup/post_import.gd")


func _initialize() -> void:
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	var scenes := 0
	var repeated := 0
	for path: String in _embedded_scenes("res://"):
		var packed := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if packed == null:
			printerr("FAIL: scene does not load: ", path)
			quit(1)
			return
		var scene := packed.instantiate()
		var copies := Dedup.share_textures(scene)
		scene.free()
		scenes += 1
		if copies == 0: continue
		repeated += 1
		printerr("FAIL: %s stores %d repeated textures (%s)" % [path, copies, _imported(path)])
	if scenes == 0: printerr("FAIL: no scene with embedded textures was found")
	print("Scene textures: %d scenes, %d with repeated textures" % [scenes, repeated])
	quit(1 if repeated > 0 or scenes == 0 else 0)


func _embedded_scenes(directory: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(directory):
		if file.get_extension() not in ["glb", "gltf"]: continue
		var path := directory.path_join(file)
		var sidecar := ConfigFile.new()
		if sidecar.load(path + ".import") == OK and str(sidecar.get_value("remap", "importer", "")) == "scene" \
				and int(sidecar.get_value("params", "gltf/embedded_image_handling", 0)) == 2:
			found.append(path)
	for child in DirAccess.get_directories_at(directory):
		if not child.begins_with(".") and not FileAccess.file_exists(directory.path_join(child).path_join(".gdignore")):
			found.append_array(_embedded_scenes(directory.path_join(child)))
	return found


func _imported(path: String) -> String:
	var sidecar := ConfigFile.new()
	return str(sidecar.get_value("remap", "path", "")) if sidecar.load(path + ".import") == OK else ""
