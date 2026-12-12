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
const ControllerService := preload("res://input/controller_service.gd")
const ControllerProfile := preload("res://input/controller_profile.gd")
const GUSTY_FINAL := "res://data/scenarios/gusty_crosswind_final_v1.json"
const DT := 1.0 / 240.0

var checks: int = 0
var failures: int = 0


# Replace only device enumeration, after the production AppRoot initializes the service.
class ApproachApp extends "res://app_root.gd":
	var observed: Array = []

	func _initialize_controllers() -> void:
		super()
		controllers.enumerate_devices = func() -> Array: return observed
		controllers.refresh()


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


func _direct_app() -> void:
	var prefs := "user://runway_approach_%d.cfg" % Time.get_ticks_usec()
	var device := {"id": 91, "name": "Synthetic calibrated radio", "guid": "approach-radio", "kind": "radio",
		"known": false, "vendor_id": 700, "product_id": 91, "serial_number": "approach-serial"}
	var profile := ControllerProfile.defaults("radio", "radio_custom")
	profile.association = {"serial_number": device.serial_number, "vendor_id": 700, "product_id": 91}
	profile.roll.axis = 7 # distinguish the saved mapping from the default axis 0
	var store := ControllerService.Store.new(prefs + ".controllers", prefs + ".legacy_rc")
	var saved: Dictionary = store.save_profile(profile)
	check("calibrated radio fixture saves", saved.get("ok", false), str(saved))
	var saved_bytes := FileAccess.get_file_as_bytes(prefs + ".controllers")
	var app := ApproachApp.new()
	app.preferences_path = prefs
	app.user_args = PackedStringArray(["--approach=west", "--weather-file=" + GUSTY_FINAL,
		"--physics-backend=gdscript_reference", "--soundscape=off", "--smoke=off",
		"--crash-effects=off", "--accident-report=off", "--scenery_audio=off"])
	app.observed = [device]
	root.add_child(app)
	var deadline: int = Time.get_ticks_msec() + 120000
	while is_instance_valid(app.flight) and not app.flight.startup_complete and Time.get_ticks_msec() < deadline:
		await process_frame
	var ready: bool = is_instance_valid(app.flight) and app.flight.startup_complete \
		and app.flight.startup_error.is_empty() and is_instance_valid(app.flight.session) and app.flight.session.is_flyable()
	check("direct AppRoot publishes the manual approach", ready)
	if ready:
		var session: Node = app.flight.session
		session.set_physics_process(false)
		session.sim.set_physics_process(false)
		var axes := {0: -0.8, 7: 0.0, 1: 0.0, 3: 0.0, 2: -1.0}
		session.read_axis = func(_id: int, axis: int) -> float: return float(axes.get(axis, 0.0))
		session.read_button = func(_id: int, _button: int) -> bool: return false
		check("direct approach automatically selects and attaches the saved radio", app.controllers != null \
			and app.controllers.registry.selected_device_id("flight") == 91 and app.controllers.session == session \
			and session.external_controller_selection and session.radio.connected and session.radio.device_id == 91 \
			and session.radio.profile.profile_id == profile.profile_id and session.radio.profile.roll.axis == 7)
		check("direct approach connects calibration persistence", session.persist_controller_profile.is_valid() \
			and session.persist_full_controller_profile.is_valid() and session.start_calibration())
		session.cancel_calibration()
		await process_frame # the normal deferred launch check opens Pause until the radio is ready
		check("unready radio holds the approach with Controls available", session.sim.paused and not session.radio.armed \
			and app.screens.is_top("pause") and app.pause_menu.controls_button.visible)
		app.open_controls()
		var setup: Node = app.screens.top()
		check("approach Controls opens the saved radio and calibration", app.screens.is_top("controls") \
			and setup.current_profile().get("profile_id", "") == profile.profile_id \
			and setup.calibrate_button.visible and not setup.calibrate_button.disabled)
		if app.screens.is_top("controls"):
			app.screens.pop()
		app.continue_flight()
		check("Continue cannot bypass radio readiness", session.sim.paused and app.screens.is_top("pause"))
		for channel: String in ["roll", "pitch", "yaw", "throttle"]:
			var axis: int = int(session.radio.profile[channel].axis)
			session.radio.on_motion(91, axis, float(axes.get(axis, 0.0)))
		for _i in 60:
			session._physics_process(DT)
		check("fresh low-throttle radio evidence arms under the menu hold", session.radio.armed and session.sim.paused)
		app.continue_flight()
		check("explicit Continue releases the armed radio", not session.sim.paused and app.screens.top() == null)
		axes[7] = 0.65
		session._physics_process(DT)
		check("saved roll mapping drives live flight input", session.commands.roll > 0.0)
		app.observed.clear()
		app.controllers.refresh()
		check("radio loss pauses without falling back to keyboard", session.sim.paused and session._controller_lost \
			and not session.radio.connected and session.commands.throttle == 0.0)
		app.observed.append(device)
		app.controllers.refresh()
		check("reconnection does not silently reclaim the active flight", app.controllers.registry.selected_device_id("flight") == -1 \
			and session._controller_lost and session.sim.paused)
	check("approach selection does not rewrite the saved profile", FileAccess.get_file_as_bytes(prefs + ".controllers") == saved_bytes)
	if is_instance_valid(app.flight) and app.flight.recorder != null:
		app.flight.recorder.detach()
	app.free()
	await process_frame
	for suffix: String in ["", ".controllers", ".controllers.tmp", ".controllers.rollback", ".legacy_rc"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(prefs + suffix))

	app = ApproachApp.new()
	app.preferences_path = prefs
	app.user_args = PackedStringArray(["--approach=east", "--physics-backend=gdscript_reference", "--soundscape=off",
		"--smoke=off", "--crash-effects=off", "--accident-report=off", "--scenery_audio=off"])
	root.add_child(app)
	check("eastbound approach keeps keyboard flight available without a controller", app.controllers != null \
		and app.controllers.registry.selected_device_id("flight") == -1 and is_instance_valid(app.flight) \
		and is_instance_valid(app.flight.session) and app.controllers.session == app.flight.session \
		and app.flight.session.input_enabled and not app.flight.session.radio.connected \
		and not app.flight.session.sim.paused and app.screens.top() == null)
	if is_instance_valid(app.flight) and app.flight.recorder != null:
		app.flight.recorder.detach()
	app.free()
	await process_frame

	# A different direct route retains its previous controller ownership.
	app = ApproachApp.new()
	app.preferences_path = prefs
	app.user_args = PackedStringArray(["--start=airborne", "--physics-backend=gdscript_reference", "--soundscape=off",
		"--smoke=off", "--crash-effects=off", "--accident-report=off", "--scenery_audio=off"])
	app.observed = [device]
	root.add_child(app)
	check("ordinary direct flight retains its existing controller path", app.controllers == null \
		and is_instance_valid(app.flight) and is_instance_valid(app.flight.session) \
		and not app.flight.session.external_controller_selection)
	if is_instance_valid(app.flight) and app.flight.recorder != null:
		app.flight.recorder.detach()
	app.free()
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
		await _direct_app()
	Engine.physics_ticks_per_second = old_hz
	print("Runway approach: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)
