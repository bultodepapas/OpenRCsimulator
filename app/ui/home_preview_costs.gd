## Import-side estimates for optional Home streaming, shared with the package exporter.
@tool
extends RefCounted

const NativeTextureScene := preload("res://ui/home_native_texture_scene.gd")
const MIB := 1024 * 1024
const ITEM_LIMIT := 32
const INDEX_PATH := "res://home_preview_resource_costs.json"
const VERSION := 1
var _read := false
var _entries := {}


func _uses_source() -> bool:
	if not _read:
		_read = true
		if FileAccess.file_exists(INDEX_PATH):
			var f := FileAccess.open(INDEX_PATH, FileAccess.READ)
			if f != null and f.get_length() <= 2 * MIB:
				var data: Variant = JSON.parse_string(f.get_as_text())
				if data is Dictionary and data.get("version") == VERSION and data.get("entries") is Dictionary:
					_entries = data.entries
	return _entries.is_empty() and OS.has_feature("editor") and not FileAccess.file_exists("res://project.binary")


func charge(path: String) -> int:
	if path.begins_with(NativeTextureScene.ROOT):
		return NativeTextureScene.charge(path)
	if not _uses_source():
		return int(_entries.get(path, -1))
	return estimate_source(path, {})


## Cooked scene bytes allow for duplicate CPU/GPU
## storage and staging. Texture dimensions also cover a decoded RGBA mip chain.
## Refuse resources with no readable import metadata or unknown transitive sizes.
static func estimate_source(path: String, seen: Dictionary) -> int:
	if seen.has(path):
		return 0
	if seen.size() >= ITEM_LIMIT or not path.begins_with("res://") or path != path.simplify_path():
		return -1
	seen[path] = true
	if path.get_extension() in ["glb", "png", "jpg", "jpeg", "webp"]:
		var bytes := _import_bytes(path)
		return _with_dependencies(path, bytes, seen) if bytes >= 0 and path.ends_with(".glb") else bytes
	if path.begins_with("res://assets/aircraft/") and path.ends_with(".res"):
		# Generated mesh libraries use Godot's compressed resource container.
		# Budget expanded CPU, staging and GPU copies, as for cooked scenes.
		var stream := FileAccess.open(path, FileAccess.READ)
		if stream == null or stream.get_length() < 20 or stream.get_buffer(4).get_string_from_ascii() != "RSCC":
			return -1
		stream.get_32() # compression mode
		var block_size := stream.get_32()
		var expanded := stream.get_32()
		if block_size == 0 or expanded == 0 or ResourceLoader.get_resource_type(path) != "MeshLibrary":
			return -1
		return _with_dependencies(path, 3 * expanded + MIB, seen)
	if path.get_extension() not in ["tres", "gdshader", "gdshaderinc"]:
		return -1
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		var remap := ConfigFile.new()
		if remap.load(path + ".remap") != OK:
			return -1
		file = FileAccess.open(str(remap.get_value("remap", "path", "")), FileAccess.READ)
	if file == null:
		return -1
	return _with_dependencies(path, 2 * file.get_length() + 65536, seen)


## Editor runs lack the exported price index. Scan only private file handles
## and parsed data on a worker. Resolve Godot dependencies on the main thread.
class SceneScan extends RefCounted:
	var path: String
	var task: int
	var bytes := -1


func scan_scene(path: String) -> SceneScan:
	if not path.ends_with(".glb") or not path.begins_with("res://") or path != path.simplify_path() or not _uses_source():
		return null
	var job := SceneScan.new()
	job.path = path
	job.task = WorkerThreadPool.add_task(func() -> void: job.bytes = _import_bytes(path), false, "Home scene estimate")
	return job


static func finish_scene(job: SceneScan) -> int:
	if job.bytes < 0:
		return -1
	return _with_dependencies(job.path, job.bytes, {job.path: true})


