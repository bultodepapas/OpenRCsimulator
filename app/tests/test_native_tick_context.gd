extends SceneTree
## NK-11 step 5: the fixed-wing tick context installed in one kernel call (set_flight_tick) from the guarded pre-step
## instead of the family adapters' two or three setters. On the production field, lake and scenery world with soft hull
## contacts, for the glow Stik, the Corsair (liquid piston), the Avanti (liquid turbine), the finite-pack electric Stik
## and the Ugly Stik, from the runway and in the air:
## - two native sessions, one with native_flight_tick_enabled off, fly byte-identical checkpoints, contact events and
##   kernel stage and context counts per tick; the driven one installs every context in one call and never calls
##   the family setters, the reference one never calls set_flight_tick;
## - an unbound plan mid-flight refuses every later call and the setters keep the flight identical;
## - malformed calls (deflections, aux, a tick tag below 1) refuse, and a context tagged for another tick or time makes
##   integrate_tick refuse.
## Skips (passes) without a verified native library that has set_flight_tick.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const NativeStage := preload("res://sim/native_stage.gd")

const AIRCRAFT := ["stik-glow-61fx-2t", "f4u-corsair-250", "sebart-avanti-s-a200-p100rx", "stik-electric-6s@pack",
	"jensen-das-ugly-stik-60"]
const TICKS := 900
const SETTERS := ["set_tick_context", "set_power_context", "set_glow_context", "set_preview_context"]

var _checks := 0
var _failures := 0
var _field: Dictionary
var _lake: Dictionary
var _world: Dictionary


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)
	else:
		print("ok ", label)


