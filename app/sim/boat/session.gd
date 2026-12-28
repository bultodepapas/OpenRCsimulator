## One accepted Simulation tick per pilot sample. All recordings are local to this run.
extends Node

const Simulation := preload("res://sim/simulation.gd")
const Boat := preload("res://physics/boat/model.gd")
const Impact := Boat.Impact
const LakeLoader := preload("res://data/lake_loader.gd")
const Course := preload("res://sim/boat/course.gd")
const EXTENSION := "res://native/boat/boat.gdextension"
const SLOW_LEAD_TICKS := 216
const MAX_TICKS := 240 * 60 * 30

var sim := Simulation.new()
var lake: Dictionary
var native: RefCounted
var prepared := false
var paused := false
var armed := false
var error := ""
var course: Course
var tape := PackedFloat64Array()
var _source_lake: Dictionary
var _conditions := {}
var _start: Dictionary
var _trials := {}
var _initial_charge := 1.0
var _live_charge := 1.0
var _initial_damage := PackedFloat64Array()
var _live_damage := PackedFloat64Array()
var _right_start := PackedFloat64Array()
var _impact_at := 0
var _slow := false
var replaying := false
var best_seconds := {}
var returned := false
var _departed := false
var _dwell := 0


func _init() -> void:
	sim.name = "Simulation"
	sim.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(sim)


## Development builds only. A stale native hull must not silently change the reference law.
static func native_current() -> bool:
	var path := "res://native/boat/source.json"
	if not OS.has_feature("editor") or not FileAccess.file_exists(path):
		return false
	var hashes: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var suffix: String = {"Linux": "so", "Windows": "dll", "macOS": "dylib"}.get(OS.get_name(), "")
	var library := "app/native/boat/openrc_boat.%s.%s" % [Engine.get_architecture_name(), suffix]
	if typeof(hashes) != TYPE_DICTIONARY or suffix.is_empty():
		return false
	var root := ProjectSettings.globalize_path("res://").path_join("..")
	for file: String in ["research/rc-speedboat/boat.cpp", "research/rc-speedboat/build.py",
			"app/physics/boat/model.gd", "app/physics/boat/impact.gd", "app/data/boats/sport_460.gd", "app/native/boat/boat.gdextension", library]:
		var full := root.path_join(file).simplify_path()
		if not FileAccess.file_exists(full) or hashes.get(file, "") != FileAccess.get_sha256(full):
			return false
	return true


func prepare(waves := false, prefer_native := true) -> bool:
	var loaded := LakeLoader.load_from()
	if not loaded.ok:
		error = "; ".join(loaded.errors)
		return false
	_source_lake = loaded.lake
	_conditions.clear()
	native = null
	if prefer_native and OS.get_environment("OPENRC_BOAT_REFERENCE") != "1" and native_current():
		if not ClassDB.class_exists(&"OpenRCBoatHull") and FileAccess.file_exists(EXTENSION):
			GDExtensionManager.load_extension(EXTENSION)
		if ClassDB.class_exists(&"OpenRCBoatHull"):
			native = ClassDB.instantiate(&"OpenRCBoatHull")
	return select_water(waves)


## K switches only the surface, never the backend or the checked lake file.
## Keep at most two sets of immutable launch data for this prepared session.
func select_water(waves: bool) -> bool:
	if _source_lake.is_empty():
		return false
	if not _conditions.has(waves):
		var water := _source_lake.duplicate(true)
		if not waves:
			water.waves = []
			water.identity = LakeLoader.identity(water)
		var evaluator := Callable(native, "hull_loads") if native != null else Callable()
		var built := Boat.build(water, evaluator)
		if not built.ok:
			error = built.get("message", "Boat model refused")
			return false
		Course.install_practice(built.model)
		_conditions[waves] = {lake = water, start = built, trials = {}}
	var selected: Dictionary = _conditions[waves]
	lake = selected.lake
	_start = selected.start
	_trials = selected.trials
	sim.mass = _start.mass
	sim.inertia = _start.inertia
	return launch()


