## LGT-11/12: every lamp takes its light from data/lighting/lamps.json, and one limit keeps the order of brightness.
extends SceneTree

const LampTable := preload("res://render/lighting/lamp_table.gd")
## Files that may create a local light outside the table, with the reason.
const EXEMPT := {
	"res://render/crash/shader_warmup.gd": "an invisible light that compiles shaders",
	"res://vehicles/ground/ground_effects.gd": "NightSkyFill is sky light for the truck, not a lamp (LGT-13 replaces it)",
	"res://explore/labs/engine_lab_effects.gd": "an exhibit with its own studio exposure",
}
const SKIPPED_FOLDERS := ["tests", "addons", ".godot"]
const EXPOSURES := [0.6, 2.0, 37.0, 1000.0, 6800.0, 90000.0]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run()
	print("lamp table: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL " + what)


func _run() -> void:
	var text := FileAccess.get_file_as_string(LampTable.PATH)
	var loaded := LampTable.parse(text)
	_check(loaded.errors.is_empty(), "the table is valid: %s" % str(loaded.errors))
	_check(loaded.lamps.size() == JSON.parse_string(text).lamps.size() and loaded.lamps.size() > 15, "every record loads")
	for id: String in loaded.lamps:
		_check(loaded.lamps[id].falloff == LampTable.INVERSE_SQUARE, "%s falls off with the square of the distance" % id)
	_limit(loaded.lamps)
	_invalid()
	_sources(loaded.lamps)


func _limit(lamps: Dictionary) -> void:
	var limited: Array = lamps.values().filter(func(lamp: LampTable.Lamp) -> bool: return lamp.pool_m > 0.0 and not is_nan(lamp.base))
	for exposure: float in EXPOSURES:
		var pools: Array[Vector2] = [] # (true, shown) exposed light on the surface that shows the pool
		for lamp: LampTable.Lamp in limited:
			var area := lamp.pool_m * lamp.pool_m
			pools.append(Vector2(lamp.base / area, lamp.energy(exposure) / area) * exposure)
		pools.sort()
		var ordered := true
		for i in range(1, pools.size()):
			ordered = ordered and (pools[i].y > pools[i - 1].y or is_equal_approx(pools[i].x, pools[i - 1].x))
		_check(ordered, "the brighter pool stays brighter at exposure %.1f" % exposure)
		_check(pools.all(func(pool: Vector2) -> bool: return pool.y > 0.0 and pool.y <= LampTable.POOL_LIMIT),
			"no pool outshines noon ground at exposure %.1f" % exposure)
	var stake: LampTable.Lamp = lamps.runway_stake
	_check(absf(stake.energy_of(5.0, 0.6) / 0.00005 - 1.0) < 0.001, "by day a small lamp keeps its real light")
	_check(is_equal_approx(stake.energy_of(5.0, 37.0, 0.5), stake.energy_of(2.5, 37.0)), "gain scales the lamp before the limit")
	_check(stake.energy_of(0.0, 37.0) == 0.0 and stake.energy_of(-1.0, 37.0) == 0.0, "an unlit lamp gives nothing")
	_check(lamps.truck_head.energy(90000.0) == lamps.truck_head.base, "a lamp without a limit keeps its light")
	var spot := SpotLight3D.new()
	var omni := OmniLight3D.new()
	stake.apply_falloff(spot)
	stake.apply_falloff(omni)
	_check(spot.spot_attenuation == 2.0 and omni.omni_attenuation == 2.0 and spot.get_meta("lamp") == "runway_stake", "the falloff and name reach both kinds of light")
	spot.free()
	omni.free()


func _invalid() -> void:
	var good := {"intensity": {"value": 5.0, "unit": "cd", "kind": "estimated", "source": "x"},
		"pool_distance": {"value": 1.0, "unit": "m", "kind": "estimated", "source": "x"}}
	_check(_errors(good) == 0, "a complete record is accepted")
	for change: Array in [["intensity", {"value": 5.0, "unit": "lm", "kind": "estimated", "source": "x"}],
			["intensity", {"value": -5.0, "unit": "cd", "kind": "estimated", "source": "x"}],
			["intensity", {"value": 5.0, "unit": "cd", "kind": "guess", "source": "x"}],
			["intensity", {"value": 5.0, "unit": "cd", "kind": "estimated", "source": ""}],
			["intensity", null], ["pool_distance", null], ["falloff", 1.0], ["intensity_from", "caller"]]:
		var record := good.duplicate()
		if change[1] == null:
			record.erase(change[0])
		else:
			record[change[0]] = change[1]
		_check(_errors(record) > 0, "a record with a wrong %s is rejected (%s)" % [change[0], str(change[1])])
	_check(LampTable.parse("[]").errors.size() == 1, "another file format is rejected")


static func _errors(record: Dictionary) -> int:
	return LampTable.parse(JSON.stringify({"format": LampTable.FORMAT, "lamps": {"x": record}})).errors.size()


## Every created light needs an apply_falloff() call in the same file, and every name in the code must exist.
func _sources(lamps: Dictionary) -> void:
	var create := RegEx.create_from_string("\\b(Omni|Spot)Light3D\\.new\\(")
	var register := RegEx.create_from_string("\\.apply_falloff\\(")
	var named := RegEx.create_from_string("LampTable\\.lamp\\(\"([a-z_]+)\"")
	var used := {}
	var seen := 0
	for path in _scripts("res://"):
		var source := FileAccess.get_file_as_string(path)
		for found in named.search_all(source):
			used[found.get_string(1)] = true
			_check(lamps.has(found.get_string(1)), "%s names a lamp in the table (%s)" % [path, found.get_string(1)])
		var made := create.search_all(source).size()
		if made == 0:
			continue
		seen += 1
		_check(EXEMPT.has(path) or register.search_all(source).size() > 0,
			"%s creates a lamp, so it takes its light from data/lighting/lamps.json (docs/LIGHTING.md)" % path)
	_check(seen > 12, "the source scan found the lamp owners (%d)" % seen)
	for path: String in EXEMPT:
		_check(create.search(FileAccess.get_file_as_string(path)) != null, "%s still needs its exemption" % path)
	var idle := lamps.keys().filter(func(id: String) -> bool: return not used.has(id) and id not in ["windsock_flood", "field_flood"])
	_check(idle.is_empty(), "every lamp in the table is used: %s" % str(idle))


static func _scripts(folder: String) -> Array[String]:
	var out: Array[String] = []
	for name in DirAccess.get_directories_at(folder):
		if name not in SKIPPED_FOLDERS:
			out.append_array(_scripts(folder.path_join(name)))
	for name in DirAccess.get_files_at(folder):
		if name.ends_with(".gd"):
			out.append(folder.path_join(name))
	return out
