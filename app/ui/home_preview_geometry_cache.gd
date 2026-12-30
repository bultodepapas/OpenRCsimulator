## UI-39-S6: parked Home geometry kept in the player profile for appearances without a cooked record.
## The cooked catalog matches only the device it was cooked on, so other devices computed the pose, frame
## bounds and shadow of every first visit live: 40–290 ms per appearance on a 5900X
## (docs/research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md). A later session reuses
## that work when the appearance's identity is unchanged: its model manifest or source scene, paint,
## structural node and mesh layout (HomePreviewDescriptor.geometry_key without mesh readback), scene
## detail, engine and the derivation code. Records hold plain values only; nothing in the profile is
## deserialized into an object. Triangles come from the CPU arrays the shadow was assembled from, so
## no mesh is read back. Writes wait for idle turns.
extends RefCounted

const Descriptor := preload("res://ui/home_preview_descriptor.gd")
const Projected := preload("res://render/projected_shadow.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const PreviewResources := preload("res://ui/home_preview_resources.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const VehiclePreview := preload("res://ui/home_vehicle_preview.gd")
const SOURCE_DIGEST := "res://addons/home_preview_export/source_digest.gd"
const BUILD_INFO := "res://build_info.json"
const DIRECTORY := "user://home_preview_geometry"
const INDEX := "index.cfg"
# Only the index layout changed. Keep geometry keys valid for plain records
# and let older readers discard an unfamiliar index as a whole on downgrade.
const INDEX_SUFFIX := "|zstd-v1"
const FORMAT := 3
const ENTRY_LIMIT := 96
const BYTE_LIMIT := 192 * 1024 * 1024
const PENDING_LIMIT := 8
## Larger than the packaged record limit: the Extra 300 EP's casters alone take 11.5 MB.
const RECORD_LIMIT := 32 * 1024 * 1024
const COMPRESS_FROM := 64 * 1024

## Headless runs (tests and tools) never touch the player profile; OPENRC_HOME_GEOMETRY_CACHE=off disables it.
static var enabled := DisplayServer.get_name() != "headless" and OS.get_environment("OPENRC_HOME_GEOMETRY_CACHE") != "off"
static var directory := DIRECTORY
static var hits := 0
static var _identity := ""
static var _loaded := false
static var _index: Dictionary = {} # key -> {file, bytes}
static var _order: Array[String] = [] # least recently used first
static var _pending: Array[Dictionary] = [] # {key, bytes}
static var _writer: RecordWrite


## Only the temporary file and immutable bytes cross to the worker. Publication,
## eviction and index changes stay serialized with lookup on the main thread.
class RecordWrite extends RefCounted:
	var key: String
	var temporary: String
	var bytes: PackedByteArray
	var digest := ""
	var size: int
	var raw_size := 0
	var task: int

	func write() -> void:
		# Repeated shadow vertices compress well. Hash the smaller on-disk
		# representation so a later menu visit also verifies fewer bytes.
		if bytes.size() >= COMPRESS_FROM:
			var compressed := bytes.compress(FileAccess.COMPRESSION_ZSTD)
			if not compressed.is_empty() and compressed.size() < bytes.size():
				raw_size = bytes.size()
				bytes = compressed
		size = bytes.size()
		_store()
		# Home may have given way to a flight before the next idle poll.
		bytes = PackedByteArray()

	func _store() -> void:
		if DirAccess.make_dir_recursive_absolute(temporary.get_base_dir()) != OK:
			return
		var file := FileAccess.open(temporary, FileAccess.WRITE)
		if file == null:
			return
		var stored := file.store_buffer(bytes)
		file.close()
		if stored:
			digest = Descriptor._digest(bytes)


static func packaged() -> bool:
	return FileAccess.file_exists("res://project.binary") or OS.has_feature("template")


## Build, renderer-independent code and engine identity. Empty disables the cache.
## A package uses its Home cook stamp, or else the clean commit its build info records (an export
## with stale cook inputs carries no stamp); a dirty or manual export keeps the cache off.
static func identity() -> String:
	if not _identity.is_empty():
		return _identity
	var stamp: Variant = JSON.parse_string(FileAccess.get_file_as_string(Descriptor.STAMP)) if FileAccess.file_exists(Descriptor.STAMP) else null
	var is_package := packaged()
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILD_INFO)) if is_package and FileAccess.file_exists(BUILD_INFO) else null
	var derive := ""
	if stamp == null and not is_package and ResourceLoader.exists(SOURCE_DIGEST):
		var digest := load(SOURCE_DIGEST) as Script
		if digest != null and digest.has_method("derive_digest"):
			derive = digest.derive_digest()
	var code := code_identity(stamp, is_package, info, derive)
	if code.is_empty():
		return ""
	_identity = "%d|%s|%s|%s" % [FORMAT, Descriptor.format_key(), code, str(ProjectSettings.get_setting("application/config/version", ""))]
	return _identity


