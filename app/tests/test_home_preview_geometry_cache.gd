extends SceneTree
## UI-39-S6: a later session reuses the parked geometry of an unchanged appearance, equal to the live result,
## and refuses missing, corrupted or foreign records without leaving files behind.

const GeometryCache := preload("res://ui/home_preview_geometry_cache.gd")
const DIRECTORY := "user://test_home_preview_geometry_cache"
const CASES := [["guaro3d-twin-porter", "", true], ["gp-extra-300s-60", "", true], ["rc-blimp-5m", "tiburon-blanco", true],
	["jensen-das-ugly-stik-60", "", false], ["extra-300-electric", "", true]]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	GeometryCache.enabled = true
	GeometryCache.directory = DIRECTORY
	_remove_directory()
	GeometryCache.clear()
	var home: Node3D = load("res://ui/home_scene.gd").new()
	root.add_child(home)
	await process_frame
	_check("the source checkout has a derivation identity", not GeometryCache.identity().is_empty())
	# Home construction stores its own first model. Start every case from an empty profile.
	_check("Home construction queues its first model", GeometryCache.pending() == 1)
	GeometryCache.flush_one()
	_check("an idle turn starts one write without publishing it", GeometryCache.pending() == 1
		and GeometryCache._writer != null and GeometryCache._index.is_empty())
	_check("first Home writes the parked preview", GeometryCache.finish_write())
	GeometryCache.clear()
	var id := "jensen-das-ugly-stik-60"
	var built: Dictionary = home._build_model(id, "")
	var reused: Dictionary = home._parked_inputs(id, built, "", home._shares_meshes(built))
	_check("a later interactive visit can use the first Home record", reused.get("descriptor_route") == "profile")
	built.root.free()
	_remove_directory()
	GeometryCache.clear()
	for case: Array in CASES:
		_round_trip(home, case[0], case[1], case[2])
	await _writer_lifecycle(home)
	_code_identity()
	_corruption(home)
	_foreign_identity(home)
	home.free()
	load("res://ui/home_scene.gd").discard_parked_preview()
	_remove_directory()
	GeometryCache.clear()
	GeometryCache.directory = GeometryCache.DIRECTORY
	GeometryCache.enabled = false
	print("Home preview geometry cache: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _flush() -> bool:
	GeometryCache.flush_one()
	return GeometryCache.finish_write()


func _build(home: Node3D, id: String, paint: String, share: bool) -> Dictionary:
	var built: Dictionary = home._build_model(id, paint)
	var source: Dictionary = home._parked_inputs(id, built, paint, share)
	var pose: Dictionary = home._parked_pose(id, built, source)
	var geometry: Dictionary = home._parked_geometry(built, pose, source, share)
	return {built = built, source = source, geometry = geometry}


func _round_trip(home: Node3D, id: String, paint: String, share: bool) -> void:
	var live := _build(home, id, paint, share)
	_check(id + " misses on the first visit", live.source.is_empty())
	_check(id + " live shape no longer holds its CPU arrays", not live.geometry.shape.has("vertices")
		and live.geometry.shape.get("parts", []).all(func(part: Dictionary) -> bool: return not part.has("vertices")))
	_check(id + " queues one record", GeometryCache.pending() == 1)
	_check(id + " writes it on an idle turn", _flush() and GeometryCache.pending() == 0)
	GeometryCache.clear() # a new session: no state but the profile
	var again := _build(home, id, paint, share)
	_check(id + " a later session reuses the record", again.source.get("descriptor_route", "") == "profile")
	var a: Dictionary = live.geometry
	var b: Dictionary = again.geometry
	_check(id + " keeps the pose", a.presentation.alignment.is_equal_approx(b.presentation.alignment)
		and is_equal_approx(a.presentation.lift, b.presentation.lift) and a.presentation.grounded == b.presentation.grounded
		and a.presentation.bounds.is_equal_approx(b.presentation.bounds))
	_check(id + " keeps the parked transform", live.built.root.transform.is_equal_approx(again.built.root.transform))
	_check(id + " keeps the shadow extent", a.extent.is_equal_approx(b.extent))
	_check(id + " keeps the shadow bounds and triangle count", a.shape.bounds.is_equal_approx(b.shape.bounds)
		and a.shape.triangles == b.shape.triangles and a.shape.get("representation", "") == b.shape.get("representation", ""))
	_check(id + " keeps the static caster triangles", _vertices(a.shape.mesh) == _vertices(b.shape.mesh))
	var parts_a: Array = a.shape.get("parts", [])
	var parts_b: Array = b.shape.get("parts", [])
	var same_parts := parts_a.size() == parts_b.size()
	for index in mini(parts_a.size(), parts_b.size()):
		var pa: Dictionary = parts_a[index]
		var pb: Dictionary = parts_b[index]
		same_parts = same_parts and pa.path == pb.path and pa.rest.is_equal_approx(pb.rest) and pa.triangles == pb.triangles
		if pa.get("shared", false):
			same_parts = same_parts and pb.mesh == (again.built.root.get_node(pb.path) as MeshInstance3D).mesh
		else:
			same_parts = same_parts and _vertices(pa.mesh) == _vertices(pb.mesh)
	_check(id + " keeps every part, rebinding shared meshes to the new model", same_parts)
	if id == "extra-300-electric":
		_check_storage(again.built)
	live.built.root.free()
	again.built.root.free()


func _check_storage(built: Dictionary) -> void:
	var key: String = GeometryCache._order.back()
	var entry: Dictionary = GeometryCache._index[key]
	var bytes := GeometryCache._read_record(entry)
	_check("large shadow uses fewer disk bytes than its restored record",
		entry.bytes < bytes.size() and entry.get("raw_size") == bytes.size())
	var oversized := entry.duplicate()
	oversized.raw_size = GeometryCache.RECORD_LIMIT + 1
	_check("oversized decompression is refused", GeometryCache._read_record(oversized).is_empty())
	var cfg := ConfigFile.new()
	_check("plain-only readers reject the whole mixed index on downgrade",
		cfg.load(DIRECTORY.path_join(GeometryCache.INDEX)) == OK
		and cfg.get_value("cache", "identity", "") != GeometryCache.identity())
	# Recreate the previous release's uncompressed record and four-field index.
	var file := FileAccess.open(DIRECTORY.path_join(entry.file), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	cfg.set_value("cache", "identity", GeometryCache.identity())
	cfg.set_value("cache", "entries", [[key, entry.file, bytes.size(), GeometryCache.Descriptor._digest(bytes)]])
	cfg.save(DIRECTORY.path_join(GeometryCache.INDEX))
	GeometryCache.clear()
	_check("previous plain records still restore", GeometryCache.lookup(key, built).get("descriptor_route") == "profile")


func _writer_lifecycle(home: Node3D) -> void:
	var id := "openrc-fpv5-x1"
	var first := _build(home, id, "", true)
	var duplicate := _build(home, id, "", true)
	_check("duplicates occupy one slot before admission", GeometryCache.pending() == 1)
	GeometryCache.flush_one()
	var during := _build(home, id, "", true)
	_check("an in-flight write cannot be read or queued twice", during.source.is_empty() and GeometryCache.pending() == 1)
	for item: Dictionary in [first, duplicate, during]:
		item.built.root.free()
	GeometryCache.clear()
	_check("clear joins only the active job", GeometryCache.pending() == 0 and GeometryCache._writer == null)
	var again := _build(home, id, "", true)
	_check("the completed write survives reopening", again.source.get("descriptor_route") == "profile")
	again.built.root.free()
	_remove_directory()
	GeometryCache.clear()
	# The new entry pushes two old records out of the byte budget.
	var next := _build(home, id, "", true)
	for key: String in ["old1", "old2", "recent"]:
		GeometryCache._index[key] = {file = key + ".bin", bytes = GeometryCache.BYTE_LIMIT / 2, sha256 = ""}
		GeometryCache._order.append(key)
	GeometryCache.flush_one()
	var deadline := Time.get_ticks_msec() + 5000
	while GeometryCache.pending() > 0 and Time.get_ticks_msec() < deadline:
		await create_timer(0.01).timeout
		GeometryCache.flush_one()
	_check("idle polling eventually publishes", GeometryCache.pending() == 0)
	GeometryCache.clear()
	GeometryCache._load()
	_check("the reopened index reflects every eviction", GeometryCache._order.size() == 2
		and GeometryCache._order.front() == "recent")
	next.built.root.free()
	_remove_directory()
	GeometryCache.clear()
	var failed := _build(home, id, "", true)
	GeometryCache.flush_one()
	GeometryCache.enabled = false
	_check("disabling before publication discards the temporary record", not GeometryCache.finish_write()
		and GeometryCache._index.is_empty() and DirAccess.get_files_at(DIRECTORY).is_empty())
	GeometryCache.enabled = true
	failed.built.root.free()
	GeometryCache.clear()


func _code_identity() -> void:
	var nitro := GeometryCache._scene_inputs("monster-car-2", "", true)
	_check("the nitro shell, fittings and suspension enter the source proof across paints",
		nitro.has("res://assets/vehicles/monster-car-2/nitro_trim.glb") and nitro.size() == 3
		and nitro.has("res://assets/vehicles/monster-car-2/nitro_suspension.glb")
		and nitro == GeometryCache._scene_inputs("monster-car-2", "baja_46", true)
		and GeometryCache._scene_revision(nitro) != GeometryCache._scene_revision(nitro.slice(0, 2)))
	var manta := GeometryCache._scene_inputs("monster-car-2", "manta_09", true)
	var common := preload("res://ui/home_vehicle_preview.gd").extra_scene_paths("monster-car-2", "", true)
	_check("only the suspension is common to both nitro shells",
		common == PackedStringArray(["res://assets/vehicles/monster-car-2/nitro_suspension.glb"])
		and manta.has(common[0]) and manta.size() == 3
		and manta.has("res://assets/vehicles/monster-car-2/manta_09.glb")
		and not manta.has("res://assets/vehicles/monster-car-2/nitro_trim.glb"))
	_check("the electric wagon enters the geometry proof only when selected",
		GeometryCache._scene_inputs("mt8-bisonte", "sierra_74", true).has("res://assets/vehicles/mt8-bisonte/sierra_74.glb")
		and GeometryCache._scene_inputs("mt8-bisonte", "", true).size() == 1)
	var engine := "res://assets/vehicle-paints/big-gasser-123/gp123.glb"
	_check("the insert is part of the selected skin's geometry proof",
		GeometryCache._scene_inputs("big-gasser-123", "diamond_gp123", false).has(engine)
		and GeometryCache._scene_inputs("big-gasser-123", "", false).is_empty())
	_check("a cook stamp identifies the code", GeometryCache.code_identity({"source": "abc"}, true, null, "") == "cook:abc")
	_check("a clean package commit identifies the code", GeometryCache.code_identity(null, true,
		{"commit": "2d76dd4de0", "dirty": false}, "") == "commit:2d76dd4de0")
	_check("a dirty package keeps the cache off", GeometryCache.code_identity(null, true, {"commit": "2d76dd4de0", "dirty": true}, "").is_empty())
	_check("a manual export keeps the cache off", GeometryCache.code_identity(null, true, {"commit": "", "dirty": false}, "").is_empty()
		and GeometryCache.code_identity(null, true, null, "").is_empty())
	_check("a checkout uses its derivation digest", GeometryCache.code_identity(null, false, null, "f00d") == "source:f00d"
		and GeometryCache.code_identity(null, false, null, "").is_empty())


func _corruption(home: Node3D) -> void:
	var id := "openrc-fpv5-x1"
	var first := _build(home, id, "", true)
	_flush()
	first.built.root.free()
	var files := Array(DirAccess.get_files_at(DIRECTORY)).filter(func(name: String) -> bool: return name.ends_with(".bin"))
	var written := files.size()
	var key: String = GeometryCache._order.back()
	var path := DIRECTORY.path_join(str(GeometryCache._index[key].file))
	var bytes := FileAccess.get_file_as_bytes(path)
	bytes[bytes.size() / 2] = bytes[bytes.size() / 2] ^ 0x5a
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	GeometryCache.clear()
	var again := _build(home, id, "", true)
	_check("a corrupted record is refused", again.source.is_empty())
	_check("a refused record is removed", not FileAccess.file_exists(path)
		and Array(DirAccess.get_files_at(DIRECTORY)).filter(func(name: String) -> bool: return name.ends_with(".bin")).size() == written - 1)
	_flush()
	again.built.root.free()
	var truncated := FileAccess.open(DIRECTORY.path_join(str(GeometryCache._index[GeometryCache._order.back()].file)), FileAccess.WRITE)
	truncated.store_buffer(PackedByteArray([1, 2, 3]))
	truncated.close()
	GeometryCache.clear()
	var third := _build(home, id, "", true)
	_check("a record of the wrong size is refused", third.source.is_empty())
	third.built.root.free()
	GeometryCache._pending.clear()


func _foreign_identity(home: Node3D) -> void:
	var cfg := ConfigFile.new()
	cfg.load(DIRECTORY.path_join(GeometryCache.INDEX))
	cfg.set_value("cache", "identity", "another build")
	cfg.save(DIRECTORY.path_join(GeometryCache.INDEX))
	GeometryCache.clear()
	var other := _build(home, "guaro3d-twin-porter", "", true)
	_check("another build's records are never used", other.source.is_empty())
	_check("another build's records are released", Array(DirAccess.get_files_at(DIRECTORY)).filter(
		func(name: String) -> bool: return name.ends_with(".bin")).is_empty())
	other.built.root.free()
	GeometryCache._pending.clear()
	GeometryCache.enabled = false
	GeometryCache.clear()
	var disabled := _build(home, "guaro3d-twin-porter", "", true)
	_check("a disabled cache stores nothing", disabled.source.is_empty() and GeometryCache.pending() == 0
		and not (disabled.built.root as Node).has_meta(home.GEOMETRY_CACHE_META))
	disabled.built.root.free()
	GeometryCache.enabled = true


func _vertices(mesh: Mesh) -> PackedVector3Array:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if mesh != null and mesh.get_surface_count() > 0 else PackedVector3Array()


func _remove_directory() -> void:
	if not DirAccess.dir_exists_absolute(DIRECTORY):
		return
	for name in DirAccess.get_files_at(DIRECTORY):
		DirAccess.remove_absolute(DIRECTORY.path_join(name))
	DirAccess.remove_absolute(DIRECTORY)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL: " + label)
