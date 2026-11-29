## Shared, immutable recording metadata. Audio streams load only when selected.
extends RefCounted

const ROOT := "res://assets/audio/field-recordings/"
static var _catalog: Array = []
static var _loaded := false

static func rows() -> Array:
	if not _loaded:
		_loaded = true
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "catalog.json"))
		if data is Dictionary and data.get("assets") is Array:
			_catalog = data.assets
	return _catalog
