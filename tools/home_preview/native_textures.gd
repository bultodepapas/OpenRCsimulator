## Offline pilot. A second process verifies the full serialized graph and the
## renderer-visible bytes of every mip before a variant is eligible for use.
extends SceneTree

const Hints := preload("res://ui/home_preview_resources.gd")
const CustomSkin := preload("res://aircraft/custom_skin.gd")
const Roster := preload("res://app_state/vehicle_roster.gd")
const SCENE := "selected.scn"
const RECEIPT := "cook.json"
const VERIFIED := "verified.json"
var _seen := {}
var _graph := HashingContext.new()
var _textures: Array[Dictionary] = []
var _basis := 0
var _pool := {}
var _aliases := {}
var _bindings: Array[Dictionary] = []
var _compress := false
var _error := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var vehicle := ""
	var paint := ""
	var output := ""
	var verify := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--vehicle="): vehicle = arg.trim_prefix("--vehicle=")
		elif arg.begins_with("--paint="): paint = arg.trim_prefix("--paint=")
		elif arg.begins_with("--out-dir="): output = arg.trim_prefix("--out-dir=")
		elif arg == "--verify": verify = true
		elif arg == "--compress": _compress = true
		else: _error = "Unknown option: " + arg
	if DisplayServer.get_name() == "headless":
		_error = "A real rendering device must supply the native compressed bytes."
	if not output.is_absolute_path() or output.begins_with("res://") or output.begins_with("user://"):
		_error = "Use an absolute scratch output directory."
	if not Roster.has(vehicle) or CustomSkin.is_custom_id(paint):
		_error = "Use a stock catalog vehicle and paint."
	var source := Hints.path_for(vehicle, paint) if _error.is_empty() else ""
	if not source.ends_with(".glb"):
		_error = "No supported stock GLB for the supplied appearance."
	var remap := ConfigFile.new()
	if _error.is_empty() and remap.load(source + ".import") != OK:
		_error = "Missing Godot importer metadata: " + source
	var imported := str(remap.get_value("remap", "path", "")) if _error.is_empty() else ""
	if _error.is_empty() and (not imported.begins_with("res://.godot/imported/") or not FileAccess.file_exists(imported)):
		_error = "Missing imported scene."
	if _error.is_empty():
		if verify:
			_verify(output, source, imported, vehicle, paint)
		elif DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output) != OK:
			_error = "Cook requires a new scratch directory."
		else:
			_cook(output, source, imported, vehicle, paint)
	if not _error.is_empty():
		printerr("Home native textures: ", _error)
	quit(0 if _error.is_empty() else 1)


