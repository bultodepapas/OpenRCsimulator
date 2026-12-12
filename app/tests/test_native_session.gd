## NK-3: session-owned native stage selection, lifecycle and exact reference parity.
## CI without a library (or with a stale receipt) exercises the explicit reference fallback.
## An independently prepared helper gates the native branch; an unexpected session fallback fails.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const NativeConfiguration := preload("res://sim/native/native_configuration.gd")
const VehicleModel := preload("res://sim/vehicle_model.gd")
const Weather := preload("res://physics/wind_config.gd")
const VisualCheckpoint := preload("res://app_state/visual_checkpoint.gd")
const VisualTimeline := preload("res://environment/visual_timeline.gd")
const VisualConfig := preload("res://environment/time_of_day_config.gd")
const WeatherAdapter := preload("res://sim/native/weather_adapter.gd")


class RestoreProbe extends Flight:
	var inspect_restore := false
	var refuse_prepared_backend := false
	var preparations: Array[Dictionary] = []

	func stage_backend_identity() -> Dictionary:
		if refuse_prepared_backend and not preparations.is_empty():
			return {backend = "deliberate-test-preparation-refusal"}
		return super.stage_backend_identity()

	func _prepare_stage_backend(time_now := NAN, backend := "") -> void:
		if inspect_restore:
			var provider := WeatherAdapter.provider_identity(self)
			preparations.append({index = _turbulence_aux_index,
				expected = turbulence_index() if _weather.has_turbulence() else -1,
				provider_ok = provider.ok, reason = provider.get("reason", "")})
		super._prepare_stage_backend(time_now, backend)

const STIK := "jensen-das-ugly-stik-60"
const P51 := "p51d-mustang-120"
const TICKS := 960

var checks := 0
var failures := 0
var _native_exercised := false
var _finished := false
var _experimental_native_macos := false
var _initialization_started := false
var field := {}
var alternate_field := {}
var lake := {}


func check(label: String, condition: bool, detail := "") -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label, " ", detail)


func set_experimental_native_macos(enabled: bool) -> void:
	if not _initialization_started:
		_experimental_native_macos = enabled


func _initialize() -> void:
	_initialization_started = true
	Engine.physics_ticks_per_second = 240
	call_deferred("run_all")


func runway(mode: String, id := STIK, probe := false) -> Node:
	var session: Node = RestoreProbe.new() if probe else Flight.new()
	session.experimental_native_macos = _experimental_native_macos
	session.input_enabled = true
	session.crash_auto_restart = false
	session.soft_hull_contacts = true
	check("select " + mode, session.setup_stage_backend(mode))
	session.setup(str(Catalog.entry(id).data), id)
	check(id + " setup is flyable", session.is_flyable(), str(session.pause_reason))
	check("field and lake accept " + mode, session.set_field(field) and session.set_lake_context(lake))
	session.start_choice = Flight.START_RUNWAY
	session.reset()
	check("runway reset succeeds " + mode, session.sim.tick == 0 and session.is_flyable()
		and session.crash.is_empty(), str(session.start_error))
	session.read_raw = func() -> Dictionary:
		var tick: int = session.sim.tick
		return {roll = 0.0, pitch = 0.06 if tick >= 600 else 0.0,
			yaw = 0.1 if tick >= 200 and tick < 260 else 0.0,
			throttle = clampf(-1.0 + 2.0 * tick / 240.0, -1.0, 1.0)}
	return session


func advance(session: Node) -> bool:
	var tick: int = session.sim.tick
	session._physics_process(session.sim.dt())
	session.sim._physics_process(session.sim.dt())
	return session.sim.tick == tick + 1


func physical(session: Node) -> PackedByteArray:
	return var_to_bytes([session.sim.tick, session.sim.state, session.sim.previous, session.sim.aux,
		session.sim.continuous, session.sim.inputs, session.sim.last_loads, session.sim.modes])


func same_steps(native: Node, reference: Node, count: int, label: String) -> void:
	var mismatches := 0
	var first := -1
	var advanced := 0
	for index: int in count:
		var n_ok := advance(native)
		var r_ok := advance(reference)
		if not n_ok or not r_ok:
			break
		advanced += 1
		if physical(native) != physical(reference):
			mismatches += 1
			if first < 0: first = index + 1
	check(label + " completes", advanced == count, "%d/%d; %s / %s" %
		[advanced, count, native.sim.fault_reason, reference.sim.fault_reason])
	check(label + " is byte-identical each tick", advanced == count and mismatches == 0,
		"mismatches=%d first=%d" % [mismatches, first])


