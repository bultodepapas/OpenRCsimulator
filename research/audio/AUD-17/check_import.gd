## Run in a clean audition project with the authoring bank at res://library/.
extends SceneTree

func _initialize() -> void:
	var base := "res://library/"
	var catalog: Variant = JSON.parse_string(FileAccess.get_file_as_string(base + "catalog.json"))
	if not catalog is Dictionary or not catalog.get("assets") is Array or catalog.assets.is_empty():
		push_error("Missing field recording catalog")
		quit(1)
		return
	var loaded := 0
	for row: Dictionary in catalog.assets:
		var path: String = base + str(row.file)
		var stream := ResourceLoader.load(path) as AudioStream
		if stream == null or absf(stream.get_length() - float(row.duration_s)) > 0.15:
			push_error("Missing or truncated field recording: " + path)
			quit(1)
			return
		loaded += 1
	print("Field recording import verified: %d streams" % loaded)
	quit(0)
