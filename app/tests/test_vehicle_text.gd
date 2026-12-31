## Every text a player reads about a vehicle exists in the eight translated languages: the summary, status and note of
## each selectable vehicle, its variant and exploration labels, and what the vehicle scenes pass to tr().
## `name` and `short_name` are proper names and stay as they are.
## Run: godot --headless --path . --script res://tests/test_vehicle_text.gd
extends SceneTree

const Roster := preload("res://app_state/vehicle_roster.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Languages := preload("res://i18n/languages.gd")
const SCENES := "res://vehicles"

var _failures := 0


func _initialize() -> void:
	var wanted := {} # text -> where it is used
	for id: String in _selectable():
		var entry: Dictionary = Catalog.entry(id) if Catalog.has(id) else Roster.entry(id)
		for field: String in ["summary", "status", "status_note"]:
			if str(entry.get(field, "")).is_empty():
				_fail("%s has no %s" % [id, field])
			else:
				# Home shows the status word capitalized.
				var shown := str(entry[field]).capitalize() if field == "status" else str(entry[field])
				wanted[shown] = "%s %s" % [id, field]
		if entry.has("variant_label"):
			wanted[str(entry.variant_label)] = id + " variant_label"
		for source: Dictionary in entry.get("exploration", []):
			wanted[str(source.label)] = id + " exploration label"
	for text: String in ["The speedboat requires the Club lake.", "The floatplane requires the Club lake.",
			"Speedboat activity could not be loaded", "Floatplane activity could not be loaded",
			"Glider activity could not be loaded", "FPV quad activity could not be loaded"]:
		wanted[text] = "launch error"
	var catalogued := wanted.size()
	_scan(SCENES, wanted)
	if catalogued < 60 or wanted.size() < catalogued + 100:
		_fail("too few texts found (%d, %d): the test no longer reads its sources" % [catalogued, wanted.size()])
	var languages := 0
	for code: String in Languages.NAMES:
		if code == "en":
			continue
		languages += 1
		var catalog := TranslationServer.get_translation_object(code)
		if catalog == null or catalog.locale != code:
			_fail("no catalog for " + code)
			continue
		for text: String in wanted:
			if str(catalog.get_message(text)).is_empty():
				_fail("%s: untranslated %s: %s" % [code, wanted[text], text])
	if languages != 8:
		_fail("expected eight translated languages, found %d" % languages)
	print("%d vehicle texts in %d languages, %d failed" % [wanted.size(), languages, _failures])
	quit(1 if _failures > 0 else 0)


func _fail(message: String) -> void:
	_failures += 1
	printerr("FAIL ", message)


## The Home list, and the shapes reached through Variants.
func _selectable() -> PackedStringArray:
	var out := Roster.ids()
	for id: String in Catalog.player_ids():
		for variant: String in Catalog.variants(id):
			if variant not in out:
				out.append(variant)
	return out


func _scan(folder: String, wanted: Dictionary) -> void:
	var call := RegEx.create_from_string("\\btr\\(\"((?:[^\"\\\\]|\\\\.)*)\"")
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			for found: RegExMatch in call.search_all(FileAccess.get_file_as_string(folder.path_join(file))):
				wanted[found.get_string(1).c_unescape()] = file
	for child: String in DirAccess.get_directories_at(folder):
		_scan(folder.path_join(child), wanted)