## ONE-7e-a: extend P-51 gear with independent reference, native stage and native whole-tick sessions.
func gear_route_parity(whole: Node) -> void:
	var reference := runway(NativeStage.BACKEND_REFERENCE, P51)
	var stage := runway(NativeStage.BACKEND_NATIVE, P51)
	for session: Node in [reference, stage, whole]:
		session.start_choice = Flight.START_AIRBORNE
		session.reset()
		check("P-51 starts with stowed gear", session.gear_state().available and session.gear_state().extension == 0.0)
		check("P-51 accepts airborne extension", session.set_gear_down(true))
	reference.sim.native_tick_enabled = false
	stage.sim.native_tick_enabled = false
	whole.sim.native_tick_enabled = true
	var identity: Dictionary = whole.stage_backend_identity()
	var distinct_routes: bool = reference.stage_backend_identity() == NativeStage.reference_identity() \
		and reference.sim.model.stage == Flight.LiquidFlight.evaluate.bind(reference) \
		and identity.get("backend") == NativeStage.BACKEND_NATIVE and stage.stage_backend_identity() == identity \
		and stage.sim._native_integrator() == null and whole.sim._native_integrator() != null
	check("P-51 installs all three execution paths", distinct_routes, str(identity))
	if distinct_routes:
		var stage_kernel: Object = stage._native_stage._native
		var whole_kernel: Object = whole.sim._native_integrator()
		var previous_stage_calls: int = stage_kernel.stage_stats().stage_calls
		var stage_ticks_before: Dictionary = stage_kernel.tick_stats()
		var whole_before: Dictionary = whole_kernel.tick_stats()
		var stage_pre_steps: int = stage.native_pre_step_answers
		var whole_pre_steps: int = whole.native_pre_step_answers
		var matched := 0
		for _tick in 240:
			if not advance(reference) or not advance(stage) or not advance(whole):
				break
			var stage_calls: int = stage_kernel.stage_stats().stage_calls
			if stage_calls <= previous_stage_calls:
				break
			previous_stage_calls = stage_calls
			var expected := physical(reference)
			var events := var_to_bytes(reference.sim.last_events)
			if physical(stage) != expected or physical(whole) != expected \
					or var_to_bytes(stage.sim.last_events) != events or var_to_bytes(whole.sim.last_events) != events:
				break
			matched += 1
		var whole_after: Dictionary = whole_kernel.tick_stats()
		check("P-51 state, commands and ordered events match at every tick", matched == 240, "%d/240" % matched)
		check("P-51 gear extends during the comparison", whole.gear_state().extension > 0.0 and whole.gear_state().extension < 1.0)
		check("P-51 gear actuator runs natively at each pre-step",
			reference.native_pre_step_answers == 0 and stage.native_pre_step_answers - stage_pre_steps == 240
			and whole.native_pre_step_answers - whole_pre_steps == 240)
		check("P-51 stage-only route leaves integration to the reference driver",
			stage_kernel.tick_stats().calls == stage_ticks_before.calls)
		check("P-51 whole-tick route answers every tick", int(whole_after.calls) - int(whole_before.calls) == 240
			and int(whole_after.answers) - int(whole_before.answers) == 240)
	stage.free()
	reference.free()


func selection() -> void:
	var session := Flight.new()
	session.experimental_native_macos = _experimental_native_macos
	check("default selects reference", session.stage_backend_status().requested == NativeStage.BACKEND_REFERENCE
		and session.stage_backend_identity() == NativeStage.reference_identity())
	session.input_enabled = false
	session.setup(str(Catalog.entry(STIK).data), STIK)
	var old_model: RefCounted = session.sim.model
	var old_stage: Callable = old_model.stage
	var before := physical(session)
	check("reference session starts on reference evaluator", session.is_flyable()
		and session.stage_backend_identity() == NativeStage.reference_identity()
		and old_stage.get_method() == &"_wheel_evaluate" and not session.checkpoint().has("stage_backend"))
	check("backend choice is immutable after setup", not session.setup_stage_backend(NativeStage.BACKEND_NATIVE)
		and session.stage_backend_status().requested == NativeStage.BACKEND_REFERENCE
		and session.stage_backend_identity() == NativeStage.reference_identity()
		and session.sim.model == old_model and session.sim.model.stage == old_stage and physical(session) == before)
	session.free()
	var choice := Flight.new()
	choice.experimental_native_macos = _experimental_native_macos
	check("unknown selection is refused", not choice.setup_stage_backend("unknown")
		and choice.stage_backend_status().requested == NativeStage.BACKEND_REFERENCE)
	check("valid choices can change before setup", choice.setup_stage_backend(NativeStage.BACKEND_NATIVE)
		and choice.setup_stage_backend(NativeStage.BACKEND_REFERENCE))
	choice.free()


