extends SceneTree
## NK-11g: the native kernel's steady GlowFlight.finish answer (NK-6n) also serves ticks with the engine off
## (engine_running false) when the stored glow state already holds a cut: finish then cuts `before` again (Life.cut:
## running false, stop reason "cut", fuel transport 0), and _accepted_validated reads none of what that cut changes.
## For every native glow aircraft:
## 1. random and boundary start and end stores around real engine-off ticks (every stop reason, running or stopped,
##    signed-zero and positive fuel transport): wherever the kernel's engine-off answer
##    (glow_steady_finish_off_component) answers, GlowFlight.finish with the engine off returns the same state bytes
##    and no events, and it answers only stores already stopped by a cut;
## 2. two native sessions, one with native_glow_engine_off_enabled = false, stay byte-identical every tick (state,
##    previous, continuous, aux, modes, loads, events, fault, crash, checkpoint and glow state) parked on the runway
##    before any start, gliding dead-stick after an engine kill, and after fuel exhaustion with the engine then killed;
##    the switched session answers every engine-off tick but the first of each stop natively and the other session
##    none, and both answer the same powered ticks;
## 3. a library without the engine-off answer is never offered engine-off terms.
## Skips (passes) without a library that has the engine-off answer.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const GlowFlight := preload("res://physics/glow/flight.gd")
const RB := preload("res://physics/rigid_body.gd")

const SAMPLES := 2000
const CUT := 2.0 # GlowFlight.REASONS.find("cut")

