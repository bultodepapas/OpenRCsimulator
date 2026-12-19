extends SceneTree
const Session = preload("res://sim/flight_session.gd")
const Field = preload("res://data/field_loader.gd")
const Wind = preload("res://physics/wind_config.gd")
const Driver = preload("res://tests/landing_test_driver.gd")
const Card = preload("res://tests/crosswind_landing_card.gd")
const Wheels = preload("res://physics/ground_wheels.gd")
const M = preload("res://physics/math3d.gd")
const RB = preload("res://physics/rigid_body.gd")
const Pilot = preload("res://sim/landing_maneuver.gd")

const SPEED := 12.0
const HEIGHT := 6.0
const MILD := 1.5
# Leave room for the Stik to coast to rest after the powered approach.
const APPROACH_POWER_REDUCTION := 0.14
const DURATION := 46.0
var failures := 0
var checks := 0


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func flight(field: Dictionary, condition: String, eastbound: bool, backend: String, recording := "") -> Dictionary:
	var fixed := condition == "fixed-spatial"
	var spatial := condition == "spatial" or fixed
	var calm := condition == "calm"
	var weather := Wind.preset("spatial-crosswind-v1") if spatial else Wind.defaults()
	if condition == "uniform":
		weather.speed_mps = MILD
		weather.from_deg = 0.0
	var label := "%s %s" % [condition, "east" if eastbound else "west"]
	var session := Session.new()
	if not session.setup_stage_backend(backend) or not session.setup_weather(weather):
		check(label + " admits backend request and weather", false)
		session.free()
		return {}
	session.setup()
	root.add_child(session)
	var card := Card.new(eastbound, recording)
	card.approach_power_reduction = APPROACH_POWER_REDUCTION
	card.fixed_final = fixed
	var duration := Card.HOLD_SECONDS if calm else DURATION
	if fixed:
		duration = 18.0
	session.crash_auto_restart = false
	var result := Driver.fly(session, field, eastbound, 0.0, 0.0, 0.0, duration, HEIGHT, card)
	result.aircraft_path = session.aircraft_path
	result.aircraft_sha256 = session.aircraft.input_identity.sha256
	result.prescribed_fuel_kg = session.aircraft.model.fuel_system.tanks[0].liquid_mass_kg
	result.field_id = field.id
	result.runway_id = field.runway
	result.terminal_impact = not session.crash.is_empty() and session.sim.fault_reason.is_empty()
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
	var expected := 5.0 * log(HEIGHT / 0.03) / log(10.0 / 0.03) if spatial else float(weather.speed_mps)
	check(label + " wind from north", absf(initial.wind_ned_mps[0] + expected) < 1e-8
		and absf(initial.wind_ned_mps[1]) < 1e-8 and absf(initial.wind_ned_mps[2]) < 1e-8)
	check(label + " reset airspeed, trim sideslip and height", absf(initial.airspeed_mps - SPEED) < 1e-8
		and absf(initial.beta_rad - record.trim_beta_rad) < 1e-8 and absf(initial.height_m - HEIGHT) < 1e-8)
	check(label + " signed air track and along-runway ground velocity",
		absf(initial.air_track_crab_rad + sign_run * asin(expected / SPEED)) < 1e-8
		and absf(initial.cross_ground_mps) < 1e-8 and absf(initial.along_ground_mps - sqrt(SPEED*SPEED - expected*expected)) < 1e-8)
	check(label + " holds solved inputs until 0.5 s", record.hold_inputs_constant and record.hold_ticks == 120
		and record.hold_end.get("tick", -1) == 120)
	var axes := ["roll", "pitch", "yaw"]
	for i in 3:
		check(label + " solved stick and servo " + axes[i], absf(initial.inputs[i] - record.trim_inputs[i]) < 1e-10
			and absf(initial.servo[axes[i]] - record.trim_inputs[i]) < 1e-10)
	check(label + " solved throttle and rpm", absf(initial.inputs[3] - record.trim_inputs[3]) < 1e-10
		and absf(initial.rpm - record.trim_rpm) < 1e-7)
	check(label + " completes or reaches fixed-command impact: " + str(result.get("error")),
		result.get("completed", false) or (fixed and result.get("terminal_impact", false)))
	if not calm:
		check(label + " reaches first contact", not record.touchdown.is_empty())
	if not record.touchdown.is_empty():
		var touch: Dictionary = record.touchdown
		for endpoint: Dictionary in [touch, record.hold_end]:
			var parts: Dictionary = endpoint.endpoint_loads
			for i in 6:
				check(label + " endpoint body load %d closes" % i,
					absf(parts.aero[i] + parts.propulsion[i] + parts.wash[i] + parts.ground[i] - parts.total[i]) < 1e-9)
		var touch_wind: float = -touch.wind_ned_mps[0]
		check(label + " crosswind at touchdown", touch_wind > 0.0 and
			(touch_wind < expected if spatial else absf(touch_wind - expected) < 1e-8))
		var wheels := {}
		for event: Dictionary in result.contacts:
			wheels[event.wheel_name] = true
			var tire: Dictionary = event.tire
			check(label + " accepted contact " + str(event.wheel_name), tire.get("ok", false)
				and tire.get("touching", false) and is_finite(event.runway_lateral_mps))
			if tire.get("ok", false):
				check_tire(label, tire)
		if not fixed:
			check(label + " loads all three wheels", wheels.size() == 3)
			check(label + " stays on runway and settles", result.min_runway_margin_m >= Driver.EDGE_MARGIN
				and result.stop_time_s > 0.0 and not result.stopped_then_moved and result.dwell_s >= Driver.STOP_DWELL)
			check(label + " bounded wheel sink", result.max_contact_sink_mps <= 1.0)
			var sliding_samples := 0
			var stuck_samples := 0
			for sample: Dictionary in record.flown:
				for tire: Dictionary in sample.get("tires", []):
					if tire.get("touching", false):
						check_tire(label, tire)
						if tire.anchor_stuck: stuck_samples += 1
						else: sliding_samples += 1
			check(label + " sampled sliding and anchored rollout", sliding_samples > 0 and stuck_samples > 0)
		else:
			for sample: Dictionary in record.flown:
				if sample.phase == "fixed_idle":
					check(label + " neutral trimmed surfaces and idle throttle on fixed final",
						sample.inputs.slice(0, 3) == initial.inputs.slice(0, 3) and sample.inputs[3] == 0.0)
		print("landing ", label, " ", JSON.stringify({crab_deg = rad_to_deg(initial.air_track_crab_rad),
			touch_s = touch.time_s, wind_mps = touch_wind, cross_ground_mps = touch.cross_ground_mps,
			sink_mps = result.max_contact_sink_mps, margin_m = result.min_runway_margin_m, stop_s = result.stop_time_s}))
	result.erase("samples") # The card includes air-relative measurements at these endpoints.
	result.weather = weather
	result.condition = condition
	result.card = record
	return result


