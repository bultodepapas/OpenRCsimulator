## SG-06 · Authoring and accepted-flight checks for the translated single-cell exercise.
extends SceneTree

const Thermal := preload("res://vehicles/glider/thermal.gd")
const Flight := preload("res://sim/flight_session.gd")
const Adapter := preload("res://statistics/fixed_wing_adapter.gd")
const Field := preload("res://physics/wind_thermal_field.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Minuet := preload("minuet_setup.gd")
const TRAINER := "res://data/aircraft/glider/glider_trainer.json"

var failures := 0
var large := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	TranslationServer.set_locale("en") # Technical checks assert the English HUD text.
	_run.call_deferred()

func _run() -> void:
	var recipe := Thermal.weather()
	var empty := Thermal.weather(false)
	var field := Field.build(recipe.spatial_wind.thermal_field)
	check(field.ok, "cell admitted")
	if field.ok: _field(field.field)
	var removed := recipe.duplicate(true)
	removed.spatial_wind.thermal_field.cells = []
	check(removed == empty, "only the cell differs")
	_instrument()
	large = "--minuet" in OS.get_cmdline_user_args()
	if not large: _pass(recipe, empty)
	if large or "--turn" in OS.get_cmdline_user_args():
		_turn(recipe, true)
		_turn(empty, false)
	print("Wide first lift failures ", failures)
	quit(0 if failures == 0 else 1)


func _field(field: RefCounted) -> void:
	for point: Array in [
		[60.0, -20.0, -100.0, 0.0, 1.8], [60.0, -20.0, -10.0, 0.0, 0.04404913533436],
		[110.0, -20.0, -100.0, 0.0, 0.0], [310.0, -20.0, -100.0, 0.0, 0.0],
		[60.0, 55.0, -100.0, 150.0, 1.8 * 0.75 ** 3], [60.0, 130.0, -100.0, 300.0, 0.0],
	]:
		var wind: Dictionary = field.sample_world(PackedFloat64Array(point.slice(0, 3)), point[3])
		check(wind.ok and absf(wind.wind_ned_mps[2] + point[4]) < 1e-10, "field " + str(point))
	var edge := PackedFloat64Array([2500.0, 0.0, -100.0])
	check(field.sample_world(edge, 3300.0).ok and not field.sample_world(edge, 3300.1).ok, "finite horizon")
	edge[0] += 0.1
	check(not field.sample_world(edge, 0.0).ok, "outside field")


func _instrument() -> void:
	var aid := Thermal.new()
	var sample := {valid = true, tick = 0, dt = 1.0 / 240.0, velocity_ned = PackedFloat64Array([10.0, 0.0, 1.0])}
	for i in 119:
		sample.tick += 1
		aid.observe(sample)
	check(is_nan(aid.climb_mps()), "warmup")
	sample.tick += 1
	aid.observe(sample)
	check(aid.climb_mps() == -1.0, "descent sign")
	sample.velocity_ned[2] = -1.0
	aid.observe(sample)
	check(aid.climb_mps() == -1.0, "same tick does not advance filter")
	for i in 96:
		sample.tick += 1
		aid.observe(sample)
	check(absf(aid.climb_mps() - (1.0 - 2.0 / exp(1.0))) < 1e-12, "one time constant")
	sample.tick += 2
	aid.observe(sample)
	check(is_nan(aid.climb_mps()), "missing tick resets warmup")
	aid.observe({tick = sample.tick + 1, dt = sample.dt, valid = false})
	check(is_nan(aid.climb_mps()), "invalid sample")


func _flight(recipe: Dictionary) -> Node:
	var flight := Flight.new()
	flight.input_enabled = false
	flight.soft_hull_contacts = not large
	if "--native" in OS.get_cmdline_user_args():
		check(flight.setup_stage_backend("native"), "select native")
	if large:
		var error := Minuet.prepare(flight, recipe)
		check(error.is_empty(), error)
		check(flight.start.V == Minuet.ENTRY_MPS, "Minuet thermal reset speed")
	else:
		flight.setup(TRAINER, "glider_trainer")
		check(flight.setup_weather(recipe), "weather admission " + flight.weather_error)
		flight.set_start_altitude(Thermal.HEIGHT_M)
		if "--cruise" not in OS.get_cmdline_user_args():
			var trim := flight.trim_at(Thermal.TRAINER_ENTRY_MPS, "glide")
			check(trim.ok, "thermal speed " + trim.message)
		flight.reset()
		check(flight.start.V == (10.0 if "--cruise" in OS.get_cmdline_user_args() else Thermal.TRAINER_ENTRY_MPS), "thermal reset speed")
	check(not flight.engine_running and flight.sim.inputs[3] == 0.0, "power-off entry")
	print("Entry ", flight.start.V, " ", flight.stage_backend_identity().backend)
	if "--native" in OS.get_cmdline_user_args():
		check(flight.stage_backend_identity().backend == "native", "native required")
	check(flight.is_flyable(), "session " + flight.start_error)
	return flight


func _pass(recipe: Dictionary, empty: Dictionary) -> void:
	var lift := _flight(recipe)
	var control := _flight(empty)
	var aid := Thermal.new()
	var adapter := Adapter.new()
	adapter.configure(lift, "glider_trainer", aid.observe)
	adapter.attach()
	var start: PackedFloat64Array = lift.sim.state.duplicate()
	check(start.slice(0, 3) == PackedFloat64Array([60.0, -40.0, -80.0]) and start.slice(0, 3) == control.sim.state.slice(0, 3), "placement")
	check(absf(lift.air_data(start).V - control.air_data(control.sim.state).V) < 1e-9 and lift.sim.inputs == control.sim.inputs, "same TAS and commands")
	print(aid.hud(start, 0.0))
	check(aid.hud(start, 0.0).contains("Bank 0°"), "level bank display")
	check(aid.hud(start, 0.0).contains("20 m at 090°") and aid.hud(start, 300.0).contains("expired"), "cue and expiry")
	for i in 240:
		lift.sim.step()
		control.sim.step()
	check(lift.sim.tick == 240 and control.sim.tick == 240 and lift.sim.fault_reason.is_empty() and control.sim.fault_reason.is_empty(), "accepted first second")
	var gain: float = control.sim.state[2] - lift.sim.state[2]
	print("First second advantage ", gain, " m, heights ", -lift.sim.state[2], " / ", -control.sim.state[2])
	print(aid.hud(lift.sim.state, lift.sim.time()))
	check(gain > 0.5 and aid.climb_mps() > 0.0 and lift.sim.state[2] < -80.0 and control.sim.state[2] > -80.0, "measured climb versus no cell")
	var saved: Dictionary = lift.checkpoint()
	var reading := aid.climb_mps()
	lift.sim.set_paused(true)
	lift.sim._physics_process(lift.sim.dt())
	check(lift.sim.tick == 240 and aid.climb_mps() == reading, "pause freezes instrument and weather")
	for i in 16: lift.sim.step()
	var continued: PackedByteArray = lift.sim.state.to_byte_array()
	adapter.detach()
	check(lift.restore_checkpoint(saved), "restore spatial session")
	for i in 16: lift.sim.step()
	check(lift.sim.tick == 256 and continued == lift.sim.state.to_byte_array(), "exact continuation with aid detached")
	lift.reset()
	aid.reset()
	check(lift.sim.state == start and is_nan(aid.climb_mps()), "restart restores release and warmup")
	# Compare k1 at one common ground velocity as well as the matched-TAS release above.
	control.reset()
	var body: PackedFloat64Array = control.sim.state.duplicate()
	check(lift.sim.reset(body) and lift.sim.state == control.sim.state, "common ground state")
	var q := body.slice(RB.ATT, RB.ATT + 4)
	lift.sim.step()
	control.sim.step()
	var thermal_down := M.q_rotate(q, lift.sim.last_loads.slice(0, 3))[2]
	var control_down := M.q_rotate(q, control.sim.last_loads.slice(0, 3))[2]
	print("Common-state initial upward force difference ", control_down - thermal_down, " N")
	check(lift.sim.tick == 1 and control.sim.tick == 1 and thermal_down < control_down, "aerodynamic response")
	lift.free()
	control.free()


## Optional longer feasibility check. The same bounded test pilot flies both fields from
## the normal straight start. It cannot see the core, height or cell state.
func _turn(recipe: Dictionary, with_cell: bool) -> void:
	var flight := _flight(recipe)
	var sim: Node = flight.sim
	var yaw := PI / 2.0
	var turn := 0.0
	var max_distance := 0.0
	var peak_input := 0.0
	# The longer wing needs more time to roll in. Begin immediately and pull
	# more elevator in bank to stay near the Minuet's best glide speed.
	var entry_delay := 0.0 if large else 1.4
	var speed_gain := 0.15 if large else 0.07
	var bank_gain := 0.38 if large else 0.12
	for tick in 5400 if large else 3600:
		var state: PackedFloat64Array = sim.state
		var air: Dictionary = flight.air_data(state)
		var bank := M.q_to_euler(state.slice(RB.ATT, RB.ATT + 4))[2]
		var target := deg_to_rad(35.0) if sim.time() >= entry_delay else 0.0
		# Bank and rate feedback follows test_banked_thermal_glide.gd. Add elevator
		# in the turn to counter the increase in required lift.
		flight.commands = {
			roll = clampf(target - bank - 0.2 * state[10], -0.5, 0.5),
			pitch = clampf(speed_gain * (air.V - flight.start.V) - 0.12 * state[11] + bank_gain * bank, -0.5, 0.5),
			yaw = clampf(5.0 * air.beta, -0.5, 0.5), throttle = 0.0,
		}
		sim.inputs = flight._inputs()
		for channel in 3: peak_input = maxf(peak_input, absf(sim.inputs[channel]))
		sim.step()
		if sim.tick != tick + 1: break
		state = sim.state
		var next := M.q_to_euler(state.slice(RB.ATT, RB.ATT + 4))[0]
		turn += wrapf(next - yaw, -PI, PI)
		yaw = next
		var east: float = state[1] - Thermal.EAST_M - Thermal.DRIFT_MPS * sim.time()
		max_distance = maxf(max_distance, sqrt((state[0] - Thermal.NORTH_M) ** 2 + east ** 2))
		if turn >= TAU: break
	if large:
		var battery: Dictionary = flight.electrical_state()
		check(battery.ok and battery.rpm == 0.0 and battery.duty == 0.0 and is_equal_approx(battery.pack_current_a, 0.32), "receiver draw only")
	var height: float = -sim.state[2]
	print("Turn with cell ", with_cell, " tick ", sim.tick, " max offset ", max_distance,
		" peak input ", peak_input, " height ", height, " speed ", flight.air_data(sim.state).V)
	check(sim.fault_reason.is_empty() and turn >= TAU and max_distance < 50.0 and peak_input < 1.0, "bounded orbit")
	check(height > Thermal.HEIGHT_M if with_cell else height < Thermal.HEIGHT_M, "height after one turn")
	flight.free()
