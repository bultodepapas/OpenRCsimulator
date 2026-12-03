## NK admission rule 4: interleaved A/B blocks of one session switch on one binary, in one headless production flight.
## Extends research/performance/session_probe.gd: the same session, collision world, lake, deterministic input tape,
## health checks, per-tick stopwatch (FlightSession._physics_process + Simulation._physics_process, Time.get_ticks_usec)
## and state fingerprint. Run it through switch_ab.py, which also flies the all-A and all-B identity runs and reduces.
## Options added to session_probe's (whose --sample-ticks is ignored):
##   --switches=a.b,c          property paths from the session (dotted), or res://script.gd::static_name; all are set
##                             together to the arm's value between ticks and read back
##   --a-value=true --b-value=false   values (true, false, an integer, a float or a string)
##   --schedule=abba|A|B       ABBA order of the arms per block (AB, BA, BA, AB, ...), or one arm throughout
##   --blocks=16 --block-ticks=450   blocks, each one window per arm; --warmup-ticks flies arm A (B for schedule B).
##                             Keep the whole flight within what the case flies without reaching the ground.
##   --counters=p,q            integer properties (same path syntax) whose change is recorded per window
##   --kernel-timers=on|off    reset and read the native stage's method timers per window
extends "../../performance/session_probe.gd"

const AB_FORMAT := "openrc-nk10-switch-ab v1"

var _switches: PackedStringArray = []
var _counters: PackedStringArray = []
var _a_value: Variant = true
var _b_value: Variant = false
var _schedule := "abba"
var _blocks := 16
var _block_ticks := 450
var _kernel_timers := false
var _windows: Array[Dictionary] = []


func _parse_extra(name: String, value: String) -> bool:
	match name:
		"switches": _switches = value.split(",", false)
		"counters": _counters = value.split(",", false)
		"a-value": _a_value = _literal(value)
		"b-value": _b_value = _literal(value)
		"schedule": _schedule = value
		"blocks": _blocks = value.to_int() if value.is_valid_int() else -1
		"block-ticks": _block_ticks = value.to_int() if value.is_valid_int() else -1
		"kernel-timers": _kernel_timers = value == "on"
		_: return false
	return true


func _parse() -> bool:
	if not super():
		return false
	if _switches.is_empty(): return _fail("--switches names at least one property path")
	if _schedule not in ["abba", "A", "B"]: return _fail("schedule must be abba, A or B")
	if _blocks < 1 or _blocks > 200 or _block_ticks < 1 or _block_ticks > 72000 \
			or _blocks * 2 * _block_ticks > 400000:
		return _fail("blocks (1..200) x 2 x block-ticks (1..72000) must stay within 400000 ticks")
	if not _observer: return _fail("the per-tick stopwatch needs --observer=on")
	if _kernel_timing: return _fail("use --kernel-timers=on (per window), not --kernel-timing")
	return true


static func _literal(text: String) -> Variant:
	if text == "true": return true
	if text == "false": return false
	if text.is_valid_int(): return text.to_int()
	if text.is_valid_float(): return text.to_float()
	return text


## {ok, object, property, reason}: a dotted path from the session, or res://script.gd::static_name.
func _resolve(path: String) -> Dictionary:
	if path.begins_with("res://"):
		var parts := path.split("::")
		var script: Script = load(parts[0]) if parts.size() == 2 and ResourceLoader.exists(parts[0]) else null
		if script == null: return {ok = false, reason = "no script for " + path}
		return {ok = true, object = script, property = parts[1]}
	var names := path.split(".")
	var owner: Object = _session
	for i in names.size() - 1:
		var next: Variant = owner.get(names[i]) if names[i] in owner else null
		if not next is Object or not is_instance_valid(next):
			return {ok = false, reason = "%s: %s is not an object" % [path, names[i]]}
		owner = next
	if not names[names.size() - 1] in owner:
		return {ok = false, reason = "%s: no property %s" % [path, names[names.size() - 1]]}
	return {ok = true, object = owner, property = names[names.size() - 1]}


func _set_arm(value: Variant) -> bool:
	for path in _switches:
		var target := _resolve(path)
		if not target.ok: return _fail(target.reason)
		target.object.set(target.property, value)
		var read: Variant = target.object.get(target.property)
		if typeof(read) != typeof(value) or read != value:
			return _fail("%s did not take the value %s (reads %s)" % [path, value, read])
	return true


