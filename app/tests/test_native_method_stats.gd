extends SceneTree
## NK-10: the kernel's opt-in per-method timing (reset_method_stats / method_stats, nk_method_timing.hpp).
## - A glow, a liquid and a finite-pack electric aircraft: two identical native sessions fly the same inputs on the
##   production field, lake and scenery collision world, timing on in one and off in the other. After every tick their
##   tick, state, previous state, continuous state, aux, modes, loads and fault are byte-identical.
## - With the timing on: no tick refuses before tick_stats' counter, so integrate_tick's calls equal the ticks the
##   kernel integrated; every row keeps callback + engine <= total, nested <= callback + engine and max <= total, and
##   the names are unique with one value per name in every column. A finite-fuel aircraft's post-tick filter re-enters
##   the kernel (stage_contact_clear), so integrate_tick shows nested time.
## - The session with the timing off records nothing; reset_method_stats(true) clears earlier counts and
##   reset_method_stats(false) leaves every counter at zero across later ticks.
## --require-native (or OPENRC_REQUIRE_NATIVE=1) fails if the library or method is unavailable; otherwise that is a
## visible skip. "NK10_METHOD_STATS_NATIVE verdict=pass" is printed only after the native checks pass.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const NativeStage := preload("res://sim/native_stage.gd")

const TICKS := 960
const MORE_TICKS := 60
const FLEET := ["stik-glow-61fx-2t", "f4u-corsair-250", "stik-electric-6s"]
const COLUMNS := ["calls", "total_ns", "max_ns", "callback_ns", "engine_ns", "nested_ns"]

var _checks := 0
var _failures := 0
var _field: Dictionary
var _lake: Dictionary
var _world: Dictionary
var _families := {}


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	var required := OS.get_environment("OPENRC_REQUIRE_NATIVE") == "1" \
		or "--require-native" in OS.get_cmdline_user_args()
	var status: Dictionary = NativeStage.library_status()
	if not status.get("ok", false) or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"method_stats"):
		if required:
			printerr("FAIL native method timing is required but unavailable: ", status)
			quit(1)
		else:
			print("NK10_METHOD_STATS_SKIP no verified native library with method timing")
			quit(0)
		return
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	_world = CollisionSetup.build(_field).get("world", {})
	for id: String in FLEET:
		_pair(id)
	_check("the fleet covered a glow, a liquid and an electric aircraft",
		_families.has("glow") and _families.has("liquid") and _families.has("electric"), str(_families))
	print("native method stats: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0 and _checks > 0:
		print("NK10_METHOD_STATS_NATIVE verdict=pass")
	quit(1 if _failures > 0 or _checks == 0 else 0)


func _session(id: String) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.native_clear_marker_enabled = false # the post-tick callback's kernel re-entry is timed here, not the marker
	s.start_choice = Flight.START_RUNWAY
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	var mode: String = "pack" if Catalog.has_battery_mode(id, "pack") else Catalog.default_battery_mode(id)
	s.setup(Catalog.data_for(id, mode), id)
	if not s.aircraft.get("ok", false):
		s.free()
		return null
	s.set_field(_field)
	s.set_lake_context(_lake)
	s.set_collision_world(_world)
	s.reset()
	if s.glow_is_active() and not bool(s.glow_state().get("running", false)):
		s.glow_start()
	return s


func _kernel(s: Node) -> Object:
	return s._native_stage._native


func _tick(s: Node) -> void:
	var dt: float = s.sim.dt()
	s._physics_process(dt)
	s.sim._physics_process(dt)


func _snapshot(s: Node) -> PackedByteArray:
	var sim: Node = s.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.continuous, sim.aux, sim.modes, sim.last_loads,
		sim.fault_reason])


## A takeoff roll, then a climb: rolling ground contact and airborne ticks in one flight.
func _controls(tick: int) -> Dictionary:
	return {roll = 0.0, pitch = 0.25 if tick > 480 else 0.0, yaw = 0.05, throttle = 1.0}


