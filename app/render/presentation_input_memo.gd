## UI-39-S1: verify unchanged presentation inputs once per process.
## A Home switch re-ran the model manifest, livery, customization and aircraft-data checks on every
## build and hashed the same files each time: 13–244 ms of a 20–280 ms imported-model build
## (docs/research/menu-investigations/2026-12-16-switch-loading-rtx3090/README.md).
## The owners' validators are unchanged and run in full on first use and whenever an input changes.
## An entry is reused only while every input file keeps the size and modification time it had when
## it was checked, and that time is at least STABLE_SEC older than the start of the check. Any later
## write therefore changes the stamp, including on two-second filesystems. An exported pack cannot
## change while the game runs. Only successful results are kept. Callers receive a deep copy.
extends RefCounted

const ModelRegistry := preload("res://aircraft/model_registry.gd")
const AircraftData := preload("res://physics/aircraft_data.gd")
const AircraftCustomization := preload("res://render/aircraft_customization.gd")
const PresentationSources := preload("res://render/presentation_sources.gd")
const WheelProfiles := preload("res://physics/wheel_profiles.gd")
const OVERLAY_CUSTOMIZATION := "res://aircraft/customization_overlay.gd"
const OVERLAY_PROOF := "res://aircraft/overlay_source_proof.gd"
const OVERLAY_MODEL_DIRECTORY := "res://data/aircraft_model_overlays"
const OVERLAY_CUSTOMIZATION_DIRECTORY := "res://data/aircraft_customization_overlays"
const STABLE_SEC := 2
const ENTRY_LIMIT := 128

## Tests and A/B measurements can disable reuse; OPENRC_PRESENTATION_MEMO=off does the same at launch.
static var enabled := OS.get_environment("OPENRC_PRESENTATION_MEMO") != "off"
static var hits := 0
static var misses := 0
static var _entries: Dictionary = {}
static var _packed := -1


static func clear() -> void:
	_entries.clear()
	hits = 0
	misses = 0


## ModelRegistry.describe(family).
static func model(family: String) -> Dictionary:
	return _value("model|" + family, ModelRegistry.describe.bind(family), _model_inputs.bind(family))


## ModelRegistry.livery() for a manifest this memo accepted. The default livery needs no file.
static func livery(manifest_sha256: String, manifest: Dictionary, livery_id: String) -> Dictionary:
	if livery_id.is_empty():
		return ModelRegistry.livery(manifest, livery_id)
	return _value("livery|%s|%s" % [manifest_sha256, livery_id], ModelRegistry.livery.bind(manifest, livery_id),
		_livery_inputs.bind(manifest, livery_id))


## AircraftData.load_file(path), reduced to the propulsion record the presentation reads.
static func aircraft_data(path: String) -> Dictionary:
	return _value("data|" + path, _load_propulsion.bind(path),
		func(_result: Dictionary) -> Array: return [path, WheelProfiles.DEFAULT_PATH])


## The customization companion for an accepted model, from the same owner AirplaneBuilder uses.
## `resolver_missing` marks an unavailable overlay resolver, which AirplaneBuilder reports as a warning.
static func customization(aircraft_id: String, family: String, manifest_sha256: String, overlay: bool) -> Dictionary:
	var compute := func() -> Dictionary:
		if not overlay:
			return AircraftCustomization.describe_for_model(aircraft_id, manifest_sha256)
		if not ResourceLoader.exists(OVERLAY_CUSTOMIZATION):
			return {ok = false, resolver_missing = true, errors = PackedStringArray(["Overlay customization resolver is unavailable."])}
		var resolver: Script = load(OVERLAY_CUSTOMIZATION)
		if resolver == null or not resolver.has_method("describe_for_model"):
			return {ok = false, resolver_missing = true, errors = PackedStringArray(["Overlay customization resolver cannot be loaded."])}
		return resolver.describe_for_model(family, manifest_sha256)
	return _value("custom|%s|%s|%s" % [aircraft_id, family, manifest_sha256], compute,
		_customization_inputs.bind(family, overlay))


static func _load_propulsion(path: String) -> Dictionary:
	var loaded: Dictionary = AircraftData.load_file(path)
	if not loaded.get("ok", false):
		return loaded
	return {ok = true, errors = PackedStringArray(), model = {propulsion = loaded.model.get("propulsion", {})}}