func _identity(source: String, imported: String, vehicle: String, paint: String) -> Dictionary:
	return {"schema": 1, "vehicle": vehicle, "paint": paint, "asset": source, "imported": imported,
		"source_sha256": FileAccess.get_sha256(source), "import_sha256": FileAccess.get_sha256(source + ".import"),
		"scene_sha256": FileAccess.get_sha256(imported), "engine": Engine.get_version_info().hash,
		"os": OS.get_name(), "arch": Engine.get_architecture_name(),
		"renderer": RenderingServer.get_current_rendering_method(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(), "api": RenderingServer.get_video_adapter_api_version()}


func _cook(output: String, source: String, imported: String, vehicle: String, paint: String) -> void:
	var receipt := _identity(source, imported, vehicle, paint)
	var scene := _read(source, true, receipt)
	if not _error.is_empty(): return
	if _basis == 0:
		_error = "No embedded Basis textures found."
		return
	receipt["converted"] = _basis
	receipt["deduplicated"] = _aliases.size()
	# Apply the projected aliases only after hashing every original material
	# property. Any setter side effect must fail the fresh-process comparison.
	for binding in _bindings:
		binding.material.set(binding.slot, binding.texture)
		if binding.material.get(binding.slot) != binding.texture:
			_error = "Cannot bind shared material texture."
			return
	receipt["compressed_scene"] = _compress
	var candidate := output.path_join(SCENE)
	if ResourceSaver.save(scene, candidate, ResourceSaver.FLAG_COMPRESS if _compress else 0) != OK:
		_error = "Cannot serialize the derivative scene."
		return
	receipt["artifact_sha256"] = FileAccess.get_sha256(candidate)
	_write(output.path_join(RECEIPT), receipt)
	if _error.is_empty():
		print("Home native textures cooked ", _basis, ", deduplicated ", _aliases.size(), ". Use --verify in a new process.")


func _verify(output: String, source: String, imported: String, vehicle: String, paint: String) -> void:
	var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(output.path_join(RECEIPT)))
	if not receipt is Dictionary:
		_error = "Missing cook receipt."
		return
	if FileAccess.file_exists(output.path_join(VERIFIED)):
		_error = "Directory already holds a verification receipt."
		return
	var current := _identity(source, imported, vehicle, paint)
	for key: String in current:
		if current[key] != receipt.get(key):
			_error = "Cook identity changed: " + key
			return
	var candidate := output.path_join(SCENE)
	if FileAccess.get_sha256(candidate) != receipt.get("artifact_sha256", ""):
		_error = "Derivative SHA-256 mismatch."
		return
	var actual := {}
	var scene := _read(candidate, false, actual)
	if not _error.is_empty(): return
	# Compare the entire ordered inventory as JSON numbers, including the byte
	# counts used for memory admission. Verification never rewrites references.
	if _basis != 0 or receipt.get("graph") != actual.graph or receipt.get("textures") != JSON.parse_string(JSON.stringify(actual.textures)):
		_error = "The resource graph, texture format or mip bytes differ from the original."
		return
	var root_node := scene.instantiate()
	if root_node == null:
		_error = "Cannot instantiate the verified graph."
		return
	root_node.free()
	receipt["verified_load_usec"] = actual.load_usec
	_write(output.path_join(VERIFIED), receipt)
	if _error.is_empty():
		print("Home native textures verified: ", _textures.size(), " textures; original/candidate load us ", receipt.load_usec, "/", actual.load_usec)


func _read(path: String, convert: bool, result: Dictionary) -> PackedScene:
	if not ResourceLoader.get_dependencies(path).is_empty():
		_error = "Only self-contained imports are eligible: " + path
		return null
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	var started := Time.get_ticks_usec()
	var scene := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as PackedScene
	result["load_usec"] = Time.get_ticks_usec() - started
	if scene == null:
		_error = "Could not load " + path
		return null
	_graph.start(HashingContext.HASH_SHA256)
	_visit(scene, convert, "PackedScene")
	result["graph"] = _graph.finish().hex_encode()
	result["textures"] = _textures
	return scene


func _visit(value: Variant, convert: bool, path: String) -> void:
	if not _error.is_empty(): return
	_token(typeof(value))
	if value is Resource:
		if _aliases.has(value):
			_error = "A shared texture also has a non-material reference at " + path
			return
		if _seen.has(value):
			_token(_seen[value])
			return
		_seen[value] = _seen.size()
		_token(value.get_class())
		if value is Script:
			_error = "Imported scene contains a script."
			return
		if value is PortableCompressedTexture2D:
			_texture(value, convert)
		var names := PackedStringArray()
		for property: Dictionary in value.get_property_list():
			var key := str(property.name)
			if value is PortableCompressedTexture2D and key == "_data":
				continue # The readback digest above covers the payload, including each mip.
			if int(property.usage) & PROPERTY_USAGE_STORAGE and key not in ["resource_path", "resource_scene_unique_id"]:
				names.append(key)
		names.sort()
		_token(names)
		for name in names:
			if not _error.is_empty(): return
			var child: Variant = value.get(name)
			if convert and value is BaseMaterial3D and child is PortableCompressedTexture2D \
					and name.ends_with("_texture") and not name.contains("/"):
				var canonical := _material_texture(child)
				if canonical != child:
					_bindings.append({material = value, slot = name, texture = canonical})
					child = canonical
			_visit(child, convert, path + "." + str(name))
	elif value is Array:
		_token(value.size())
		for i: int in value.size(): _visit(value[i], convert, path + "[%d]" % i)
	elif value is Dictionary:
		var keys: Array = value.keys()
		keys.sort()
		_token(keys.size())
		for key: Variant in keys:
			_visit(key, convert, path + ".key")
			_visit(value[key], convert, path + "[" + str(key) + "]")
	elif value is PackedByteArray:
		_token(value.size())
		if not value.is_empty(): _graph.update(value)
	elif typeof(value) == TYPE_OBJECT and value == null:
		_token("null object")
	elif typeof(value) == TYPE_RID and not value.is_valid():
		_token("empty RID")
	elif typeof(value) in [TYPE_RID, TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL]:
		_error = "Unsupported %s at %s" % [type_string(typeof(value)), path]
	else:
		_token(value)


