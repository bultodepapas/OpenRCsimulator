@tool
extends EditorExportPlugin

const Sources := preload("res://addons/home_preview_export/source_digest.gd")
const DESCRIPTORS := "res://assets/home_preview/"
const MAX_RECORD_BYTES := 8 * 1024 * 1024
const MAX_PACKAGE_BYTES := 128 * 1024 * 1024


func _get_name() -> String:
	return "home_preview_geometry"


func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	preload("res://addons/home_preview_export/resource_costs.gd").write_index(self)
	preload("res://addons/home_preview_export/native_textures.gd").include_verified(self, features)
	var directory := OS.get_environment("OPENRC_HOME_PREVIEW_COOK_DIR")
	if directory.is_empty(): directory = DESCRIPTORS
	var manifest := _small_json(directory.path_join("build.json"))
	var target := str(manifest.get("platform", "")).get_slice("/", 0).to_lower()
	if not manifest.get("rendered", false) or target not in features:
		return
	var source := str(manifest.get("source", ""))
	if source.is_empty() or source != Sources.digest():
		print("Home preview cook inputs changed. Export uses the live geometry builder.")
		return
	var index_path := directory.path_join("catalog.res")
	var index_hash := str(manifest.get("index_sha256", ""))
	var records: Variant = manifest.get("records")
	if not records is Dictionary or records.is_empty() or records.size() > 1024 or index_hash.length() != 64:
		return
	var qualifying := OS.get_environment("OPENRC_HOME_PREVIEW_QUALIFY") == "1"
	var scope := _small_json(directory.path_join("package.json"))
	var approved: Dictionary = scope.get("appearances", {})
	if not qualifying and (scope.get("source") != source or scope.get("index_sha256") != index_hash or
			scope.get("platform") != manifest.platform or approved.is_empty()):
		return
	var retained := approved.values()
	var files := {"catalog.res": index_hash}
	for signature: String in records:
		if not qualifying and not retained.has(signature): continue
		if signature.length() != 64 or not signature.is_valid_hex_number(false):
			return
		files[signature + ".res"] = records[signature]
	var total := 0
	for name: String in files:
		var path := directory.path_join(name)
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null or file.get_length() <= 0 or file.get_length() > MAX_RECORD_BYTES:
			return
		total += file.get_length()
		file.close()
		if total > MAX_PACKAGE_BYTES or FileAccess.get_sha256(path) != files[name]:
			return
	for name: String in files:
		add_file(DESCRIPTORS + name, FileAccess.get_file_as_bytes(directory.path_join(name)), false)
	var stamp := {source = source, index_sha256 = index_hash, qualifying = qualifying, appearances = approved}
	add_file("res://home_preview_export.json", JSON.stringify(stamp).to_utf8_buffer(), false)


func _small_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 256 * 1024: return {}
	var data: Variant = JSON.parse_string(file.get_as_text())
	return data if data is Dictionary else {}


func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	# Only the complete set explicitly admitted above may enter the package.
	if path.begins_with(DESCRIPTORS):
		skip()