func trajectory(native: Node, reference: Node) -> void:
	check("native start installs the owned stage", native.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE
		and native._native_stage != null and native._native_stage.owns_stage(native))
	var before := physical(native)
	var helper: RefCounted = native._native_stage
	var stage: Callable = native.sim.model.stage
	check("native selection cannot change after setup", not native.setup_stage_backend(NativeStage.BACKEND_REFERENCE)
		and native.stage_backend_status().requested == NativeStage.BACKEND_NATIVE
		and native._native_stage == helper and native.sim.model.stage == stage and physical(native) == before)
	check("native and reference reset bytes agree", physical(native) == physical(reference))
	same_steps(native, reference, TICKS, "takeoff roll")
	check("takeoff tape actually moved aircraft", absf(native.sim.state[3]) > 1.0)
	var old_context := var_to_bytes([native.sim.aux, native.sim.inputs])
	native.reset()
	reference.reset()
	check("reset replaces old tick context", native.sim.tick == 0 and reference.sim.tick == 0
		and old_context != var_to_bytes([native.sim.aux, native.sim.inputs]))
	check("reset tick-zero loads and all physical bytes match", physical(native) == physical(reference)
		and native.is_flyable() and reference.is_flyable())
	same_steps(native, reference, 48, "post-reset continuation")


func checkpoints(native: Node, reference: Node) -> void:
	var native_cp: Dictionary = native.checkpoint()
	var ref_cp: Dictionary = reference.checkpoint()
	check("native checkpoint wraps its physical format and backend", native_cp.get("format") == Flight.NATIVE_CHECKPOINT_FORMAT
		and native_cp.get("stage_physics_format") == ref_cp.get("format")
		and native_cp.get("stage_backend") == native.stage_backend_identity()
		and native_cp.get("simulation") == ref_cp.get("simulation"))
	var n_before := physical(native)
	var r_before := physical(reference)
	var n_helper: RefCounted = native._native_stage
	var n_model: RefCounted = native.sim.model
	var wrong: Dictionary = native_cp.duplicate(true)
	wrong.stage_backend.binary_sha256 = "0".repeat(64) if wrong.stage_backend.binary_sha256 != "0".repeat(64) else "1".repeat(64)
	check("different native binary refuses restore", not native.restore_checkpoint(wrong)
		and physical(native) == n_before and native._native_stage == n_helper and native.sim.model == n_model
		and native._native_stage.owns_stage(native))
	check("native rejects reference checkpoint", not native.restore_checkpoint(ref_cp)
		and physical(native) == n_before and native._native_stage == n_helper and native._native_stage.owns_stage(native))
	check("reference rejects native checkpoint", not reference.restore_checkpoint(native_cp)
		and physical(reference) == r_before and reference.stage_backend_identity() == NativeStage.reference_identity())
	var malformed: Dictionary = native_cp.duplicate(true)
	malformed.erase("stage_physics_format")
	check("native wrapper without inner format refuses restore", not native.restore_checkpoint(malformed)
		and physical(native) == n_before and native._native_stage == n_helper and native._native_stage.owns_stage(native))
	same_steps(native, reference, 16, "pre-restore continuation")
	check("matching native and reference checkpoints restore", native.restore_checkpoint(native_cp)
		and reference.restore_checkpoint(ref_cp))
	check("restore reinstates saved bytes and native identity", physical(native) == n_before
		and physical(reference) == r_before and native.stage_backend_identity() == native_cp.stage_backend)
	# Restore is intentionally paused. Replay feeds the same stored inputs directly to sim.step().
	var equal := true
	var advanced := 0
	for index: int in 32:
		for session: Node in [native, reference]:
			session.sim.inputs[0] = 0.05 if index < 16 else -0.04
			session.sim.inputs[1] = 0.02
			session.sim.inputs[2] = -0.01
			session.sim.inputs[3] = 0.35
			session.sim.step()
		if native.sim.tick != native_cp.simulation.tick + index + 1 or reference.sim.tick != ref_cp.simulation.tick + index + 1:
			break
		advanced += 1
		equal = equal and physical(native) == physical(reference)
	check("restored tape stays byte-identical", advanced == 32 and equal,
		"%d/32; %s / %s" % [advanced, native.sim.fault_reason, reference.sim.fault_reason])


