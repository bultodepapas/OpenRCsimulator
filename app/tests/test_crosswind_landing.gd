extends SceneTree
const Session = preload("res://sim/flight_session.gd")
const Field = preload("res://data/field_loader.gd")
const Wind = preload("res://physics/wind_config.gd")
const Driver = preload("res://tests/landing_test_driver.gd")
const Card = preload("res://tests/crosswind_landing_card.gd")

const SPEED := 12.0
const HEIGHT := 6.0
const MILD := 1.5
const DURATION := 46.0
var failures := 0
var checks := 0


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func flight(field: Dictionary, spatial: bool, eastbound: bool, backend: String) -> Dictionary:
	var weather := Wind.preset("spatial-crosswind-v1") if spatial else Wind.defaults()
	if not spatial:
		weather.speed_mps = MILD
		weather.from_deg = 0.0
	var label := "%s %s" % ["spatial" if spatial else "uniform", "east" if eastbound else "west"]
	var session := Session.new()
	if not session.setup_stage_backend(backend) or not session.setup_weather(weather):
		check(label + " admits backend request and weather", false)
		session.free()
		return {}
	session.setup()
	root.add_child(session)
	var card := Card.new(eastbound)
	var result := Driver.fly(session, field, eastbound, 0.0, 0.0, 0.0, DURATION, HEIGHT, card)
	var reason: String = session.stage_backend_error
	session.free()
	if card.result.initial.is_empty():
		check(label + " accepts airborne reset: " + str(result.get("error")), false)
		return {}
	var record: Dictionary = card.result
	check(label + " actual backend " + str(record.backend) + " " + reason, record.backend.backend == backend)
	var initial: Dictionary = record.initial
	var sign_run := 1.0 if eastbound else -1.0
	# Independent log-law and wind triangle at the datum. Compare actual ground and air velocities.
	var expected := 5.0 * log(HEIGHT / 0.03) / log(10.0 / 0.03) if spatial else MILD
	check(label + " wind from north", absf(initial.wind_ned_mps[0] + expected) < 1e-8
		and absf(initial.wind_ned_mps[1]) < 1e-8 and absf(initial.wind_ned_mps[2]) < 1e-8)
	check(label + " reset airspeed, trim sideslip and height", absf(initial.airspeed_mps - SPEED) < 1e-8
		and absf(initial.beta_rad - record.trim_beta_rad) < 1e-8 and absf(initial.height_m - HEIGHT) < 1e-8)
	check(label + " signed air track and along-runway ground velocity",
		absf(initial.air_track_crab_rad + sign_run * asin(expected / SPEED)) < 1e-8
		and absf(initial.cross_ground_mps) < 1e-8 and absf(initial.along_ground_mps - sqrt(SPEED*SPEED - expected*expected)) < 1e-8)
	check(label + " holds solved inputs until 0.5 s", record.hold_inputs_constant and record.hold_ticks == 120
		and record.hold_end.get("tick", -1) == 120)
	check(label + " completes accepted ticks: " + str(result.get("error")), result.get("completed", false))
	check(label + " reaches first contact", not record.touchdown.is_empty())
	if not record.touchdown.is_empty():
		var touch: Dictionary = record.touchdown
		var touch_wind: float = -touch.wind_ned_mps[0]
		check(label + " crosswind at touchdown", touch_wind > 0.0 and
			(touch_wind < expected if spatial else absf(touch_wind - expected) < 1e-8))
		var wheels := {}
		for event: Dictionary in result.contacts:
			wheels[event.wheel_name] = true
			var tire: Dictionary = event.tire
			check(label + " accepted contact " + str(event.wheel_name), tire.get("ok", false)
				and tire.get("normal_load_n", -1.0) >= 0.0 and is_finite(event.runway_lateral_mps))
		check(label + " loads all three wheels", wheels.size() == 3)
		print("landing ", label, " ", JSON.stringify({crab_deg = rad_to_deg(initial.air_track_crab_rad),
			touch_s = touch.time_s, wind_mps = touch_wind, cross_ground_mps = touch.cross_ground_mps,
			sink_mps = result.max_contact_sink_mps, margin_m = result.min_runway_margin_m, stop_s = result.stop_time_s}))
	result.erase("samples") # The card includes air-relative measurements at these endpoints.
	result.weather = weather
	result.card = record
	return result


func _initialize() -> void:
	var old_hz := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 240
	var loaded := Field.load_from()
	var backend := "gdscript_reference"
	var report := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--backend="):
			backend = arg.trim_prefix("--backend=")
		if arg.begins_with("--report="):
			report = arg.trim_prefix("--report=")
	check("default runway loads", loaded.ok)
	var flights := []
	if loaded.ok:
		for spatial: bool in [false, true]:
			for eastbound: bool in [true, false]:
				flights.append(flight(loaded.field, spatial, eastbound, backend))
	if not report.is_empty():
		var file := FileAccess.open(report, FileAccess.WRITE)
		check("writes report", file != null)
		if file != null:
			file.store_string(JSON.stringify(flights, "\t", true, true) + "\n")
	Engine.physics_ticks_per_second = old_hz
	print("%d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