static func _import_bytes(path: String) -> int:
	var remap := ConfigFile.new()
	if remap.load(path + ".import") != OK or not remap.has_section("remap"):
		return -1
	if not str(remap.get_value("params", "import_script/path", "")).is_empty():
		return -1
	var largest := -1
	for key in remap.get_section_keys("remap"):
		if key != "path" and not key.begins_with("path."):
			continue
		var file := FileAccess.open(str(remap.get_value("remap", key)), FileAccess.READ)
		if file == null:
			continue
		var size := file.get_length()
		if path.ends_with(".glb"):
			largest = maxi(largest, 3 * size + MIB)
		elif file.get_buffer(4).get_string_from_ascii() == "GST2":
			file.get_32() # version
			var width := file.get_32()
			var height := file.get_32()
			if width > 0 and height > 0 and width <= 32768 and height <= 32768:
				# Include both native import storage and decoded pixel staging.
				var charge := 2 * size + 65536
				charge = maxi(charge, width * height * 8)
				largest = maxi(largest, charge)
	if largest < 0 or not path.ends_with(".glb"):
		return largest
	var basis: bool = remap.get_value("remap", "importer", "") == "scene" and int(remap.get_value("params", "gltf/embedded_image_handling", -1)) == 2
	var expanded := _glb_charge(path, basis)
	if expanded < 0:
		return -1
	return largest + expanded


static func _with_dependencies(path: String, charge: int, seen: Dictionary) -> int:
	for dependency in ResourceLoader.get_dependencies(path):
		var parts := dependency.split("::")
		var child := parts[parts.size() - 1] if parts.size() == 3 else parts[0]
		if child.begins_with("uid://"):
			child = ResourceUID.get_id_path(ResourceUID.text_to_id(child))
		var bytes := estimate_source(child, seen)
		if bytes < 0:
			return -1
		charge += bytes
	return charge


## glTF source buffer bytes alone omit embedded image expansion, importer-created
## channel maps and geometry staging. Budget a plain embedded buffer plus all uses
## of its PNG and JPEG textures. Other codecs, unbounded geometry and data URIs
## have no certified expansion on this route and are left to a real selection.
static func _glb_charge(path: String, basis := false) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 28 or f.get_32() != 0x46546c67 or f.get_32() != 2 or f.get_32() != f.get_length():
		return -1
	var json_bytes := f.get_32()
	if json_bytes <= 0 or json_bytes > MIB or f.get_32() != 0x4e4f534a or json_bytes > f.get_length() - 28:
		return -1
	var doc: Variant = JSON.parse_string(f.get_buffer(json_bytes).get_string_from_utf8())
	if not doc is Dictionary:
		return -1
	var bin_size := f.get_32()
	var chunk := f.get_32()
	var start := f.get_position()
	if chunk != 0x004e4942 or bin_size != f.get_length() - start:
		return -1
	var buffers: Array = doc.get("buffers", [])
	if buffers.size() != 1 or buffers[0].has("uri"):
		return -1
	var declared_size := int(buffers[0].get("byteLength", -1))
	if declared_size < bin_size - 3 or declared_size > bin_size:
		return -1
	for extension: String in doc.get("extensionsUsed", []):
		if not extension.begins_with("KHR_materials_") and extension != "KHR_texture_transform":
			return -1
	var expanded := 2 * bin_size + 4096 * (doc.get("nodes", []) as Array).size()
	var views: Array = doc.get("bufferViews", [])
	for accessor: Dictionary in doc.get("accessors", []):
		var count := int(accessor.get("count", -1))
		if count < 0 or count > 4000000:
			return -1
		# Allow three float32 arrays for staging and CPU/GPU copies.
		var width := int({"SCALAR":1, "VEC2":2, "VEC3":3, "VEC4":4, "MAT2":4, "MAT3":9, "MAT4":16}.get(accessor.get("type"), 0))
		if width == 0:
			return -1
		# The imported scene already stores dense morphs. Always price every
		# vertex, even if only a handful have a non-zero displacement.
		if accessor.has("sparse") and (not basis or not _bounded_morph(accessor, views, declared_size)):
			return -1
		expanded += 12 * width * count
	var images: Array = doc.get("images", [])
	var pixels: Array[int] = []
	var largest_area := 0
	var unreferenced := {}
	for image: Dictionary in images:
		var idx := int(image.get("bufferView", -1))
		if idx < 0 or idx >= views.size() or image.has("uri"):
			return -1
		var view: Dictionary = views[idx]
		var offset := int(view.get("byteOffset", 0))
		var length := int(view.get("byteLength", -1))
		if view.get("buffer", -1) != 0 or offset < 0 or length < 33 or length > declared_size - offset:
			return -1
		f.seek(start + offset)
		f.big_endian = true
		var area := -1
		match image.get("mimeType"):
			"image/png":
				if f.get_32() != 0x89504e47 or f.get_32() != 0x0d0a1a0a or f.get_32() != 13 or f.get_32() != 0x49484452:
					return -1
				area = _pixels(f.get_32(), f.get_32())
			"image/jpeg":
				area = _jpeg_pixels(f, length)
		if area <= 0:
			return -1
		if basis:
			largest_area = maxi(largest_area, area)
			unreferenced[pixels.size()] = area
		else:
			expanded += 16 * area
		pixels.append(area)
	var textures: Array = doc.get("textures", [])
	var uses := {}
	_count_texture_uses(doc.get("materials", []), uses)
	for index: int in uses:
		if index < 0 or index >= textures.size():
			return -1
	for index in textures.size():
		var texture: Dictionary = textures[index]
		var image := int(texture.get("source", -1))
		if image < 0 or image >= pixels.size() or texture.has("extensions"):
			return -1
		unreferenced.erase(image)
		expanded += (8 if basis else 32) * pixels[image] * maxi(1, int(uses.get(index, 0)))
	if basis:
		# Imported Basis scenes already contain the converted maps. Allow
		# an RGBA mip chain per use plus scratch for the largest transcode.
		expanded += 8 * largest_area
		for area: int in unreferenced.values():
			expanded += 8 * area
	return expanded


