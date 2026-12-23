## TPD-14b. The toy loads' own file: what it keeps, what it refuses to touch, and the choices Home and the Workshop share.
## Run: godot --headless --path app --script res://tests/test_toy_load_store.gd
extends SceneTree

const Store := preload("res://app_state/toy_load_store.gd")
const Choices := preload("res://ui/toy_load_choices.gd")
const STIK := "jensen-das-ugly-stik-60"

var _checks := 0
var _failures := 0
var _folder := "user://test_toy_load_store_%d" % Time.get_ticks_usec()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(_folder)
	_saving()
	_damage()
	_drafts()
	_choices()
	_airplanes()
	for file: String in DirAccess.get_files_at(_folder):
		DirAccess.remove_absolute(_folder.path_join(file))
	DirAccess.remove_absolute(_folder)
	print("Toy load store: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _saving() -> void:
	var path := _folder.path_join("loads.json")
	var store := Store.new(path)
	var key := Store.aircraft_key(STIK)
	_check("no file means no load", store.toys(key).is_empty() and store.state == "ok" and not FileAccess.file_exists(path))
	_check("forgetting nothing writes nothing", store.put(key, {}) == OK and not FileAccess.file_exists(path))
	var bright := Choices.default_load()
	_check("a load is saved", store.put(key, bright) == OK and Store.new(path).toys(key) == bright, Store.new(path).toys(key))
	_check("only this file was made", Array(DirAccess.get_files_at(_folder)) == ["loads.json"], DirAccess.get_files_at(_folder))
	var custom := Choices.with_option(Choices.with_option(Choices.with_palette(bright, "candy"), "lights", "off"), "realism", true)
	var other := Store.new(path)
	_check("a second build has its own", other.put(Store.build_key("a"), custom) == OK
		and Store.new(path).toys(Store.build_key("a")) == custom and Store.new(path).toys(key) == bright)
	_check("a change rereads what another writer saved", store.put(key, custom) == OK
		and Store.new(path).toys(Store.build_key("a")) == custom)
	_check("the previous bytes stay in the backup", Store.new(path + ".bak").toys(key) == bright)
	var modified := FileAccess.get_file_as_bytes(path + ".bak")
	_check("an equal load is not written again", store.put(key, custom) == OK and FileAccess.get_file_as_bytes(path + ".bak") == modified)
	var taken := store.toys(key)
	taken.slots[0].primary = "000000"
	_check("callers get a copy", store.toys(key) == custom)
	for invalid: Dictionary in [{count = Choices.MAX_TOYS + 1, batch = false}, {count = 2}, {count = 1, batch = false, extra = 1}]:
		_check("an invalid load is refused", store.put(key, invalid) == ERR_INVALID_PARAMETER and store.toys(key) == custom)
	_check("a removed load leaves the file", store.put(key, {}) == OK and Store.new(path).toys(key).is_empty()
		and not FileAccess.get_file_as_string(path).contains(key))
	# Windows removes the old file before the rename; stop between the two.
	DirAccess.copy_absolute(path, path + ".bak")
	DirAccess.rename_absolute(path, path + ".tmp")
	_check("an interrupted replacement reads the backup", Store.new(path).toys(Store.build_key("a")) == custom)
	var memory := Store.new()
	_check("without a path the load lasts for the session", memory.put(key, bright) == OK and memory.toys(key) == bright)


func _damage() -> void:
	var key := Store.aircraft_key(STIK)
	var bright := Choices.default_load()
	var count := 0
	for text: String in ["", "{", "[]", '{"format":"other","version":1,"loads":{}}', '{"format":"openrc-toy-loads","version":1,"loads":[]}',
			'{"format":"openrc-toy-loads","version":1,"loads":{"aircraft:x":{"count":99,"batch":false}}}',
			'{"format":"openrc-toy-loads","version":1,"loads":{},"draft":{"digest":3}}']:
		count += 1
		var path := _folder.path_join("damaged%d.json" % count)
		_write(path, text)
		var store := Store.new(path)
		_check("a damaged file starts empty and stays", store.state == "damaged" and store.toys(key).is_empty()
			and FileAccess.get_file_as_string(path) == text, text)
		_check("the next load works", store.put(key, bright) == OK and Store.new(path).toys(key) == bright, text)
		var kept := false
		for file: String in DirAccess.get_files_at(_folder):
			kept = kept or (file.begins_with("damaged%d.json" % count) and file != "damaged%d.json" % count
				and FileAccess.get_file_as_string(_folder.path_join(file)) == text)
		_check("and the damaged bytes are kept beside it", kept, text)
	var newer := _folder.path_join("newer.json")
	var words := '{"format":"openrc-toy-loads","version":2,"anything":[1]}'
	_write(newer, words)
	var session := Store.new(newer)
	_check("a newer file starts empty", session.state == "newer" and session.toys(key).is_empty())
	_check("its loads last for the session", session.put(key, bright) != OK and session.toys(key) == bright)
	session.put(Store.build_key("b"), bright)
	session.put_draft("d", bright)
	_check("a newer file is never written", FileAccess.get_file_as_string(newer) == words and session.toys(key) == bright
		and not FileAccess.file_exists(newer + ".bak") and not FileAccess.file_exists(newer + ".tmp"))


func _drafts() -> void:
	var path := _folder.path_join("drafts.json")
	var store := Store.new(path)
	var bright := Choices.default_load()
	_check("a draft load belongs to one draft", store.put_draft("one", bright) == OK and Store.new(path).draft("one") == bright
		and Store.new(path).draft("two").is_empty() and Store.new(path).draft("").is_empty())
	_check("clearing it", store.put_draft("", {}) == OK and Store.new(path).draft("one").is_empty())


func _choices() -> void:
	var toys := Choices.default_load()
	_check("three medium toys, one bright colour each", toys == {count = 3, batch = false, slots = toys.slots}
		and Choices.Loadout.valid(toys) and Choices.size_of(toys) == "medium" and Choices.palette_of(toys) == "bright")
	for id: String in Choices.PALETTES:
		var dressed := Choices.with_count(Choices.with_palette(toys, id), Choices.MAX_TOYS)
		_check("every new toy follows " + id, Choices.Loadout.valid(dressed) and Choices.palette_of(dressed) == id
			and Choices.palette_of(Choices.with_count(dressed, 1)) == id)
	var mixed := Choices.with_size(toys, "large")
	mixed.slots[1]["size"] = "small"
	mixed.slots[1].primary = "123456"
	_check("toys set one by one read as custom", Choices.size_of(mixed) == "" and Choices.palette_of(mixed) == "")
	_check("a new toy keeps the others", Choices.with_count(mixed, 4).slots.slice(0, 3) == mixed.slots)
	_check("options never change their argument", toys == Choices.default_load())
	_check("one toy has nothing to release together", not Choices.with_count(Choices.with_option(toys, "batch", true), 1).batch)
	_check("defaults are left out, so equal choices are equal", Choices.with_option(Choices.with_option(toys, "realism", true), "realism", false) == toys
		and Choices.with_option(Choices.with_option(toys, "lights", "on"), "lights", "auto") == toys)
	var blue := Choices.with_option(Choices.with_option(toys, "beacon", "blue"), "blink", "double")
	_check("the beacon stays with the load", Choices.Loadout.valid(blue) and Choices.with_count(Choices.with_size(blue, "tiny"), 9).beacon == "blue"
		and Choices.with_palette(blue, "candy").blink == "double" and Choices.Loadout.recipes(blue)[2].beacon == [Color("2868ff")]
		and Choices.Loadout.recipes(Choices.with_option(blue, "lights", "off"))[0].beacon.is_empty())
	for key: String in Choices.Loadout.SHARED:
		var labels: Dictionary = {"lights": Choices.LIGHT_LABELS, "beacon": Choices.BEACON_LABELS, "blink": Choices.BLINK_LABELS}[key]
		_check("every %s choice has a name" % key, labels.keys() == Choices.Loadout.SHARED[key])
	_check("grams grow with each toy", Choices.grams(Choices.with_count(toys, 4)) > Choices.grams(toys), Choices.grams(toys))


func _airplanes() -> void:
	var fitted := 0
	for id: String in Choices.Catalog.ids():
		var reason := Choices.refusal(id)
		_check(id + " has a seat or a reason", reason.is_empty() == not Choices.Mount.resolve(id).is_empty())
		if reason.is_empty() and Choices.Catalog.is_player_selectable(id):
			fitted += 1
			var share: float = load("res://accessories/parachute/toy_drop.gd").load_share(Choices.with_count(Choices.default_load(), 4), Choices.airplane_kg(id))
			_check(id + " mass is known", Choices.airplane_kg(id) > 0.5, Choices.airplane_kg(id))
			_check(id + " refuses Realism above the limit only", Choices.too_heavy(Choices.with_count(Choices.default_load(), 4),
				Choices.airplane_kg(id)) == (share > 0.15), share)
	_check("airplanes that carry the pod", fitted >= 7, fitted)
	_check("a 1 kg airplane is too light", Choices.too_heavy(Choices.default_load(), 1.0))
	_check("reasons", Choices.refusal("extra-300-electric").contains("clearance") and Choices.refusal("guaro3d-twin-porter").contains("clearance")
		and Choices.refusal("moonrunner-x99").contains("belly") and Choices.refusal("import:x").contains("Imported")
		and Choices.refusal(STIK, 0.5).contains("size"))
