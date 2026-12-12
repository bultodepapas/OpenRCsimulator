## Direct manual approach admission, signed wind triangle, restart and pilot input.
extends SceneTree

const Main := preload("res://main.gd")
const Session := preload("res://sim/flight_session.gd")
const Approach := preload("res://scenarios/runway_approach.gd")
const Field := preload("res://data/field_loader.gd")
const Wind := preload("res://physics/wind_config.gd")
const WindField := preload("res://physics/wind_field.gd")
const Air := preload("res://physics/air_data.gd")
const M := preload("res://physics/math3d.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const GUSTY_FINAL := "res://data/scenarios/gusty_crosswind_final_v1.json"

var checks: int = 0
var failures: int = 0


func check(label: String, passed: bool, detail: String = "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label, " ", detail)


func _initialize() -> void:
	call_deferred("_run")


func _new_session(field: Dictionary, weather: Dictionary) -> Node:
	var session: Node = Session.new()
	session.input_enabled = false
	check("weather accepted", session.setup_weather(weather), session.weather_error)
	session.setup()
	check("field accepted", session.set_field(field), session.surface_error)
	return session


func _check_endpoint(session: Node, eastbound: bool, label: String) -> void:
	var state: PackedFloat64Array = session.sim.state
	var direction: float = 1.0 if eastbound else -1.0
	var attitude: PackedFloat64Array = state.slice(6, 10)
	var velocity: PackedFloat64Array = M.q_rotate(attitude, state.slice(3, 6))
	var wind: PackedFloat64Array = session._initial_wind(state.slice(0, 3))
	var air: Dictionary = Air.compute(state, wind, session.air_density(state))
	check(label + " starts outside the selected threshold at 6 m", absf(state[0] - 15.0) < 1e-9 \
		and absf(state[1] + direction * 144.0) < 1e-9 and absf(state[2] + 6.0) < 1e-9)
	check(label + " cancels cross-track wind and proceeds along runway", absf(velocity[0]) < 1e-8 \
		and direction * velocity[1] > 0.0, str(velocity))
	check(label + " keeps 12 m/s and trim sideslip in the actual air", absf(air.V - 12.0) < 1e-8 \
		and absf(air.beta - session.start.beta) < 1e-8)
	check(label + " leaves pilot axes neutral", absf(session.commands.roll) < 1e-12 \
		and absf(session.commands.pitch) < 1e-12 and absf(session.commands.yaw) < 1e-12 \
		and absf(session.commands.throttle - session.start.throttle) < 1e-12)


func _practice(field: Dictionary, weather: Dictionary, eastbound: bool, label: String) -> void:
	var session: Node = _new_session(field, weather)
	var error: String = Approach.configure(session, field, eastbound)
	check(label + " prepares", error.is_empty(), error)
	if error.is_empty():
		session.reset()
		check(label + " resets into flight", session.is_flyable(), session.start_error)
		_check_endpoint(session, eastbound, label)
		var first: PackedFloat64Array = session.sim.state.duplicate()
		session.reset()
		check(label + " restart preserves placement and wind", session.is_flyable() and session.sim.state == first)
		# Exercise the normal keyboard/controller command boundary; the helper does not own pilot commands.
		session.input_enabled = true
		session.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 1.0, yaw = 0.0, throttle = 1.0}
		session._physics_process(session.sim.dt())
		check(label + " leaves manual pitch input live", session.commands.pitch > 0.0)
	session.free()


func _option_admission() -> void:
	var main: Node = Main.new()
	main.aircraft_id = Catalog.DEFAULT_ID
	check("ordinary flight is unaffected", main._approach_option_error({}).is_empty())
	check("east and west options admitted", main._approach_option_error({approach = "east"}).is_empty() \
		and main._approach_option_error({approach = "west"}).is_empty())
	for args: Dictionary in [{approach = true}, {approach = "north"}, {approach = "east", alt = "6"},
			{approach = "east", "quick-flight" = true}, {approach = "east", "trim-throttle" = "0.5"},
			{approach = "east", scripted = true}, {approach = "east", "electric-demo" = "6s"}]:
		# In production _scripted is resolved from arguments before the admission check.
		main._scripted = args.has("scripted")
		check("incompatible approach option refused " + str(args), not main._approach_option_error(args).is_empty())
	main._scripted = false
	main.start_choice = Session.START_RUNWAY
	check("runway start conflicts", not main._approach_option_error({approach = "east"}).is_empty())
	main.start_choice = Session.START_AIRBORNE
	main.aircraft_id = "gp-extra-300s-60"
	check("another aircraft conflicts", not main._approach_option_error({approach = "east"}).is_empty())
	main.free()


func _refused_weather(field: Dictionary, from_deg: float, label: String) -> void:
	var weather: Dictionary = Wind.defaults()
	weather.speed_mps = 15.0
	weather.from_deg = from_deg
	var session: Node = _new_session(field, weather)
	var start_before: PackedByteArray = var_to_bytes(session.start)
	var physical_before: PackedFloat64Array = session.sim.state.duplicate()
	var error: String = Approach.configure(session, field, true)
	check(label + " is refused before changing the flight", not error.is_empty() \
		and var_to_bytes(session.start) == start_before and session.sim.state == physical_before, error)
	session.free()


func _direct_main() -> void:
	var main: Node = Main.new()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.set_user_args(PackedStringArray(["--approach=west", "--weather-file=" + GUSTY_FINAL,
		"--physics-backend=gdscript_reference", "--soundscape=off", "--smoke=off",
		"--crash-effects=off", "--accident-report=off", "--scenery_audio=off"]))
	root.add_child(main)
	var deadline: int = Time.get_ticks_msec() + 120000
	while is_instance_valid(main) and not main.startup_complete and Time.get_ticks_msec() < deadline:
		await process_frame
	var ready: bool = is_instance_valid(main) and main.startup_complete and main.startup_error.is_empty() \
		and is_instance_valid(main.session) and main.session.is_flyable()
	check("direct Main entry publishes an approach", ready, str(main.startup_error))
	if ready:
		_check_endpoint(main.session, false, "direct Main")
		check("direct Main keeps pilot input and selected backend", main.session.input_enabled \
			and main.session.stage_backend_identity().backend == "gdscript_reference")
		var initial: PackedFloat64Array = main.session.sim.state.duplicate()
		main.session.reset()
		check("direct Main restart retains the approach", main.session.is_flyable() and main.session.sim.state == initial)
		_check_gusty_final(main.session)
	if main.recorder != null:
		main.recorder.detach()
		main.recorder = null
	main.free()
	await process_frame


func _check_gusty_final(session: Node) -> void:
	var config: Dictionary = session.weather_configuration().duplicate(true)
	config.spatial_wind.gusts.events = []
	var background := WindField.build(config)
	check("same seeded background without pulses builds", background.ok)
	if not background.ok:
		return
	var s: PackedFloat64Array = session.sim.state.duplicate()
	var position := s.slice(0, 3)
	# At 6 m the gust taper is one. Subtract the same modes, profile and clock at the same mast.
	for sample: Array in [[0.0, 0.0, 0.0], [2.75, 1.0, 0.35], [7.5, -2.0, -0.65], [15.5, 0.85, -0.5], [18.0, 0.0, 0.0]]:
		var actual: PackedFloat64Array = session.wind_at(sample[0], s)
		var base: PackedFloat64Array = background.field.sample_world(position, sample[0])
		check("authored gust vector at %.2f s" % sample[0],
			M.norm(M.sub(M.sub(actual, base), M.v3(sample[1], sample[2], 0))) < 1e-9)
	# Prescribed westbound transect at 6 m. Both signs must occur in the realized vertical air motion.
	var min_down := INF
	var max_down := -INF
	for i in 121:
		var time := i * 0.1
		s[1] = position[1] - 11.0 * time
		var down: float = session.wind_at(time, s)[2]
		min_down = minf(min_down, down)
		max_down = maxf(max_down, down)
	check("westbound final encounters rising and sinking air", min_down < -0.05 and max_down > 0.05)
	print("Gusty final 6 m transect: vertical air velocity (NED) ", min_down, " to ", max_down, " m/s")


func _run() -> void:
	var old_hz: int = Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 240
	var loaded: Dictionary = Field.load_from()
	check("default field loads", loaded.ok)
	_option_admission()
	if loaded.ok:
		var mild: Dictionary = Wind.defaults()
		mild.speed_mps = 1.5
		for eastbound: bool in [true, false]:
			_practice(loaded.field, Wind.preset("calm"), eastbound, "calm " + str(eastbound))
			_practice(loaded.field, mild, eastbound, "steady " + str(eastbound))
			_practice(loaded.field, Wind.preset("spatial-crosswind-v1"), eastbound, "spatial " + str(eastbound))
		_practice(loaded.field, Wind.preset("gusty"), true, "gusty")
		_practice(loaded.field, Wind.preset("turbulent"), false, "turbulent")
		_refused_weather(loaded.field, 0.0, "excess crosswind")
		_refused_weather(loaded.field, 90.0, "excess headwind")
		await _direct_main()
	Engine.physics_ticks_per_second = old_hz
	print("Runway approach: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)