var _checks := 0
var _failures := 0
var _rng := RandomNumberGenerator.new()
var _field: Dictionary
var _lake: Dictionary


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	_rng.seed = 7114
	var status: Dictionary = NativeStage.library_status()
	if not status.get("ok", false) or not ClassDB.class_has_method(&"OpenRCNativeKernel",
			&"glow_steady_finish_off_component"):
		print("NK11G_SKIP no native library with the engine-off glow finish")
		quit(0)
		return
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	_check("GlowFlight.REASONS keeps the cut at index 2", GlowFlight.REASONS.find("cut") == int(CUT))
	var fleet: PackedStringArray = []
	for id: String in Catalog.ids():
		var probe := _session(id, Flight.START_RUNWAY, true)
		if probe == null:
			continue
		if probe.glow_is_active():
			fleet.append(id)
		probe.free()
	_check("glow aircraft park natively on the runway", fleet.size() >= 1, str(fleet))
	for id: String in fleet:
		_direct(id)
		_pair(id, "parked", Flight.START_RUNWAY, 1440)
		_pair(id, "dead_stick", Flight.START_AIRBORNE, 1440)
		_pair(id, "fuel", Flight.START_AIRBORNE, 2400)
		_pair(id, "dead_stick", Flight.START_AIRBORNE, 720, "reads")
		_pair(id, "dead_stick", Flight.START_AIRBORNE, 720, "unbound")
		_old_library(id)
	print("native glow engine off: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0 and _checks > 0:
		print("NK11G_ENGINE_OFF_OK")
	quit(1 if _failures > 0 or _checks == 0 else 0)


## A native session; `start_engine` runs glow_start as the flight tests do. route "reads": the kernel reads the steady
## conditions from the session instead of the tick flags; "unbound": the glow plan is called every tick.
func _session(id: String, start: String, switched: bool, start_engine := false, route := "") -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.start_choice = start
	s.native_glow_engine_off_enabled = switched
	s.native_glow_steady_flags_enabled = route != "reads"
	s.native_glow_plan_enabled = route != "unbound"
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	s.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
	if not s.aircraft.get("ok", false):
		s.free()
		return null
	s.set_field(_field)
	s.set_lake_context(_lake)
	s.reset()
	if not s.is_flyable() or s.stage_backend_identity().backend != NativeStage.BACKEND_NATIVE \
			or s.sim._native_integrator() == null:
		s.free()
		return null
	if start_engine and s.glow_is_active() and not bool(s.glow_state().get("running", false)):
		s.glow_start()
	return s


func _tick(s: Node) -> void:
	var dt: float = s.sim.dt()
	s._physics_process(dt)
	s.sim._physics_process(dt)


## Enter the guarded tick as Simulation.step does (test_native_glow_finish): the pre-step installs the native context.
func _enter_tick(s: Node) -> PackedFloat64Array:
	var restore: PackedFloat64Array = s.sim.aux.duplicate()
	var next: PackedFloat64Array = s._kernel_pre_step(s.sim.aux.duplicate(), s.sim.inputs.duplicate(), s.sim.dt())
	if next.size() == restore.size():
		s.sim.aux = next
	return restore


func _direct(id: String) -> void:
	var s := _session(id, Flight.START_RUNWAY, true)
	s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
	var stats := {answered = 0, mismatched = 0, refused = 0, refused_plain = 0, refused_cut_plain = 0,
		answered_not_cut = 0, reference_failed = 0, boundary = 0, boundary_answered = 0}
	var first := ""
	for round in 3:
		for i in 120:
			_tick(s)
		if not s.crash.is_empty() or not s.sim.fault_reason.is_empty():
			break
		var restore := _enter_tick(s)
		var terms: PackedFloat64Array = s._native_glow_finish_terms()
		_check(id + ": the engine-off tick carries the steady terms", terms.size() == 9 and not s.engine_running,
			str(terms))
		if terms.size() != 9:
			s.sim.aux = restore
			continue
		var origin: PackedFloat64Array = s.sim._packed_state(s.sim.state)
		var t: float = s.sim.time()
		for i in SAMPLES / 3:
			var dt: float = s.sim.dt() if i % 17 != 0 else 0.0
			var start := _random_start(origin)
			var end := _random_end(start, terms)
			var detail := _compare(s, start, end, t, dt, terms, stats)
			if first.is_empty() and not detail.is_empty():
				first = detail
		for store: Array in _boundary_pairs(origin, terms):
			var before_answered: int = stats.answered
			var detail := _compare(s, store[0], store[1], t, s.sim.dt(), terms, stats)
			if first.is_empty() and not detail.is_empty():
				first = "boundary %s: %s" % [store[2], detail]
			stats.boundary += 1
			if stats.answered > before_answered:
				stats.boundary_answered += 1
		s.sim.aux = restore
	print("NK11G_DIRECT %s %s" % [id, str(stats)])
	_check(id + ": every engine-off answer equals GlowFlight.finish byte for byte", stats.mismatched == 0,
		first + str(stats))
	_check(id + ": the kernel answers only stores stopped by a cut", stats.answered_not_cut == 0, str(stats))
	_check(id + ": the kernel answers the cut stores finish accepts and refuses the rest",
		stats.answered > SAMPLES / 10 and stats.refused > SAMPLES / 10 and stats.refused_cut_plain == 0, str(stats))
	s.free()


## GlowFlight.finish with the engine off against the kernel's engine-off answer for one pair, with the firing
## fraction finish reads. Returns a description of the first difference, or "".
func _compare(s: Node, start: PackedFloat64Array, end: PackedFloat64Array, t: float, dt: float,
		terms: PackedFloat64Array, stats: Dictionary) -> String:
	var empty: Array[Dictionary] = []
	var at: float = t + dt
	var body: PackedFloat64Array = end.slice(0, RB.SIZE)
	var values: PackedFloat64Array = end.slice(RB.SIZE)
	var firing: float = s.native_glow_firing(body, values, at)
	if not is_finite(firing):
		var point: Dictionary = GlowFlight.point(s, body, values, at)
		firing = float(point.get("firing_fraction", NAN)) if point.get("ok", false) else NAN
	s.engine_running = false
	var reference: Variant = GlowFlight.finish(start, t, dt, s, {ok = true, state = end, events = []}, empty)
	var plain: bool = reference is Dictionary and (reference.events as Array).is_empty()
	if not plain:
		stats.reference_failed += 1
	var g := RB.SIZE
	var cut: bool = start[g + 7] == 0.0 and start[g + 8] == CUT
	var native: PackedFloat64Array = s._native_stage._native.glow_steady_finish_off_component(start, end, dt, terms,
		firing) if is_finite(firing) else PackedFloat64Array()
	if native.is_empty():
		stats.refused += 1
		if plain:
			stats.refused_plain += 1
			# A cut store the steady checks accept: the same pair with the engine running must refuse too.
			if cut and is_finite(firing) and not s._native_stage._native.glow_steady_finish_component(start, end, dt,
					terms, firing).is_empty():
				stats.refused_cut_plain += 1
		return ""
	stats.answered += 1
	if not cut:
		stats.answered_not_cut += 1
	if not plain or var_to_bytes(reference.state) != var_to_bytes(native):
		stats.mismatched += 1
		return "native %s reference %s " % [str(native.slice(g, g + 12)),
			str(reference.state.slice(g, g + 12) if plain else reference)]
	return ""


## Plausible engine-off pairs, each stopped store with one stop reason or transport: [start, end, label].
func _boundary_pairs(origin: PackedFloat64Array, terms: PackedFloat64Array) -> Array:
	var g := RB.SIZE
	var base := origin.duplicate()
	base[g + 5] = 0.0
	base[g + 6] = 0.4
	base[g + 7] = 0.0
	base[g + 8] = CUT
	base[g + 9] = 12.0
	base[g + 10] = 9.0
	base[g + 11] = 0.3
	var next := base.duplicate()
	next[g] = minf(base[g], terms[2])
	next[g + 6] = base[g + 6] + 0.05
	var pairs: Array = [[base, next, "cut"]]
	var cases := {
		not_started = {g + 8: 1.0}, stall = {g + 8: 3.0}, fuel_exhausted = {g + 8: 4.0}, overheat = {g + 8: 5.0},
		fuel_starved = {g + 8: 6.0}, no_reason = {g + 8: 0.0},
		running_cut = {g + 7: 1.0}, running = {g + 7: 1.0, g + 8: 0.0},
		cut_transport = {g + 5: 2.0e-4}, cut_negative_zero_transport = {g + 5: -0.0}, cut_no_fuel = {g + 1: 0.0},
	}
	# No start with negative fuel transport: Life.cut rejects it and finish then fails with a script error (accepted
	# stores never carry one); the kernel refuses it (b[5] < 0) and leaves it to finish.
	for label: String in cases:
		var a := base.duplicate()
		for index: int in cases[label]:
			a[index] = cases[label][index]
		var b := next.duplicate()
		b[g + 1] = minf(b[g + 1], a[g + 1])
		pairs.append([a, b, label])
	# The end store's own running flag and stop reason are not the accepted ones.
	var other := next.duplicate()
	other[g + 7] = 1.0
	other[g + 8] = 0.0
	pairs.append([base, other, "end_running"])
	return pairs


## A start store around a real engine-off one: mostly stopped by a cut, otherwise any stop reason or running.
func _random_start(origin: PackedFloat64Array) -> PackedFloat64Array:
	var out := origin.duplicate()
	var g := RB.SIZE
	out[g + 6] = _rng.randf_range(0.0, 2.0)
	out[g + 11] = [0.0, 0.5, 0.999999999999, _rng.randf()][_rng.randi_range(0, 3)]
	out[g + 7] = 0.0
	out[g + 8] = CUT
	match _rng.randi_range(0, 7):
		0: out[g + 8] = float(_rng.randi_range(0, 6))
		1: out[g + 7] = 1.0
		2: out[g + 5] = [0.0, -0.0, 1.0e-4][_rng.randi_range(0, 2)]
		3: out[g + 1] = 0.0
	return out


## An end store after one engine-off tick: the rpm decays, then at most one value at or across a check finish makes.
func _random_end(start: PackedFloat64Array, terms: PackedFloat64Array) -> PackedFloat64Array:
	var out := start.duplicate()
	var g := RB.SIZE
	for k in 3:
		out[RB.POS + k] += _rng.randf_range(-0.1, 0.1)
		out[RB.VEL + k] += _rng.randf_range(-0.5, 0.5)
	out[g] = _rng.randf_range(0.0, terms[2])
	out[g + 1] = maxf(0.0, start[g + 1] - _rng.randf_range(0.0, 1.0e-6))
	out[g + 2] = clampf(start[g + 2] + _rng.randf_range(-1.0, 1.0), 1.0, terms[4] - 1.0)
	out[g + 3] = _rng.randf()
	out[g + 4] = _rng.randf()
	out[g + 5] = maxf(0.0, start[g + 5] + _rng.randf_range(-1.0e-6, 1.0e-6))
	out[g + 6] = start[g + 6] + _rng.randf_range(0.0, 0.3)
	match _rng.randi_range(0, 9):
		3: out[g] = [terms[2] * 1.01, -1.0, 0.0][_rng.randi_range(0, 2)]
		4: out[g + 1] = [start[g + 1] + 1.0e-13, -1.0e-9][_rng.randi_range(0, 1)]
		5: out[g + 2] = [terms[4], -1.0][_rng.randi_range(0, 1)]
		6: out[g + 5] = [0.0, -0.0, -1.0e-9][_rng.randi_range(0, 2)]
		7: out[g + 6] = start[g + 6] - 1.0e-11
		8: out[g + 7] = 1.0 - out[g + 7]
	return out


func _controls(scenario: String, tick: int) -> Dictionary:
	match scenario:
		"parked":
			return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.3 if tick > 720 else 0.0}
		"dead_stick":
			return {roll = 0.0, pitch = -0.05, yaw = 0.02, throttle = 1.0 if tick < 240 else 0.0}
	return {roll = 0.0, pitch = 0.1, yaw = 0.0, throttle = 1.0}


