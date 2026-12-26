## The pilot's battery box: a few charged flight packs shared by every aircraft that flies a finite pack. Flying drains
## a pack, a restart or crash continues with what is left, and an empty pack needs real time on the charger.
## It keeps charge fractions and charger times only; the pack physics stays in the session. Callers pass the clock
## (Unix seconds) so tests never wait. One small file of its own; "" keeps the box in memory.
extends RefCounted

const BadBackup := preload("res://app_state/bad_settings_backup.gd")
const DEFAULT_PATH := "user://battery_box.json"
const FORMAT := "openrc-battery-box"
const VERSION := 1
const MAX_BYTES := 64 * 1024
const TEMPORARY_SUFFIX := ".tmp"
const DEFAULT_PACKS := 3
const MAX_PACKS := 12
const DEFAULT_CHARGE_MINUTES := 45.0
const MAX_CHARGE_MINUTES := 24.0 * 60.0
## A pack below this goes on the charger instead of into the next flight. It also keeps every start above the
## voltage where a speed controller could miscount the cells.
const USABLE_FRACTION := 0.25

var path := ""
var charge_minutes := DEFAULT_CHARGE_MINUTES
## {charge = 0..1, ready_at = Unix seconds on the charger, 0 when off it}
var packs: Array[Dictionary] = []
## The pack in the aircraft, or -1.
var current := -1
## False for a file written by a newer version: the box then lasts for this session only.
var writable := true


func _init(file_path := "", now := NAN) -> void:
	path = file_path
	_fill(DEFAULT_PACKS)
	_read()
	refresh(now if is_finite(now) else Time.get_unix_time_from_system())


## Takes finished packs off the charger and puts loose empty ones on it.
func refresh(now: float) -> void:
	var charge_s := charge_minutes * 60.0
	for index: int in packs.size():
		var pack := packs[index]
		if pack.ready_at > 0.0:
			# A clock set back never makes a pack wait longer than one full charge.
			pack.ready_at = minf(pack.ready_at, now + charge_s)
			if now >= pack.ready_at:
				pack.charge = 1.0
				pack.ready_at = 0.0
		elif index != current and pack.charge < USABLE_FRACTION:
			pack.ready_at = now + charge_s


func ready_count(now: float) -> int:
	refresh(now)
	return packs.filter(_usable).size()


## Whole minutes until the next pack is charged, at least 1; 0 when one is ready now.
func minutes_to_next(now: float) -> int:
	if ready_count(now) > 0:
		return 0
	var soonest := INF
	for pack: Dictionary in packs:
		if pack.ready_at > 0.0:
			soonest = minf(soonest, pack.ready_at - now)
	return maxi(1, ceili((soonest if is_finite(soonest) else charge_minutes * 60.0) / 60.0))


## The pack for the next start: the one already in the aircraft while it is usable, else the emptiest usable one, so
## a started pack is finished before a fresh one. {ok, index, charge}; ok = false when every pack is charging.
## Changes no pack: a start can still be refused after this, and take() connects the pack once it is not.
func choose(now: float) -> Dictionary:
	refresh(now)
	var index := current if current >= 0 and _usable(packs[current]) else -1
	if index < 0:
		for candidate: int in packs.size():
			if _usable(packs[candidate]) and (index < 0 or packs[candidate].charge < packs[index].charge):
				index = candidate
	return {ok = false} if index < 0 else {ok = true, index = index, charge = packs[index].charge}


## The chosen pack flies: it replaces the one in the aircraft, which goes on the charger when it is empty.
func take(index: int, now: float) -> void:
	current = index
	refresh(now)
	save()


## The charge left in the aircraft's pack. It only ever falls: a rewound flight does not refill a pack.
func record(charge: float) -> void:
	if current >= 0 and is_finite(charge):
		packs[current].charge = clampf(minf(charge, packs[current].charge), 0.0, 1.0)


## The flight is over: the pack comes out, and an empty one goes on the charger.
func finish(now: float) -> void:
	if current < 0:
		return
	current = -1
	refresh(now)
	save()


func save() -> Error:
	if path.is_empty():
		return OK
	if not writable:
		return ERR_FILE_NO_PERMISSION
	var record_data := {format = FORMAT, version = VERSION, charge_minutes = charge_minutes, packs = packs}
	var temporary := path + TEMPORARY_SUFFIX
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_string(JSON.stringify(record_data, "\t", true) + "\n")
	file.close()
	return DirAccess.rename_absolute(temporary, path) if stored else ERR_FILE_CANT_WRITE


static func _usable(pack: Dictionary) -> bool:
	return pack.ready_at == 0.0 and pack.charge >= USABLE_FRACTION


func _fill(count: int) -> void:
	packs.clear()
	for _index: int in count:
		packs.append({charge = 1.0, ready_at = 0.0})


func _read() -> void:
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		writable = false
		return
	var parser := JSON.new()
	var parsed: bool = file.get_length() <= MAX_BYTES and parser.parse(file.get_as_text()) == OK
	file.close()
	var data: Dictionary = parser.data if parsed and parser.data is Dictionary else {}
	var version: Variant = data.get("version")
	if data.get("format") == FORMAT and version is float and version > VERSION:
		writable = false
		return
	var loaded: Array[Dictionary] = []
	var valid: bool = data.get("format") == FORMAT and version == VERSION and data.get("packs") is Array \
		and _within(data.get("charge_minutes"), 0.0, MAX_CHARGE_MINUTES)
	if valid:
		for pack: Variant in data.packs:
			valid = valid and pack is Dictionary and _within(pack.get("charge"), 0.0, 1.0) \
				and _within(pack.get("ready_at"), 0.0, 1.0e12)
			if valid:
				loaded.append({charge = float(pack.charge), ready_at = float(pack.ready_at)})
	if not valid or loaded.is_empty() or loaded.size() > MAX_PACKS:
		writable = BadBackup.preserve(path).error == OK # keep the damaged file aside and start with a full box
		return
	charge_minutes = float(data.charge_minutes)
	packs = loaded


static func _within(value: Variant, low: float, high: float) -> bool:
	return value is float and is_finite(value) and value >= low and value <= high