## The derivation-code part of the identity, from the cook stamp, a package's build info or a checkout digest.
static func code_identity(stamp: Variant, packaged: bool, info: Variant, derive: String) -> String:
	if stamp is Dictionary and not str(stamp.get("source", "")).is_empty():
		return "cook:" + str(stamp.source)
	if packaged:
		if info is Dictionary and info.get("dirty") == false and str(info.get("commit", "")).length() >= 7:
			return "commit:" + str(info.commit)
		return ""
	return "source:" + derive if not derive.is_empty() else ""


## The appearance key for a freshly built model. Empty when the inputs cannot be identified.
static func key_for(id: String, paint: String, model: Dictionary, rotor: bool, share: bool) -> String:
	if not enabled or identity().is_empty() or Descriptor.built_is_custom(model):
		return ""
	var source := str(model.get("model_manifest_sha256", ""))
	# Activities lack a model manifest. Packaged identity already covers the
	# assets. In a checkout, equal timestamps and bounds cannot prove vertices.
	if not packaged():
		var paths := _scene_inputs(id, paint, source.is_empty())
		if not paths.is_empty():
			var proof := _scene_revision(paths)
			if proof.is_empty(): return ""
			source += "|" + proof
	var structure := Descriptor.geometry_key(model, rotor, false)
	if structure.is_empty():
		return ""
	var root := model.root as Node
	var inputs := [identity(), id, paint, source, str(root.get_meta("asset_sha256", "")), structure, share]
	return Descriptor._digest(var_to_bytes(inputs))


## An aircraft's manifest doesn't cover optional geometry installed by
## the skin, e.g. the GP123 engine under the transparent covering.
static func _scene_inputs(id: String, paint: String, needs_scene: bool) -> PackedStringArray:
	var paths := PackedStringArray()
	if needs_scene:
		paths.append(PreviewResources.path_for(id, paint))
		paths.append_array(VehiclePreview.extra_scene_paths(id, paint))
	if not paint.is_empty():
		for path in VehiclePaint.resource_paths(PreviewResources._paint_family(id), paint):
			if path.ends_with(".glb"): paths.append(path)
	return paths


## Only editable checkouts need these extra bytes. Avoid GPU readback
## and skip profile reuse if the source proof would exceed the input budget.
static func _scene_revision(paths: PackedStringArray) -> String:
	if paths.has(""): return ""
	var sources := load(SOURCE_DIGEST) as Script
	if sources == null: return ""
	var proof: Dictionary = sources.startup_proofs(paths)
	return "" if proof.is_empty() else Descriptor._digest(var_to_bytes(proof))


## Recreate a stored geometry for `model`, or {} on any mismatch.
static func lookup(key: String, model: Dictionary) -> Dictionary:
	if key.is_empty():
		return {}
	_load()
	var entry: Dictionary = _index.get(key, {})
	if entry.is_empty():
		return {}
	var start := Time.get_ticks_usec()
	var bytes := _read_record(entry)
	if bytes.is_empty():
		_forget(key) # a damaged vertex array can still decode; only the recorded digest proves the bytes
		return {}
	var record: Variant = bytes_to_var(bytes) # no objects: a profile file never creates one
	var geometry := _restore(record, key, model.root as Node3D)
	if geometry.is_empty():
		_forget(key)
		return {}
	_order.erase(key)
	_order.append(key)
	hits += 1
	geometry.descriptor_route = "profile"
	geometry.descriptor_lookup_usec = Time.get_ticks_usec() - start
	return geometry


## Four-field index rows are plain records. Compressed rows also give
## the original length. Bound both allocations before reading or decoding.
static func _read_record(entry: Dictionary) -> PackedByteArray:
	var size := int(entry.bytes)
	var raw_size := int(entry.get("raw_size", 0))
	if size <= 0 or size > RECORD_LIMIT or (raw_size != 0 and (raw_size <= size or raw_size > RECORD_LIMIT)):
		return PackedByteArray()
	var file := FileAccess.open(directory.path_join(str(entry.file)), FileAccess.READ)
	if file == null or file.get_length() != size:
		return PackedByteArray()
	var bytes := file.get_buffer(size)
	file.close()
	if bytes.size() != size or Descriptor._digest(bytes) != str(entry.sha256):
		return PackedByteArray()
	if raw_size == 0:
		return bytes
	var decoded := bytes.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	return decoded if decoded.size() == raw_size else PackedByteArray()


