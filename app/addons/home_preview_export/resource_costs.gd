## Stamp import-side admission estimates into the exported player. Source and
## package use the same estimator; unknown resources keep ordinary foreground loading.
@tool
extends RefCounted

const Costs := preload("res://ui/home_preview_costs.gd")
const ROOTS := ["res://assets/aircraft", "res://assets/airships", "res://assets/multirotors",
	"res://assets/vehicles"]


static func write_index(exporter: EditorExportPlugin) -> void:
	var paths := {}
	for root: String in ROOTS:
		_collect_scenes(root, paths)
	_collect_paints(JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicle_paints.json")), paths)
	var entries := {}
	for path: String in paths:
		var cost := Costs.estimate_source(path, {})
		if cost > 0:
			entries[path] = cost
	exporter.add_file(Costs.INDEX_PATH, JSON.stringify({version = Costs.VERSION, entries = entries}).to_utf8_buffer(), false)


static func _collect_scenes(dir: String, paths: Dictionary) -> void:
	for name in DirAccess.get_files_at(dir):
		if name.get_extension() in ["glb", "res"]:
			paths[dir.path_join(name)] = true
	for child in DirAccess.get_directories_at(dir):
		_collect_scenes(dir.path_join(child), paths)


static func _collect_paints(data: Variant, paths: Dictionary) -> void:
	if data is String:
		if data.begins_with("res://"):
			paths[data] = true
	elif data is Dictionary:
		_collect_paints(data.values(), paths)
	elif data is Array:
		for item: Variant in data:
			_collect_paints(item, paths)
