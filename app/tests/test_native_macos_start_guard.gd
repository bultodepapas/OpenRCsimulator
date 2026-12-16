extends SceneTree
## NK-M1b: the Mac domain's start guard as a bounded native compare (OpenRCNativeKernel.macos_start_guard_matches,
## nk_macos_start_guard.hpp) against the reference byte comparison of native_macos_domain.gd
## (`_start_bytes(start) == guard.start_bytes`).
## - Differential table, any platform with the library: for synthetic production-shaped starts (String and StringName
##   keys and values), a small start and the solved starts of real sessions, the kernel is armed once per base and
##   every mutation is asked of both. They must agree on every case: the identical and restored starts, every key
##   removed, added, moved and retyped, every value retyped, every float and state bit flipped, signed zeros and NaN
##   payloads, every string character changed, wrong state lengths, oversized keys, values and field counts, nested
##   values, non-dictionaries, a typed dictionary, a surrogate against U+FFFD, and in-place writes through aliases of
##   the armed start's state (taken before and after arming) that are then restored without re-arming.
## - Flights, macOS only (the Mac domain context exists only there): screened stock sessions with the start switch
##   (NativeStage.native_macos_start_enabled) on and off are byte-identical per tick; with it on the kernel answers
##   every eligible check and the byte comparison is never needed, with it off it never answers. A changed start
##   (metadata, an aliased state element) is refused through both switch states and the restored start is accepted
##   without a new native context; a native match never overrides the stale-owner refusal.
## macOS: pass `-- --experimental-native-macos=true` (the research opt-in of run.py and session_probe.gd) to load the
## library and let this test's sessions install the native stage; without it a Mac run is a visible skip.
## --require-native (or OPENRC_REQUIRE_NATIVE=1) fails without a verified library binding the start guard.
## --extension=<descriptor> (test-only, for a deliberate mutant) runs the synthetic table against an uninstalled build.
## "NK_M1B_START_GUARD_NATIVE verdict=pass" is printed only after the native checks pass.

const Session := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Domain := preload("res://sim/native_macos_domain.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")

const FLIGHT_TICKS := 600
const FLOAT_KEYS := ["V", "aileron", "alpha", "beta", "elevator", "gamma", "max_speed_mps", "pitch_command",
	"reference_speed_mps", "requested_throttle", "residual", "roll_command", "rpm", "rudder", "throttle", "thrust",
	"yaw_command"]