func visual_checkpoints(native: Node, reference: Node) -> void:
	var config: Dictionary = VisualConfig.defaults()
	config.mode = "astronomical"
	var fixed: Dictionary = VisualTimeline.create(config).timeline
	var progressing: Dictionary = VisualTimeline.create_progressing(config, 0, 1).timeline
	for session: Node in [native, reference]:
		var backend: String = session.stage_backend_identity().backend
		for kind: String in ["fixed", "progressing"]:
			var snapshot: Dictionary = session.checkpoint()
			var timeline: Dictionary = fixed if kind == "fixed" else progressing
			var saved: Dictionary = VisualCheckpoint.make(snapshot, timeline, "test-field")
			var loaded: Dictionary = VisualCheckpoint.read(saved.get("checkpoint", {}), "test-field")
			var identical: bool = loaded.get("ok", false) \
				and var_to_bytes(loaded.get("physics", {})) == var_to_bytes(snapshot) \
				and var_to_bytes(loaded.get("timeline", {})) == var_to_bytes(timeline)
			check(backend + " " + kind + " visual pair preserves the actual checkpoint", identical,
				str(saved.get("errors", [])) + " / " + str(loaded.get("errors", [])))
			if not identical:
				continue
			var previous_tick: int = session.sim.tick
			session.sim.step()
			var advanced: bool = session.sim.tick == previous_tick + 1 and session.sim.fault_reason.is_empty()
			check(backend + " " + kind + " visual physics restores after advancing", advanced \
				and session.restore_checkpoint(loaded.physics) \
				and var_to_bytes(session.checkpoint()) == var_to_bytes(snapshot) \
				and session.stage_backend_identity().backend == backend, str(session.sim.fault_reason))


func spatial_visual_checkpoints(native: Node, reference: Node) -> void:
	var config: Dictionary = Weather.spatial_defaults()
	for session: Node in [native, reference]:
		var backend: String = session.stage_backend_identity().backend
		session.reset()
		var accepted: bool = session.sim.tick == 0 and session.is_flyable() and session.setup_weather(config)
		if accepted:
			session.reset()
		check(backend + " spatial weather resets", accepted and session.is_flyable() \
			and session.stage_backend_identity().backend == backend, str(session.stage_backend_status()))
		if not accepted or not session.is_flyable() or session.stage_backend_identity().backend != backend:
			return
		var snapshot: Dictionary = session.checkpoint()
		check(backend + " spatial checkpoint retains its receipt", snapshot.has("spatial_weather_receipt") \
			and (snapshot.get("format") == "openrc-flight-checkpoint v12" \
				or snapshot.get("stage_physics_format") == "openrc-flight-checkpoint v12"))
		for defect: String in ["missing_receipt", "wrong_hash", "wrong_inner", "changed_weather", "extra_receipt"]:
			var damaged: Dictionary = snapshot.duplicate(true)
			if not damaged.has("spatial_weather_receipt"):
				break
			match defect:
				"missing_receipt": damaged.erase("spatial_weather_receipt")
				"wrong_hash": damaged.spatial_weather_receipt.content_sha256 = "0".repeat(64)
				"wrong_inner": damaged.spatial_physics_format = "openrc-flight-checkpoint v1"
				"changed_weather": damaged.weather_config.spatial_wind.profile.reference_speed_mps += 0.125
				"extra_receipt": damaged.spatial_weather_receipt.unexpected = true
			var timeline: Dictionary = VisualTimeline.create(VisualConfig.defaults()).timeline
			check(backend + " spatial " + defect + " is refused", \
				not VisualCheckpoint.make(damaged, timeline, "test-field").ok \
				and not VisualCheckpoint.read(damaged, "test-field").ok)
	visual_checkpoints(native, reference)


