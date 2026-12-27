## SG-01/05/06 detached oracle. Run with -- --extension=<absolute research descriptor>.
## Compare a reference FlightSession against a detached Simulation with C++
## loads and sampled pre-step. Both use reference RK4. No production install.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Simulation := preload("res://sim/simulation.gd")
const Weather := preload("res://physics/wind_config.gd")
const NativeConfiguration := preload("res://sim/native/native_configuration.gd")
const WeatherAdapter := preload("res://sim/native/weather_adapter.gd")
const StageConfig := preload("res://sim/native/stage_config.gd")
const Thermal := preload("res://vehicles/glider/thermal.gd")
const TRAINER := "res://data/aircraft/glider/glider_trainer.json"

var failures := 0
var checks := 0


func _check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label)
	return condition


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	var descriptor := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--extension="):
			descriptor = arg.trim_prefix("--extension=")
	if not _check(descriptor.is_absolute_path() and not ClassDB.class_exists("OpenRCNativeKernel") \
			and GDExtensionManager.load_extension(descriptor) == OK, "load requested research extension"):
		quit(1)
		return
	for scenario in ["calm", "spatial-light-breeze-v1", "hand", "thermal"]:
		var flight := Flight.new()
		flight.input_enabled = false
		flight.soft_hull_contacts = true
		if scenario == "hand": flight.start_choice = Flight.START_HAND_LAUNCH
		if scenario == "thermal": _check(flight.setup_weather(Thermal.weather()), "thermal weather")
		flight.setup(TRAINER, "glider_trainer")
		if scenario == "spatial-light-breeze-v1":
			_check(flight.setup_weather(Weather.preset(scenario)), "spatial weather")
			flight.reset()
		elif scenario == "thermal":
			flight.set_start_altitude(Thermal.HEIGHT_M)
			flight.reset()
		if _check(flight.is_flyable(), "trainer setup " + flight.start_error):
			print("Checking glider ", scenario)
			if scenario == "hand": _check(flight.trace_meta().launch_choice == "hand_launch", "hand release")
			if scenario == "thermal": _check(flight.sim.state[2] == -Thermal.HEIGHT_M, "thermal altitude")
			_exercise(flight)
		flight.free()
	print("Glider native stage checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _exercise(flight: Node) -> void:
	var sim: Node = flight.sim
	var boundary := NativeConfiguration.prepare(flight, WeatherAdapter.config_for)
	if not _check(boundary.ok, "prepare " + str(boundary.get("reason", ""))): return
	var native: Object = ClassDB.instantiate("OpenRCNativeKernel")
	var source: Dictionary = boundary.config
	for key in ["prop", "supply", "layout", "gear", "hull"]:
		var bad: Dictionary = source.duplicate(true)
		match key:
			"prop": bad.model.propulsion.stopped_drag = 0.01
			"supply": bad.model.capabilities.energy = "ocv_resistance"
			"layout": bad.layout.input_count = 5
			"gear": bad.retractable = true
			"hull": bad.soft_hull = false
		_check(not native.prepare_stage(bad).ok, "reject " + key)
	var prepared: Dictionary = native.prepare_stage(source)
	if not _check(prepared.ok, "C++ stage " + str(prepared)): return
	if not _check(native.prepare_pre_step(StageConfig.pre_step_config_for(flight)).ok, "C++ pre-step"): return
	_check(native.prepare_configuration_guard(flight, boundary.identity).ok, "configuration guard")
	_check(native.prepare_weather_guard(flight, boundary.weather_identity).ok, "weather guard")
	var invalid: PackedFloat64Array = sim.aux.duplicate()
	invalid[0] = 1.0
	var d := StageConfig.pack_deflections(flight._deflections(sim.aux))
	_check(not native.set_tick_context(invalid, sim.inputs, d, sim.time()), "refuse nonzero reserved RPM")
	invalid = sim.inputs.duplicate()
	invalid[3] = 1.0
	_check(not native.set_tick_context(sim.aux, invalid, d, sim.time()), "refuse nonzero reserved throttle")
	var candidate := Simulation.new()
	candidate.mass = sim.mass
	candidate.gravity = sim.gravity
	candidate.inertia = sim.inertia.duplicate()
	candidate.aux = sim.aux.duplicate()
	candidate.inputs = sim.inputs.duplicate()
	candidate.modes = sim.modes.duplicate()
	candidate.model.aux_size = sim.aux.size()
	candidate.model.modes_size = sim.modes.size()
	candidate.model.continuous_size = 0
	candidate.model.loads = Callable(native, "body_loads")
	candidate.model.rotor_momentum = Callable(native, "body_rotor")
	candidate.model.pre_tick = _sample.bind(candidate, flight, native)
	if _check(native.set_tick_context(sim.aux, sim.inputs, d, 0.0) and candidate.reset(sim.state), "native initial loads"):
		_trajectory(flight, candidate, native)
	candidate.free()


func _sample(aux: PackedFloat64Array, inputs: PackedFloat64Array, dt: float, candidate: Node,
		flight: Node, native: Object) -> PackedFloat64Array:
	if not native.configuration_guard_matches(flight) or not native.weather_guard_matches(flight):
		return PackedFloat64Array()
	var d := StageConfig.pack_deflections(flight._deflections(aux))
	var sampled: PackedFloat64Array = native.pre_step(aux, inputs, dt, candidate.state, candidate.continuous,
		candidate.time(), false, false, d, 0)
	if sampled.size() != aux.size(): return PackedFloat64Array()
	d = StageConfig.pack_deflections(flight._deflections(sampled))
	if not native.set_tick_context(sampled, inputs, d, candidate.time()): return PackedFloat64Array()
	return sampled


func _trajectory(flight: Node, candidate: Node, native: Object) -> void:
	var sim: Node = flight.sim
	_check(candidate._native_integrator() == null, "reference RK4")
	native.reset_stage_stats(false)
	var resume := {}
	var finish := PackedByteArray()
	for tick in 48:
		if tick == 8: sim.inputs[0] = 0.35
		if tick == 24: sim.inputs[0] = -0.35
		candidate.inputs = sim.inputs.duplicate()
		sim.step()
		candidate.step()
		if not _check(sim.tick == tick + 1 and candidate.tick == sim.tick and not sim.paused and not candidate.paused,
				"accepted tick %d " % tick + sim.fault_reason + candidate.fault_reason): return
		var stats: Dictionary = native.stage_stats()
		if not _check(stats.stage_calls == 4 * sim.tick and stats.context_calls == sim.tick,
				"four native loads per tick %d " % tick + str(stats)): return
		var expected: Dictionary = sim.checkpoint()
		if not _check(not expected.is_empty() and var_to_bytes(expected) == var_to_bytes(candidate.checkpoint()) \
				and sim.last_events == candidate.last_events, "exact accepted frame at tick %d" % tick): return
		if tick == 31: resume = candidate.checkpoint()
	finish = var_to_bytes(candidate.checkpoint())
	_check(candidate.restore_checkpoint(resume), "native stage checkpoint")
	for tick in 16: candidate.step()
	_check(finish == var_to_bytes(candidate.checkpoint()), "exact continuation")
	print("C++ glider body loads, reference RK4, spatial=", flight._weather.is_spatial(),
		" matched ticks=", sim.tick, " restored ticks=16 stats=", native.stage_stats())
	_check(native.body_rotor(sim.aux).to_byte_array() == flight.rotor_momentum(sim.aux).to_byte_array(), "no rotor")
	var contact: PackedFloat64Array = sim.state.duplicate()
	contact[2] = -0.01
	contact[10] = 0.35
	contact[11] = -0.12
	contact[12] = 0.2
	var ground: PackedFloat64Array = native.body_loads(contact, sim.time())
	_check(ground.size() == 6 and ground.to_byte_array() == flight._loads(contact, sim.time()).to_byte_array(),
		"soft hull with body rates")

	_check(native.configuration_guard_matches(flight), "immutable configuration")
	flight.aircraft.model.glide_speed += 1.0
	candidate.step()
	_check(not native.configuration_guard_matches(flight) and candidate.tick == sim.tick \
		and candidate.paused and not candidate.fault_reason.is_empty(), "reject mutated installation without commitment")
