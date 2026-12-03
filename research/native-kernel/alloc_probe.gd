## NK-13: heap allocations per steady tick of the native kernel, from the diagnostic counting library
## (build_windows.py --define NK_ALLOC_PROBE; src/nk_alloc_probe.hpp). Never installable and never run against the
## installed library: this harness loads the tool-root build named by --extension through NativeStage's own
## class/ABI check (research-only loader, as research/avanti-s/av17-r5/native_mix.gd does) and refuses a library
## without the counter. It flies production FlightSessions on the native backend exactly as
## research/performance/session_probe.gd drives them (detached session, collision world, lake, its trim and runway
## input tapes), resets the counter before each measured tick and reads it after, outside every timed method.
## The helicopter (HelicopterFlightSession, airborne start, neutral sticks) does not use integrate_tick: its tick calls
## the bound `stage` four times, and its row reports that method's allocations instead.
## Per row it reports integrate_tick's own allocations per tick by source (cpp: operator new in the library;
## godot_cpp: godot-cpp's allocator; engine: the engine's malloc family) and by phase, its outside calls, and every
## other timed method's own allocations per tick.
## Assertion (NK-13): on an airborne trim row of an aircraft in STEADY_LIMITS, no measured tick may allocate more
## than the stated number in integrate_tick's own code; the run then fails (nonzero exit).
## Run: run.py --script alloc_probe.gd with OPENRC_NK_TOOL_ROOT naming the diagnostic build root;
##      options aircraft=<id,...> cases=trim,runway warmup=<ticks> samples=<ticks> assert=on|off.
extends "oracle.gd"

const NativeStage := preload("res://sim/native_stage.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const HelicopterSession := preload("res://sim/helicopter_flight_session.gd")
const HELICOPTER := "xcell-60-research"
const PROBE_FORMAT := "openrc-nk13-alloc-probe v1"
const DEFINE := "-DNK_ALLOC_PROBE"
## [aircraft id, battery mode] per row; the plan's NK-10 aircraft and the unpowered Ugly Stik.
const ROWS := [
	["stik-glow-61fx-2t", "ideal"],
	["stik-electric-6s", "pack"],
	["f4u-corsair-250", "ideal"],
	["sebart-avanti-s-a200-p100rx", "ideal"],
	["jensen-das-ugly-stik-60", "ideal"],
]
const CASES := ["trim", "runway"]
## The most integrate_tick may allocate in its own code on any steady airborne (trim) tick, per source: the floor
## measured after NK-13 step 2 (2026-12-03, Windows). No C++ allocation remains except the glow plan's decode. Engine
## allocations that remain: the result the reference returns ({state, continuous, aux, loads, events}: the
## Dictionary and its storage, the fresh state/continuous/loads buffers and their Variant boxing, the events Array;
## 21 on the plain finish; Corsair and Avanti +5, which come with their block_aux aux-projection callback: the
## aux duplicate the aliasing rule requires and the argument boxing, not attributed call by call) and one engine
## allocation in the step-plan prologue (its glow-plan Dictionary, constructed on every tick). The glow Stik adds the
## glow plan read and decode (8 cpp, 6 godot_cpp, 18 engine; NK-11a binds it at installation), the steady finish's
## {state, events} Dictionary and the finish's own result (integrate 8, finish 27); the finite pack's decode adds its
## planned-state copy and plan call (3 engine; NK-11a). Lower these when NK-11a lands.
const STEADY_LIMITS := {
	"stik-glow-61fx-2t": {cpp = 8, godot_cpp = 6, engine = 53},
	"stik-electric-6s": {cpp = 0, godot_cpp = 0, engine = 24},
	"f4u-corsair-250": {cpp = 0, godot_cpp = 0, engine = 27},
	"sebart-avanti-s-a200-p100rx": {cpp = 0, godot_cpp = 0, engine = 27},
	"jensen-das-ugly-stik-60": {cpp = 0, godot_cpp = 0, engine = 22},
}

var _world: Dictionary = {}
var _field: Dictionary = {}
var _lake: Dictionary = {}


func _extra_option_names() -> PackedStringArray:
	return PackedStringArray(["aircraft", "cases", "warmup", "samples", "assert"])


## The diagnostic library only, verified against its own receipt, then loaded through NativeStage's check.
func _load_native_extension() -> bool:
	var root := _extension.get_base_dir()
	var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(root.path_join("build-receipt.json")))
	if not receipt is Dictionary:
		printerr("NK13_ALLOC no readable build receipt beside " + _extension)
		return false
	var flags: Array = receipt.get("cxxflags_appended", [])
	if DEFINE not in flags or receipt.get("mutant", true):
		printerr("NK13_ALLOC the library is not a %s diagnostic build" % DEFINE)
		return false
	var binary := root.path_join("lib/openrc_native_kernel.dll")
	if FileAccess.get_sha256(binary) != str(receipt.get("binary_sha256", "")):
		printerr("NK13_ALLOC the library differs from its receipt")
		return false
	var row: Dictionary = receipt.duplicate(true)
	row.mirrored_sources = receipt.get("reference_sources_sha256", {})
	var source_error: String = NativeStage._source_error(row)
	if not source_error.is_empty():
		printerr("NK13_ALLOC " + source_error)
		return false
	NativeStage._library_error = NativeStage._initialize_library(_extension, row)
	NativeStage._library_checked = true
	if not NativeStage._library_error.is_empty():
		printerr("NK13_ALLOC " + NativeStage._library_error)
		return false
	_native = ClassDB.instantiate(NativeStage.NATIVE_CLASS)
	if _native == null or not _native.has_method("alloc_probe_stats") or not _native.has_method("alloc_probe_reset"):
		printerr("NK13_ALLOC the loaded library has no allocation counter")
		return false
	return true


