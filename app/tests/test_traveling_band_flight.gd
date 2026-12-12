## A traveling gust crosses the actual Stik in free flight, then on an authored final.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Field := preload("res://data/field_loader.gd")
const Approach := preload("res://scenarios/runway_approach.gd")
const Wind := preload("res://physics/wind_config.gd")
const WindField := preload("res://physics/wind_field.gd")
const Card := preload("res://tests/crosswind_landing_card.gd")
const Driver := preload("res://tests/landing_test_driver.gd")
const M := preload("res://physics/math3d.gd")
const EXERCISE := "res://data/scenarios/traveling_crosswind_final_v1.json"
var failures := 0
var checks := 0
var backend := "gdscript_reference"


# Freeze the 240 Hz pilot's commands before comparing contact times. At finer rates
# the same command drives each subinterval, including its final approach and flare.
class ContactTape extends "res://tests/crosswind_landing_card.gd":
	var commands_240: Array[Dictionary] = []
	var accepted_inputs: Array[PackedFloat64Array] = []
	var replay_stride := 0
	var same_inputs := true

	func commands(session: Node, pilot: RefCounted, clearance: float) -> Dictionary:
		if replay_stride > 0:
			return commands_240[floori(float(session.sim.tick) / replay_stride)]
		var command := super.commands(session, pilot, clearance)
		commands_240.append(command.duplicate())
		return command

	func accepted_tick(session: Node, pilot: RefCounted) -> void:
		if replay_stride > 0:
			var index := floori(float(session.sim.tick - 1) / replay_stride)
			same_inputs = same_inputs and session.sim.inputs == accepted_inputs[index]
		else:
			accepted_inputs.append(session.sim.inputs.duplicate())
		super.accepted_tick(session, pilot)


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool) -> bool:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)
	return passed


func session_for(weather: Dictionary, field: Dictionary) -> Node:
	var session := Flight.new()
	session.input_enabled = false
	session.crash_auto_restart = false
	if check("backend and weather admitted", session.setup_stage_backend(backend) and session.setup_weather(weather)):
		session.setup()
		if check("aircraft and field installed", session.is_flyable() and session.set_field(field)):
			return session
	session.free()
	return null


