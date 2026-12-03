extends SceneTree
## NK-11 step 6: the clear-contact proof inside integrate_tick. When the post-tick callback is the session's own and the
## tick context carries the session's conditions, the kernel proves the contact step clear itself, skips the callback
## and leaves a marker; the session applies the callback's bookkeeping at the top of _on_sim_stepped (or _on_sim_faulted).
## On the production field, lake and scenery world with soft hull contacts, for the glow Stik, the Corsair, the Avanti,
## the finite-pack electric Stik and the Ugly Stik:
## - two native sessions on their own callbacks, one with native_clear_marker_enabled, fly byte-identical checkpoints,
##   contact events and every contact bookkeeping field after each published tick: in the air, from the runway, landing,
##   nosing over (hull contact), touching the lake and cycling the retractable gear. Each answered tick calls no
##   post-tick GDScript (the session's own clear proof is not asked); every other tick reaches the reference callback,
##   and each contact regime but the runway roll does so somewhere in the fleet; in the air at least 99% of ticks are
##   answered;
## - the proof's mode bits and answers equal the session's own computation over random endpoints, with and without the
##   lake and the world, near the lake threshold and at each retractable gear pose;
## - a fault after the post-tick stage leaves the same session fields as the reference;
## - a configuration change mid-flight refuses the stale binding (guard), a replaced propeller disc refuses the marker,
##   and an equal collision world installed mid-flight is rebound.
## Skips (passes) without a verified native library that has prepare_clear_plan.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const NativeConfiguration := preload("res://sim/native/native_configuration.gd")
const SceneryCollision := preload("res://sim/scenery_collision.gd")
const LakeCollision := preload("res://sim/lake_collision.gd")
const SimulationScript := preload("res://sim/simulation.gd")
const VehicleModel := preload("res://sim/vehicle_model.gd")
const RB := preload("res://physics/rigid_body.gd")
const GlowFlight := preload("res://physics/glow/flight.gd")

const AIRCRAFT := ["stik-glow-61fx-2t", "f4u-corsair-250", "sebart-avanti-s-a200-p100rx", "stik-electric-6s@pack",
	"jensen-das-ugly-stik-60"]
const REASON_GEAR := 6
const SAMPLES := 1500