static func _bounded_morph(accessor: Dictionary, views: Array, size: int) -> bool:
	var sparse: Variant = accessor.sparse
	if not sparse is Dictionary or accessor.get("type") != "VEC3" or accessor.get("componentType") != 5126:
		return false
	var count := int(sparse.get("count", -1))
	if count < 1 or count > int(accessor.count):
		return false
	for kind: String in ["indices", "values"]:
		var field: Variant = sparse.get(kind)
		if not field is Dictionary:
			return false
		var index := int(field.get("bufferView", -1))
		if index < 0 or index >= views.size() or not views[index] is Dictionary:
			return false
		var view: Dictionary = views[index]
		var start := int(view.get("byteOffset", 0))
		var length := int(view.get("byteLength", -1))
		var offset := int(field.get("byteOffset", 0))
		var stride := 12 if kind == "values" else int({5121: 1, 5123: 2, 5125: 4}.get(int(field.get("componentType", -1)), 0))
		if view.get("buffer") != 0 or view.has("byteStride") or start < 0 or length < 0 or length > size - start \
				or offset < 0 or stride == 0 or offset > length - count * stride:
			return false
	return true


static func _pixels(width: int, height: int) -> int:
	if width <= 0 or height <= 0 or width > 32768 or height > 32768:
		return -1
	return width * height


## Read only the header of an embedded 8-bit baseline or progressive JPEG.
## Walk segment lengths so a thumbnail inside APP metadata cannot set the price.
static func _jpeg_pixels(f: FileAccess, length: int) -> int:
	var start := f.get_position()
	var end := start + length - 2
	f.seek(end)
	if f.get_16() != 0xffd9:
		return -1
	f.seek(start)
	if f.get_16() != 0xffd8:
		return -1
	var limit := mini(end, start + 65536)
	var area := -1
	for segment in 64:
		if f.get_position() + 4 > limit:
			return -1
		var marker := f.get_16()
		var size := f.get_16()
		var next := f.get_position() + size - 2
		if size < 2 or next > limit:
			return -1
		if marker in [0xffc0, 0xffc2]: # Start of frame
			if area != -1 or size < 8 or f.get_8() != 8:
				return -1
			var height := f.get_16()
			var width := f.get_16()
			var channels := f.get_8()
			area = _pixels(width, height)
			if area < 0 or channels not in [1, 3] or size != 8 + 3 * channels:
				return -1
		elif marker == 0xffda: # Start of scan
			if size < 8 or next >= end:
				return -1
			var components := f.get_8()
			return area if components in [1, 2, 3] and size == 6 + 2 * components else -1
		elif marker not in [0xffc4, 0xffdb, 0xffdd, 0xfffe] and not (marker >= 0xffe0 and marker <= 0xffef):
			return -1
		f.seek(next)
	return -1


static func _count_texture_uses(data: Variant, uses: Dictionary) -> void:
	if data is Dictionary:
		for key: String in data:
			var field: Variant = data[key]
			if key.ends_with("Texture") and field is Dictionary and field.has("index"):
				var index := int(field.index)
				uses[index] = int(uses.get(index, 0)) + 1
			else:
				_count_texture_uses(field, uses)
	elif data is Array:
		for item: Variant in data:
			_count_texture_uses(item, uses)