func rejected_reset() -> void:
	var session := runway(NativeStage.BACKEND_NATIVE)
	var model: RefCounted = session.sim.model
	model.aux_size = session.sim.aux.size()
	model.continuous_size = session.sim.continuous.size()
	model.modes_size = session.sim.modes.size()
	model.state_layout_identity = "native-session-reset-fixture-v1"
	var reject := [false]
	var calls := [0]
	var observed_candidate := [false]
	var old_helper: RefCounted
	model.state_validator = func(_frame: Dictionary, context: Dictionary) -> bool:
		if reject[0] and context.tick == 0:
			calls[0] += 1
			observed_candidate[0] = session._native_stage != old_helper and session._native_stage != null
			return false
		return true
	# The deliberate fixture changes the installed model contract. Prepare its
	# native owner at the same explicit boundary before exercising rollback.
	session._prepare_stage_backend()
	old_helper = session._native_stage
	check("reset fixture installs explicit layout", session.sim.reset(session.sim.state.duplicate()))
	for index: int in 8: session.sim.step()
	check("reset fixture advances", session.sim.tick == 8 and not session.checkpoint().is_empty())
	var before := physical(session)
	var saved := var_to_bytes(session.checkpoint())
	var old_stage: Callable = model.stage
	reject[0] = true
	session.reset()
	reject[0] = false
	check("reset is rejected after a new helper was staged", calls[0] > 0 and observed_candidate[0]
		and not session.start_error.is_empty())
	check("rejected reset retains helper, model and stage", session._native_stage == old_helper
		and session.sim.model == model and model.stage == old_stage and old_helper.owns_stage(session))
	check("rejected reset retains checkpoint and physical bytes", physical(session) == before
		and var_to_bytes(session.checkpoint()) == saved)
	session.sim.step()
	check("old helper flies after reset rollback", session.sim.tick == 9 and session.sim.fault_reason.is_empty())
	session.free()


func reprepare() -> void:
	var native := runway(NativeStage.BACKEND_NATIVE)
	var reference := runway(NativeStage.BACKEND_REFERENCE)
	# Exercise meaningful accepted configuration changes at tick zero, where lake replacement is permitted.
	for change: String in ["lake-clear", "lake-install", "soft-off", "soft-on", "field"]:
		var old_helper: RefCounted = native._native_stage
		var old_surfaces: PackedFloat64Array = native.ground_surfaces.duplicate()
		var n_ok := true
		var r_ok := true
		match change:
			"lake-clear":
				n_ok = native.set_lake_context({})
				r_ok = reference.set_lake_context({})
			"lake-install":
				n_ok = native.set_lake_context(lake)
				r_ok = reference.set_lake_context(lake)
			"soft-off":
				native.soft_hull_contacts = false
				reference.soft_hull_contacts = false
			"soft-on":
				native.soft_hull_contacts = true
				reference.soft_hull_contacts = true
			"field":
				n_ok = native.set_field(alternate_field)
				r_ok = reference.set_field(alternate_field)
				check("field replacement changes physical surfaces", native.ground_surfaces != old_surfaces)
		check(change + " accepted and re-prepared", n_ok and r_ok and native._native_stage != old_helper
			and native.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE
			and native._native_stage.configuration_matches(native), str(native.stage_backend_status()))
		native.reset()
		reference.reset()
		check(change + " reset loads match", physical(native) == physical(reference))
	# Run after the final field/lake/hull combination, rather than comparing only setup metadata.
	same_steps(native, reference, 24, "re-prepared field/lake/hull")
	native.free()
	reference.free()


func stale_mutation() -> void:
	# NK-6p: a native flight freezes its guarded configuration, so an in-place model edit fails at the write.
	var frozen := runway(NativeStage.BACKEND_NATIVE)
	check("a native flight's aircraft model is read-only", (frozen.aircraft as Dictionary).is_read_only()
		and (frozen.aircraft.model as Dictionary).is_read_only())
	frozen.free()
	# The guard's refusal still covers writable containers: the same edit with the freeze off.
	NativeConfiguration.freeze_guarded_configuration = false
	var session := runway(NativeStage.BACKEND_NATIVE)
	NativeConfiguration.freeze_guarded_configuration = true
	for index: int in 8: session.sim.step()
	var helper: RefCounted = session._native_stage
	var engine: Object = helper.get("_native")
	var stats: Dictionary = engine.call("stage_stats")
	var before := physical(session)
	var old_mass: float = session.aircraft.model.mass_kg
	session.aircraft.model.mass_kg = old_mass + 0.01 # in-place bypass of accepted boundaries
	check("rollback guard cannot accept changed physical coefficients", not helper.restore_configuration_guard(session))
	check("in-place model edit refuses checkpoint", session.checkpoint().is_empty())
	session.sim.step()
	var after: Dictionary = engine.call("stage_stats")
	check("in-place edit faults before native context or stage", session.sim.tick == 8
		and physical(session) == before and not session.sim.fault_reason.is_empty()
		and not session.stage_backend_error.is_empty()
		and after.stage_calls == stats.stage_calls and after.context_calls == stats.context_calls)
	session.aircraft.model.mass_kg = old_mass
	session.reset()
	check("reset after reverting edit restores a native flight", session.is_flyable()
		and session.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE and session.sim.tick == 0)
	session.free()