func _pair(id: String) -> void:
	var on := _session(id)
	var off := _session(id)
	var ready: bool = on != null and off != null \
		and on.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE \
		and off.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE \
		and on.sim._native_integrator() != null and off.sim._native_integrator() != null \
		and _kernel(on).has_method("method_stats")
	_check(id + ": two native sessions whose ticks the kernel integrates", ready)
	if not ready:
		for s: Variant in [on, off]:
			if s != null:
				(s as Node).free()
		return
	var family: String = on._native_stage._family
	_families[family] = true
	var holder := {tick = 0}
	for s: Node in [on, off]:
		s.read_raw = func() -> Dictionary: return _controls(holder.tick)
	on._native_stage.reset_method_stats(true)
	off._native_stage.reset_method_stats(false)
	var before := int(_kernel(on).tick_stats().calls)
	var flown := _fly(on, off, holder, TICKS, id + " timing on/off")
	var integrated := int(_kernel(on).tick_stats().calls) - before
	_check(id + ": the pair flew at least 600 ticks", flown >= 600, "%d %s" % [flown, on.sim.fault_reason])
	var stats: Dictionary = on._native_stage.method_stats()
	_check(id + ": the timing is on", stats.get("enabled") == true, str(stats.get("enabled")))
	_check_shape(stats, id)
	var tick_row := _row(stats, "integrate_tick")
	_check(id + ": no tick refused before tick_stats' counter (integrate_tick's calls equal the ticks integrated)",
		integrated > 0 \
		and tick_row.calls == integrated, "%d / %d" % [tick_row.calls, integrated])
	_check(id + ": integrate_tick measured its callbacks and model property reads", tick_row.total_ns > 0 \
		and tick_row.callback_ns > 0 and tick_row.engine_ns > 0, str(tick_row))
	if family in ["glow", "liquid"]:
		var clear := _row(stats, "stage_contact_clear")
		_check(id + ": the post-tick filter re-entered the kernel (stage_contact_clear)", clear.calls > 0, str(clear))
		_check(id + ": integrate_tick carries that re-entry as nested time", tick_row.nested_ns > 0, str(tick_row))
	var silent: Dictionary = off._native_stage.method_stats()
	_check(id + ": the session with the timing off recorded nothing", silent.get("enabled") == false and _all_zero(silent),
		str(silent))
	print("NK10_FLIGHT %s family=%s ticks=%d integrated=%d integrate_tick=%s" % [id, family, flown, integrated,
		str(tick_row)])

	on._native_stage.reset_method_stats(true)
	var cleared: Dictionary = on._native_stage.method_stats()
	_check(id + ": reset_method_stats(true) clears earlier counts", cleared.get("enabled") == true and _all_zero(cleared),
		str(cleared))
	_fly(on, off, holder, MORE_TICKS, id + " after reset(true)")
	_check(id + ": counting resumes after reset_method_stats(true)", _sum(on._native_stage.method_stats(), "calls") > 0)
	on._native_stage.reset_method_stats(false)
	var stopped: Dictionary = on._native_stage.method_stats()
	_check(id + ": reset_method_stats(false) zeroes every counter", stopped.get("enabled") == false and _all_zero(stopped),
		str(stopped))
	_fly(on, off, holder, MORE_TICKS, id + " after reset(false)")
	var still: Dictionary = on._native_stage.method_stats()
	_check(id + ": every counter stays zero with the timing off", still.get("enabled") == false and _all_zero(still),
		str(still))
	on.free()
	off.free()


## Flies both sessions tick by tick and checks byte identity after each; returns the ticks flown.
func _fly(on: Node, off: Node, holder: Dictionary, ticks: int, label: String) -> int:
	var flown := 0
	var mismatched := 0
	var first := ""
	for i in ticks:
		holder.tick = int(on.sim.tick)
		_tick(on)
		_tick(off)
		flown += 1
		if _snapshot(on) != _snapshot(off):
			mismatched += 1
			if first.is_empty():
				first = "tick %d: on %s %s / off %s %s" % [on.sim.tick, str(on.sim.state), on.sim.fault_reason,
					str(off.sim.state), off.sim.fault_reason]
		if not on.sim.fault_reason.is_empty() or not on.crash.is_empty() \
				or not off.sim.fault_reason.is_empty() or not off.crash.is_empty():
			break
	_check(label + ": every tick is byte-identical with the timing on and off", mismatched == 0 and flown > 0,
		"%d of %d %s" % [mismatched, flown, first])
	return flown


## Columnar shape and per-row invariants of one method_stats() answer.
func _check_shape(stats: Dictionary, label: String) -> void:
	var names: Variant = stats.get("names")
	var shaped: bool = typeof(names) == TYPE_PACKED_STRING_ARRAY and not (names as PackedStringArray).is_empty()
	if shaped:
		for column: String in COLUMNS:
			var values: Variant = stats.get(column)
			shaped = shaped and typeof(values) == TYPE_PACKED_INT64_ARRAY \
				and (values as PackedInt64Array).size() == (names as PackedStringArray).size()
	_check(label + ": every column has one value per name", shaped, str(stats.keys()))
	_check(label + ": no scope overflowed", typeof(stats.get("overflow")) == TYPE_INT and int(stats.overflow) == 0,
		str(stats.get("overflow")))
	if not shaped:
		return
	var unique := {}
	for name: String in names:
		unique[name] = true
	_check(label + ": the names are unique", unique.size() == (names as PackedStringArray).size(), str(names))
	_check(label + ": the names include integrate_tick and stage_contact_clear",
		unique.has("integrate_tick") and unique.has("stage_contact_clear"), str(names))
	var broken: PackedStringArray = []
	for i in (names as PackedStringArray).size():
		var calls: int = stats.calls[i]
		var total: int = stats.total_ns[i]
		var outside: int = int(stats.callback_ns[i]) + int(stats.engine_ns[i])
		if outside > total or int(stats.nested_ns[i]) > outside or int(stats.max_ns[i]) > total \
				or (calls == 0 and total != 0) or calls < 0:
			broken.append(names[i])
	_check(label + ": every row keeps callback + engine <= total, nested <= callback + engine and max <= total",
		broken.is_empty(), str(broken))


func _row(stats: Dictionary, name: String) -> Dictionary:
	var names: PackedStringArray = stats.get("names", PackedStringArray())
	var index := names.find(name)
	var out := {name = name}
	for column: String in COLUMNS:
		var values: PackedInt64Array = stats.get(column, PackedInt64Array())
		out[column] = values[index] if index >= 0 and index < values.size() else -1
	return out


func _sum(stats: Dictionary, column: String) -> int:
	var total := 0
	for value: int in stats.get(column, PackedInt64Array()):
		total += value
	return total


func _all_zero(stats: Dictionary) -> bool:
	if typeof(stats.get("names")) != TYPE_PACKED_STRING_ARRAY or int(stats.get("overflow", -1)) != 0:
		return false
	for column: String in COLUMNS:
		var values: Variant = stats.get(column)
		if typeof(values) != TYPE_PACKED_INT64_ARRAY:
			return false
		for value: int in values:
			if value != 0:
				return false
	return true


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])