func _checks() -> void:
	_report.format = PROBE_FORMAT
	_report.alloc = {rows = [], limits = STEADY_LIMITS}
	var warmup := int(_options.get("warmup", "2400"))
	var samples := int(_options.get("samples", "960"))
	var asserting := str(_options.get("assert", "on")) == "on"
	var selected: PackedStringArray = str(_options.get("aircraft", "")).split(",", false)
	var cases: PackedStringArray = str(_options.get("cases", ",".join(CASES))).split(",", false)
	_report.alloc.warmup = warmup
	_report.alloc.samples = samples
	_report.alloc.assert = asserting
	var field: Dictionary = FieldLoader.load_from()
	var lake: Dictionary = LakeLoader.load_from(LakeLoader.DEFAULT_PATH)
	if not field.ok or not lake.ok:
		_failures.append("field/lake load failed")
		return
	_field = field.field
	_lake = lake.lake
	var built: Dictionary = CollisionSetup.build(_field)
	if not built.get("ok", false):
		_failures.append("collision world build failed")
		return
	_world = built.world
	var probe: Dictionary = _native.alloc_probe_stats()
	if probe.get("format") != PROBE_FORMAT:
		_failures.append("unexpected probe format")
		return
	for entry: Array in ROWS:
		if not selected.is_empty() and str(entry[0]) not in selected:
			continue
		for case: String in cases:
			var row := _fly(str(entry[0]), str(entry[1]), case, warmup, samples)
			_report.alloc.rows.append(row)
			_print_row(row)
			if asserting:
				_assert_row(row)
	if (selected.is_empty() or HELICOPTER in selected) and "trim" in cases:
		var row := _fly(HELICOPTER, "ideal", "airborne", warmup, samples)
		_report.alloc.rows.append(row)
		_print_row(row)
		if asserting:
			_assert_row(row)
	_native.alloc_probe_reset(false)