static func _value(key: String, compute: Callable, inputs: Callable) -> Dictionary:
	if enabled:
		var entry: Dictionary = _entries.get(key, {})
		if not entry.is_empty() and _current(entry.stamps):
			hits += 1
			return (entry.value as Dictionary).duplicate(true)
	misses += 1
	var started := int(Time.get_unix_time_from_system())
	var result: Dictionary = compute.call()
	if not enabled or not result.get("ok", false):
		return result
	var stamps := {}
	for path: String in inputs.call(result):
		var stamp := _stamp(path, started)
		if stamp.is_empty():
			return result # recently written or unreadable: verify it again next time
		stamps[path] = stamp
	if _entries.size() >= ENTRY_LIMIT:
		_entries.clear()
	_entries[key] = {stamps = stamps, value = result.duplicate(true)}
	return result


static func _current(stamps: Dictionary) -> bool:
	for path: String in stamps:
		if _stamp(path, -1) != stamps[path]:
			return false
	return true


## "" while a file may still be changing. `before` (unix seconds) is the start of the check;
## -1 compares an existing stamp. Directories are stamped by their sorted listing.
static func _stamp(path: String, before: int) -> String:
	var target := _filesystem_path(path)
	if target.is_empty():
		return ""
	if _is_packed():
		return "pack"
	if DirAccess.dir_exists_absolute(target):
		var directory := DirAccess.open(target)
		if directory == null:
			return ""
		var names := Array(directory.get_files()) + Array(directory.get_directories()).map(func(name: String) -> String: return name + "/")
		names.sort()
		return "dir:" + "|".join(names)
	if not FileAccess.file_exists(target):
		return "absent"
	var modified := FileAccess.get_modified_time(target)
	if modified <= 0 or before >= 0 and modified > before - STABLE_SEC:
		return ""
	return "%d:%d" % [FileAccess.get_size(target), modified]


## Registry authoring records are relative to the repository root; resources use res://.
## user:// is accepted for focused tests; presentation inputs never live there.
static func _filesystem_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return path
	if path.is_empty() or path.begins_with("/") or path.contains("\\") or path.contains(":") or path.contains(".."):
		return ""
	return ProjectSettings.globalize_path("res://").path_join("../" + path)


static func _is_packed() -> bool:
	if _packed < 0:
		_packed = 1 if FileAccess.file_exists("res://project.binary") or OS.has_feature("template") else 0
	return _packed == 1


static func _model_inputs(result: Dictionary, family: String) -> Array:
	var paths := [ModelRegistry.MANIFEST_ROOT + family + ".json", ModelRegistry.PACKAGE_PROOF_PATH]
	if ModelRegistry.OVERLAY_FAMILIES.has(family):
		paths.append_array([OVERLAY_MODEL_DIRECTORY, OVERLAY_MODEL_DIRECTORY + "/" + family + ".json"])
		var proof: Script = load(OVERLAY_PROOF) if ResourceLoader.exists(OVERLAY_PROOF) else null
		if proof != null and proof.has_method("source_paths"):
			paths.append_array(proof.source_paths(family))
		for registered: String in ModelRegistry.OVERLAY_FAMILIES:
			paths.append(ModelRegistry.MANIFEST_ROOT + registered + ".json")
	var manifest: Dictionary = result.get("manifest", {})
	_collect_paths(manifest, paths)
	var asset: Dictionary = manifest.get("asset", {})
	if asset.get("kind") == "imported_glb":
		paths.append(str(asset.get("path", "")) + ".import")
	return paths


static func _livery_inputs(_result: Dictionary, manifest: Dictionary, livery_id: String) -> Array:
	var paths := [ModelRegistry.PACKAGE_PROOF_PATH]
	for record: Variant in manifest.get("liveries", []):
		if record is Dictionary and record.get("id") == livery_id:
			paths.append_array([str(record.path), str(record.path) + ".import"])
	return paths


static func _customization_inputs(_result: Dictionary, family: String, overlay: bool) -> Array:
	var paths := [AircraftCustomization.REGISTRY_PATH, PresentationSources.PACKAGE_PATH]
	for path: String in PresentationSources.SOURCE_PATHS + PresentationSources.SOURCE_PATHS_V2 + PresentationSources.SOURCE_PATHS_V3:
		if not paths.has(path):
			paths.append(path)
	if overlay:
		paths.append_array([OVERLAY_CUSTOMIZATION_DIRECTORY, OVERLAY_CUSTOMIZATION_DIRECTORY + "/" + family + ".json"])
		# The overlay resolver describes its model again; that check reads the model inputs.
		var described: Dictionary = _entries.get("model|" + family, {})
		if described.is_empty():
			return [""] # unknown model inputs: never reuse
		paths.append_array(described.stamps.keys())
	return paths


static func _collect_paths(value: Variant, into: Array) -> void:
	if value is Dictionary:
		for key: Variant in value:
			var item: Variant = value[key]
			if str(key) == "path" and item is String:
				into.append(item)
			else:
				_collect_paths(item, into)
	elif value is Array:
		for item: Variant in value:
			_collect_paths(item, into)
