# M5-W-AUD-12/23/26. A fixed-command dead-stick Stik crosses the stock drifting
# thermal and its return ring. The paired control removes only the thermal cell.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Wind := preload("res://physics/wind_config.gd")
const Trim := preload("res://physics/trim.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const STIK := "res://data/aircraft/jensen_ugly_stik_60.json"
const EPOCH := 191.0 # Near-peak transect. The cell peaks at world time 195 s.
const TICKS := 1920
const SPEED := 15.0
const RADIUS := 35.0
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var backend := "gdscript_reference"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--backend="):
			backend = arg.trim_prefix("--backend=")
	var weather := Wind.preset("spatial-thermal-soaring-v2")
	if _check("stock thermal preset available", not weather.is_empty()):
		weather.spatial_wind.identity.epoch_offset_s = EPOCH
		weather.spatial_wind.thermal_field.identity.epoch_offset_s = EPOCH
		var control_weather := weather.duplicate(true)
		control_weather.spatial_wind.thermal_field.cells = []
		var control := _fly(control_weather, false, backend)
		var cell := _fly(weather, true, backend)
		if not control.is_empty() and not cell.is_empty():
			_check("matching initial airspeeds and fixed controls", absf(control.speed - cell.speed) < 1.0e-9
				and absf(cell.speed - SPEED) < 1.0e-9 and control.inputs == cell.inputs)
			_check("background glide sinks at the 15 m/s trim point", control.mean_sink > 1.0 and control.mean_sink < 2.3)
			_check("crossing retains more energy height and ends higher", cell.energy_change > control.energy_change + 0.2
				and cell.end_height > control.end_height + 0.2)
	print("Thermal glide card: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


# The preset drifts FROM east at the log-law free-air speed (upper join at 100 m).
# Compute the center independently from the published birth location/time and drift law.
func _center_east(time_s: float) -> float:
	var drift_west := 1.5 * log(100.0 / 0.03) / log(10.0 / 0.03)
	return -120.0 - drift_west * (EPOCH + time_s - 15.0)


func _fly(weather: Dictionary, has_cell: bool, backend: String) -> Dictionary:
	var label := "thermal" if has_cell else "background"
	var session := Flight.new()
	session.input_enabled = false
	session.physics_enabled = false
	if not _check(label + " accepts weather and backend", session.setup_stage_backend(backend) and session.setup_weather(weather)):
		session.free()
		return {}
	session.setup(STIK)
	if not _check(label + " accepts Stik", session.is_flyable()):
		session.free()
		return {}
	session.set_start_altitude(106.5)
	var glide := session.trim_at(SPEED, "glide")
	if not _check(label + " solves dead-stick trim", glide.ok):
		session.free()
		return {}
	var position := M.v3(220.0 - 60.0, _center_east(0.0), -106.5)
	session.start.state = Trim.state_for(SPEED, glide.alpha, glide.gamma, 0.0, position)
	session.reset()
	var sim: Node = session.sim
	var mass := session.mass_properties()
	if not _check(label + " accepts 240 Hz constant-mass glide at the requested location", session.start_error.is_empty()
			and sim.tick == 0 and sim.dt() == 1.0/240.0 and sim.state.slice(0, 3) == position
			and session.stage_backend_identity().backend == backend and session.start.mode == "glide"
			and mass.ok and not mass.finite_fuel and M.norm(mass.cg_body_m) == 0.0):
		printerr(session.start_error, " ", session.stage_backend_status())
		session.free()
		return {}
	var inputs: PackedFloat64Array = sim.inputs.duplicate()
	var start := _observe(session, has_cell)
	var previous := start
	var work_m := 0.0
	var transport_m := 0.0
	var wind_change_m := 0.0
	var air_descent_m := 0.0
	var max_wind_error := 0.0
	var max_radius := 0.0
	var still_gliding := true
	var encounters := {}
	var dt: float = sim.dt()
	for i in TICKS:
		sim.step()
		if sim.tick != i + 1:
			break
		var sample := _observe(session, has_cell)
		var air_mean := M.scale(M.add(previous.air_ned, sample.air_ned), 0.5)
		# last_loads is the accepted tick's first-stage wrench. Pair it with the
		# attitude and body air velocity at the START of that same tick.
		var force_ned := M.q_rotate(previous.attitude, sim.last_loads.slice(0, 3))
		work_m += dt * M.dot(previous.air_ned, force_ned) / (sim.gravity * mass.mass_kg)
		transport_m -= 0.5 * dt * (previous.wind[2] + sample.wind[2])
		wind_change_m -= M.dot(air_mean, M.sub(sample.wind, previous.wind)) / sim.gravity
		air_descent_m += dt * air_mean[2]
		max_wind_error = maxf(max_wind_error, absf(sample.wind[2] - sample.expected_down))
		max_radius = maxf(max_radius, sample.radius)
		still_gliding = still_gliding and sim.inputs == inputs and inputs[3] == 0.0 \
			and not session.engine_running and sim.aux[Flight.AUX_RPM] == 0.0
		if has_cell:
			_retain_closest(encounters, "core", sample, sample.radius)
			var which := "inbound_ring" if sample.north < 220.0 else "outbound_ring"
			_retain_closest(encounters, which, sample, absf(sample.radius - sqrt(2.0) * RADIUS))
		previous = sample
	var complete := _check(label + " accepts every tick with fixed controls and stopped prop", sim.tick == TICKS
		and still_gliding and sim.fault_reason.is_empty() and session.crash.is_empty())
	if not complete:
		printerr("tick ", sim.tick, " ", sim.fault_reason)
		session.free()
		return {}
	var energy_change: float = previous.energy_height - start.energy_height
	var descent: float = start.height - previous.height
	var budget_residual: float = energy_change - (work_m + transport_m + wind_change_m)
	_check(label + " remains inside analytic radial domain with predicted wind", max_radius < 4.0 * RADIUS and max_wind_error < 1.0e-9)
	_check(label + " ground descent equals integrated air descent less upward transport", absf(descent - (air_descent_m - transport_m)) < 0.002)
	# First-order work quadrature, metre tolerance over eight seconds with 1/240 s samples.
	_check(label + " specific-energy height closes against force work and moving air", absf(budget_residual) < 0.02)
	if has_cell:
		if _check("core with both return-ring crossings recorded", encounters.size() == 3):
			var core: Dictionary = encounters.core
			_check("crosses within 1 m of axis near peak age and height", core.radius < 1.0 and absf(core.world_time - 195.0) < 0.5
				and absf(core.height - 100.0) < 4.0 and core.wind_up > 1.18)
			for key in ["inbound_ring", "outbound_ring"]:
				var ring: Dictionary = encounters[key]
				_check(key + " samples predicted sink at sqrt(2) radii", ring.distance < 0.1 and ring.wind_up < -0.15)
		print("Thermal encounters ", JSON.stringify(encounters))
	print("Glide ", label, " backend=", session.stage_backend_identity().backend, " ticks=", sim.tick, " inputs=", inputs,
		" ground_sink_mps=", descent / sim.time(), " air_sink_mps=", air_descent_m / sim.time(),
		" energy_change_m=", energy_change, " work_m=", work_m, " vertical_transport_m=", transport_m,
		" traversed_wind_m=", wind_change_m, " energy_residual_m=", budget_residual)
	var result := {speed = M.norm(start.air_ned), inputs = inputs, energy_change = energy_change,
		end_height = previous.height, mean_sink = descent / sim.time()}
	session.free()
	return result


func _observe(session: Node, has_cell: bool) -> Dictionary:
	var sim: Node = session.sim
	var s: PackedFloat64Array = sim.state
	var t: float = sim.time()
	var wind: PackedFloat64Array = session.wind_at(t, s)
	var attitude := s.slice(RB.ATT, RB.ATT + 4)
	var ground := M.q_rotate(attitude, s.slice(RB.VEL, RB.VEL + 3))
	var air := M.sub(ground, wind)
	var center_e := _center_east(t)
	var r2 := pow(s[0] - 220.0, 2) + pow(s[1] - center_e, 2)
	var ratio := r2 / (RADIUS * RADIUS)
	var age_fraction := (EPOCH + t - 15.0) / 360.0
	var life := pow(4.0 * age_fraction * (1.0 - age_fraction), 3)
	var up := 1.2 * life * pow(sin(-s[2] * PI / 200.0), 2) * (1.0 - ratio) * exp(-ratio) if has_cell else 0.0
	return {world_time = EPOCH + t, north = s[0], east = s[1], height = -s[2], center_e = center_e,
		radius = sqrt(r2), wind = wind, expected_down = -up, attitude = attitude, air_ned = air,
		ground_sink = ground[2], energy_height = -s[2] + M.dot(air, air) / (2.0 * sim.gravity)}


func _retain_closest(receipts: Dictionary, key: String, sample: Dictionary, distance: float) -> void:
	if not receipts.has(key) or distance < receipts[key].distance:
		receipts[key] = {distance = distance, world_time = sample.world_time, north = sample.north, east = sample.east,
			center_north = 220.0, center_east = sample.center_e, height = sample.height, radius = sample.radius,
			wind_up = -sample.wind[2], ground_sink = sample.ground_sink, air_sink = sample.air_ned[2]}


func _check(label: String, passed: bool) -> bool:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL ", label)
	return passed
