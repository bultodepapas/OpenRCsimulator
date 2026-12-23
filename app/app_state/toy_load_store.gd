## TPD-14b. Toy parachute loads by airplane or saved build, in one small file of their own. Saved builds, profiles and
## preferences never mention a load, so no version of the app can damage them because of it.
## Every change rereads the file, replaces it whole and leaves the previous bytes in `.bak`. A newer file is never
## written: loads then last for the session. A damaged file moves aside, unchanged, before the first new write.
extends RefCounted

const Loadout := preload("res://accessories/parachute/toy_parachute_loadout.gd")
const BadBackup := preload("res://app_state/bad_settings_backup.gd")
const DEFAULT_PATH := "user://toy_loads.json"
const FORMAT := "openrc-toy-loads"
const VERSION := 1
const MAX_BYTES := 1024 * 1024
const BACKUP_SUFFIX := ".bak"
const TEMPORARY_SUFFIX := ".tmp"

## "" keeps loads in memory only.
var path := ""
## "ok", "damaged" or "newer": what the last read found.
var state := "ok"
var _loads := {}
var _draft := {}
var _unsaved := false # a failed write keeps the session's loads instead of rereading older ones


func _init(file_path := "") -> void:
	path = file_path
	_read()


static func aircraft_key(id: String) -> String:
	return "aircraft:" + id


static func build_key(id: String) -> String:
	return "build:" + id


func toys(key: String) -> Dictionary:
	return (_loads.get(key, {}) as Dictionary).duplicate(true)


## Saves a load, or forgets it when {}. Nothing is written when nothing changes.
func put(key: String, load_value: Dictionary) -> Error:
	if key.is_empty() or not (load_value.is_empty() or Loadout.valid(load_value)):
		return ERR_INVALID_PARAMETER
	_reread()
	if toys(key) == load_value:
		return OK
	if load_value.is_empty():
		_loads.erase(key)
	else:
		_loads[key] = load_value.duplicate(true)
	return _write()


## The load of the Workshop's recovery draft. `digest` ties it to that exact draft.
func draft(digest: String) -> Dictionary:
	return (_draft.toys as Dictionary).duplicate(true) if _draft.get("digest", "") == digest else {}


func put_draft(digest: String, load_value: Dictionary) -> Error:
	if not (load_value.is_empty() or Loadout.valid(load_value)):
		return ERR_INVALID_PARAMETER
	_reread()
	var next := {} if load_value.is_empty() else {digest = digest, toys = load_value.duplicate(true)}
	if next == _draft:
		return OK
	_draft = next
	return _write()


func _reread() -> void:
	if not _unsaved and state != "newer":
		_read()


func _read() -> void:
	_loads = {}
	_draft = {}
	state = "ok"
	if path.is_empty():
		_unsaved = true
		return
	var source := path
	if not FileAccess.file_exists(path):
		# Windows can remove the old file and stop before the new one takes its name.
		source = path + BACKUP_SUFFIX
		if not FileAccess.file_exists(path + TEMPORARY_SUFFIX) or not FileAccess.file_exists(source):
			return
	var file := FileAccess.open(source, FileAccess.READ)
	var parser := JSON.new()
	if file == null or file.get_length() > MAX_BYTES or parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
		state = "damaged"
		return
	var data: Dictionary = parser.data
	var version: Variant = data.get("version")
	if data.get("format") == FORMAT and version is float and version > VERSION:
		state = "newer"
		return
	if data.get("format") != FORMAT or version != VERSION or not data.get("loads") is Dictionary:
		state = "damaged"
		return
	var loads := {}
	for key: String in data.loads:
		loads[key] = _decoded(data.loads[key])
		if not Loadout.valid(loads[key]):
			state = "damaged"
			return
	var saved: Variant = data.get("draft", {})
	if not saved is Dictionary or not (saved.is_empty() or (saved.get("digest") is String and Loadout.valid(_decoded(saved.get("toys"))))):
		state = "damaged"
		return
	_loads = loads
	_draft = {} if saved.is_empty() else {digest = saved.digest, toys = _decoded(saved.toys)}


## JSON has only floats, and the load schema wants a whole number of toys.
static func _decoded(value: Variant) -> Variant:
	if value is Dictionary and value.get("count") is float and value.count == floorf(value.count):
		value = value.duplicate(true)
		value.count = int(value.count)
	return value


func _write() -> Error:
	if path.is_empty():
		return OK
	_unsaved = true
	if state == "newer":
		return ERR_FILE_NO_PERMISSION
	if state == "damaged":
		var kept: Dictionary = BadBackup.preserve(path)
		if kept.error != OK:
			return kept.error
		state = "ok"
	var record := {format = FORMAT, version = VERSION, loads = _loads}
	if not _draft.is_empty():
		record.draft = _draft
	var bytes := (JSON.stringify(record, "\t", true) + "\n").to_utf8_buffer()
	var temporary := path + TEMPORARY_SUFFIX
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_buffer(bytes)
	file.close()
	var error := OK if stored and FileAccess.get_file_as_bytes(temporary) == bytes else ERR_FILE_CANT_WRITE
	if error == OK and FileAccess.file_exists(path):
		error = DirAccess.copy_absolute(path, path + BACKUP_SUFFIX)
	if error == OK:
		error = DirAccess.rename_absolute(temporary, path)
	_unsaved = error != OK
	return error
