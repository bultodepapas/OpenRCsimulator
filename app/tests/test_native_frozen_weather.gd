extends SceneTree
## NK-11i: once the kernel accepted a native stage, NativeStage freezes the live weather providers' guarded containers
## (the field's _config and _atmosphere, the spatial and thermal _config), and the weather guard's plan proves each by
## its identity instead of a deep snapshot (switch NativeStage.native_weather_frozen_enabled).
## - Flights of the glow Stik, the Corsair and the Ugly Stik in gusty, calm and spatial-thermal weather, 1,200 ticks
##   each, are byte-identical per tick in three sessions: frozen with the rule on, frozen with the rule off, and with
##   the freeze off. Frozen, every guarded container is read-only all the way down and the plan proves them by identity
##   (none with the rule off or the freeze off); the counters show every guard pass answered so.
## - A helicopter in gusty weather, frozen and not, flies identically through a reset whose publication rollback
##   compares the provider's values: the frozen containers are kept, not replaced by guard copies.
## Skips (passes) without a verified native library; --require-native fails instead.
## "NK11I_FROZEN_WEATHER_NATIVE verdict=pass" is printed only after the native checks pass.

const Flight := preload("res://sim/flight_session.gd")
const HelicopterSession := preload("res://sim/helicopter_flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const NativeWeather := preload("res://sim/native/native_weather.gd")
const Weather := preload("res://physics/wind_config.gd")

const AIRCRAFT := ["stik-glow-61fx-2t", "f4u-corsair-250", "jensen-das-ugly-stik-60"]
const WEATHER := ["gusty", "calm", "spatial"]
const TICKS := 1200

var _checks := 0
var _failures := 0
var _field: Dictionary
var _native_flights := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	var required := OS.get_environment("OPENRC_REQUIRE_NATIVE") == "1" or "--require-native" in OS.get_cmdline_user_args()
	var status: Dictionary = NativeStage.library_status()
	if not status.get("ok", false) or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"set_weather_frozen_roots"):
		if required:
			printerr("FAIL a verified native library with set_weather_frozen_roots is required: ", status)
			quit(1)
		else:
			print("NK11I_FROZEN_WEATHER_SKIP no verified native library with set_weather_frozen_roots")
			quit(0)
		return
	_field = FieldLoader.load_from().field
	for id: String in AIRCRAFT:
		for weather: String in WEATHER:
			_flights(id, weather)
	_helicopter()
	NativeWeather.freeze_weather_containers = true
	print("native frozen weather: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0 and _native_flights > 0:
		print("NK11I_FROZEN_WEATHER_NATIVE verdict=pass")
	quit(1 if _failures > 0 or (required and _native_flights == 0) else 0)


func _weather_config(weather: String) -> Variant:
	match weather:
		"gusty": return Weather.preset("gusty")
		"spatial": return Weather.preset("spatial-thermal-soaring-v2")
	return null


func _session(id: String, weather: String, freeze: bool) -> Node:
	NativeWeather.freeze_weather_containers = freeze
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.start_choice = Flight.START_AIRBORNE
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	s.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
	s.set_field(_field)
	var config: Variant = _weather_config(weather)
	if config != null:
		_check("%s accepts weather %s" % [id, weather], s.setup_weather(config), s.weather_error)
	s.reset()
	NativeWeather.freeze_weather_containers = true
	if s.glow_is_active() and not bool(s.glow_state().get("running", false)):
		s.glow_start()
	return s


## The guarded provider containers: [label, container].
func _containers(field: RefCounted) -> Array:
	var out := [["field._config", field.get("_config")], ["field._atmosphere", field.get("_atmosphere")]]
	var spatial: Variant = field.get("_spatial")
	if spatial != null:
		out.append(["spatial._config", spatial.get("_config")])
		var thermal: Variant = spatial.get("_thermal_field")
		if thermal != null:
			out.append(["thermal._config", thermal.get("_config")])
	return out


func _deep_read_only(value: Variant) -> bool:
	if value is Dictionary:
		if not (value as Dictionary).is_read_only():
			return false
		for key: Variant in value:
			if not _deep_read_only(value[key]):
				return false
	elif value is Array:
		if not (value as Array).is_read_only():
			return false
		for item: Variant in value:
			if not _deep_read_only(item):
				return false
	return true


func _any_read_only(value: Variant) -> bool:
	if value is Dictionary:
		if (value as Dictionary).is_read_only():
			return true
		for key: Variant in value:
			if _any_read_only(value[key]):
				return true
	elif value is Array:
		if (value as Array).is_read_only():
			return true
		for item: Variant in value:
			if _any_read_only(item):
				return true
	return false


func _flights(id: String, weather: String) -> void:
	var label := "%s/%s" % [id, weather]
	var frozen := _session(id, weather, true)
	var rule_off := _session(id, weather, true)
	var writable := _session(id, weather, false)
	var sessions: Array[Node] = [frozen, rule_off, writable]
	for s: Node in sessions:
		if s.stage_backend_identity().backend != NativeStage.BACKEND_NATIVE:
			_check(label + " flies natively", false, str(s.stage_backend_status()))
			for t: Node in sessions: t.free()
			return
	_native_flights += 1
	rule_off._native_stage.native_weather_frozen_enabled = false
	var containers := _containers(frozen._weather)
	for pair: Array in containers:
		_check("%s: frozen, %s is read-only all the way down" % [label, pair[0]], _deep_read_only(pair[1]))
	for pair: Array in _containers(writable._weather):
		_check("%s: with the freeze off, %s stays writable" % [label, pair[0]], not _any_read_only(pair[1]))
	var expected_roots := containers.size()
	var stats_frozen: Dictionary = frozen._native_stage._native.weather_frozen_stats()
	var stats_rule_off: Dictionary = rule_off._native_stage._native.weather_frozen_stats()
	var stats_writable: Dictionary = writable._native_stage._native.weather_frozen_stats()
	_check(label + ": the frozen plan proves every container root by identity",
		int(stats_frozen.available) == expected_roots and int(stats_frozen.plan_frozen_roots) == expected_roots,
		str(stats_frozen))
	_check(label + ": with the rule off the frozen roots keep their snapshots",
		int(stats_rule_off.available) == expected_roots and int(stats_rule_off.plan_frozen_roots) == 0, str(stats_rule_off))
	_check(label + ": with the freeze off no root is frozen",
		int(stats_writable.available) == 0 and int(stats_writable.plan_frozen_roots) == 0, str(stats_writable))
	var answers: int = frozen._native_stage.native_weather_frozen_answers
	var eligible: int = frozen._native_stage.native_weather_frozen_eligible
	var off_answers: int = rule_off._native_stage.native_weather_frozen_answers
	var off_eligible: int = rule_off._native_stage.native_weather_frozen_eligible
	var holder := {tick = 0}
	for s: Node in sessions:
		s.read_raw = func() -> Dictionary:
			return {roll = 0.05 if holder.tick > 900 else 0.0, pitch = 0.15 if holder.tick > 480 else 0.0, yaw = 0.02,
				throttle = 0.8}
	var mismatched := 0
	var flown := 0
	var first := ""
	for i: int in TICKS:
		holder.tick = int(frozen.sim.tick)
		for s: Node in sessions:
			_tick(s)
		flown += 1
		var a := _snapshot(frozen)
		if a != _snapshot(rule_off) or a != _snapshot(writable):
			mismatched += 1
			if first.is_empty():
				first = "tick %d: %s / %s / %s" % [frozen.sim.tick, frozen.sim.fault_reason, rule_off.sim.fault_reason,
					writable.sim.fault_reason]
		if not frozen.sim.fault_reason.is_empty() or not frozen.crash.is_empty():
			break
	_check(label + ": byte-identical frozen (rule on and off) and writable", mismatched == 0 and flown >= 600,
		"%d of %d %s" % [mismatched, flown, first])
	var served: int = frozen._native_stage.native_weather_frozen_answers - answers
	var asked: int = frozen._native_stage.native_weather_frozen_eligible - eligible
	_check(label + ": frozen, every guard pass proves the roots by identity", served > 0 and served == asked,
		"%d / %d" % [served, asked])
	_check(label + ": rule off, eligible passes and no identity proof",
		rule_off._native_stage.native_weather_frozen_answers == off_answers
		and rule_off._native_stage.native_weather_frozen_eligible - off_eligible == asked,
		"%d / %d" % [rule_off._native_stage.native_weather_frozen_answers - off_answers,
		rule_off._native_stage.native_weather_frozen_eligible - off_eligible])
	_check(label + ": the freeze off makes no guard pass eligible", writable._native_stage.native_weather_frozen_eligible == 0)
	_profile(frozen, rule_off, label)
	print("NK11I_FLIGHT %s ticks=%d served=%d eligible=%d roots=%d" % [label, flown, served, asked, expected_roots])
	for s: Node in sessions: s.free()


## The guard's own profile, frozen against the rule off (an untimed indication here; evidence is taken apart).
func _profile(frozen: Node, rule_off: Node, label: String) -> void:
	var on: Dictionary = frozen._native_stage._native.weather_guard_profile(frozen, 2000)
	var off: Dictionary = rule_off._native_stage._native.weather_guard_profile(rule_off, 2000)
	_check(label + ": the profile reports the frozen roots and drops their snapshots",
		int(on.get("plan_frozen_roots", -1)) > 0 and int(on.get("plan_snapshots", -1)) == 0
		and int(off.get("plan_frozen_roots", -1)) == 0 and int(off.get("plan_snapshots", -1)) > 0,
		"%s / %s" % [str(on.get("plan_snapshots")), str(off.get("plan_snapshots"))])
	print("NK11I_PROFILE %s on: whole=%.0f snapshots=%.0f watches=%d / off: whole=%.0f snapshots=%.0f watches=%d ns" % [
		label, float(on.get("whole_ns", NAN)), float(on.get("snapshots_ns", NAN)), int(on.get("plan_watches", -1)),
		float(off.get("whole_ns", NAN)), float(off.get("snapshots_ns", NAN)), int(off.get("plan_watches", -1))])


func _helicopter() -> void:
	var sessions: Array[Node] = []
	for freeze: bool in [true, false]:
		NativeWeather.freeze_weather_containers = freeze
		var s: Node = HelicopterSession.new()
		s.input_enabled = false
		s.physics_enabled = false
		var ok: bool = s.setup_stage_backend(NativeStage.BACKEND_NATIVE) and s.setup() and s.set_field(_field) \
			and s.setup_weather(Weather.preset("gusty")) and s.set_start_choice("airborne") and s.reset()
		NativeWeather.freeze_weather_containers = true
		sessions.append(s)
		if not ok or s._native_stage == null or not s._native_stage.is_installed():
			_check("the helicopter flies natively (freeze %s)" % freeze, false, str(s.stage_backend_status()))
			for t: Node in sessions: t.free()
			return
	_native_flights += 1
	var frozen: Node = sessions[0]
	var writable: Node = sessions[1]
	var roots := _containers(frozen._weather)
	for pair: Array in roots:
		_check("helicopter: frozen, %s is read-only all the way down" % pair[0], _deep_read_only(pair[1]))
	_check("helicopter: the frozen plan proves its roots by identity",
		int(frozen._native_stage._native.weather_frozen_stats().plan_frozen_roots) == roots.size())
	var identities := []
	for pair: Array in roots: identities.append(pair[1])
	var detail := _helicopter_steps(sessions, 240)
	_check("helicopter: 240 ticks byte-identical frozen and writable", detail.is_empty(), detail)
	for s: Node in sessions:
		_check("helicopter: the reset publishes", s.reset(), s.start_error)
	var kept := true
	var after := _containers(frozen._weather)
	for i: int in roots.size():
		kept = kept and is_same(after[i][1], identities[i]) and _deep_read_only(after[i][1])
	_check("helicopter: the reset's rollback keeps the frozen containers", kept)
	_check("helicopter: native again after the reset", frozen._native_stage != null and frozen._native_stage.is_installed()
		and int(frozen._native_stage._native.weather_frozen_stats().plan_frozen_roots) == roots.size())
	detail = _helicopter_steps(sessions, 240)
	_check("helicopter: 240 ticks after the reset byte-identical", detail.is_empty(), detail)
	for s: Node in sessions: s.free()


func _helicopter_steps(sessions: Array[Node], count: int) -> String:
	for i: int in count:
		var input := PackedFloat64Array([0.01 if i % 4 < 2 else -0.01, 0.005 if i % 6 < 3 else -0.005, 0.0,
			float(sessions[1].commands.throttle)])
		for s: Node in sessions:
			for axis: int in 4: s.commands[["roll", "pitch", "yaw", "throttle"][axis]] = input[axis]
			s.sim.inputs = input.duplicate()
			s.sim.step()
		var a: Node = sessions[0]
		var b: Node = sessions[1]
		if var_to_bytes([a.sim.tick, a.sim.state, a.sim.previous, a.sim.aux, a.sim.continuous, a.sim.modes, a.sim.fault_reason]) \
				!= var_to_bytes([b.sim.tick, b.sim.state, b.sim.previous, b.sim.aux, b.sim.continuous, b.sim.modes, b.sim.fault_reason]):
			return "tick %d: %s / %s" % [a.sim.tick, a.sim.fault_reason, b.sim.fault_reason]
		if not a.sim.fault_reason.is_empty():
			return "fault " + a.sim.fault_reason
	return ""


func _tick(s: Node) -> void:
	var dt: float = s.sim.dt()
	s._physics_process(dt)
	s.sim._physics_process(dt)


func _snapshot(s: Node) -> PackedByteArray:
	var sim: Node = s.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.continuous, sim.aux, sim.modes, sim.last_loads,
		sim.fault_reason, s.crash])


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])