var _mac_opt_in := OS.get_name() == "macOS" and "--experimental-native-macos=true" in OS.get_cmdline_user_args()
var _kernel: Object
var _checks := 0
var _failures := 0
var _cases := 0
var _accepted := 0
var _bases := 0
var _flights := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	var required := OS.get_environment("OPENRC_REQUIRE_NATIVE") == "1" or "--require-native" in OS.get_cmdline_user_args()
	var extension := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--extension="): extension = argument.trim_prefix("--extension=")
	if not extension.is_empty():
		_run_extension(extension)
		return
	var status: Dictionary = NativeStage.library_status(_mac_opt_in)
	if not status.get("ok", false) or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"macos_start_guard_matches"):
		if required:
			printerr("FAIL the native start guard is required but unavailable: ", status)
			quit(1)
		else:
			print("NK_M1B_START_GUARD_SKIP no verified native library with macos_start_guard_matches: ", status)
			quit(0)
		return
	_kernel = ClassDB.instantiate(&"OpenRCNativeKernel")
	_table(_production_shaped(false), "string keys")
	_table(_production_shaped(true), "string-name keys")
	_table({V = 15.0, state = _state()}, "small")
	_refused_bases()
	var real := _real_sessions()
	var sessions: Dictionary = real.get("sessions", {})
	for label: String in sessions:
		_table(sessions[label].start.duplicate(true), label)
	_flights_on_mac(sessions, real.get("context", []))
	for label: String in sessions:
		sessions[label].free()
	print("NK_M1B_START_GUARD bases=%d cases=%d accepted=%d flights=%d" % [_bases, _cases, _accepted, _flights])
	print("native macos start guard: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0 and _cases > 0:
		print("NK_M1B_START_GUARD_NATIVE verdict=pass")
	quit(1 if _failures > 0 or _cases == 0 else 0)


## Test-only route for an uninstalled build (a deliberate mutant): `--extension=<descriptor>` loads that library and
## runs the synthetic differential bases only; no session, no NativeStage. Never a qualification of the build.
func _run_extension(extension: String) -> void:
	var status: int = GDExtensionManager.load_extension(extension)
	if status != OK or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"macos_start_guard_matches"):
		printerr("FAIL cannot load the start guard from ", extension, ": ", status)
		quit(1)
		return
	_kernel = ClassDB.instantiate(&"OpenRCNativeKernel")
	_table(_production_shaped(false), "string keys")
	_table(_production_shaped(true), "string-name keys")
	_table({V = 15.0, state = _state()}, "small")
	_refused_bases()
	print("NK_M1B_START_GUARD extension=%s bases=%d cases=%d accepted=%d" % [extension, _bases, _cases, _accepted])
	print("native macos start guard (extension): %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 or _cases == 0 else 0)


func _state() -> PackedFloat64Array:
	return PackedFloat64Array([60.0, -40.0, -30.0, 17.25, -0.0, 0.5, 0.9998, 0.0123, -0.0042, 0.0071, 0.001, -0.002, 0.003])


## The solved trim result's shape (23 fields, as the M1 probe recorded), with awkward floats.
func _production_shaped(names: bool) -> Dictionary:
	var start := {}
	var values := {ok = true, V = 17.25, aileron = -0.0, alpha = 0.06981317007977318, beta = 0.0,
		elevator = -0.1234567890123, gamma = 1.0 / 3.0, iterations = 12, max_speed_mps = 38.5,
		message = "trimmed level", mode = "level", pitch_command = 0.1, reference_speed_mps = 17.25,
		requested_throttle = 0.5, residual = 3.0e-12, roll_command = 5.0e-324, rpm = 9123.75, rudder = -1.0e-300,
		search_iterations = -7, state = _state(), throttle = 0.4999999999999999, thrust = 1.0e300, yaw_command = 0.0}
	for key: String in values:
		var value: Variant = values[key]
		if names and value is String: value = StringName(value)
		start[StringName(key) if names else key] = value
	return start


func _reference(start: Variant, bytes: PackedByteArray) -> bool:
	var current := Domain._start_bytes(start)
	return not current.is_empty() and current == bytes


## One case: the kernel (armed with the base) and the byte comparison must answer alike.
func _case(start: Variant, bytes: PackedByteArray, label: String) -> void:
	var reference := _reference(start, bytes)
	var native: bool = _kernel.macos_start_guard_matches(start)
	_cases += 1
	if reference: _accepted += 1
	_check("%s: native %s, bytes %s" % [label, native, reference], native == reference)


func _ordered(pairs: Array) -> Dictionary:
	var out := {}
	for pair: Array in pairs:
		out[pair[0]] = pair[1]
	return out


func _pairs(start: Dictionary) -> Array:
	var out := []
	for key: Variant in start:
		out.append([key, start[key]])
	return out


func _with(start: Dictionary, key: Variant, value: Variant) -> Dictionary:
	var out: Dictionary = start.duplicate(true)
	out[key] = value
	return out


func _bits(value: float, bit: int) -> float:
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_double(0, value)
	bytes[bit / 8] = bytes[bit / 8] ^ (1 << (bit % 8))
	return bytes.decode_double(0)


func _nan(payload: int, negative: bool) -> float:
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_s64(0, (0x7FF8000000000000 | payload) if not negative else (-0x8000000000000 | payload))
	return bytes.decode_double(0)


func _retyped(value: Variant) -> Array:
	match typeof(value):
		TYPE_FLOAT:
			return [int(value) if is_finite(value) else 0, str(value), StringName(str(value)), value != 0.0,
				PackedFloat64Array([value]), [value], Vector2(value, value), null]
		TYPE_INT:
			return [float(value), value != 0, str(value), PackedInt64Array([value])]
		TYPE_BOOL:
			return [int(value), float(value), str(value)]
		TYPE_STRING:
			return [StringName(value), value.to_utf8_buffer(), 0, [value]]
		TYPE_STRING_NAME:
			return [String(value), 0]
		TYPE_PACKED_FLOAT64_ARRAY:
			var array: Array = Array(value)
			var shorter: PackedFloat64Array = value.slice(0, 12)
			var longer: PackedFloat64Array = value.duplicate()
			longer.append(0.0)
			return [array, PackedFloat32Array(array), shorter, longer, PackedFloat64Array(), PackedInt64Array([1, 2]),
				{state = value}]
	return [null]


func _table(base: Dictionary, label: String) -> void:
	var bytes := Domain._start_bytes(base)
	_check(label + ": the base start encodes", not bytes.is_empty())
	if bytes.is_empty(): return
	var armed: Dictionary = _kernel.prepare_macos_start_guard(base)
	_check(label + ": the kernel arms the base", armed.get("ok", false), str(armed))
	if not armed.get("ok", false): return
	_bases += 1
	var pairs := _pairs(base)
	var keys: Array = base.keys()
	_case(base, bytes, label + " identical")
	_case(base.duplicate(true), bytes, label + " deep copy")
	_case(base.duplicate(false), bytes, label + " shallow copy")
	var frozen: Dictionary = base.duplicate(true)
	frozen.make_read_only()
	_case(frozen, bytes, label + " read-only copy")
	for not_dictionary: Variant in [null, [], "start", 1, PackedByteArray(bytes)]:
		_case(not_dictionary, bytes, label + " not a dictionary " + type_string(typeof(not_dictionary)))
	_case({}, bytes, label + " empty")
	# Keys: removed, moved to the end, swapped with the next, retyped, added.
	for index: int in keys.size():
		var removed: Dictionary = base.duplicate(true)
		removed.erase(keys[index])
		_case(removed, bytes, "%s remove %s" % [label, keys[index]])
		var moved := pairs.duplicate(true)
		moved.append(moved.pop_at(index))
		_case(_ordered(moved), bytes, "%s move %s last" % [label, keys[index]])
		if index + 1 < keys.size():
			var swapped := pairs.duplicate(true)
			var held: Array = swapped[index]
			swapped[index] = swapped[index + 1]
			swapped[index + 1] = held
			_case(_ordered(swapped), bytes, "%s swap %s" % [label, keys[index]])
		var retyped := pairs.duplicate(true)
		retyped[index][0] = String(keys[index]) if keys[index] is StringName else StringName(keys[index])
		_case(_ordered(retyped), bytes, "%s retype key %s" % [label, keys[index]])
	for extra: Array in [["extra", 0], ["extra", 0.0], ["extra", ""], ["extra", false], [&"extra", &"x"],
			["x".repeat(129), 1], ["state2", PackedFloat64Array()]]:
		_case(_with(base, extra[0], extra[1]), bytes, "%s add %s=%s" % [label, str(extra[0]).left(12), type_string(typeof(extra[1]))])
	# Values.
	for key: Variant in keys:
		var value: Variant = base[key]
		for other: Variant in _retyped(value):
			_case(_with(base, key, other), bytes, "%s retype %s to %s" % [label, key, type_string(typeof(other))])
		for nested: Variant in [{a = 1}, [1], RefCounted.new(), Vector3.ONE]:
			_case(_with(base, key, nested), bytes, "%s nest %s %s" % [label, key, type_string(typeof(nested))])
		match typeof(value):
			TYPE_FLOAT:
				for bit: int in 64:
					_case(_with(base, key, _bits(value, bit)), bytes, "%s %s bit %d" % [label, key, bit])
				for special: float in [0.0, -0.0, INF, -INF, NAN, _nan(1, false), _nan(0x5555, false), _nan(0, true),
						value]:
					_case(_with(base, key, special), bytes, "%s %s special %s" % [label, key, str(special)])
			TYPE_INT:
				for bit: int in 64:
					_case(_with(base, key, value ^ (1 << bit)), bytes, "%s %s bit %d" % [label, key, bit])
			TYPE_BOOL:
				_case(_with(base, key, not value), bytes, "%s %s flipped" % [label, key])
			TYPE_STRING, TYPE_STRING_NAME:
				var text := String(value)
				var variants: Array[String] = [text + "x", text.left(-1), "", text.to_upper(), "x".repeat(1025),
					text + String.chr(0xD800), text + String.chr(0xFFFD), "x".repeat(2000)]
				for position: int in text.length():
					variants.append(text.left(position) + String.chr(text.unicode_at(position) ^ 1) + text.substr(position + 1))
				for changed: String in variants:
					_case(_with(base, key, StringName(changed) if value is StringName else changed), bytes,
						"%s %s text %s" % [label, key, changed.left(16)])
			TYPE_PACKED_FLOAT64_ARRAY:
				for element: int in value.size():
					for bit: int in 64:
						var state: PackedFloat64Array = value.duplicate()
						state[element] = _bits(state[element], bit)
						_case(_with(base, key, state), bytes, "%s state[%d] bit %d" % [label, element, bit])
	# Field count bounds: up to 64 fields stays inside the encoding bounds only if equal, 65 never.
	var many: Dictionary = base.duplicate(true)
	var filler := 0
	while many.size() < 65:
		many["filler_%d" % filler] = filler
		filler += 1
		if many.size() == 64: _case(many.duplicate(), bytes, label + " 64 fields")
	_case(many, bytes, label + " 65 fields")
	var typed := Dictionary(base.duplicate(true), TYPE_NIL, &"", null, TYPE_NIL, &"", null)
	_case(typed, bytes, label + " untyped-constructed copy")
	var key_type := TYPE_STRING_NAME if keys[0] is StringName else TYPE_STRING
	var same_type := true
	for key: Variant in keys: same_type = same_type and typeof(key) == key_type
	if same_type:
		_case(Dictionary(base.duplicate(true), key_type, &"", null, TYPE_NIL, &"", null), bytes, label + " typed keys")
	_aliases(base, bytes, label)


## In-place writes on the armed start itself, through aliases, restored without re-arming.
func _aliases(base: Dictionary, bytes: PackedByteArray, label: String) -> void:
	var before_arm: PackedFloat64Array = base.state
	_check(label + ": re-arm the base", _kernel.prepare_macos_start_guard(base).get("ok", false))
	var alias: PackedFloat64Array = base.state
	var original: float = alias[0]
	alias[0] = original + 1.0
	_check(label + ": the state alias writes the armed start", base.state[0] == original + 1.0)
	_case(base, bytes, label + " state alias write")
	alias[0] = original
	_case(base, bytes, label + " state alias restored")
	before_arm[1] = before_arm[1] + 0.5
	_check(label + ": an alias taken before arming writes the armed start", base.state == before_arm)
	_case(base, bytes, label + " pre-arm alias write")
	before_arm[1] = before_arm[1] - 0.5
	_case(base, bytes, label + " pre-arm alias restored")
	alias.resize(14)
	_case(base, bytes, label + " state alias resize")
	alias.resize(13)
	_case(base, bytes, label + " state alias resized back")
	alias.append(0.0)
	_case(base, bytes, label + " state alias append")
	alias.resize(13)
	var saved: PackedFloat64Array = alias.duplicate()
	alias.fill(0.25)
	_case(base, bytes, label + " state alias fill")
	for index: int in saved.size():
		alias[index] = saved[index]
	_case(base, bytes, label + " state alias refilled")
	var key: Variant = base.keys()[0]
	var value: Variant = base[key]
	base.erase(key)
	_case(base, bytes, label + " first key erased in place")
	var rebuilt := {}
	rebuilt[key] = value
	rebuilt.merge(base)
	base.clear()
	base.merge(rebuilt)
	_case(base, bytes, label + " first key restored in place")


## The kernel refuses to arm what the bounded validation refuses, and a refused arm answers false.
func _refused_bases() -> void:
	var good := _production_shaped(false)
	for change: Array in [["state", PackedFloat64Array([1.0])], ["nested", [1]], ["x".repeat(129), 1],
			["message", "x".repeat(1025)], ["state", [1.0]]]:
		var bad := _with(good, change[0], change[1])
		var armed: Dictionary = _kernel.prepare_macos_start_guard(bad)
		_check("refused base %s: bytes refuse" % str(change[0]).left(12), Domain._start_bytes(bad).is_empty())
		_check("refused base %s: kernel refuses to arm" % str(change[0]).left(12), not armed.get("ok", false), str(armed))
		_check("refused base %s: a disarmed guard refuses" % str(change[0]).left(12),
			not _kernel.macos_start_guard_matches(bad) and not _kernel.macos_start_guard_matches(good))
	var no_state := good.duplicate(true)
	no_state.erase("state")
	_check("a start without state does not arm", not _kernel.prepare_macos_start_guard(no_state).get("ok", false))
	_check("a typed start does not arm",
		not _kernel.prepare_macos_start_guard(Dictionary(good, TYPE_STRING, &"", null, TYPE_NIL, &"", null)).get("ok", false))
	var huge := good.duplicate(true)
	for index: int in 40:
		huge["k%02d" % index] = "x".repeat(60)
	_check("an oversized start: bytes refuse and the kernel refuses to arm",
		Domain._start_bytes(huge).is_empty() and not _kernel.prepare_macos_start_guard(huge).get("ok", false))


func _session(id: String, production: bool, world: Dictionary, field: Dictionary, lake: Dictionary) -> Node:
	var s: Node = Session.new()
	s.experimental_native_macos = _mac_opt_in
	if production: s.trim_throttle = 0.5
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	s.input_enabled = true
	s.physics_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
	if not s.is_flyable() or not s.set_field(field) or not s.set_collision_world(world) or not s.set_lake_context(lake):
		_check(id + " session sets up", false, str(s.pause_reason))
		s.free()
		return null
	s.reset()
	return s


## Solved stock starts (reference and production trim) with the stock field, world and lake, as session_probe.gd.
func _real_sessions() -> Dictionary:
	var field: Dictionary = FieldLoader.load_from()
	var lake: Dictionary = LakeLoader.load_from(LakeLoader.DEFAULT_PATH)
	var built: Dictionary = CollisionSetup.build(field.field) if field.get("ok", false) else {}
	_check("stock field, lake and world load", field.get("ok", false) and lake.get("ok", false) and built.get("ok", false))
	if not built.get("ok", false): return {}
	var sessions := {}
	for spec: Array in [["jensen-das-ugly-stik-60", false], ["f4u-corsair-250", true],
			["big-gasser-123", true]]:
		var s := _session(spec[0], spec[1], built.world, field.field, lake.lake)
		if s != null: sessions["%s %s" % [spec[0], "production" if spec[1] else "reference"]] = s
	_check("three solved stock sessions", sessions.size() == 3)
	return {sessions = sessions, context = [built.world, field.field, lake.lake]}


func _tick(s: Node) -> void:
	var dt: float = s.sim.dt()
	s._physics_process(dt)
	s.sim._physics_process(dt)


func _snapshot(s: Node) -> PackedByteArray:
	var sim: Node = s.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.continuous, sim.aux, sim.modes, sim.last_loads,
		sim.fault_reason, s.crash])