func _read_raw(session: Node, case: String) -> Callable:
	return func() -> Dictionary:
		var raw := {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
		if case == "runway":
			raw.throttle = -1.0 # session_probe's idle runway tape
		return raw


func _helicopter_session() -> Dictionary:
	var session: Node = HelicopterSession.new()
	if not session.setup_stage_backend(NativeStage.BACKEND_NATIVE):
		session.free()
		return {error = "backend selection failed"}
	session.input_enabled = true
	session.physics_enabled = true
	session.read_raw = _read_raw(session, "airborne")
	if not session.setup(Catalog.data_for(HELICOPTER, "ideal"), HELICOPTER):
		var reason := str(session.start_error)
		session.free()
		return {error = "setup: " + reason}
	if not session.set_field(_field) or not session.set_collision_world(_world) or not session.set_start_choice("airborne"):
		session.free()
		return {error = "environment or start installation failed"}
	if not session.reset() or not session.sim.fault_reason.is_empty() or session.sim.paused or not session.crash.is_empty():
		var reason := str(session.pause_reason)
		session.free()
		return {error = "reset: " + reason}
	if session.stage_backend_identity().get("backend") != NativeStage.BACKEND_NATIVE:
		var reason := str(session.stage_backend_error)
		session.free()
		return {error = "native backend refused: " + reason}
	return {session = session}


func _session(aircraft: String, battery: String, case: String) -> Dictionary:
	if aircraft == HELICOPTER:
		return _helicopter_session()
	var session: Node = Session.new()
	if not session.setup_stage_backend(NativeStage.BACKEND_NATIVE):
		session.free()
		return {error = "backend selection failed"}
	session.input_enabled = true
	session.physics_enabled = true
	session.crash_auto_restart = false
	session.soft_hull_contacts = true
	session.read_raw = _read_raw(session, case)
	session.setup(Catalog.data_for(aircraft, battery), aircraft)
	if not session.is_flyable():
		var reason := str(session.pause_reason)
		session.free()
		return {error = "setup: " + reason}
	if battery == "pack" and not session.battery_is_pack():
		session.free()
		return {error = "battery mode is not the finite pack"}
	if not session.set_field(_field) or not session.set_collision_world(_world) or not session.set_lake_context(_lake):
		session.free()
		return {error = "environment installation failed"}
	if case == "runway":
		if not Session.runway_aircraft_supported(aircraft):
			session.free()
			return {error = "no runway start"}
		session.start_choice = Session.START_RUNWAY
	session.reset()
	if not session.sim.fault_reason.is_empty() or session.sim.paused or not session.crash.is_empty():
		var reason := str(session.pause_reason)
		session.free()
		return {error = "reset: " + reason}
	if session.stage_backend_identity().get("backend") != NativeStage.BACKEND_NATIVE:
		var reason := str(session.stage_backend_error)
		session.free()
		return {error = "native backend refused: " + reason}
	return {session = session}


static func _advance(session: Node) -> bool:
	var tick: int = session.sim.tick
	session._physics_process(session.sim.dt())
	session.sim._physics_process(session.sim.dt())
	return session.sim.tick == tick + 1 and session.sim.fault_reason.is_empty() and session.crash.is_empty()


## One row: per-tick allocation counts over the measured window.
func _fly(aircraft: String, battery: String, case: String, warmup: int, samples: int) -> Dictionary:
	var row := {aircraft = aircraft, battery = battery, case = case, ok = false}
	var made := _session(aircraft, battery, case)
	if not made.has("session"):
		row.error = made.error
		return row
	var session: Node = made.session
	var kernel: Object = session._native_stage._native
	for i in warmup:
		if not _advance(session):
			row.error = "warm-up ended at tick %d: %s" % [session.sim.tick, session.pause_reason]
			session.free()
			return row
	var series := {} # key -> PackedInt64Array per tick
	var methods := {} # method -> {source -> PackedInt64Array}
	var native_ticks := 0
	var unbalanced := 0
	var ran := 0
	for i in samples:
		kernel.alloc_probe_reset(true)
		var advanced := _advance(session)
		var stats: Dictionary = kernel.alloc_probe_stats()
		if not advanced:
			row.error = "flight ended at tick %d: %s" % [session.sim.tick, session.pause_reason]
			break
		ran += 1
		unbalanced += int(stats.unbalanced) + int(stats.overflow)
		var calls: Dictionary = stats.methods
		var tick: Dictionary = calls.get("integrate_tick", {})
		if aircraft == HELICOPTER:
			if int(calls.get("stage", {}).get("calls", 0)) == 4:
				native_ticks += 1
		elif int(tick.get("calls", 0)) == 1:
			native_ticks += 1
		for source: String in ["cpp", "godot_cpp", "engine", "outside_cpp", "outside_godot_cpp", "outside_engine"]:
			_push(series, "integrate_tick." + source, int(tick.get(source, 0)))
		for phase: String in stats.phases:
			for source: String in ["cpp", "godot_cpp", "engine"]:
				_push(series, "phase.%s.%s" % [phase, source], int(stats.phases[phase][source]))
		for name: String in calls:
			if name == "integrate_tick":
				continue
			if not methods.has(name):
				methods[name] = {}
			for source: String in ["calls", "cpp", "godot_cpp", "engine"]:
				_push(methods[name], source, int(calls[name][source]))
	kernel.alloc_probe_reset(false) # removes the hooks before the session's kernel is freed
	row.ticks = ran
	row.native_ticks = native_ticks
	row.unbalanced = unbalanced
	row.integrate_tick = {}
	row.phases = {}
	for key: String in series:
		var summary := _summary(series[key], ran)
		if key.begins_with("phase."):
			var parts := key.split(".")
			if not row.phases.has(parts[1]):
				row.phases[parts[1]] = {}
			row.phases[parts[1]][parts[2]] = summary
		else:
			row.integrate_tick[key.trim_prefix("integrate_tick.")] = summary
	row.methods = {}
	for name: String in methods:
		row.methods[name] = {}
		for source: String in methods[name]:
			row.methods[name][source] = _summary(methods[name][source], ran)
	row.ok = ran == samples and native_ticks == samples and unbalanced == 0
	if ran == samples and native_ticks != samples:
		row.error = "only %d of %d measured ticks were native %s calls" % [native_ticks, samples,
			"stage" if aircraft == HELICOPTER else "integrate_tick"]
	session.free()
	return row


static func _push(table: Dictionary, key: String, value: int) -> void:
	if not table.has(key):
		table[key] = PackedInt64Array()
	table[key].append(value)


## min / median / max / mean over the measured ticks (a tick without the method counts 0).
static func _summary(values: PackedInt64Array, ticks: int) -> Dictionary:
	var sorted := values.duplicate()
	while sorted.size() < ticks:
		sorted.append(0)
	sorted.sort()
	if sorted.is_empty():
		return {min = 0, median = 0, max = 0, mean = 0.0}
	var total := 0
	for value in sorted:
		total += value
	return {min = sorted[0], median = sorted[sorted.size() / 2], max = sorted[sorted.size() - 1],
		mean = float(total) / sorted.size()}


func _print_row(row: Dictionary) -> void:
	if not row.has("integrate_tick") or row.integrate_tick.is_empty():
		print("NK13_ALLOC %s/%s/%s: %s" % [row.aircraft, row.battery, row.case, row.get("error", "no data")])
		return
	var t: Dictionary = row.integrate_tick
	var text := "NK13_ALLOC %s/%s/%s ticks=%d native=%d integrate_tick self cpp=%s godot_cpp=%s engine=%s outside cpp=%s engine=%s" % [
		row.aircraft, row.battery, row.case, row.ticks, row.native_ticks, _span(t.cpp), _span(t.godot_cpp),
		_span(t.engine), _span(t.outside_cpp), _span(t.outside_engine)]
	for phase: String in row.phases:
		var p: Dictionary = row.phases[phase]
		text += " | %s %s/%s/%s" % [phase, _span(p.cpp), _span(p.godot_cpp), _span(p.engine)]
	for name: String in row.methods:
		var m: Dictionary = row.methods[name]
		if int(m.cpp.max) + int(m.godot_cpp.max) + int(m.engine.max) > 0:
			text += " | %s %s/%s/%s" % [name, _span(m.cpp), _span(m.godot_cpp), _span(m.engine)]
	if row.has("error"):
		text += " | error: " + str(row.error)
	print(text)


## "median" when constant, else "min-median-max".
static func _span(s: Dictionary) -> String:
	if int(s.min) == int(s.max):
		return str(s.median)
	return "%d-%d-%d" % [s.min, s.median, s.max]


func _assert_row(row: Dictionary) -> void:
	var name := "alloc/%s/%s/%s" % [row.aircraft, row.battery, row.case]
	_compare(name + "/complete", PackedFloat64Array([1.0]), PackedFloat64Array([1.0 if row.ok else 0.0]))
	if not row.ok:
		_failures.append("%s incomplete: %s" % [name, row.get("error", "unbalanced probe frames")])
		return
	if row.case != "trim" or not STEADY_LIMITS.has(row.aircraft):
		return
	var limits: Dictionary = STEADY_LIMITS[row.aircraft]
	for source: String in limits:
		var observed: int = int(row.integrate_tick[source].max)
		var ok: bool = observed <= int(limits[source])
		_compare("%s/%s<=%d" % [name, source, limits[source]], PackedFloat64Array([1.0]), PackedFloat64Array([1.0 if ok else 0.0]))
		if not ok:
			_failures.append("%s: integrate_tick allocated %d %s on a steady airborne tick (limit %d)" % [
				name, observed, source, limits[source]])