func publication_guard(expect_native: bool) -> void:
	for field_name: String in ["ground_surfaces", "airframe_surfaces"]:
		var session := runway(NativeStage.BACKEND_NATIVE)
		for index: int in 4: session.sim.step()
		var before: PackedFloat64Array = session.get(field_name).duplicate()
		var attempted := [0]
		var installed := [null]
		var stats_at_publication := [{}]
		session.resetting.connect(func() -> void:
			attempted[0] += 1
			installed[0] = session._native_stage
			if installed[0] != null:
				stats_at_publication[0] = installed[0].get("_native").call("stage_stats")
			session.set(field_name, PackedFloat64Array()), CONNECT_ONE_SHOT)
		session.reset()
		check(field_name + " publication attempted exactly once", attempted[0] == 1)
		check(field_name + " publication cannot change prepared data", session.get(field_name) == before
			and session._native_stage == installed[0]
			and session.sim.tick == 0 and session.sim.paused and not session.sim.fault_reason.is_empty())
		if expect_native:
			check(field_name + " retains its prepared native helper", session._native_stage != null
				and session._native_stage.configuration_matches(session))
			if session._native_stage != null:
				var engine: Object = session._native_stage.get("_native")
				session.sim.step()
				var after: Dictionary = engine.call("stage_stats")
				check(field_name + " rejected publication cannot advance native", session.sim.tick == 0
					and after.stage_calls == stats_at_publication[0].stage_calls
					and after.context_calls == stats_at_publication[0].context_calls)
		else:
			session.sim.step()
			check(field_name + " rejected publication cannot advance reference", session.sim.tick == 0)
		session.free()


func old_helper() -> void:
	var session := runway(NativeStage.BACKEND_NATIVE)
	var old: RefCounted = session._native_stage
	var replacement := VehicleModel.new()
	replacement.stage = Callable(session, "_wheel_evaluate")
	replacement.pre_tick = Callable(session, "_kernel_pre_step")
	check("replacement model installs", session.sim.set_model(replacement))
	var new_stage: Callable = replacement.stage
	var new_pre_tick: Callable = replacement.pre_tick
	old.uninstall(session)
	check("old helper cannot overwrite a replacement model", session.sim.model == replacement
		and replacement.stage == new_stage and replacement.pre_tick == new_pre_tick)
	session.free()


func weather_lifecycle(expect_native: bool) -> void:
	var session := runway(NativeStage.BACKEND_NATIVE)
	var reference := runway(NativeStage.BACKEND_REFERENCE)
	check("calm custom atmosphere selection accepts", reference.setup_weather(Weather.preset("cool-dense")))
	reference.reset()
	var calm_checkpoint: Dictionary = reference.checkpoint()
	check("reference checkpoint is calm and carries custom atmosphere", reference.is_flyable()
		and reference.weather_is_calm() and calm_checkpoint.has("weather_config"))
	if expect_native:
		var would_promote: Dictionary = NativeStage.new().prepare(reference)
		check("calm custom reference checkpoint would otherwise qualify for native", would_promote.ok,
			str(would_promote.get("reason", "")))
	check("gusty weather selection accepts", session.setup_weather(Weather.preset("gusty")))
	session.reset()
	check("gusty weather retains the available backend", session.is_flyable()
		and session.stage_backend_identity().backend == (NativeStage.BACKEND_NATIVE if expect_native else NativeStage.BACKEND_REFERENCE)
		and (str(session.stage_backend_status().reason).is_empty() if expect_native else not str(session.stage_backend_status().reason).is_empty()),
		str(session.stage_backend_status()))
	session.sim.step()
	check("selected weather advances", session.sim.tick == 1 and session.sim.fault_reason.is_empty())
	if expect_native:
		check("native weather session refuses a reference checkpoint", not session.restore_checkpoint(calm_checkpoint))
		# Reproduce a session already running the reference fallback while its
		# launch preference remains native. Exact restore must keep that identity.
		session._prepare_stage_backend(NAN, NativeStage.BACKEND_REFERENCE)
	check("reference calm checkpoint restores into native-requested session", session.restore_checkpoint(calm_checkpoint))
	check("reference restore does not silently promote backend", session.stage_backend_status().requested == NativeStage.BACKEND_NATIVE
		and session.stage_backend_identity() == NativeStage.reference_identity()
		and session.weather_is_calm() and physical(session) == physical(reference), str(session.stage_backend_status()))
	session.sim.step()
	reference.sim.step()
	check("reference restore continues with matching bytes", session.sim.tick == 1
		and physical(session) == physical(reference) and session.sim.fault_reason.is_empty())
	reference.free()
	session.free()


