## Opt-in Home-only packed scenes. The exported source GLBs keep their ordinary
## importer remaps, including on other devices and when entering flight.
@tool
extends RefCounted

const Native := preload("res://ui/home_native_texture_scene.gd")
const Hints := preload("res://ui/home_preview_resources.gd")
const Registry := preload("res://aircraft/model_registry.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const MAX_BYTES := 384 * 1024 * 1024


static func include_verified(exporter: EditorExportPlugin, features: PackedStringArray) -> void:
	var root := OS.get_environment("OPENRC_HOME_NATIVE_TEXTURES")
	if root.is_empty(): return
	if not root.is_absolute_path() or root.contains("://") or not DirAccess.dir_exists_absolute(root):
		push_warning("Home native textures: use an absolute external trial directory.")
		return
	var dirs := PackedStringArray()
	if FileAccess.file_exists(root.path_join("verified.json")):
		dirs.append(root)
	else:
		for name in DirAccess.get_directories_at(root):
			dirs.append(root.path_join(name))
	var trials := {}
	for dir in dirs:
		var record := _verified(dir, features)
		if record.is_empty():
			push_warning("Home native textures: skipping ineligible trial " + dir)
			continue
		var key := str(record.asset)
		for field: String in Native.DEVICE_KEYS: key += "\n" + str(record[field])
		if trials.has(key):
			push_warning("Home native textures: multiple trials for the same asset and device; skipping that selection.")
			trials[key] = {}
		else:
			trials[key] = {dir = dir, record = record}
	var records := []
	var payloads := {}
	for trial: Dictionary in trials.values():
		if trial.is_empty(): continue
		var dir := str(trial.dir)
		var record: Dictionary = trial.record
		var hash := str(record.artifact_sha256)
		if not payloads.has(hash):
			var bytes := FileAccess.get_file_as_bytes(dir.path_join("selected.scn"))
			# Validate the exact bytes handed to the exporter.
			var digest := HashingContext.new()
			digest.start(HashingContext.HASH_SHA256)
			digest.update(bytes)
			if digest.finish().hex_encode() != hash: continue
			exporter.add_file(Native.ROOT + hash + ".scn", bytes, false)
			payloads[hash] = true
		records.append(record)
	if not records.is_empty():
		exporter.add_file(Native.INDEX, JSON.stringify({schema = 1, scenes = records}).to_utf8_buffer(), false)
		print("Home native textures included ", records.size(), " verified appearance/device records.")


static func _verified(dir: String, features: PackedStringArray) -> Dictionary:
	var file := FileAccess.open(dir.path_join("verified.json"), FileAccess.READ)
	if file == null or file.get_length() > 2 * 1024 * 1024: return {}
	var r: Variant = JSON.parse_string(file.get_as_text())
	if not r is Dictionary or r.get("schema") != 1 or int(r.get("converted", 0)) <= 0 \
			or int(r.get("verified_load_usec", 0)) <= 0 or r.get("textures") is not Array: return {}
	if str(r.get("os", "")).to_lower() not in features or r.get("engine") != Engine.get_version_info().hash: return {}
	var source := str(r.get("asset", ""))
	var vehicle := str(r.get("vehicle", ""))
	if source != Hints.path_for(vehicle, str(r.get("paint", ""))) or not source.begins_with("res://assets/aircraft/"): return {}
	var model := Registry.describe(Catalog.visual_family(vehicle))
	if not model.ok or model.manifest.get("version") != 2 or model.manifest.builder.script != "res://aircraft/imported_model.gd": return {}
	var remap := ConfigFile.new()
	if remap.load(source + ".import") != OK or remap.get_value("remap", "path", "") != r.get("imported"): return {}
	if FileAccess.get_sha256(source) != r.get("source_sha256") or FileAccess.get_sha256(source + ".import") != r.get("import_sha256") \
			or FileAccess.get_sha256(str(r.imported)) != r.get("scene_sha256"): return {}
	var artifact := str(r.get("artifact_sha256", ""))
	if artifact.length() != 64 or not artifact.is_valid_hex_number(false): return {}
	file = FileAccess.open(dir.path_join("selected.scn"), FileAccess.READ)
	if file == null or file.get_length() <= 0 or file.get_length() > MAX_BYTES: return {}
	# The verifier inventories distinct reloaded texture objects. Two resources
	# with the same pixels but different settings still incur two full charges.
	if r.textures.size() < int(r.converted): return {}
	var bytes := 3 * file.get_length() + 1024 * 1024
	var formats := []
	for texture: Variant in r.textures:
		if not texture is Dictionary: return {}
		for field: String in ["bytes", "w", "h", "format"]:
			var number: Variant = texture.get(field)
			if typeof(number) not in [TYPE_INT, TYPE_FLOAT] or number <= 0 or number > MAX_BYTES or number != int(number): return {}
		var digest := str(texture.get("sha256", ""))
		if digest.length() != 64 or not digest.is_valid_hex_number(false): return {}
		var format := int(texture.format)
		if Native.format_feature(format).is_empty(): return {}
		bytes += 3 * int(texture.bytes)
		if format not in formats: formats.append(format)
	if formats.is_empty(): return {}
	var record := {asset = source, source_sha256 = r.source_sha256, artifact_sha256 = artifact, charge = bytes, formats = formats}
	for key: String in Native.DEVICE_KEYS:
		if str(r.get(key, "")).is_empty(): return {}
		record[key] = r[key]
	return record