func _flights_on_mac(sessions: Dictionary, context: Array) -> void:
	if OS.get_name() != "macOS":
		print("NK_M1B_START_GUARD_FLIGHTS_SKIP the Mac domain context exists only on macOS")
		return
	if not _mac_opt_in:
		_check("macOS flights need --experimental-native-macos=true", false)
		return
	for label: String in sessions:
		var spec: PackedStringArray = label.split(" ")
		var pair := []
		for enabled: bool in [true, false]:
			var s := _session(spec[0], spec[1] == "production", context[0], context[1], context[2])
			if s == null: return
			pair.append(s)
		_flight_pair(label, pair[0], pair[1], sessions[label])
		for s: Node in pair: s.free()


func _flight_pair(label: String, on: Node, off: Node, other: Node) -> void:
	var helpers: Array = [on._native_stage, off._native_stage]
	var ready := true
	for helper: Variant in helpers:
		ready = ready and helper != null and not helper._macos_domain_context.is_empty() and helper._macos_start_bound \
			and helper._macos_domain_context.get("native_start_guard", {}).get("ok", false)
	_check(label + ": both sessions fly native inside the Mac domain with the start guard bound", ready,
		str(on.stage_backend_status()))
	if not ready: return
	_flights += 1
	off._native_stage.native_macos_start_enabled = false
	var same := true
	for tick: int in FLIGHT_TICKS:
		_tick(on)
		_tick(off)
		same = same and _snapshot(on) == _snapshot(off)
	_check(label + ": switch on and off fly byte-identically", same and on.sim.fault_reason.is_empty())
	var a: RefCounted = helpers[0]
	var b: RefCounted = helpers[1]
	_check(label + ": on, the kernel answers every eligible check",
		a.native_macos_start_eligible >= FLIGHT_TICKS and a.native_macos_start_answers == a.native_macos_start_eligible \
		and a.native_macos_start_refusals == 0, "%d/%d" % [a.native_macos_start_answers, a.native_macos_start_eligible])
	_check(label + ": off, it never answers", b.native_macos_start_eligible >= FLIGHT_TICKS \
		and b.native_macos_start_answers == 0 and b.native_macos_start_refusals == 0)
	# A changed start is refused through both switch states; the restored start is accepted by the same context.
	var guard: RefCounted = a._macos_domain_context.guard
	var kernel: Object = a._native
	for kind: String in ["metadata", "state alias"]:
		var original: float = on.start.V
		var alias: PackedFloat64Array = on.start.state
		var element: float = alias[3]
		if kind == "metadata": on.start.V = original + 0.01
		else: alias[3] = element + 0.01
		var refusals: int = a.native_macos_start_refusals
		var refused_on: bool = not a.configuration_matches(on)
		a.native_macos_start_enabled = false
		var refused_off: bool = not a.configuration_matches(on)
		a.native_macos_start_enabled = true
		_check("%s: changed start %s refused through both switch states" % [label, kind],
			refused_on and refused_off and a.native_macos_start_refusals == refusals + 1)
		if kind == "metadata": on.start.V = original
		else: alias[3] = element
		var answers: int = a.native_macos_start_answers
		_check("%s: restored start %s accepted without a new native context" % [label, kind],
			a.configuration_matches(on) and a.native_macos_start_answers == answers + 1 and is_same(a._native, kernel) \
			and is_same(a._macos_domain_context.guard, guard))
	_check(label + ": a native start match never overrides the stale-owner refusal",
		a._native.macos_start_guard_matches(on.start) \
		and not Domain.guard_matches(other, a._macos_domain_context.guard, true) \
		and not Domain.guard_matches(off, a._macos_domain_context.guard, true))
	for tick: int in 4:
		_tick(on)
	_check(label + ": the owner flies on after the restored start", on.sim.fault_reason.is_empty())
