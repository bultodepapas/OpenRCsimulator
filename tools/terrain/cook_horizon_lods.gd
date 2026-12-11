## Run with the pinned Godot editor. Native meshoptimizer retains the sector borders.
extends SceneTree

const Horizon := preload("res://render/horizon.gd")
var baked_sectors := 0
var levels := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args != PackedStringArray(["--write"]) and args != PackedStringArray(["--check"]):
		printerr("Expected --check or --write")
		quit(2)
		return
	var pieces := Horizon.build_split(Horizon.COOKED_RADIUS, Horizon.COOKED_SECTORS, _lods)
	if baked_sectors != Horizon.COOKED_SECTORS or pieces.is_empty():
		printerr("Incomplete horizon cook")
		quit(1)
		return
	var pack := Resource.new()
	pack.resource_scene_unique_id = "StockHorizon"
	pack.set_meta("recipe", Horizon.COOKED_RECIPE)
	pack.set_meta("profile_sha256", FileAccess.get_sha256(Horizon.PATH))
	pieces.inner.resource_scene_unique_id = "Inner"
	for i in pieces.sectors.size():
		pieces.sectors[i].resource_scene_unique_id = "Sector_%02d" % i
	pack.set_meta("inner", pieces.inner)
	pack.set_meta("sectors", pieces.sectors)
	var target := ProjectSettings.globalize_path(Horizon.COOKED_PATH)
	# Save beside the destination so a failed cook never truncates the shipped resource.
	var staging_dir := target.get_base_dir() if args[0] == "--write" else OS.get_user_data_dir()
	var temp := staging_dir.path_join(".horizon-%d.res" % OS.get_process_id())
	var result := ResourceSaver.save(pack, temp, ResourceSaver.FLAG_COMPRESS)
	if result == OK:
		if args[0] == "--write":
			result = DirAccess.rename_absolute(temp, target)
		elif FileAccess.get_sha256(temp) != FileAccess.get_sha256(target):
			printerr("Stale horizon resource; rebuild with --write")
			result = ERR_INVALID_DATA
	if FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
	if result == OK:
		print("Cooked horizon sectors: ", baked_sectors, ", LODs: ", levels)
	quit(0 if result == OK else 1)


# A sector and every simplified level must have precisely the same oriented
# boundary edges, including edges shared with the full-resolution near disc.
func _boundary(indices: PackedInt32Array) -> Dictionary:
	var edges := {}
	for i in range(0, indices.size(), 3):
		for j in 3:
			var a := indices[i + j]
			var b := indices[i + (j + 1) % 3]
			if not edges.erase(Vector2i(b, a)):
				edges[Vector2i(a, b)] = true
	return edges


func _lods(arrays: Array) -> Dictionary:
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(0.0, 0.0, [])
	var lods := {}
	var boundary := _boundary(arrays[Mesh.ARRAY_INDEX])
	for level in importer.get_surface_lod_count(0):
		var indices := importer.get_surface_lod_indices(0, level)
		var error_m := importer.get_surface_lod_size(0, level)
		if error_m > 0.0 and not indices.is_empty() and _boundary(indices) == boundary:
			lods[error_m] = indices
	levels += lods.size()
	if not lods.is_empty():
		baked_sectors += 1
	return lods