# Exact command tape: hold the reset trim. Compare the same 1.25 s of flight at each Hz.
# The normal points east. The front starts 3 m ahead of the aircraft and travels west.
func crossing(field: Dictionary, hz: int, amplitude: float) -> Dictionary:
	Engine.physics_ticks_per_second = hz
	var weather := Wind.preset("spatial-crosswind-v1")
	weather.spatial_wind.format = "openrc-spatial-wind v3"
	weather.spatial_wind.traveling_band = {law = "traveling-transverse-c2-v1", normal_ne = [0, 1],
		origin_normal_m = -141.0, width_m = 4.0, speed_mps = -1.5, amplitude_mps = amplitude}
	var session := session_for(weather, field)
	if session == null:
		return {}
	var setup_error := Approach.configure(session, field, true)
	if not check("airborne start " + setup_error, setup_error.is_empty()):
		session.free()
		return {}
	session.reset()
	var sim: Node = session.sim
	var n := roundi(1.25 * hz)
	var valid := check("requested backend and clock active", session.is_flyable() and sim.tick == 0
		and sim.dt() == 1.0 / hz and session.stage_backend_identity().backend == backend)
	var tape: PackedFloat64Array = sim.inputs.duplicate()
	var initial: PackedFloat64Array = sim.state.duplicate()
	var checkpoint := {}
	var force_impulse := M.v3(0.0, 0.0, 0.0)
	var moment_impulse := M.v3(0.0, 0.0, 0.0)
	var peak_band := 0.0
	var peak_yaw := 0.0
	var stationary := Wind.preset("spatial-crosswind-v1")
	var background := WindField.build(stationary)
	var peak_s := 0.0
	for i in n:
		if not valid:
			break
		var attitude: PackedFloat64Array = sim.state.slice(6, 10)
		sim.step()
		valid = sim.tick == i + 1 and sim.inputs == tape and sim.fault_reason.is_empty()
		if not valid:
			break
		var t: float = sim.time()
		var p: PackedFloat64Array = sim.state.slice(0, 3)
		var difference: float = session.wind_at(t)[0] - background.field.sample_world(p, t)[0]
		if absf(difference) > peak_band:
			peak_band = absf(difference)
			peak_s = t
		peak_yaw = maxf(peak_yaw, absf(sim.state[12] - initial[12]))
		# The logged body wrench is k1 at the start of the accepted interval.
		# Rotate both integrands into fixed NED before accumulating rectangles.
		var loads: PackedFloat64Array = sim.last_loads
		force_impulse = M.add(force_impulse, M.scale(M.q_rotate(attitude, loads.slice(0, 3)), sim.dt()))
		moment_impulse = M.add(moment_impulse, M.scale(M.q_rotate(attitude, loads.slice(3, 6)), sim.dt()))
		if hz == 240 and amplitude != 0.0 and i + 1 == 96:
			checkpoint = session.checkpoint()
			check("checkpoint captured inside the gust", not checkpoint.is_empty())
	check("every fixed-input tick accepted in free flight", valid and sim.tick == n and sim.state[2] < -5.0)
	var end: PackedFloat64Array = sim.state.duplicate()
	if not checkpoint.is_empty():
		var before: PackedByteArray = var_to_bytes(session.checkpoint())
		var corrupt := checkpoint.duplicate(true)
		corrupt.weather_config.spatial_wind.traveling_band.speed_mps += 0.5
		check("rejects altered weather with stale receipt atomically", not session.restore_checkpoint(corrupt)
			and var_to_bytes(session.checkpoint()) == before)
		check("restores a checkpoint inside the gust", session.restore_checkpoint(checkpoint) and sim.tick == 96)
		for i in range(96, n):
			sim.step()
		check("same-law continuation reproduces all 13 state components", sim.tick == n
			and sim.state.to_byte_array() == end.to_byte_array())
	var report := {hz = hz, position = end.slice(0, 3), rates = end.slice(10, 13),
		force_impulse_ned_ns = force_impulse, moment_impulse_ned_nms = moment_impulse,
		peak_mps = peak_band, peak_s = peak_s, peak_yaw_radps = peak_yaw, inputs = tape, initial = initial}
	session.free()
	return report


func compare_rates(rows: Array) -> void:
	for key: String in ["position", "rates", "force_impulse_ned_ns", "moment_impulse_ned_nms"]:
		var coarse := M.norm(M.sub(rows[0][key], rows[1][key]))
		var fine := M.norm(M.sub(rows[1][key], rows[2][key]))
		print("band refinement ", key, " 240/480=", coarse, " 480/960=", fine)
		check("common-endpoint refinement " + key, fine < coarse * 0.9 + 1e-10)
	for row: Dictionary in rows:
		check("resolved crosswind and yaw at %d Hz" % row.hz, row.peak_mps > 1.99 and row.peak_mps <= 2.0
			and row.peak_yaw_radps > 0.03 and row.peak_s > 0.3 and row.peak_s < 0.5)
		print("band crossing ", row.hz, " Hz  peak_wind_mps=", row.peak_mps,
			" peak_time_s=", row.peak_s, " peak_body_yaw_rate_radps=", row.peak_yaw_radps)