func _read_counters() -> Dictionary:
	var out := {}
	for path in _counters:
		var target := _resolve(path)
		out[path] = int(target.object.get(target.property)) if target.ok else null
	return out


func _arms(block: int) -> PackedStringArray:
	if _schedule != "abba": return PackedStringArray([_schedule, _schedule])
	return PackedStringArray(["A", "B"]) if block % 4 in [0, 3] else PackedStringArray(["B", "A"])


func _run() -> void:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var ok := _prepare()
	if ok:
		for path in _switches + _counters:
			var target := _resolve(path)
			if not target.ok:
				ok = _fail(target.reason)
				break
	if ok:
		_hash_tick(digest)
		ok = _set_arm(_b_value if _schedule == "B" else _a_value)
		for index in _warmup:
			if not ok or not _advance(false):
				ok = false
				break
			_warmup_done += 1
			_hash_tick(digest)
	var stage := _kernel_stage() if ok and _kernel_timers else null
	if ok and _kernel_timers and stage == null:
		ok = _fail("--kernel-timers=on: the native stage has no method timers")
	for block in _blocks:
		if not ok: break
		var arms := _arms(block)
		for position in 2:
			var arm: String = arms[position]
			var value: Variant = _a_value if arm == "A" else _b_value
			if not _set_arm(value):
				ok = false
				break
			var before := _read_counters()
			if stage != null: stage.call("reset_method_stats", true)
			var ticks := PackedInt64Array()
			var first_tick: int = _session.sim.tick
			for index in _block_ticks:
				if not _advance(true):
					ok = false
					break
				_sample_done += 1
				ticks.append(_tick_usec[_tick_usec.size() - 1])
				_hash_tick(digest)
			var after := _read_counters()
			var deltas := {}
			for path in _counters:
				deltas[path] = after[path] - before[path] if after[path] != null and before[path] != null else null
			var window := {block = block, position = position, order = arms[0] + arms[1], arm = arm, value = value,
				first_tick = first_tick, tick_usec = ticks, counters = deltas}
			if stage != null:
				window.kernel = stage.call("method_stats")
			_windows.append(window)
			if not ok: break
	if stage != null: stage.call("reset_method_stats", false)
	_write_ab(digest.finish().hex_encode())


func _write_ab(fingerprint: String) -> void:
	var own: Script = get_script()
	var report := {
		format = AB_FORMAT, complete = _failure.is_empty(), failure = _failure,
		aircraft_id = _aircraft, case_id = _case, battery = _battery_mode if _battery_explicit else null,
		trim_profile = _trim_profile if _trim_explicit else null,
		backend = {requested = _backend_requested, actual = _backend_identity},
		schedule = _schedule, switches = _switches, a_value = _a_value, b_value = _b_value, counters = _counters,
		blocks = _blocks, block_ticks = _block_ticks, kernel_timers = _kernel_timers,
		completed = {warmup_ticks = _warmup_done, sample_ticks = _sample_done},
		requested = {warmup_ticks = _warmup, sample_ticks = _blocks * 2 * _block_ticks},
		windows = _windows, fingerprint = fingerprint, fingerprint_boundaries = _fingerprint_boundaries,
		final_tick = _session.sim.tick if _session != null else 0, input_reads = _input_reads,
		probe_sha256 = FileAccess.get_sha256(own.resource_path) if own != null else "",
		session_probe_sha256 = FileAccess.get_sha256((own.get_base_script() as Script).resource_path) \
			if own != null and own.get_base_script() != null else "",
		clock = "Time.get_ticks_usec around FlightSession._physics_process + Simulation._physics_process (session_probe tick_usec)",
		machine = {os = OS.get_name(), processor = OS.get_processor_name(), logical_cpu_count = OS.get_processor_count(),
			godot = Engine.get_version_info().string},
		scope = "Headless detached production session on one binary; switch values are set between ticks and read back. Fingerprint covers the same arrays as session_probe at every boundary of this flight.",
	}
	var file := FileAccess.open(_output, FileAccess.WRITE)
	if file == null:
		printerr("switch A/B: cannot open output: %s" % FileAccess.get_open_error())
		quit(1)
		return
	file.store_string(JSON.stringify(report, "\t", true, true) + "\n")
	file.close()
	if _session != null: _session.free()
	if _failure.is_empty():
		print("switch A/B: complete (%s, %d windows, fingerprint %s)" % [_schedule, _windows.size(), fingerprint])
		quit(0)
	else:
		printerr("switch A/B: incomplete: " + _failure)
		quit(1)
