extends SceneTree
## NK-15: a Club flight with the RC car circuit on the installed native stage, for every fixed-wing aircraft, as the
## menu installs it (circuit, its collision dressing, field, lake).
## - The stock circuit is accepted: a course the kernel cannot decode would silently return players to GDScript.
## - Low over the raised dirt and rolling on it, every tick is byte-identical to the reference session, owns the native
##   stage, and lets the kernel answer the contact step, the substeps and the hull sweep.
## - On every published endpoint the native facts, compressions and ground audio rows equal their references.
## - A hit on the dirt publishes the reference's crash. A checkpoint resumes the same native flight.
## - native_rc_track_enabled off flies the reference; a circuit replaced behind the guard refuses the tick.
## --require-native (or OPENRC_REQUIRE_NATIVE=1) fails without the verified library; otherwise that is a visible skip.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const NativeFallback := preload("res://app_state/native_fallback.gd")
const GroundAudioModel := preload("res://audio/ground_audio_model.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const Crossing := preload("res://physics/rc_track_crossing.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")

const TICKS := 96
const DEEP := ["jensen-das-ugly-stik-60", "p51d-mustang-120", "stik-glow-61fx-2t"]

var _checks := 0
var _failures := 0
var _field: Dictionary
var _lake: Dictionary
var _track: Dictionary
var _world: Dictionary


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	var required := OS.get_environment("OPENRC_REQUIRE_NATIVE") == "1" or "--require-native" in OS.get_cmdline_user_args()
	var status: Dictionary = NativeStage.library_status()
	if not status.ok or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"stage_rc_track_hit"):
		print("NK15_SKIP no verified native library with the circuit: ", status.reason)
		quit(1 if required else 0)
		return
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	var loaded: Dictionary = Track.load_default()
	_check("the stock circuit loads", loaded.ok)
	if not loaded.ok:
		quit(1)
		return
	_track = loaded.track
	var built: Dictionary = CollisionSetup.build(_field, _track)
	_check("the circuit's collision world builds", built.ok)
	_world = built.world
	# --part=k/n flies every nth aircraft, so that hosts can run the fleet in parallel; the default flies all of them.
	var part := PackedStringArray(["0", "1"])
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="): part = argument.trim_prefix("--part=").split("/")
	var flown := 0
	for entry: Dictionary in Catalog.airplane_flyable_entries():
		var id := str(entry.id)
		flown += 1
		if flown % int(part[1]) != int(part[0]): continue
		_pair(id, "low-pass")
		_pair(id, "ground")
	_check("the fixed-wing catalog was flown", flown >= 15, str(flown))
	if part[0] == "0":
		for id: String in DEEP: _pair(id, "impact")
		_checkpoint(DEEP[0])
		_switch_and_guard(DEEP[0])
	print("native RC circuit: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0: print("NK15_NATIVE verdict=pass")
	quit(1 if _failures else 0)


func _session(id: String, regime: String, backend: String) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.cost_observations_enabled = true
	s.setup_stage_backend(backend)
	s.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
	var ready: bool = s.set_field(_field) and s.set_lake_context(_lake) and s.set_collision_world(_world) and s.set_rc_track(_track)
	var grounded: bool = regime == "ground" and s.wheel_count() > 0
	s.start_choice = Flight.START_RUNWAY if grounded else Flight.START_AIRBORNE
	if not grounded: s.start.state = _placed(s.start.state, regime)
	s.reset()
	if grounded: ready = s.sim.reset(_placed(s.sim.state, regime)) and ready
	_check("%s %s starts" % [id, regime], ready and s.is_flyable() and not s.sim.paused and s.crash.is_empty(), s.pause_reason)
	s.read_raw = func() -> Dictionary:
		var tick: int = s.sim.tick
		if regime == "ground": return {roll = 0.0, pitch = 0.1, yaw = 0.4 if tick % 80 < 40 else -0.4, throttle = -0.3}
		return {roll = 0.05 if tick % 60 < 30 else -0.05, pitch = 0.02, yaw = 0.0, throttle = 0.1}
	return s


## Eastbound over the west half at 3 m, or diving into the mounds; on the ground, north from the access road.
func _placed(source: PackedFloat64Array, regime: String) -> PackedFloat64Array:
	var s := source.duplicate()
	var q := RB._att(s)
	var heading := 0.0 if regime == "ground" else 0.5 * PI
	q = M.q_mul(M.q_from_axis_angle(PackedFloat64Array([0.0, 0.0, 1.0]), heading - float(M.q_to_euler(q)[0])), q)
	if regime == "impact": q = M.q_mul(q, M.q_from_axis_angle(PackedFloat64Array([0.0, 1.0, 0.0]), -0.45))
	for axis: int in 4: s[RB.ATT + axis] = q[axis]
	if regime == "ground":
		s[RB.POS] = 30.5
		s[RB.POS + 1] = float(_track.access.east_m)
		s[RB.POS + 2] -= float(Track.sample(_track, s[RB.POS], s[RB.POS + 1]).height_m)
		# Slow enough to stay on the wheels: an electric aircraft that hops with its motor stopped can be refused on
		# touchdown by both backends (the unsupported reverse breakaway in FlightSession._coupled_response).
		s[RB.VEL] = 2.0
	else:
		s[RB.POS] = float(_track.center_north_m) + 4.0
		s[RB.POS + 1] = float(_track.center_east_m) - 14.0
		s[RB.POS + 2] = -3.0 if regime == "low-pass" else -2.0
	return s


func _tick(s: Node) -> bool:
	var before: int = s.sim.tick
	s._physics_process(s.sim.dt())
	s.sim._physics_process(s.sim.dt())
	return s.sim.tick == before + 1


static func _plain(value: Variant, depth := 0) -> Variant:
	if depth > 8: return "deep"
	if value is Object:
		var fields := {}
		for property: Dictionary in value.get_property_list():
			if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE: fields[property.name] = _plain(value.get(property.name), depth + 1)
		return fields
	if value is Dictionary:
		var out := {}
		for key: Variant in value: out[key] = _plain(value[key], depth + 1)
		return out
	if value is Array: return value.map(func(item: Variant) -> Variant: return _plain(item, depth + 1))
	return value


static func _frame(s: Node) -> PackedByteArray:
	var sim: Node = s.sim
	return var_to_bytes([sim.tick, sim.state, sim.aux, sim.continuous, sim.inputs, sim.last_loads, sim.modes,
		str(sim.fault_reason), str(s.pause_reason), _plain(s.crash)])


func _pair(id: String, regime: String) -> void:
	var label := id + " " + regime
	var reference := _session(id, regime, NativeStage.BACKEND_REFERENCE)
	var native := _session(id, regime, NativeStage.BACKEND_NATIVE)
	var status: Dictionary = native.stage_backend_status()
	_check(label + " flies the native stage", status.identity.get("backend") == NativeStage.BACKEND_NATIVE, status.reason)
	if native._native_stage == null:
		reference.free()
		native.free()
		return
	var ran := 0
	var owned := 0
	var facts := 0
	var rows := 0
	var problem := ""
	for i: int in TICKS:
		var advanced: Array = [_tick(reference), _tick(native)]
		if native._native_stage != null and native._native_stage.owns_stage(native): owned += 1
		if _frame(reference) != _frame(native): problem = "tick %d differs" % native.sim.tick
		if not problem.is_empty() or advanced != [true, true]: break
		ran += 1
		problem = _endpoint_difference(native)
		if not native.published_endpoint_facts(native.sim.state).is_empty(): facts += 1
		if not reference.crash.is_empty() or not problem.is_empty(): break
	rows = native.native_audio_row_answers
	var crashed: bool = not reference.crash.is_empty()
	var detail := "%s ran %d owned %d facts %d rows %d crashed %s; %s" % [problem, ran, owned, facts, rows, crashed, native.sim.fault_reason]
	_check(label + " equals the reference on every tick and endpoint", problem.is_empty() and (ran == TICKS or crashed), detail)
	# Endpoint facts describe wheels; an aircraft without them never has any.
	_check(label + " keeps the native stage", owned >= ran and (facts >= ran - 1 if native.wheel_count() > 0 else facts == 0), detail)
	_check(label + " answers every hull sweep", native.native_rc_track_sweep_answers == native.native_rc_track_sweep_eligible
		and not native.native_clear_marker_disabled.has("rc_track"), str(native.native_clear_marker_disabled))
	if regime == "ground" and native.wheel_count() > 0: _check(label + " reads the ground audio rows", rows > ran / 2, detail)
	if regime == "impact":
		_check(label + " hits the raised dirt", crashed and native.native_rc_track_sweep_answers > 0, detail)
	reference.free()
	native.free()


## The native answers for the published endpoint against the session's own reference functions.
func _endpoint_difference(s: Node) -> String:
	var body: PackedFloat64Array = s.sim.state
	var answer: PackedFloat64Array = s.published_endpoint_facts(body)
	if not answer.is_empty():
		var expected := PackedFloat64Array([float(s.air_data(body, s.sim.time()).get("V", NAN))])
		expected.append_array(s.environment.ground(body[0], body[1]))
		expected.append(1.0 if s.gear_collapsed(body) else 0.0)
		expected.append_array(s.gear_compressions(body))
		if var_to_bytes(answer) != var_to_bytes(expected): return "endpoint facts at tick %d: %s / %s" % [s.sim.tick, answer, expected]
	var native: Array = GroundAudioModel.snapshot_contacts(s, {})
	s.native_wheel_rows_enabled = false
	s.native_audio_rows_enabled = false
	var approach: bool = s.native_approach_speeds_enabled
	s.native_approach_speeds_enabled = false
	var reference: Array = GroundAudioModel.snapshot_contacts(s, {})
	s.native_wheel_rows_enabled = true
	s.native_audio_rows_enabled = true
	s.native_approach_speeds_enabled = approach
	return "" if var_to_bytes(native) == var_to_bytes(reference) else "ground audio rows at tick %d" % s.sim.tick


func _checkpoint(id: String) -> void:
	var s := _session(id, "ground", NativeStage.BACKEND_NATIVE)
	for i: int in 30: _tick(s)
	var saved: Dictionary = s.checkpoint()
	var inputs: Array[PackedFloat64Array] = []
	for i: int in 40:
		_tick(s)
		inputs.append(s.sim.inputs.duplicate())
	var first := [s.sim.tick, s.sim.state, s.sim.aux, s.sim.continuous, s.sim.last_loads, s.sim.modes].duplicate(true)
	var restored: bool = not saved.is_empty() and s.restore_checkpoint(saved)
	# A restored session waits for its recorded inputs.
	for input: PackedFloat64Array in inputs:
		s.sim.inputs = input.duplicate()
		s.sim.step()
	var second := [s.sim.tick, s.sim.state, s.sim.aux, s.sim.continuous, s.sim.last_loads, s.sim.modes]
	_check("a checkpoint on the circuit resumes the native flight", restored and var_to_bytes(second) == var_to_bytes(first)
		and s.stage_backend_identity().get("backend") == NativeStage.BACKEND_NATIVE,
		"restored %s ticks %s %s %s" % [restored, first[0], second[0], s.sim.fault_reason])
	s.free()


func _switch_and_guard(id: String) -> void:
	var s := _session(id, "low-pass", NativeStage.BACKEND_NATIVE)
	s.native_rc_track_enabled = false
	s.reset()
	var off: Dictionary = s.stage_backend_status()
	_check("the switch returns the flight to the reference", off.identity.get("backend") == NativeStage.BACKEND_REFERENCE
		and NativeFallback.classify(off) == "domain", str(off))
	s.native_rc_track_enabled = true
	s.reset()
	_check("and back", s.stage_backend_identity().get("backend") == NativeStage.BACKEND_NATIVE, s.stage_backend_error)
	_check("a tick flies before the change", _tick(s))
	var other: Dictionary = _track.duplicate(true)
	other.pad_height_m = float(other.pad_height_m) + 0.001
	_check("another circuit is refused in flight", not s.set_rc_track(other) and not s.set_rc_track({}))
	s._rc_track = other
	var before: int = s.sim.tick
	_tick(s)
	_check("a circuit replaced behind the guard refuses the tick", s.sim.tick == before and not str(s.sim.fault_reason).is_empty(),
		str(s.sim.fault_reason))
	s.free()
	# A course from a newer format: the reference flies it, and the fallback reads as an outdated library.
	var newer := _session(id, "low-pass", NativeStage.BACKEND_NATIVE)
	var course: Dictionary = _track.duplicate(true)
	course.camber_m = 0.1
	_check("a newer course is installed", newer.set_rc_track(course))
	newer.reset()
	var refused: Dictionary = newer.stage_backend_status()
	_check("its unknown key is named", str(refused.reason).contains("camber_m"), str(refused.reason))
	_check("and reported as an outdated native build", NativeFallback.classify(refused) == "stale")
	newer.free()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)