## Restore between two v2 layouts, rather than the historical calm-v1 refusal.
## Probe the production adapter at the exact prepare boundary even without a native library.
func weather_layout_restore(backend: String) -> void:
	var steady: Dictionary = Weather.preset("turbulent")
	steady.turbulence_rms_mps = [0.0, 0.0, 0.0]
	steady.speed_mps = 3.0
	var configs := {"steady-v2": steady, "turbulent": Weather.preset("turbulent")}
	for source_weather: String in ["steady-v2", "turbulent"]:
		for saved_tick: int in [0, 37]:
			var source := runway(backend)
			var probing := backend == NativeStage.BACKEND_REFERENCE
			var target := runway(backend, STIK, probing)
			var other := "turbulent" if source_weather == "steady-v2" else "steady-v2"
			check("layout source selection", source.setup_weather(configs[source_weather]))
			check("layout target selection", target.setup_weather(configs[other]))
			source.reset()
			target.reset()
			check("layout fixtures use the requested backend", source.stage_backend_identity().backend == backend
				and target.stage_backend_identity().backend == backend)
			for tick: int in saved_tick: source.sim.step()
			var snapshot: Dictionary = source.checkpoint()
			check("layout snapshot is v2 weather", not snapshot.is_empty()
				and snapshot.weather_config.format == Weather.TURBULENCE_FORMAT)
			if probing:
				var original_cache: int = target._turbulence_aux_index
				var original_bytes := physical(target)
				var original_checkpoint := var_to_bytes(target.checkpoint())
				target.inspect_restore = true
				target.refuse_prepared_backend = true
				check("layout restore refuses after candidate preparation", not target.restore_checkpoint(snapshot)
					and target.preparations.size() == 1 and target.preparations[0].index != original_cache)
				target.refuse_prepared_backend = false
				check("layout refusal restores bytes and cache", physical(target) == original_bytes
					and target._turbulence_aux_index == original_cache
					and var_to_bytes(target.checkpoint()) == original_checkpoint)
				target.sim.step()
				check("original reference owner advances after layout rollback", target.sim.tick == 1
					and target.sim.fault_reason.is_empty())
				target.preparations.clear()
			if probing: target.inspect_restore = true
			var restored: bool = target.restore_checkpoint(snapshot)
			var label := "%s %s tick %d" % [backend, source_weather, saved_tick]
			if probing:
				check(label + " stages the candidate cache before preparation", target.preparations.size() == 1
					and target.preparations[0].index == target.preparations[0].expected
					and target.preparations[0].provider_ok, str(target.preparations))
			check(label + " restores exact backend and bytes", restored
				and source.stage_backend_identity() == target.stage_backend_identity()
				and physical(source) == physical(target), str(target.stage_backend_status()))
			if restored:
				# Includes the next OU interval/RNG update and the next native guard.
				for tick: int in 8:
					source.sim.step()
					target.sim.step()
					check(label + " continues tick " + str(tick), physical(source) == physical(target)
						and target.sim.fault_reason.is_empty())
			source.free()
			target.free()


## Late native refusal on an explicit same-width model contract. The first
## kernel validation sees the original helper; the final validation must see a
## freshly staged helper before rejecting. No live provider is made invalid.
func weather_native_restore_refusal() -> void:
	var session := runway(NativeStage.BACKEND_NATIVE)
	check("native refusal fixture selects OU weather", session.setup_weather(Weather.preset("turbulent")))
	session.reset()
	var model: RefCounted = session.sim.model
	model.aux_size = session.sim.aux.size()
	model.continuous_size = session.sim.continuous.size()
	model.modes_size = session.sim.modes.size()
	model.state_layout_identity = "native-weather-restore-refusal-v1"
	var original := [null]
	var reject := [false]
	var rejected_after_prepare := [false]
	model.state_validator = func(_frame: Dictionary, _context: Dictionary) -> bool:
		if reject[0] and session._native_stage != original[0]:
			rejected_after_prepare[0] = session._native_stage != null
			return false
		return true
	session._prepare_stage_backend()
	original[0] = session._native_stage
	check("native refusal fixture resets explicit layout", session.sim.reset(session.sim.state.duplicate()))
	for tick: int in 8: session.sim.step()
	var snapshot: Dictionary = session.checkpoint()
	var before := physical(session)
	var saved := var_to_bytes(snapshot)
	var stage: Callable = model.stage
	var cache: int = session._turbulence_aux_index
	reject[0] = true
	var restored: bool = session.restore_checkpoint(snapshot)
	reject[0] = false
	check("native restore rejects only after fresh helper preparation", not snapshot.is_empty()
		and not restored and rejected_after_prepare[0])
	check("native restore refusal retains exact owner, guard and bytes", session._native_stage == original[0]
		and model.stage == stage and session._turbulence_aux_index == cache
		and original[0].owns_stage(session) and original[0].configuration_matches(session)
		and physical(session) == before and var_to_bytes(session.checkpoint()) == saved)
	session.sim.step()
	check("native original owner advances after late refusal", session.sim.tick == 9
		and session.sim.fault_reason.is_empty() and session.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE)
	session.free()


