## Source-side receipt used by the offline geometry cook and exporter only.
## Hash raw inputs in native FileAccess code; no source files are read by the player.
@tool
extends RefCounted

const DIRECTORIES := ["res://aircraft", "res://vehicles", "res://physics", "res://data/aircraft",
	"res://data/aircraft_models", "res://data/aircraft_model_overlays", "res://data/aircraft_customization_overlays",
	"res://data/airships", "res://data/vehicles", "res://data/ground_vehicle", "res://data/multirotors",
	"res://assets/aircraft", "res://assets/vehicle-paints", "res://assets/vehicles", "res://assets/multirotors",
	"res://assets/airships", "res://render/lighting", "res://render/rotor"]
const DERIVE := ["res://ui/home_scene.gd", "res://ui/home_presentation.gd", "res://ui/home_vehicle_preview.gd",
	"res://ui/home_preview_geometry.gd", "res://ui/home_preview_descriptor.gd",
	"res://render/projected_shadow.gd", "res://render/shadow.gd", "res://render/world/aircraft_lights.gd"]
const FILES := ["res://render/airplane.gd", "res://ui/home_native_texture_scene.gd", "res://spec.gd", "res://workshop/presentation.gd",
	"res://render/scene_detail.gd", "res://render/vehicle_paint.gd", "res://app_state/aircraft_catalog.gd",
	"res://app_state/vehicle_roster.gd", "res://data/aircraft_customization.json", "res://data/vehicle_paints.json"]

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