## Queue a live geometry for an idle write. Drops the CPU arrays from the live shape either way.
static func remember(key: String, geometry: Dictionary) -> void:
	var shape: Dictionary = geometry.get("shape", {})
	var vertices: Variant = shape.get("vertices")
	var parts: Array = shape.get("parts", [])
	var record := {}
	if not key.is_empty():
		_load()
	if not key.is_empty() and not _index.has(key) and pending() < PENDING_LIMIT and not _queued(key) and vertices is PackedVector3Array \
			and shape.get("bounds") is AABB and geometry.get("presentation") is Dictionary and geometry.get("extent") is Vector2:
		var stored_parts := []
		var complete := true
		for part: Dictionary in parts:
			var local: Variant = part.get("vertices")
			if part.get("shared", false):
				stored_parts.append({path = part.path, rest = part.rest, bounds = part.bounds, triangles = part.triangles, shared = true})
			elif local is PackedVector3Array:
				stored_parts.append({path = part.path, rest = part.rest, bounds = part.bounds, triangles = part.triangles, vertices = local})
			else:
				complete = false
				break
		if complete:
			record = {format = FORMAT, key = key, presentation = _plain_presentation(geometry.presentation), extent = geometry.extent,
				shape = {bounds = shape.bounds, triangles = shape.triangles, vertices = vertices, parts = stored_parts,
					representation = str(shape.get("representation", ""))}}
	shape.erase("vertices")
	for part: Dictionary in parts:
		part.erase("vertices")
	if record.is_empty():
		return
	var bytes := var_to_bytes(record)
	if bytes.size() <= RECORD_LIMIT:
		_pending.append({key = key, bytes = bytes})


static func _queued(key: String) -> bool:
	if _writer != null and _writer.key == key:
		return true
	for item in _pending:
		if item.key == key:
			return true
	return false


## Start one write or publish its result. Return true only on publication.
## An idle turn never waits for the worker to finish writing the payload.
static func flush_one() -> bool:
	if _writer != null:
		return WorkerThreadPool.is_task_completed(_writer.task) and finish_write()
	if not enabled or _pending.is_empty():
		return false
	var item: Dictionary = _pending.pop_front()
	_writer = RecordWrite.new()
	_writer.key = item.key
	_writer.bytes = item.bytes
	_writer.temporary = directory.path_join(_writer.key.left(32) + ".bin.tmp")
	_writer.task = WorkerThreadPool.add_task(_writer.write, false, "Home preview cache")
	return false


## Join the single outstanding task on shutdown, even if Home has been replaced.
static func finish_write() -> bool:
	if _writer == null:
		return false
	var job := _writer
	# At exit a pipeline compilation ahead of this job can need the main
	# thread to service a rendering call. Idle publication never enters here.
	while not WorkerThreadPool.is_task_completed(job.task):
		RenderingServer.force_sync()
		OS.delay_msec(2)
	WorkerThreadPool.wait_for_task_completion(job.task)
	_writer = null
	var name := job.key.left(32) + ".bin"
	if job.digest.is_empty() or not enabled or job.temporary.get_base_dir() != directory \
			or DirAccess.rename_absolute(job.temporary, directory.path_join(name)) != OK:
		DirAccess.remove_absolute(job.temporary)
		return false
	_index[job.key] = {file = name, bytes = job.size, sha256 = job.digest}
	if job.raw_size > 0:
		_index[job.key].raw_size = job.raw_size
	_order.append(job.key)
	_prune()
	_save_index()
	return true


static func pending() -> int:
	return _pending.size() + int(_writer != null)


static func clear() -> void:
	finish_write()
	_loaded = false
	_identity = ""
	_index = {}
	_order = []
	_pending = []
	hits = 0