func run_all() -> void:
	var loaded_field: Dictionary = FieldLoader.load_from()
	var loaded_lake: Dictionary = LakeLoader.load_from()
	var raw_field: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FieldLoader.DEFAULT_PATH))
	for surface: Dictionary in raw_field.surfaces:
		if surface.id == raw_field.runway:
			surface.length_east_west.value = float(surface.length_east_west.value) + 2.0
	var loaded_alternate: Dictionary = FieldLoader.validate(raw_field)
	check("field and lake fixtures load", loaded_field.ok and loaded_lake.ok and loaded_alternate.ok,
		str(loaded_alternate.get("errors", [])))
	if not loaded_field.ok or not loaded_lake.ok or not loaded_alternate.ok:
		finish()
		return
	field = loaded_field.field
	alternate_field = loaded_alternate.field
	lake = loaded_lake.lake
	selection()
	var reference := runway(NativeStage.BACKEND_REFERENCE)
	var probe := NativeStage.new()
	var status: Dictionary = NativeStage.library_status(_experimental_native_macos)
	var prepared: Dictionary = probe.prepare(reference)
	var native := runway(NativeStage.BACKEND_NATIVE)
	var actual: Dictionary = native.stage_backend_status()
	check("session preserves requested backend", actual.requested == NativeStage.BACKEND_NATIVE)
	if not prepared.ok:
		check("unavailable or stale helper gives a reason", not str(prepared.reason).is_empty())
		if status.ok:
			check("installed library refusal is a stale source", str(prepared.reason).begins_with("mirrored source differs"), str(prepared.reason))
		check("session falls back with reason", actual.identity == NativeStage.reference_identity()
			and not str(actual.reason).is_empty() and native.sim.model.stage.get_method() == &"_wheel_evaluate", str(actual))
		same_steps(native, reference, 24, "fallback")
		print("NK3_NATIVE_SESSION_SKIP native unavailable or stale: ", prepared.reason)
	else:
		check("eligible native request does not fall back", actual.identity.get("backend") == NativeStage.BACKEND_NATIVE,
			str(actual))
		if actual.identity.get("backend") == NativeStage.BACKEND_NATIVE:
			_native_exercised = true
			trajectory(native, reference)
			checkpoints(native, reference)
			visual_checkpoints(native, reference)
			spatial_visual_checkpoints(native, reference)
			rejected_reset()
			reprepare()
			stale_mutation()
			old_helper()
	weather_lifecycle(prepared.ok)
	weather_layout_restore(NativeStage.BACKEND_REFERENCE)
	if prepared.ok:
		weather_layout_restore(NativeStage.BACKEND_NATIVE)
		weather_native_restore_refusal()
	publication_guard(prepared.ok)
	var liquid := runway(NativeStage.BACKEND_NATIVE, P51)
	check("finite-liquid aircraft uses the available backend", liquid.stage_backend_identity().backend ==
		(NativeStage.BACKEND_NATIVE if prepared.ok else NativeStage.BACKEND_REFERENCE), str(liquid.stage_backend_status()))
	if prepared.ok:
		gear_route_parity(liquid)
	liquid.free()
	native.free()
	reference.free()
	finish()


func finish() -> void:
	_finished = true
	print("NK3_NATIVE_SESSION checks=%d failures=%d" % [checks, failures])
	if _native_exercised and checks > 0 and failures == 0:
		print("NK3_NATIVE_SESSION_NATIVE verdict=pass")
	quit(1 if failures else 0)