func refuse_mid_gust(field: Dictionary, authored: Dictionary) -> void:
	var weather := authored.duplicate(true)
	weather.spatial_wind.domain.time_horizon_s = 60.0
	weather.spatial_wind.identity.epoch_offset_s = 59.999
	# Center at the initial east coordinate, with the same propagation as the training exercise.
	weather.spatial_wind.traveling_band.origin_normal_m = -144.0 - 59.999 - 100.0
	var session := session_for(weather, field)
	if session == null:
		return
	var err := Approach.configure(session, field, true)
	if not check("refusal fixture starts in the band", err.is_empty()):
		session.free()
		return
	session.reset()
	var sim: Node = session.sim
	var before: Dictionary = sim.checkpoint()
	var emitted := [0]
	sim.stepped.connect(func(_tick, _time, _state, _loads, _inputs, _aux): emitted[0] += 1)
	var now: PackedFloat64Array = session.wind_at(0.0)
	var midpoint: PackedFloat64Array = session.wind_at(0.5 * sim.dt())
	var expected := -1.5 * log(6.0 / 0.03) / log(10.0 / 0.03) - 2.0
	check("current sample has peak gust and next midpoint exceeds horizon", absf(now[0] - expected) < 1e-10 and is_nan(midpoint[0]))
	sim.step()
	var same := true
	for key: String in ["state", "previous", "aux", "continuous", "modes", "inputs", "last_loads"]:
		same = same and var_to_bytes(sim.get(key)) == var_to_bytes(before[key])
	check("invalid stage rolls back without publication while band active", same and sim.tick == before.tick
		and sim.paused and not sim.fault_reason.is_empty() and emitted[0] == 0)
	session.free()


func _run() -> void:
	var recording := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--backend="): backend = arg.trim_prefix("--backend=")
		if arg.begins_with("--record="): recording = arg.trim_prefix("--record=")
	var old_hz := Engine.physics_ticks_per_second
	var field: Dictionary = Field.load_from().field
	var baseline := crossing(field, 240, 0.0)
	var rows := []
	for hz: int in [240, 480, 960]:
		var row := crossing(field, hz, 2.0)
		if not row.is_empty(): rows.append(row)
	if rows.size() == 3 and not baseline.is_empty():
		compare_rates(rows)
		check("gust and matched no-gust control have the same physical entry and commands",
			rows[0].initial == baseline.initial and rows[0].inputs == baseline.inputs)
		check("gust adds yaw response above background", rows[0].peak_yaw_radps > baseline.peak_yaw_radps + 0.03)
	Engine.physics_ticks_per_second = 240
	var weather = JSON.parse_string(FileAccess.get_file_as_string(EXERCISE))
	if check("authored practice available", weather is Dictionary):
		refuse_mid_gust(field, weather)
		var recorded := ContactTape.new(true, recording)
		var contact_times := []
		var clock_rates := [240, 480, 960] if "--contact-refinement" in OS.get_cmdline_user_args() else [240]
		for hz: int in clock_rates:
			Engine.physics_ticks_per_second = hz
			var session := session_for(weather, field)
			if session == null:
				break
			root.add_child(session)
			var card := recorded if hz == 240 else ContactTape.new(true)
			if hz > 240:
				card.replay_stride = roundi(float(hz) / 240.0)
				card.commands_240 = recorded.commands_240
				card.accepted_inputs = recorded.accepted_inputs
			var duration := 14.0 if hz == 240 else 10.0
			var run := Driver.fly(session, field, true, 0.0, 0.0, 0.0, duration, Approach.HEIGHT_M, card)
			var ok := check("authored final completes through wheel contact on requested backend", run.get("completed", false)
				and run.get("touchdown_time_s", -1.0) > 0.0 and session.stage_backend_identity().backend == backend)
			check("every accepted command matches the 240 Hz tape", card.same_inputs)
			print("band final backend=", session.stage_backend_identity().backend, " hz=", hz, " tick=", session.sim.tick,
				" first_contact_s=", run.get("touchdown_time_s"), " wheel_sink_mps=", run.get("max_contact_sink_mps"),
				" edge_margin_m=", run.get("min_runway_margin_m"))
			session.free()
			if not ok:
				break
			contact_times.append(run.touchdown_time_s)
		if contact_times.size() == 3:
			# Gate the shift in physical distance (half a metre at entry speed), and require
			# refinement to reduce the difference. Contact combines several discrete laws.
			var coarse := absf(contact_times[1] - contact_times[0])
			var fine := absf(contact_times[2] - contact_times[1])
			check("first-contact shift decreases and stays within 0.5 m at entry speed",
				fine <= coarse + 1.0 / 960.0 and absf(contact_times[2] - contact_times[0]) * Approach.SPEED_MPS < 0.5)
	Engine.physics_ticks_per_second = old_hz
	print("Traveling band flight: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