static func _restore(record: Variant, key: String, root: Node3D) -> Dictionary:
	if not record is Dictionary or record.get("format") != FORMAT or record.get("key") != key:
		return {}
	var pose: Variant = record.get("presentation")
	var extent: Variant = record.get("extent")
	var shape: Variant = record.get("shape")
	if not pose is Dictionary or not extent is Vector2 or not extent.is_finite() or not shape is Dictionary:
		return {}
	if not pose.has_all(["alignment", "bounds", "lift", "contacts", "grounded"]) or not pose.alignment is Basis \
			or not pose.alignment.is_finite() or not pose.bounds is AABB or not pose.bounds.is_finite() \
			or typeof(pose.lift) != TYPE_FLOAT or not is_finite(pose.lift):
		return {}
	var vertices: Variant = shape.get("vertices")
	if not vertices is PackedVector3Array or vertices.is_empty() or vertices.size() % 3 != 0 \
			or not shape.get("bounds") is AABB or not shape.bounds.is_finite() or typeof(shape.get("triangles")) != TYPE_INT:
		return {}
	var parts: Array[Dictionary] = []
	for item: Variant in shape.get("parts", []):
		if not item is Dictionary or not item.get("path") is NodePath or not item.get("rest") is Transform3D \
				or not item.get("bounds") is AABB or typeof(item.get("triangles")) != TYPE_INT:
			return {}
		var node := root.get_node_or_null(item.path)
		if not node is Node3D:
			return {}
		var mesh: Mesh
		if item.get("shared", false):
			if not node is MeshInstance3D or (node as MeshInstance3D).mesh == null:
				return {}
			mesh = (node as MeshInstance3D).mesh
		else:
			var local: Variant = item.get("vertices")
			if not local is PackedVector3Array or local.is_empty() or local.size() % 3 != 0:
				return {}
			mesh = Projected._mesh(local)
		var part := {path = item.path, mesh = mesh, rest = item.rest, bounds = item.bounds, triangles = item.triangles}
		if item.get("shared", false):
			part.shared = true
		parts.append(part)
	var restored := {mesh = Projected._mesh(vertices), bounds = shape.bounds, triangles = shape.triangles}
	if not parts.is_empty():
		restored.parts = parts
	if not str(shape.get("representation", "")).is_empty():
		restored.representation = str(shape.representation)
	return {presentation = (pose as Dictionary).duplicate(true), extent = extent, shape = restored}


static func _plain_presentation(pose: Dictionary) -> Dictionary:
	var plain := {}
	for key: String in ["alignment", "bounds", "lift", "contacts", "grounded", "propeller_angle"]:
		if pose.has(key):
			plain[key] = pose[key]
	return plain


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_index = {}
	_order = []
	var cfg := ConfigFile.new()
	var path := directory.path_join(INDEX)
	if identity().is_empty() or not FileAccess.file_exists(path):
		return
	var stored_identity: Variant = cfg.get_value("cache", "identity", "") if cfg.load(path) == OK else ""
	if stored_identity != identity() and stored_identity != identity() + INDEX_SUFFIX:
		# Another build, engine or derivation: its records can never match. Release them.
		for name in DirAccess.get_files_at(directory):
			if name.ends_with(".bin") or name.ends_with(".tmp"):
				DirAccess.remove_absolute(directory.path_join(name))
		DirAccess.remove_absolute(path)
		return
	var stored: Variant = cfg.get_value("cache", "entries", [])
	if not stored is Array or (stored as Array).size() > ENTRY_LIMIT:
		return
	for item: Variant in stored:
		if item is Array and (item as Array).size() in [4, 5] and item[0] is String and item[1] is String \
				and typeof(item[2]) == TYPE_INT and item[3] is String and str(item[1]).is_valid_filename() and str(item[1]).ends_with(".bin"):
			if item.size() == 5 and (typeof(item[4]) != TYPE_INT or item[4] <= 0):
				continue
			_index[item[0]] = {file = item[1], bytes = item[2], sha256 = item[3]}
			if item.size() == 5:
				_index[item[0]].raw_size = item[4]
			_order.append(item[0])


static func _save_index() -> void:
	var entries := []
	for key: String in _order:
		var entry: Dictionary = _index[key]
		var row := [key, entry.file, entry.bytes, entry.sha256]
		if entry.has("raw_size"):
			row.append(entry.raw_size)
		entries.append(row)
	var cfg := ConfigFile.new()
	cfg.set_value("cache", "identity", identity() + INDEX_SUFFIX)
	cfg.set_value("cache", "entries", entries)
	cfg.save(directory.path_join(INDEX))


static func _prune() -> void:
	var total := 0
	for key: String in _order:
		total += int(_index[key].bytes)
	while not _order.is_empty() and (_order.size() > ENTRY_LIMIT or total > BYTE_LIMIT):
		var key: String = _order[0]
		total -= int(_index[key].bytes)
		_forget(key, false) # Publish the whole batch with the new entry.


static func _forget(key: String, save := true) -> void:
	var entry: Dictionary = _index.get(key, {})
	_index.erase(key)
	_order.erase(key)
	if not entry.is_empty():
		DirAccess.remove_absolute(directory.path_join(str(entry.file)))
		if save:
			_save_index()