func _run() -> void:
	if not NativeStage.library_status().get("ok", false) \
			or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"set_flight_tick"):
		print("NK11_CONTEXT_SKIP no native library with set_flight_tick")
		quit(0)
		return
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	_world = CollisionSetup.build(_field).get("world", {})
	for spec: String in AIRCRAFT:
		for start: String in [Flight.START_RUNWAY, Flight.START_AIRBORNE]:
			_pair(spec, start)
		_malformed(spec)
		_context_probe(spec)
	print("NK11_CONTEXT_OK" if _failures == 0 else "NK11_CONTEXT_FAILED")
	print("native tick context: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 or _checks == 0 else 0)


func _session(spec: String, start: String, lean: bool) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.start_choice = start
	s.native_flight_tick_enabled = lean
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	var parts: PackedStringArray = spec.split("@")
	s.setup(Catalog.data_for(parts[0], parts[1] if parts.size() > 1 else Catalog.default_battery_mode(parts[0])), parts[0])
	if not s.aircraft.get("ok", false):
		s.free()
		return null
	s.set_field(_field)
	s.set_lake_context(_lake)
	s.set_collision_world(_world)
	s.reset()
	if not s.is_flyable():
		s.free()
		return null
	if s.glow_is_active() and not bool(s.glow_state().get("running", false)):
		s.glow_start()
	return s


func _tick(s: Node) -> void:
	var dt: float = s.sim.dt()
	s._physics_process(dt)
	s.sim._physics_process(dt)


func _kernel(s: Node) -> Object:
	return s._native_stage._native


func _calls(s: Node, name: String) -> int:
	var stats: Dictionary = s._native_stage.method_stats()
	var names: PackedStringArray = stats.get("names", PackedStringArray())
	var index := names.find(name)
	return int(stats.calls[index]) if index >= 0 else -1


func _snapshot(s: Node) -> PackedByteArray:
	return var_to_bytes([s.checkpoint(), s.contact_events(), s.sim.fault_reason, s.sim.paused, s.crash.is_empty(),
		s._native_stage.stage_stats().get("stage_calls"), s._native_stage.stage_stats().get("context_calls")])


func _pair(spec: String, start: String) -> void:
	var label := "%s %s" % [spec, start]
	var a := _session(spec, start, true)
	var b := _session(spec, start, false)
	var ready: bool = a != null and b != null and a.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE \
		and b.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE and a._native_stage.flight_tick_native != null
	_check(label + ": two native sessions with the one-call context bound", ready,
		"" if a == null else str(a.stage_backend_status()))
	if not ready:
		for s: Node in [a, b]:
			if s != null:
				s.free()
		return
	var runway := start == Flight.START_RUNWAY
	var raw := func() -> Dictionary:
		return {roll = 0.0, pitch = 0.2, yaw = 0.0, throttle = 1.0} if runway \
			else {roll = 0.03, pitch = 0.02, yaw = 0.0, throttle = 0.6}
	a.read_raw = raw
	b.read_raw = raw
	for s: Node in [a, b]:
		s._native_stage.reset_method_stats(true)
	var answers_before: int = a.native_flight_tick_answers
	var eligible_before: int = a.native_flight_tick_eligible
	var mismatched := 0
	var first := ""
	var unbound_at := TICKS - 150
	var refusals_before := 0
	for i in TICKS:
		if i == unbound_at:
			refusals_before = int(_kernel(a).flight_tick_stats().refusals)
			_kernel(a).prepare_flight_tick({}) # an unbound plan: every later context goes through the setters
		_tick(a)
		_tick(b)
		if _snapshot(a) != _snapshot(b):
			mismatched += 1
			if first.is_empty():
				first = "tick %d: %s / %s" % [a.sim.tick, a.sim.fault_reason, b.sim.fault_reason]
		if not a.sim.fault_reason.is_empty() or not a.crash.is_empty():
			break
	var flown: int = a.sim.tick
	var answers: int = a.native_flight_tick_answers - answers_before
	var detail := "ticks=%d answers=%d %s" % [flown, answers, str(_kernel(a).flight_tick_stats())]
	_check(label + ": every tick is byte-identical with the one-call context on and off", mismatched == 0, first + " " + detail)
	_check(label + ": the one-call context answered every tick before the unbinding",
		answers == mini(flown, unbound_at) and flown > unbound_at, detail)
	_check(label + ": every tick offered the context (rule 5 eligible)",
		a.native_flight_tick_eligible - eligible_before == flown and b.native_flight_tick_eligible == 0, detail)
	_check(label + ": the unbound plan refused every later tick",
		int(_kernel(a).flight_tick_stats().refusals) - refusals_before == flown - unbound_at, detail)
	var setters_a := 0
	var setters_b := 0
	for name: String in SETTERS:
		setters_a += maxi(0, _calls(a, name))
		setters_b += maxi(0, _calls(b, name))
	var context_calls := _calls(b, "set_tick_context")
	_check(label + ": the driven session called the family setters only after the unbinding",
		_calls(a, "set_flight_tick") == flown and _calls(a, "set_tick_context") == flown - unbound_at
		and setters_a <= (flown - unbound_at) * 3, "set_flight_tick=%d setters=%d" % [_calls(a, "set_flight_tick"), setters_a])
	_check(label + ": the reference session never called set_flight_tick",
		_calls(b, "set_flight_tick") == 0 and context_calls == flown and setters_b >= flown, "setters=%d" % setters_b)
	print("NK11_CONTEXT_PAIR %s ticks=%d answers=%d setters_driven=%d setters_reference=%d alt=%.1f" % [label, flown,
		answers, setters_a, setters_b, -a.sim.state[2]])
	a.free()
	b.free()


## The same aux, inputs, state and power installed through the family setters and through set_flight_tick give the
## kernel the same tick context: one stage evaluation (stage_substep_probe: the substep count and the whole stage
## dictionary, with the liquid preview where it is captured) is byte-identical, with the engine running and stopped.
func _context_probe(spec: String) -> void:
	var s := _session(spec, Flight.START_AIRBORNE, true)
	if s == null or s._native_stage == null or s._native_stage.flight_tick_native == null:
		_check(spec + ": a native session for the context probe", false)
		if s != null:
			s.free()
		return
	s.read_raw = func() -> Dictionary: return {roll = 0.1, pitch = 0.05, yaw = 0.02, throttle = 0.7}
	for i in 30:
		_tick(s)
	var k: Object = _kernel(s)
	var sim: Node = s.sim
	var running: bool = s.engine_running
	var previews := 0
	for engine: bool in [true, false]:
		s.engine_running = engine
		var aux: PackedFloat64Array = sim.aux
		var reference_ok: bool = s._native_stage.tick_context(s, aux, sim.inputs)
		var reference: Array = k.stage_substep_probe(sim.model, sim.state, sim.continuous, aux, sim.time(), sim.dt())
		var flags: int = (1 if s.engine_running else 0) | (2 if s.failure_power_cut_active() else 0)
		var lean_ok: bool = k.set_flight_tick(sim.tick + 1, aux, sim.inputs, s._packed_deflections(aux), sim.state,
			sim.continuous, sim.time(), s.propulsion_throttle(), flags)
		var lean: Array = k.stage_substep_probe(sim.model, sim.state, sim.continuous, aux, sim.time(), sim.dt())
		if reference.size() == 2 and reference[1] is Dictionary and (reference[1] as Dictionary).has("stage_context"):
			previews += 1
		_check("%s engine %s: the one-call context evaluates the stage as the setters' context does" % [spec, engine],
			reference_ok and lean_ok and reference.size() == 2 and var_to_bytes(reference) == var_to_bytes(lean),
			"%s / %s" % [str(reference).left(400), str(lean).left(400)])
	s.engine_running = running
	if spec == "f4u-corsair-250":
		_check(spec + ": the liquid piston's preview was captured and compared", previews > 0)
	s.free()


## Malformed calls refuse; a context of another tick or time makes integrate_tick refuse before any evaluation.
func _malformed(spec: String) -> void:
	var s := _session(spec, Flight.START_AIRBORNE, true)
	if s == null or s._native_stage == null or s._native_stage.flight_tick_native == null:
		_check(spec + ": a native session for the malformed calls", false)
		if s != null:
			s.free()
		return
	for i in 10:
		_tick(s)
	var k: Object = _kernel(s)
	var sim: Node = s.sim
	var deflections: PackedFloat64Array = s._packed_deflections(sim.aux)
	var flags: int = 1 if s.engine_running else 0
	var refusals: int = int(k.flight_tick_stats().refusals)
	var short: PackedFloat64Array = deflections.slice(0, 3)
	var aux: PackedFloat64Array = sim.aux
	var bad_aux: PackedFloat64Array = aux.slice(0, aux.size() - 1)
	_check(spec + ": short deflections refuse", not k.set_flight_tick(sim.tick + 1, sim.aux, sim.inputs, short, sim.state,
		sim.continuous, sim.time(), 0.5, flags))
	_check(spec + ": a short aux refuses", not k.set_flight_tick(sim.tick + 1, bad_aux, sim.inputs, deflections, sim.state,
		sim.continuous, sim.time(), 0.5, flags))
	_check(spec + ": a tick tag below 1 refuses", not k.set_flight_tick(0, sim.aux, sim.inputs, deflections, sim.state,
		sim.continuous, sim.time(), 0.5, flags))
	_check(spec + ": each malformed call counted as a refusal", int(k.flight_tick_stats().refusals) - refusals == 3,
		str(k.flight_tick_stats()))
	for case: Array in [[sim.tick + 2, sim.time(), "another tick"], [sim.tick + 1, sim.time() + sim.dt(), "another time"]]:
		var stale: int = int(k.flight_tick_stats().stale)
		var installed: bool = k.set_flight_tick(case[0], sim.aux, sim.inputs, deflections, sim.state, sim.continuous,
			case[1], s.propulsion_throttle(), flags)
		var answer: Dictionary = k.integrate_tick(sim.model, sim.state, sim.continuous, sim.aux, sim.time(), sim.dt(),
			sim.tick, sim.mass, sim.gravity, sim.inertia, sim._inertia_inv)
		_check("%s: a context for %s refuses integrate_tick" % [spec, case[2]],
			installed and answer.is_empty() and int(k.flight_tick_stats().stale) == stale + 1, str(k.flight_tick_stats()))
	s.free()