func check_tire(label: String, tire: Dictionary) -> void:
	var tangential := sqrt(tire.longitudinal_force_n ** 2.0 + tire.lateral_force_n ** 2.0)
	check(label + " contact force inside friction circle", tangential <= tire.traction_limit_n + 1e-8)
	if tire.law == "wheel_spin":
		check(label + " longitudinal slip", absf(tire.longitudinal_slip_mps - (tire.wheel_long_speed_mps - tire.wheel_rim_speed_mps)) < 1e-10)
		if tire.anchor_stuck and absf(tire.longitudinal_slip_mps) < Wheels.STICK_SPEED:
			return
		check(label + " sliding tire dissipates energy", tire.slip_force_n * tire.longitudinal_slip_mps <= 1e-8
			and tire.rolling_force_n * tire.wheel_long_speed_mps <= 1e-8 and tire.lateral_force_n * tire.wheel_side_speed_mps <= 1e-8)


func check_pilot() -> void:
	var s := RB.make_state(M.v3(0, 0, -6), M.v3(11, 0, 0), M.q_from_euler(PI / 2, 0, 0), M.v3(0, 0, 0))
	var card := Card.new(true)
	card.approach_power_reduction = APPROACH_POWER_REDUCTION
	var pilot := Pilot.new(0, true, 0.55, 0.0)
	for scale: float in [0.0, 1.0]:
		var command := card.steer(pilot, s, 5.0, M.v3(-0.5 * scale, 2.0 * scale, 0.0))
		var forward := 11.0 - 2.0 * scale
		var side := -0.5 * scale
		var yaw := 5.0 * atan2(side, forward) + 0.5 * asin(side / SPEED)
		var throttle := 0.55 - 0.14 + 0.08 * (SPEED - sqrt(forward * forward + side * side))
		check("same ground velocity responds to air-relative speed and sideslip",
			absf(command.throttle - throttle) < 1e-10 and absf(command.yaw - yaw) < 1e-10)


func _initialize() -> void:
	var old_hz := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = 240
	var loaded := Field.load_from()
	check_pilot()
	var backend := "gdscript_reference"
	var report := ""
	var recording := ""
	var west_recording := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--backend="):
			backend = arg.trim_prefix("--backend=")
		if arg.begins_with("--report="):
			report = arg.trim_prefix("--report=")
		if arg.begins_with("--record-west="):
			west_recording = arg.trim_prefix("--record-west=")
		if arg.begins_with("--record="):
			recording = arg.trim_prefix("--record=")
	check("default runway loads", loaded.ok)
	var flights := []
	if loaded.ok:
		for eastbound: bool in [true, false]:
			var calm := flight(loaded.field, "calm", eastbound, backend)
			var uniform := flight(loaded.field, "uniform", eastbound, backend)
			if calm.has("card") and uniform.has("card") and not calm.card.hold_end.is_empty() and not uniform.card.hold_end.is_empty():
				var a: Dictionary = calm.card.hold_end
				var b: Dictionary = uniform.card.hold_end
				check("uniform wind preserves free-flight trim response", absf(a.airspeed_mps - b.airspeed_mps) < 1e-7
					and absf(a.beta_rad - b.beta_rad) < 1e-7 and absf(a.sink_mps - b.sink_mps) < 1e-7)
				for i in 6:
					check("uniform wind preserves body load %d" % i, absf(a.body_loads_n_nm[i] - b.body_loads_n_nm[i]) < 1e-6)
			var spatial := flight(loaded.field, "spatial", eastbound, backend, recording if eastbound else west_recording)
			var fixed := flight(loaded.field, "fixed-spatial", eastbound, backend)
			flights.append_array([calm, uniform, spatial, fixed])
	for f: Dictionary in flights:
		if f.get("condition", "") in ["uniform", "spatial"] and not f.card.touchdown.is_empty():
			var sign_run := 1.0 if f.eastbound else -1.0
			check("downwind drift reverses on reciprocal controlled finals", sign_run * f.card.touchdown.cross_ground_mps > 0.1)
	if not report.is_empty():
		var file := FileAccess.open(report, FileAccess.WRITE)
		check("writes report", file != null)
		if file != null:
			file.store_string(JSON.stringify(flights, "\t", true, true) + "\n")
	Engine.physics_ticks_per_second = old_hz
	print("%d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
