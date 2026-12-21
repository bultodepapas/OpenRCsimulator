## Source receipts for the offline cook, exporter and editable checkout.
## Hash raw inputs in native FileAccess code. Packaged players use the export stamp.
@tool
extends RefCounted

const DIRECTORIES := ["res://aircraft", "res://vehicles", "res://physics", "res://data/aircraft",
	"res://data/aircraft_models", "res://data/aircraft_model_overlays", "res://data/aircraft_customization_overlays",
	"res://data/airships", "res://data/vehicles", "res://data/ground_vehicle", "res://data/multirotors",
	"res://assets/aircraft", "res://assets/vehicle-paints", "res://assets/vehicles", "res://assets/multirotors",
	"res://assets/airships", "res://render/lighting", "res://render/rotor"]
const DERIVE := ["res://ui/home_scene.gd", "res://ui/home_presentation.gd", "res://ui/home_vehicle_preview.gd",
	"res://ui/home_preview_geometry.gd", "res://ui/home_preview_descriptor.gd",
	"res://render/projected_shadow.gd", "res://render/shadow.gd", "res://render/world/aircraft_lights.gd",
	"res://render/aircraft_detail.gd", "res://render/skin_quality.gd", "res://app_state/home_paints.gd",
	"res://render/vehicle_paint.gd", "res://render/airplane.gd", "res://data/vehicle_paints.json"]
const FILES := ["res://ui/home_native_texture_scene.gd", "res://spec.gd", "res://workshop/presentation.gd",
	"res://render/scene_detail.gd", "res://app_state/aircraft_catalog.gd",
	"res://app_state/vehicle_roster.gd", "res://data/aircraft_customization.json"]


## Bound the source bytes that a procedural timing can ask Home to verify.
static func startup_proofs(paths: PackedStringArray) -> Dictionary:
	var sources := {}
	var total := 0
	for path in paths:
		if sources.has(path): continue
		if not FileAccess.file_exists(path): return {}
		for input: String in [path, path + ".import"]:
			if input != path and not FileAccess.file_exists(input): continue
			var size := FileAccess.get_size(input)
			if size < 0: return {}
			total += size
			if total > 32 * 1024 * 1024: return {}
			var digest := FileAccess.get_sha256(input)
			if digest.length() != 64: return {}
			sources[input] = digest
	return sources

static func derive_digest() -> String:
	return _hash_files(DERIVE)


static func digest() -> String:
	var files: Array = FILES.duplicate()
	files.append_array(DERIVE)
	for path: String in DIRECTORIES:
		if DirAccess.dir_exists_absolute(path):
			_collect(path, files)
	# The main render directory also owns procedural paint and geometry helpers.
	for name in DirAccess.get_files_at("res://render"):
		if name.ends_with(".gd") or name.ends_with(".gdshader"):
			var path := "res://render/".path_join(name)
			if not files.has(path):
				files.append(path)
	return _hash_files(files)


static func _hash_files(files: Array) -> String:
	files = files.duplicate()
	files.sort()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	for path in files:
		var sha := FileAccess.get_sha256(path)
		if sha.length() != 64: return ""
		hash.update((path + "\n" + sha + "\n").to_utf8_buffer())
	return hash.finish().hex_encode()


static func _collect(path: String, files: Array) -> void:
	for file in DirAccess.get_files_at(path):
		if not file.begins_with(".") and file.get_extension() not in ["md", "txt", "uid"]:
			files.append(path.path_join(file))
	for child in DirAccess.get_directories_at(path):
		if not child.begins_with("."):
			_collect(path.path_join(child), files)
