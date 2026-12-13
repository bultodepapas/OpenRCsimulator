## Optional, target-verified textures for Home's shared glTF importer. All
## resources load under their own paths, including their embedded subresources.
@tool
extends RefCounted

const INDEX := "res://home_native_textures.json"
const ROOT := "res://home_preview_native/"
const DEVICE_KEYS := ["engine", "os", "arch", "renderer", "driver", "adapter", "api"]
static var _read := false
static var _selected := {}
static var _by_path := {}


static func device() -> Dictionary:
	return {engine = Engine.get_version_info().hash, os = OS.get_name(), arch = Engine.get_architecture_name(),
		renderer = RenderingServer.get_current_rendering_method(), driver = RenderingServer.get_current_rendering_driver_name(),
		adapter = RenderingServer.get_video_adapter_name(), api = RenderingServer.get_video_adapter_api_version(),
		formats = supported_formats()}


static func supported_formats() -> Array:
	var result := []
	for feature: String in ["astc", "astc_hdr", "etc2", "s3tc", "rgtc", "bptc"]:
		if OS.has_feature(feature): result.append(feature)
	return result


static func format_feature(format: int) -> String:
	if format in [Image.FORMAT_ASTC_4x4, Image.FORMAT_ASTC_6x6, Image.FORMAT_ASTC_8x8]: return "astc"
	if format in [Image.FORMAT_ASTC_4x4_HDR, Image.FORMAT_ASTC_6x6_HDR, Image.FORMAT_ASTC_8x8_HDR]: return "astc_hdr"
	if format >= Image.FORMAT_ETC and format <= Image.FORMAT_ETC2_RA_AS_RG: return "etc2"
	if format >= Image.FORMAT_BPTC_RGBA and format <= Image.FORMAT_BPTC_RGBFU: return "bptc"
	if format in [Image.FORMAT_RGTC_R, Image.FORMAT_RGTC_RG]: return "rgtc"
	if format in [Image.FORMAT_DXT1, Image.FORMAT_DXT3, Image.FORMAT_DXT5, Image.FORMAT_DXT5_RA_AS_RG]: return "s3tc"
	return ""


static func matches(record: Dictionary, target: Dictionary) -> bool:
	for key: String in DEVICE_KEYS:
		if str(record.get(key, "")).is_empty() or record.get(key) != target.get(key):
			return false
	var formats: Variant = record.get("formats")
	if not formats is Array or formats.is_empty(): return false
	for format: Variant in formats:
		if format_feature(int(format)) not in target.get("formats", []): return false
	return true


static func _load_index() -> void:
	if _read: return
	_read = true
	if not FileAccess.file_exists(INDEX) or not FileAccess.file_exists("res://project.binary"): return
	var file := FileAccess.open(INDEX, FileAccess.READ)
	if file == null or file.get_length() > 512 * 1024: return
	var data: Variant = JSON.parse_string(file.get_as_text())
	if not data is Dictionary or data.get("schema") != 1 or data.get("scenes") is not Array: return
	var target := device()
	for record: Variant in data.scenes:
		if not record is Dictionary or not matches(record, target): continue
		var source := str(record.get("asset", ""))
		var artifact := str(record.get("artifact_sha256", ""))
		var path := ROOT + artifact + ".scn"
		if artifact.length() != 64 or not artifact.is_valid_hex_number(false) or not ResourceLoader.exists(path): continue
		_selected[source] = record
		_by_path[path] = record


static func preferred(source: String, verified_sha := "") -> String:
	_load_index()
	var record: Dictionary = _selected.get(source, {})
	if record.is_empty() or (not verified_sha.is_empty() and record.source_sha256 != verified_sha):
		return source
	return ROOT + str(record.artifact_sha256) + ".scn"


static func discard(source: String) -> void:
	_selected.erase(source)


static func charge(path: String) -> int:
	if not path.begins_with(ROOT): return -1
	_load_index()
	return int(_by_path.get(path, {}).get("charge", -1))


static func original_subresource_path(path: String) -> String:
	if not path.begins_with(ROOT): return path
	var split := path.find("::")
	if split < 0: return path
	_load_index()
	var record: Dictionary = _by_path.get(path.left(split), {})
	return path if record.is_empty() else str(record.asset) + path.substr(split)


## Called only from the Home builder, after its existing manifest and livery
## checks. Returning an empty dictionary delegates to the ordinary glTF route.
static func build(manifest: Dictionary, livery: Dictionary) -> Dictionary:
	var source := str(livery.path)
	var path := preferred(source, str(livery.sha256))
	if source == path: return {}
	var scene := load(path) as PackedScene
	var importer := load(str(manifest.builder.script)) as Script
	var geometry := load(str(manifest.geometry.script)) as Script
	var data: Variant = geometry.get("DATA") if geometry != null else null
	if scene != null and importer != null and data is Dictionary:
		var instance := scene.instantiate()
		if instance is Node3D:
			var result: Dictionary = importer.build_scene(instance, data, manifest, livery)
			if result.ok:
				# A flight retains the portable import, so parking this separate scene
				# beyond Home would keep a second set of GPU textures alive.
				result.model.home_native_texture_scene = true
				return result.model
		elif instance != null:
			instance.free()
	discard(source)
	return {}