func launch(trial := false, fresh_pack := true, replay := false, slalom := false,
		right_start := PackedFloat64Array()) -> bool:
	if _start.is_empty() or not _start.ok:
		return false
	if trial and not _trials.has(slalom):
		var built := Boat.build(lake, Callable(native, "hull_loads") if native != null else Callable())
		if not built.ok:
			return false
		_trials[slalom] = built.model
		Course.install(built.model, slalom)
	if not sim.set_model(_trials[slalom] if trial else _start.model):
		return false
	if not replay:
		# Retrieval during playback must not refund the spent part of the pack.
		_initial_charge = _start.continuous[2] if fresh_pack else (_live_charge if replaying else sim.continuous[2])
		_initial_damage = PackedFloat64Array() if fresh_pack else (
				_live_damage if replaying else sim.aux.slice(Impact.HULL, Impact.AT))
		_right_start = right_start.duplicate()
		_impact_at = 0
		_slow = false
		tape.clear()
	_departed = false
	_dwell = 0
	returned = false
	replaying = replay
	armed = false
	course = Course.new(slalom) if trial else null
	var body: PackedFloat64Array = _start.body.duplicate()
	if trial:
		body[0] = 110.0 if slalom else 102.0
		body[1] = 95.0 if slalom else 119.0
		body[2] += Boat.Lake.water_height_down(lake, body[0], body[1]) - Boat.Lake.water_height_down(lake, 90.0, 125.0)
	sim.inputs = PackedFloat64Array([0.0, 0.0])
	sim.continuous = _start.continuous.duplicate()
	sim.continuous[2] = _initial_charge
	sim.modes = _start.modes.duplicate()
	sim.aux = _start.aux.duplicate()
	if trial:
		sim.modes.append_array(PackedInt64Array([0, 0, 0]))
	for i in _initial_damage.size():
		sim.aux[Impact.HULL + i] = _initial_damage[i]
	if not _right_start.is_empty():
		body = _right_start.duplicate()
		sim.modes[0] = Impact.RIGHTING
		for i in 3:
			body[3 + i] = 0.0
			body[10 + i] = 0.0

	prepared = sim.reset(body)
	error = sim.fault_reason
	set_pause(not prepared)
	return prepared


func can_right() -> bool:
	return prepared and not replaying and sim.modes[0] == Impact.ROLL \
			and Boat.Lake.shore_distance_validated(lake, sim.state[0], sim.state[1]) >= 0.85


func right_capsize() -> bool:
	return can_right() and launch(false, false, false, false, sim.state)


func slow_motion() -> bool:
	return replaying and _slow and sim.tick >= _impact_at - SLOW_LEAD_TICKS


func replay_run(slow := false) -> bool:
	if slow and _impact_at == 0:
		return false
	if tape.is_empty() or (not replaying and sim.tick * 2 != tape.size()):
		return false
	if not replaying:
		_live_charge = sim.continuous[2]
		_live_damage = sim.aux.slice(Impact.HULL, Impact.AT)
	_slow = slow
	return launch(course != null, false, true, course != null and course.slalom)


## A stopped run can be inspected, replayed or replaced, never driven on.
func ended() -> bool:
	return not prepared or not error.is_empty() or \
			(sim.aux[Impact.AT] > 0.0 and sim.tick >= sim.aux[Impact.AT] + Impact.SETTLE_TICKS) \
			or (course != null and course.finish_tick >= 0.0) \
			or (replaying and sim.tick * 2 >= tape.size())


func set_pause(value: bool) -> void:
	if not value and ended():
		return
	paused = value
	sim.set_paused(value)
	if value:
		armed = false


func arm(throttle: float, steering: float) -> bool:
	armed = prepared and sim.modes[0] == Impact.FREE and not paused and not replaying and not ended() \
			and absf(throttle) <= 0.04 and absf(steering) <= 0.1 and sim.continuous[2] > 0.01
	return armed


func tick_once(throttle: float, steering: float) -> bool:
	if not prepared or paused or not error.is_empty():
		return false
	if not is_finite(throttle) or not is_finite(steering):
		set_pause(true)
		return false
	if replaying:
		if sim.tick * 2 >= tape.size():
			set_pause(true)
			return false
		sim.inputs = tape.slice(sim.tick * 2, sim.tick * 2 + 2)
	else:
		sim.inputs = PackedFloat64Array([clampf(throttle, 0.0, 1.0) if armed else 0.0, clampf(steering, -1.0, 1.0)])
	var old_tick := sim.tick
	sim.step()
	if sim.tick != old_tick + 1 or not sim.fault_reason.is_empty():
		error = sim.fault_reason if not sim.fault_reason.is_empty() else "Boat tick refused"
		set_pause(true)
		return false
	if sim.modes[0] != Impact.FREE:
		armed = false
		if not replaying and sim.tick == sim.aux[Impact.AT]:
			_impact_at = sim.tick
	if not replaying and sim.tick <= MAX_TICKS:
		tape.append_array(sim.inputs)
	if course != null:
		course.read_frame(sim.modes, sim.aux)
		if course.finish_tick >= 0.0 and not course.invalid and not replaying:
			var key := result_key()
			best_seconds[key] = minf(course.elapsed(sim.tick), best_seconds.get(key, INF))
	elif sim.modes[0] == 0:
		_observe_return()
	if ended():
		set_pause(true)
	return true


func result_key() -> String:
	return sim.model.identity.course + "/" + lake.identity + "/" + sim.model.identity.law + "/" + sim.model.identity.data


func _observe_return() -> void:
	var b := sim.state
	var distance_sq := (b[0] - 90.0) ** 2 + (b[1] - 125.0) ** 2
	if distance_sq >= 100.0:
		_departed = true
	if _departed and distance_sq < 4.0 and b[3] ** 2 + b[4] ** 2 < 0.25:
		_dwell += 1
		returned = returned or _dwell >= 240
	else:
		_dwell = 0
