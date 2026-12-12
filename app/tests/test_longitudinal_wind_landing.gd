## M5-W: fore/aft wind on a fixed-command final and a matched-surface rollout.
extends SceneTree

const Session := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Wind := preload("res://physics/wind_config.gd")
const Driver := preload("res://tests/landing_test_driver.gd")
const Card := preload("res://tests/crosswind_landing_card.gd")
const Tape := preload("res://tests/landing_command_tape.gd")
const Approach := preload("res://scenarios/runway_approach.gd")
const ROLL_SPEED_MPS := 4.0

var backend := "gdscript_reference"
var eastbound := true
var until_stop := false
var checks := 0
var failures := 0


func check(label: String, passed: bool) -> bool:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)
	return passed


func fly(field: Dictionary, wind_along: float, card: RefCounted, duration: float, shift := 0.0) -> Dictionary:
	var weather := Wind.defaults()
	weather.speed_mps = absf(wind_along)
	weather.from_deg = 270.0 if (wind_along > 0.0) == eastbound else 90.0
	var session := Session.new()
	session.input_enabled = false
	session.crash_auto_restart = false
	if not check("admits backend and weather", session.setup_stage_backend(backend) and session.setup_weather(weather)):
		session.free()
		return {}
	session.setup()
	root.add_child(session)
	var run := Driver.fly(session, field, eastbound, 0.0, 0.0, shift, duration, Approach.HEIGHT_M, card)
	var ok := check("complete landing, wind %.1f m/s: %s" % [wind_along, run.get("error", "")],
		run.get("completed", false) and not card.result.touchdown.is_empty())
	check("executing backend is " + backend, session.stage_backend_identity().backend == backend)
	if backend == "native":
		check("native stages advanced throughout landing", session._native_stage != null
			and session._native_stage.stage_stats().stage_calls >= 4 * session.sim.tick)
	session.free()
	return run if ok else {}


# The launch is BEFORE_THRESHOLD_M from the near end of the stock strip.
func report_contact(card: RefCounted, run: Dictionary, wind_along: float) -> void:
	var sign_run := 1.0 if eastbound else -1.0
	var position: float = sign_run * (run.touchdown_east_m - card.result.initial.east_m) - Approach.BEFORE_THRESHOLD_M
	var touch: Dictionary = card.result.touchdown
	print("fixed final along_wind_mps=", wind_along, " entry_ground_mps=", card.result.initial.along_ground_mps,
		" contact_airspeed_mps=", touch.airspeed_mps, " contact_ground_mps=", touch.along_ground_mps,
		" first_wheel_from_threshold_m=", position)


func fixed_finals(field: Dictionary) -> void:
	var still := Tape.new(eastbound)
	var calm := fly(field, 0.0, still, 10.0)
	if not check("calm command tape covers 2,400 ticks", not calm.is_empty() and still.commands_240.size() == 2400):
		return
	report_contact(still, calm, 0.0)
	for along: float in [-3.0, 3.0]:
		var card := Tape.new(eastbound)
		card.commands_240 = still.commands_240
		card.accepted_inputs = still.accepted_inputs
		card.replay_stride = 1
		var run := fly(field, along, card, 10.0)
		if run.is_empty():
			continue
		check("every applied command matches calm", card.same_inputs)
		var entry: Dictionary = card.result.initial
		var base: Dictionary = still.result.initial
		check("same airborne entry and trim airspeed", entry.east_m == base.east_m and entry.height_m == base.height_m
			and absf(entry.airspeed_mps - Approach.SPEED_MPS) < 1e-8)
		check("wind triangle at entry", absf(entry.along_ground_mps - base.along_ground_mps - along) < 1e-8)
		var touch: Dictionary = card.result.touchdown
		var calm_touch: Dictionary = still.result.touchdown
		check("touchdown airspeed agrees within 0.1 m/s", absf(touch.airspeed_mps - calm_touch.airspeed_mps) < 0.1)
		check("signed wind survives to touchdown ground speed",
			absf(touch.along_ground_mps - calm_touch.along_ground_mps - along) < 0.15)
		var sign_run := 1.0 if eastbound else -1.0
		var displacement: float = sign_run * (run.touchdown_east_m - calm.touchdown_east_m)
		# Horizontal advection predicts W * t. The ground and contact event vary slightly along the strip.
		check("touchdown moves by the wind drift during final",
			absf(displacement - along * calm.touchdown_time_s) < 1.0)
		report_contact(card, run, along)


func ground_roll(card: RefCounted) -> float:
	var previous: Dictionary = card.result.touchdown
	for sample: Dictionary in card.result.flown:
		if sample.tick <= previous.tick:
			continue
		if previous.along_ground_mps > ROLL_SPEED_MPS and sample.along_ground_mps <= ROLL_SPEED_MPS:
			var weight := inverse_lerp(float(previous.along_ground_mps), float(sample.along_ground_mps), ROLL_SPEED_MPS)
			var east := lerpf(float(previous.east_m), float(sample.east_m), weight)
			return (1.0 if eastbound else -1.0) * (east - float(card.result.touchdown.east_m))
		previous = sample
	return NAN


func matched_rollouts(field: Dictionary) -> void:
	# Extend only the runway material. Shift the test start by the extra half-length to keep
	# the original world coordinates. On the stock strip the headwind touches before the threshold
	# and the tailwind can run off the far end, so their tires would encounter different surfaces.
	var extended := field.duplicate(true)
	var extra_length := 400.0
	for surface: Dictionary in extended.surfaces:
		if surface.id == extended.runway:
			surface.length_east_west += extra_length
	var distances := PackedFloat64Array()
	var stopping_distances := PackedFloat64Array()
	for along: float in [-3.0, 0.0, 3.0]:
		var card := Card.new(eastbound)
		var run := fly(extended, along, card, 90.0 if until_stop else 36.0, extra_length * 0.5)
		if run.is_empty():
			return
		check("all wheels stay on the same runway material", run.min_runway_margin_m > 0.0)
		var distance := ground_roll(card)
		check("measured a forward roll to 4 m/s", is_finite(distance) and distance > 0.0)
		distances.append(distance)
		print("same surface along_wind_mps=", along, " roll_to_4_mps_m=", distance)
		if until_stop:
			if not check("stops and holds on pavement", run.stop_time_s > 0.0 and not run.stopped_then_moved):
				return
			var to_rest: float = (1.0 if eastbound else -1.0) * (run.stop_east_m - card.result.touchdown.east_m)
			stopping_distances.append(to_rest)
			print("same surface along_wind_mps=", along, " roll_to_rest_m=", to_rest)
	if until_stop:
		check("headwind, calm and tailwind have increasing distances to rest",
			stopping_distances[0] < stopping_distances[1] and stopping_distances[1] < stopping_distances[2])
	check("tailwind needs more runway to slow and headwind needs less",
		distances[0] < distances[1] and distances[1] < distances[2])


func _initialize() -> void:
	var old_hz := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 240
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--backend="):
			backend = arg.trim_prefix("--backend=")
		elif arg == "--west":
			eastbound = false
		elif arg == "--until-stop":
			until_stop = true
	var loaded := Field.load_from()
	if check("default field loads", loaded.ok):
		fixed_finals(loaded.field)
		matched_rollouts(loaded.field)
	Engine.physics_ticks_per_second = old_hz
	print("Longitudinal wind landing: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