## Restrict the exception to immutable, unscripted material textures. Compare
## the original Basis stream (including its flags) as well as the device result.
## The first occurrence is visited immediately and owns the inventory entry.
func _material_texture(texture: PortableCompressedTexture2D) -> PortableCompressedTexture2D:
	if _aliases.has(texture): return _aliases[texture]
	if _seen.has(texture) or texture.resource_local_to_scene or texture.get_script() != null \
			or not texture.get_meta_list().is_empty() or texture.get_compression_mode() != PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL:
		return texture
	var source: PackedByteArray = texture.get("_data")
	if source.is_empty():
		_error = "Missing embedded Basis buffer."
		return texture
	var key := [_sha256(source), texture.resource_name, texture.size_override, texture.keep_compressed_buffer]
	if not _pool.has(key):
		_pool[key] = {texture = texture, index = _textures.size()}
		return texture
	var first: Dictionary = _pool[key]
	if _readback(texture, texture.get_image()) != _textures[first.index]:
		_error = "Identical Basis inputs have different renderer readbacks."
		return texture
	_aliases[texture] = first.texture
	return first.texture


func _sha256(data: PackedByteArray) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data)
	return hash.finish().hex_encode()


func _readback(texture: PortableCompressedTexture2D, image: Image) -> Dictionary:
	if image == null or image.is_empty():
		_error = "Missing renderer texture readback."
		return {}
	var data := image.get_data()
	# Include both the underlying mip chain and the public texture dimensions.
	return {"w": image.get_width(), "h": image.get_height(), "format": image.get_format(),
		"mips": image.get_mipmap_count(), "bytes": data.size(), "sha256": _sha256(data),
		"surface": [texture.get_format(), texture.get_width(), texture.get_height(), texture.has_alpha(), texture.get_mipmap_count()]}


func _texture(texture: PortableCompressedTexture2D, convert: bool) -> void:
	var image := texture.get_image()
	var info := _readback(texture, image)
	if info.is_empty(): return
	_textures.append(info)
	_token(info)
	if texture.get_compression_mode() != PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL: return
	_basis += 1
	if not convert: return
	var format := image.get_format()
	var mode := _mode(format)
	if not image.is_compressed() or mode < 0:
		_error = "Unsupported readback format %d; cannot preserve native blocks." % format
		return
	var original_size := texture.size_override
	texture.create_from_image(image, mode as PortableCompressedTexture2D.CompressionMode)
	texture.size_override = original_size
	if texture.get_compression_mode() != mode:
		_error = "Native block copy failed."


func _mode(format: int) -> int:
	if (format >= Image.FORMAT_DXT1 and format <= Image.FORMAT_RGTC_RG) or format == Image.FORMAT_DXT5_RA_AS_RG:
		return PortableCompressedTexture2D.COMPRESSION_MODE_S3TC
	if format >= Image.FORMAT_ETC and format <= Image.FORMAT_ETC2_RA_AS_RG:
		return PortableCompressedTexture2D.COMPRESSION_MODE_ETC2
	if format >= Image.FORMAT_BPTC_RGBA and format <= Image.FORMAT_BPTC_RGBFU:
		return PortableCompressedTexture2D.COMPRESSION_MODE_BPTC
	if (format >= Image.FORMAT_ASTC_4x4 and format <= Image.FORMAT_ASTC_8x8_HDR) or (format >= Image.FORMAT_ASTC_6x6 and format <= Image.FORMAT_ASTC_6x6_HDR):
		return PortableCompressedTexture2D.COMPRESSION_MODE_ASTC
	return -1


func _token(value: Variant) -> void:
	_graph.update(var_to_bytes(value))


func _write(path: String, record: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_error = "Cannot open " + path
		return
	if not file.store_string(JSON.stringify(record, "\t") + "\n"):
		_error = "Could not write " + path
	file.close()