## Two native sessions, the engine-off answer on and off. parked: never started; dead_stick: started, killed at tick
## 240; fuel: started on a nearly empty tank, killed 120 ticks after the engine stops.
func _pair(id: String, scenario: String, start: String, ticks: int, route := "") -> void:
	var label := ("%s %s %s" % [id, scenario, route]).strip_edges()
	var pair: Array = []
	for switched: bool in [true, false]:
		var s := _session(id, start, switched, scenario != "parked", route)
		if s == null:
			_check(label + ": the session starts", false)
			for other: Node in pair:
				other.free()
			return
		pair.append(s)
	if scenario == "fuel":
		var install: Dictionary = pair[0].aircraft.model.propulsion.glow
		for s: Node in pair:
			var values: PackedFloat64Array = s.sim.continuous
			values[1] = values[GlowFlight.LINE_FUEL_INDEX] + float(install.unusable_fuel_kg) + 0.0002
			s.sim.continuous = values
	var holder := {tick = 0}
	for s: Node in pair:
		s.read_raw = func() -> Dictionary: return _controls(scenario, holder.tick)
	var stats_before: Array = [_stats(pair[0]), _stats(pair[1])]
	var answers_before: Array = [pair[0]._native_stage._native.glow_finish_answers(),
		pair[1]._native_stage._native.glow_finish_answers()]
	var mismatched := -1
	var flown := 0
	var off_ticks := 0
	var stops := 0
	var off_event_ticks := 0
	var stopped_at := -1
	var events := {}
	var was_off := false
	for tick: int in ticks:
		holder.tick = tick
		if scenario == "dead_stick" and tick == 240:
			for s: Node in pair:
				s.engine_running = false
		if scenario == "fuel" and stopped_at >= 0 and tick == stopped_at + 120:
			for s: Node in pair:
				s.engine_running = false
		var off: bool = not pair[0].engine_running
		if off:
			off_ticks += 1
			if not was_off:
				stops += 1
		was_off = off
		_tick(pair[0])
		_tick(pair[1])
		flown += 1
		if off and not pair[0].sim.last_events.is_empty():
			off_event_ticks += 1
		for event: Dictionary in pair[0].sim.last_events:
			events[str(event.type)] = int(events.get(str(event.type), 0)) + 1
			if str(event.type) == "glow_stopped" and stopped_at < 0:
				stopped_at = tick
		if _snapshot(pair[0]) != _snapshot(pair[1]):
			mismatched = tick
			break
		if not pair[0].sim.fault_reason.is_empty() or not pair[0].crash.is_empty():
			break
	var after: Array = [_stats(pair[0]), _stats(pair[1])]
	var answered: Array = []
	var eligible: Array = []
	var steady: Array = []
	var calls: Array = []
	for i: int in 2:
		answered.append(int(after[i].get("glow_engine_off_answers", 0)) - int(stats_before[i].get("glow_engine_off_answers", 0)))
		eligible.append(int(after[i].get("glow_engine_off_ticks", 0)) - int(stats_before[i].get("glow_engine_off_ticks", 0)))
		calls.append(int(after[i].calls) - int(stats_before[i].calls))
		steady.append(int(pair[i]._native_stage._native.glow_finish_answers()) - int(answers_before[i]))
	var detail := ("ticks %d kernel ticks %s engine-off ticks %d (stops %d, with events %d) engine-off answers %s "
		+ "eligible %s steady answers %s events %s fault '%s' crash %s") % [flown, calls, off_ticks, stops,
		off_event_ticks, answered, eligible, steady, events, pair[0].sim.fault_reason, not pair[0].crash.is_empty()]
	print("NK11G_COUNTERS %s %s" % [label, detail])
	_check(label + ": every tick byte-identical with the engine-off answer on and off", mismatched < 0,
		"diverged at tick %d; %s" % [mismatched, detail])
	_check(label + ": the kernel integrated the ticks", calls[0] >= flown - 1 and calls[0] > 100 and calls[1] == calls[0],
		detail)
	# An engine-off tick that locates an event (the propeller stopping) runs finish on both sides.
	_check(label + ": the switched session answered every engine-off tick but the first of each stop",
		off_ticks > 100 and answered[0] >= off_ticks - stops - off_event_ticks and answered[0] <= eligible[0]
		and eligible[0] <= off_ticks, detail)
	_check(label + ": the session counters read the kernel's",
		pair[0]._native_stage.native_glow_engine_off_answers == int(after[0].glow_engine_off_answers)
		and pair[0]._native_stage.native_glow_engine_off_eligible == int(after[0].glow_engine_off_ticks), detail)
	_check(label + ": the switch off answers no engine-off tick and the same powered ticks", answered[1] == 0
		and steady[0] - answered[0] == steady[1], detail)
	if route == "reads":
		_check(label + ": the kernel read the steady conditions from the session",
			int(after[0].glow_steady_read) > int(stats_before[0].glow_steady_read)
			and int(after[0].glow_steady_flagged) == int(stats_before[0].glow_steady_flagged), detail)
	if route == "unbound":
		_check(label + ": the plan was not bound", not pair[0]._native_stage._glow_plan_bound, detail)
	if scenario == "fuel":
		_check(label + ": the engine stopped for fuel before it was killed", events.has("glow_stopped")
			and stopped_at >= 0, detail)
	for s: Node in pair:
		s.free()


## A library without the engine-off answer: the plan's steady terms stay empty while the engine is off.
func _old_library(id: String) -> void:
	var s := _session(id, Flight.START_RUNWAY, true)
	if s == null:
		return
	for i in 4:
		_tick(s)
	var restore := _enter_tick(s)
	var offered: int = s._native_glow_finish_terms().size()
	s._native_stage._glow_engine_off_ready = false
	var old: int = s._native_glow_finish_terms().size()
	s._native_stage._glow_engine_off_ready = true
	s.sim.aux = restore
	_check(id + ": engine-off terms only for a library that answers them", offered == 9 and old == 0,
		"offered %d, older library %d" % [offered, old])
	s.free()


func _stats(s: Node) -> Dictionary:
	return s._native_stage._native.tick_stats()


func _snapshot(s: Node) -> PackedByteArray:
	var sim: Node = s.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.continuous, sim.aux, sim.modes, sim.last_loads,
		_plain(sim.last_events), sim.fault_reason, sim.paused, sim.inputs, _plain(s.crash), s.checkpoint(),
		_plain(s.glow_state())])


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
		var out := []
		for item: Variant in value:
			out.append(_plain(item))
		return out
	return value


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])
	else:
		print("ok ", label)
