## Ground meshes that a script computes point by point, kept in the player profile. The RC circuit's dirt and its shadow
## caster took 0.5 s of every start and always came out the same. A record holds plain arrays under the caller's content
## key and the code that made them; anything unexpected is a miss, and the caller computes the mesh as before.
extends RefCounted

const GeometryCache := preload("res://ui/home_preview_geometry_cache.gd")
const FORMAT := 1
const LIMIT_BYTES := 32 * 1024 * 1024
## Two circuits' meshes. Older records go when a new one is written.
const KEEP := 4

## Headless runs (tests and tools) never touch the player profile.
static var enabled := DisplayServer.get_name() != "headless"
static var directory := "user://surface_store"
static var hits := 0
static var _code := {}


## Surface arrays for `key`, or [] when there is no sound record. `sources` are the scripts that compute them.
static func fetch(name: String, key: String, sources: PackedStringArray) -> Array:
	var path := _path(name, key, sources)
	if path.is_empty() or not FileAccess.file_exists(path):
		return []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > LIMIT_BYTES:
		return []
	var digest := file.get_buffer(32)
	var size := file.get_64()
	var packed := file.get_buffer(file.get_length() - file.get_position())
	if size <= 0 or size > LIMIT_BYTES or _digest(packed) != digest:
		return []
	var bytes := packed.decompress(size, FileAccess.COMPRESSION_ZSTD)
	var record: Variant = bytes_to_var(bytes) if not bytes.is_empty() else null # plain values only, never an object
	if not record is Array or record.size() != Mesh.ARRAY_MAX or not record[Mesh.ARRAY_VERTEX] is PackedVector3Array \
			or not record[Mesh.ARRAY_INDEX] is PackedInt32Array or record[Mesh.ARRAY_INDEX].is_empty():
		return []
	hits += 1
	return record


static func keep(name: String, key: String, sources: PackedStringArray, arrays: Array) -> void:
	var path := _path(name, key, sources)
	if path.is_empty() or DirAccess.make_dir_recursive_absolute(directory) != OK:
		return
	var bytes := var_to_bytes(arrays)
	var packed := bytes.compress(FileAccess.COMPRESSION_ZSTD)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return
	var stored := file.store_buffer(_digest(packed)) and file.store_64(bytes.size()) and file.store_buffer(packed)
	file.close()
	if not stored or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		DirAccess.remove_absolute(path + ".tmp")
		return
	var records := []
	for found: String in DirAccess.get_files_at(directory):
		records.append([FileAccess.get_modified_time(directory.path_join(found)), found])
	records.sort()
	for old: Array in records.slice(0, maxi(0, records.size() - KEEP)):
		DirAccess.remove_absolute(directory.path_join(old[1]))


static func _path(name: String, key: String, sources: PackedStringArray) -> String:
	if not enabled or key.is_empty():
		return ""
	var code := _code_identity(sources)
	return "" if code.is_empty() else directory.path_join("%s-%s.bin" % [name, ("%d|%s|%s" % [FORMAT, code, key]).sha256_text().left(40)])


## A checkout hashes the scripts themselves. A package names its commit; without a clean one nothing is kept.
static func _code_identity(sources: PackedStringArray) -> String:
	var id := "|".join(sources)
	if not _code.has(id):
		var code := ""
		if GeometryCache.packaged():
			code = GeometryCache.identity()
		else:
			for source in sources: code += FileAccess.get_sha256(source)
		_code[id] = code
	return _code[id]


static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish()