var _checks := 0
var _failures := 0
var _rng := RandomNumberGenerator.new()
var _field: Dictionary
var _lake: Dictionary
var _world: Dictionary
var _reached := {}
var _quiet := {}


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
			or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"prepare_clear_plan"):
		print("NK11_MARKER_SKIP no native library with the clear marker")
		quit(0)
		return
	_rng.seed = 1106
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	_world = CollisionSetup.build(_field).get("world", {})
	for spec: String in AIRCRAFT:
		for scenario: String in ["trim", "runway", "landing", "nose_over", "lake", "gear"]:
			_flight(spec, scenario)
		_oracle(spec, true, true)
		_oracle(spec, false, true)
		_oracle(spec, false, false)
		_fault_after_post_tick(spec)
	# Contact regimes over the fleet: some ticks of each reached the reference callback (landings and the nose-over
	# through the hull terminal, every lake touch, the gear in transit). Runway rolls are answered (NK-11d).
	for scenario: String in ["landing", "nose_over", "lake", "gear"]:
		_check("the fleet's %s ticks reached the reference callback" % scenario, int(_reached.get(scenario, 0)) > 0,
			str(_reached))
	_check("the fleet's ground contacts answered quiet hull terminals", int(_quiet.get("runway", 0)) > 0
		and int(_quiet.get("nose_over", 0)) > 0 and int(_quiet.get("landing", 0)) > 0, str(_quiet))
	_stale_binding("f4u-corsair-250")
	_stale_binding("stik-glow-61fx-2t")
	print("NK11_MARKER_OK" if _failures == 0 else "NK11_MARKER_FAILED")
	print("native clear marker: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 or _checks == 0 else 0)


func _session(spec: String, start: String, marker: bool, lake := true, world := true) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.start_choice = start
	s.native_clear_marker_enabled = marker
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	var parts: PackedStringArray = spec.split("@")
	s.setup(Catalog.data_for(parts[0], parts[1] if parts.size() > 1 else Catalog.default_battery_mode(parts[0])), parts[0])
	if not s.aircraft.get("ok", false):
		s.free()
		return null
	s.set_field(_field)
	if lake:
		s.set_lake_context(_lake)
	if world:
		s.set_collision_world(_world)
	s.reset()
	if not s.is_flyable() or s.stage_backend_identity().backend != NativeStage.BACKEND_NATIVE:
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


func _bound_calls(s: Node, name: String) -> int:
	var stats: Dictionary = s._native_stage.method_stats()
	var names: PackedStringArray = stats.get("names", PackedStringArray())
	var index := names.find(name)
	return int(stats.calls[index]) if index >= 0 else -1


## Objects by their script properties, Callables by name.
func _plain(value: Variant) -> Variant:
	if value is Object:
		return _plain(inst_to_dict(value)) if value.get_script() != null else value.get_class()
	if value is Callable:
		return str(value.get_method())
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _plain(value[key])
		return out
	if value is Array:
		return value.map(_plain)
	return value


## Every field the post-tick callback's clear path writes, and what _on_sim_stepped publishes from them.
func _bookkeeping(s: Node) -> Array:
	return [s._pending_contact_tick, _plain(s._pending_crash), s._pending_crash_state, _plain(s._pending_scenery_event),
		_plain(s._pending_lake_event), s._pending_scenery_damage, s._pending_scenery_tick, s._resolving_contact,
		s._terminal_before_values, _plain(s._last_scenery_event), _plain(s._last_lake_event),
		s.native_clear_contact_answers, s.native_terminal_quiet_answers, _plain(s.crash), s._scenery_damage,
		s._native_clear_marker, s.pause_reason]


func _snapshot(s: Node) -> PackedByteArray:
	return var_to_bytes([s.checkpoint(), _plain(s.contact_events()), s.sim.fault_reason, s.sim.paused, _bookkeeping(s)])


func _controls(scenario: String) -> Callable:
	match scenario:
		"runway":
			return func() -> Dictionary: return {roll = 0.0, pitch = 0.2, yaw = 0.0, throttle = 1.0}
		"landing", "lake":
			return func() -> Dictionary: return {roll = 0.0, pitch = -0.05, yaw = 0.0, throttle = 0.0}
		"nose_over":
			return func() -> Dictionary: return {roll = 0.0, pitch = -1.0, yaw = 0.0, throttle = 1.0}
	return func() -> Dictionary: return {roll = 0.03, pitch = 0.02, yaw = 0.0, throttle = 0.6}


func _place(s: Node, scenario: String) -> void:
	var body: PackedFloat64Array = s.sim.state.duplicate()
	if scenario == "landing":
		body[RB.POS + 2] = -3.0
		body[RB.VEL] = 15.0
		body[RB.VEL + 2] = 2.0
	elif scenario == "lake":
		var bank: PackedFloat64Array = LakeCollision._polygon_bounds(_lake.bank_ne_m)
		body[RB.POS] = 0.5 * (bank[0] + bank[1])
		body[RB.POS + 1] = 0.5 * (bank[2] + bank[3])
		body[RB.POS + 2] = float(_lake.water_level_down_m) - 2.5
		body[RB.VEL] = 12.0
		body[RB.VEL + 2] = 2.5
	else:
		return
	s.sim.reset(body)


func _flight(spec: String, scenario: String) -> void:
	var label := "%s %s" % [spec, scenario]
	var start: String = Flight.START_RUNWAY if scenario in ["runway", "nose_over"] else Flight.START_AIRBORNE
	var a := _session(spec, start, true)
	var b := _session(spec, start, false)
	if a == null or b == null:
		_check(label + ": two native sessions", false)
		for s: Node in [a, b]:
			if s != null:
				s.free()
		return
	if scenario == "gear" and not a.gear_is_retractable():
		a.free()
		b.free()
		return
	var bound: bool = a._native_stage._clear_marker_bound and a._native_stage.flight_tick_native != null
	_check(label + ": the clear plan is bound on the session's own callbacks", bound, str(_kernel(a).clear_marker_stats()))
	for s: Node in [a, b]:
		_place(s, scenario)
		s.read_raw = _controls(scenario)
		s._native_stage.reset_method_stats(true)
	var before: Dictionary = _kernel(a).clear_marker_stats()
	var reference_before: Dictionary = _kernel(b).clear_marker_stats()
	var session_before: int = a.native_clear_marker_answers
	var eligible_before: int = a.native_clear_marker_eligible
	var ticks: int = {trim = 1200, runway = 1200, landing = 720, nose_over = 720, lake = 720, gear = 1500}[scenario]
	var mismatched := 0
	var first := ""
	for i in ticks:
		if scenario == "gear" and i in [10, 700]:
			for s: Node in [a, b]:
				s.set_gear_down(i == 700)
		_tick(a)
		_tick(b)
		if _snapshot(a) != _snapshot(b):
			mismatched += 1
			if first.is_empty():
				first = "tick %d: %s / %s" % [a.sim.tick, str(_bookkeeping(a)).left(300), str(_bookkeeping(b)).left(300)]
		if not a.sim.fault_reason.is_empty() or not a.crash.is_empty() or not b.crash.is_empty():
			break
	var after: Dictionary = _kernel(a).clear_marker_stats()
	var delta := {}
	for key: String in after:
		if typeof(after[key]) == TYPE_INT:
			delta[key] = int(after[key]) - int(before.get(key, 0))
	var flown: int = a.sim.tick
	var answered: int = delta.answers + delta.quiet
	var references: int = delta.reference_calls
	var detail := "ticks=%d %s session_disabled=%s stage=%s" % [flown, str(delta), str(a.native_clear_marker_disabled),
		str(a._native_stage.clear_marker_refusals)]
	_check(label + ": every tick and bookkeeping field is byte-identical with the marker on and off", mismatched == 0,
		first + " " + detail)
	_check(label + ": the session applied every marker", a.native_clear_marker_answers - session_before == answered, detail)
	_check(label + ": each tick was answered or reached the reference callback once", answered + references == flown, detail)
	_check(label + ": the session's own proof ran only inside reference callbacks (no post-tick GDScript on answered ticks)",
		_bound_calls(a, "stage_contact_clear") <= references, "stage_contact_clear=%d %s" % [
			_bound_calls(a, "stage_contact_clear"), detail])
	_check(label + ": the switch off never answers", int(_kernel(b).clear_marker_stats().answers) == int(reference_before.answers)
		and b.native_clear_marker_answers == 0)
	_check(label + ": every tick carried the session's conditions (rule 5 eligible)",
		a.native_clear_marker_eligible - eligible_before == flown, detail)
	if scenario == "trim":
		_check(label + ": at least 99% of airborne ticks answered natively", answered * 100 >= flown * 99, detail)
	_reached[scenario] = int(_reached.get(scenario, 0)) + references
	_quiet[scenario] = int(_quiet.get(scenario, 0)) + int(delta.quiet)
	if scenario == "gear":
		_check(label + ": gear-transit ticks reached the reference callback", int(delta.get("gear", 0)) > 0, detail)
	print("NK11_MARKER_COUNTS %s %s" % [label, detail])
	a.free()
	b.free()


## The kernel's proof (clear_marker_probe: [mode, answer or -reason]) against the session's own computation of the same
## mode bits and the native proof it calls with the session's own arguments (NativeStage.clear_contact_step).
func _oracle(spec: String, lake: bool, world: bool) -> void:
	var label := "%s oracle lake=%s world=%s" % [spec, lake, world]
	var s := _session(spec, Flight.START_RUNWAY, true, lake, world)
	if s == null:
		_check(label + ": a native session", false)
		return
	for i in 20:
		_tick(s)
	var model: RefCounted = s.sim.model
	if not model.post_tick.is_valid() and not model.post_tick_joint.is_valid():
		s.free() # no collision query: no post-tick filter to answer
		return
	var sim: Node = s.sim
	var plan: Dictionary = s.native_clear_plan()
	_check(label + ": the bound lake threshold is the session's, bit for bit",
		var_to_bytes(plan.lake_threshold) == var_to_bytes(s._contact_lake_threshold()))
	var next: PackedFloat64Array = s._kernel_pre_step(sim.aux, sim.inputs, sim.dt()) # this tick's context and session bits
	_check(label + ": the guarded pre-step installed the context", next.size() == sim.aux.size())
	var sampled: bool = model.post_tick_joint.is_valid()
	var index: int = s._liquid_index() if s.liquid_fuel_is_active() else 1
	var origin: PackedFloat64Array = sim.state.duplicate()
	var values: PackedFloat64Array = sim.continuous.duplicate()
	var threshold: float = s._contact_lake_threshold()
	var bank: PackedFloat64Array = LakeCollision._polygon_bounds(_lake.bank_ne_m)
	var mismatched := 0
	var first := ""
	var answers := {}
	var poses: Array = [-1.0]
	if s.gear_is_retractable():
		poses = [1.0, 0.0, 0.5]
	for pose: float in poses:
		var aux: PackedFloat64Array = sim.aux.duplicate()
		if pose >= 0.0:
			aux[s.gear_aux_index()] = pose
		var saved: PackedFloat64Array = sim.aux
		sim.aux = aux # current_landing_gear reads sim.aux, as it does inside the tick
		for i in SAMPLES:
			var previous := origin.duplicate()
			var kind := i % 5
			if kind == 0 and not _lake.is_empty(): # over the lake bank, around the lake threshold
				previous[RB.POS] = lerpf(bank[0], bank[1], _rng.randf())
				previous[RB.POS + 1] = lerpf(bank[2], bank[3], _rng.randf())
				previous[RB.POS + 2] = (threshold if is_finite(threshold) else 0.0) - _rng.randf_range(0.0, 3.0)
			elif kind == 1:
				previous[RB.POS] += _rng.randf_range(-250.0, 250.0)
				previous[RB.POS + 1] += _rng.randf_range(-250.0, 250.0)
				previous[RB.POS + 2] = -_rng.randf_range(0.0, 25.0)
			elif kind == 2:
				previous[RB.POS + 2] = -_rng.randf_range(25.0, 150.0)
			else:
				previous[RB.POS] += _rng.randf_range(-30.0, 30.0)
				previous[RB.POS + 2] += _rng.randf_range(-0.3, 0.3)
			for k in 3:
				previous[RB.VEL + k] = _rng.randf_range(-30.0, 30.0)
			var candidate := previous.duplicate()
			for k in 3:
				candidate[RB.POS + k] += previous[RB.VEL + k] / 240.0
			var after_values := values.duplicate()
			if sampled and i % 17 == 0:
				after_values[index] = [-1.0, NAN, 1.0e6][i % 3]
			elif sampled:
				after_values[index] = maxf(0.0, values[index] - _rng.randf_range(0.0, 0.001))
			var probe: PackedInt64Array = _kernel(s).clear_marker_probe(model, previous, candidate, values if sampled \
				else PackedFloat64Array(), after_values if sampled else PackedFloat64Array(), aux, sim.tick)
			var expected := _expected(s, sampled, previous, candidate, values, after_values, pose)
			var answer: int = probe[1] if probe.size() == 2 else -99
			answers[answer] = int(answers.get(answer, 0)) + 1
			if probe.size() != 2 or probe[0] != expected[0] or maxi(answer, 0) != expected[1] \
					or (pose == 0.5 and answer != -REASON_GEAR):
				mismatched += 1
				if first.is_empty():
					first = "sample %d pose %s: kernel %s / session %s" % [i, pose, str(probe), str(expected)]
		sim.aux = saved
	_check(label + ": the kernel's mode bits and answers equal the session's", mismatched == 0, first + " " + str(answers))
	_check(label + ": both clear and refused endpoints were compared", answers.has(1) or answers.has(2), str(answers))
	s.free()


## [mode, answer] of FlightSession._clear_contact_step for these endpoints, computed as it computes them.
func _expected(s: Node, sampled: bool, previous: PackedFloat64Array, candidate: PackedFloat64Array,
		values: PackedFloat64Array, after_values: PackedFloat64Array, pose: float) -> Array:
	var mode := 1 if sampled else 0
	var store_index := 0
	if sampled:
		if s.liquid_fuel_is_active():
			mode |= 2
			store_index = s._liquid_index()
		elif s.glow_is_active():
			mode |= 4
			store_index = GlowFlight.SIZE + s.wheel_count()
	var world: Dictionary = s._collision_world
	if not world.is_empty() and not world.proxies.is_empty():
		mode |= 8
		if sampled and SceneryCollision._world_is_valid(world):
			mode |= 32
	if not s._lake.is_empty():
		mode |= 16
		if sampled and s._lake_definition_valid() and s.sim.dt() > 0.0:
			mode |= 64
	var hull_reach: float = NAN
	if sampled and not s._hull_contact.is_empty():
		mode |= 128
		hull_reach = float(s._hull_contact.reach)
	if pose == 0.5:
		return [0, 0]
	var answer: int = s._native_stage.clear_contact_step(s, previous, candidate, s.aircraft.model.crash_hull,
		s._contact_probe_reach(), s._contact_lake_threshold(), s._lake_bank_bounds, values if sampled \
		else PackedFloat64Array(), after_values if sampled else PackedFloat64Array(), mode, store_index, hull_reach)
	return [mode, answer]


## A bare Simulation restored from the session's checkpoint runs one tick on the session's own callbacks whose auxiliary
## projection fails after the post-tick stage; its fault reaches the session's own handler. The session's fields end as
## the reference's.
func _fault_after_post_tick(spec: String) -> void:
	var label := spec + " fault after the post-tick stage"
	var results: Array = []
	for marker: bool in [true, false]:
		var s := _session(spec, Flight.START_AIRBORNE, marker)
		if s == null:
			_check(label + ": a native session", false)
			return
		for i in 60:
			_tick(s)
		var model: RefCounted = s.sim.model
		if not model.post_tick.is_valid() and not model.post_tick_joint.is_valid():
			s.free()
			return
		var checkpoint: Dictionary = s.sim.checkpoint()
		var b: Node = SimulationScript.new()
		var m: RefCounted = VehicleModel.new()
		for property: Dictionary in model.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				m.set(property.name, model.get(property.name))
		m.events = model.events.duplicate()
		m.pre_tick = func(a: PackedFloat64Array, inputs: PackedFloat64Array, dt: float) -> Variant:
			return s._kernel_pre_step(a, inputs, dt)
		b.mass = s.sim.mass
		b.inertia = s.sim.inertia.duplicate()
		b.gravity = s.sim.gravity
		b.continuous = checkpoint.get("continuous", PackedFloat64Array()).duplicate()
		b.aux = checkpoint.get("aux", PackedFloat64Array()).duplicate()
		b.modes = checkpoint.get("modes", PackedInt64Array()).duplicate()
		if not b.set_model(m) or not b.restore_checkpoint(checkpoint):
			_check(label + ": the bare kernel restores the checkpoint", false)
			b.free()
			s.free()
			return
		m.block_aux = func(_c: PackedFloat64Array, _a: PackedFloat64Array) -> Variant: return PackedFloat64Array([NAN])
		b.faulted.connect(s._on_sim_faulted)
		b.native_tick_enabled = true
		var before: Dictionary = _kernel(s).clear_marker_stats()
		b.step()
		var after: Dictionary = _kernel(s).clear_marker_stats()
		results.append({fault = b.fault_reason, fields = var_to_bytes(_bookkeeping(s)),
			answered = int(after.answers) + int(after.quiet) - int(before.answers) - int(before.quiet),
			marker = s._native_clear_marker})
		b.free()
		s.free()
	var detail := str(results).left(600)
	_check(label + ": the same fault", results[0].fault == results[1].fault and not str(results[0].fault).is_empty(), detail)
	_check(label + ": the kernel answered the proof before the fault", results[0].answered == 1 and results[1].answered == 0,
		detail)
	_check(label + ": every session field ends as the reference's", results[0].fields == results[1].fields, detail)
	_check(label + ": the marker was consumed", results[0].marker == -1, detail)


## Configuration changes mid-flight, on both sessions of a pair.
func _stale_binding(spec: String) -> void:
	var freeze: bool = NativeConfiguration.freeze_guarded_configuration
	NativeConfiguration.freeze_guarded_configuration = false # writable containers, so an in-place edit can be made
	for change: String in ["hull_reach", "prop_disc", "world"]:
		var label := "%s %s mid-flight" % [spec, change]
		var a := _session(spec, Flight.START_AIRBORNE, true)
		var b := _session(spec, Flight.START_AIRBORNE, false)
		if a == null or b == null:
			_check(label + ": two native sessions", false)
			for s: Node in [a, b]:
				if s != null:
					s.free()
			continue
		for s: Node in [a, b]:
			s.read_raw = _controls("trim")
		var mismatched := 0
		var answers_at_change := -1
		var refusals := 0
		for i in 240:
			if i == 120:
				answers_at_change = a.native_clear_marker_answers
				refusals = int(a._native_stage.clear_marker_refusals.get("prop_disc", 0))
				for s: Node in [a, b]:
					match change:
						"hull_reach": s._hull_contact.reach = float(s._hull_contact.reach) + 0.25
						"prop_disc": s._prop_disc = s._prop_disc.duplicate(true)
						"world": s.set_collision_world(_world)
			_tick(a)
			_tick(b)
			if _snapshot(a) != _snapshot(b):
				mismatched += 1
			if not a.sim.fault_reason.is_empty() or not b.sim.fault_reason.is_empty():
				break
		var detail := "tick=%d fault=%s answers=%d/%d %s" % [a.sim.tick, a.sim.fault_reason, answers_at_change,
			a.native_clear_marker_answers, str(a._native_stage.clear_marker_refusals)]
		_check(label + ": byte-identical with the marker on and off", mismatched == 0, detail)
		match change:
			"hull_reach":
				_check(label + ": the guard refused the next tick and no stale marker was applied",
					a.sim.tick == 120 and not a.sim.fault_reason.is_empty() and a.native_clear_marker_answers == answers_at_change,
					detail)
			"prop_disc":
				_check(label + ": a replaced disc refuses every later marker",
					a.native_clear_marker_answers == answers_at_change and a.sim.tick == 240
					and int(a._native_stage.clear_marker_refusals.get("prop_disc", 0)) - refusals == 120, detail)
			"world":
				_check(label + ": an equal world installed mid-flight is rebound and keeps answering",
					a.sim.tick == 240 and a.native_clear_marker_answers - answers_at_change > 100
					and is_same(a._collision_world, a._native_stage._reach_world), detail)
		a.free()
		b.free()
	NativeConfiguration.freeze_guarded_configuration = freeze
