# HELI-13a. Continuous, held-target servo stand. No flight admission.
extends SceneTree

const Data := preload("res://physics/rotorcraft_data.gd")
const Servos := preload("res://physics/rotorcraft/servo_interval.gd")
const Flight := preload("res://physics/rotorcraft/flight_dynamics.gd")

var checks := 0
var failures := 0
var model: Dictionary
var state := PackedFloat64Array()
var sticks := PackedFloat64Array([0.0, 0.0, 1.0, 1.0])
var rest := PackedFloat64Array([0.0, 0.0, 0.0, 0.09])
var rates := PackedFloat64Array([4.0, 4.0, 4.0, 1.0])
var lags := PackedFloat64Array([0.125, 0.125, 0.125, 0.0])


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)


func close(label: String, actual: float, expected: float, tol: float = 1.0e-13) -> void:
	check(label, is_finite(actual) and absf(actual - expected) <= tol)


func _initialize() -> void:
	var hx := Data.load_file("res://data/aircraft/hx700_electric_3d_experimental.json")
	if not hx.ok or hx.release_gate.flight_qualified:
		printerr("expected the laboratory HX-700 profile")
		quit(1)
		return
	model = hx.context.electronics_model
	state.resize(Flight.STATE_SIZE)
	state[6] = 1.0
	state[Flight.OMEGA] = hx.context.main_model.omega_nominal_rad_s
	_held_response()
	_near_instant_join()
	_mixed_controls()
	_refine()
	_rejections()
	print("HELI-13a held servo interval: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _held_response() -> void:
	var start := rest.duplicate()
	var speed := rates.duplicate()
	var lag := lags.duplicate()
	var command := sticks.duplicate()
	var held := Servos.prepare(model, state, command, start, speed, lag, 0.5)
	check("prepared one held FBL command", held.ok)
	if not held.ok:
		return
	start.fill(0.5)
	speed.fill(0.0)
	lag.fill(1.0)
	command.fill(-1.0)
	held.demand.swash_servo_targets.fill(-1.0)
	held.demand.tail_collective_rad = -0.3
	var plan: Servos.HeldInterval = held.plan
	var endpoint := Servos.sample(plan, 0.5)
	var half := Servos.sample(plan, 0.25)
	check("zero-time sample preserves accepted bits", Servos.sample(plan, 0.0).positions.to_byte_array() == rest.to_byte_array())
	close("slew segment", Servos.sample(plan, 0.0625).positions[0], 0.25)
	close("continuous join", Servos.sample(plan, 0.125).positions[0], 0.5)
	close("one lag time after join", half.positions[0], 0.8160602794142788)
	close("three lag times after join", endpoint.positions[1], 0.975106465816068)
	close("independent pure slew tail", Servos.sample(plan, 0.05).tail_collective_rad, 0.14)
	close("tail reaches controller target", endpoint.tail_collective_rad, 0.19)
	close("achieved collective in radians", half.collective_75_rad, 0.24 * 0.8160602794142788)
	close("equal servos preserve zero cyclic", half.cyclic_forward_rad, 0.0)
	var saved: PackedByteArray = half.positions.to_byte_array()
	half.positions.fill(-0.9)
	check("repeated RK midpoint detached", Servos.sample(plan, 0.25).positions.to_byte_array() == saved)
	for t: float in [-0.01, 0.5001, NAN, INF]:
		check("refuse out-of-interval sample", not Servos.sample(plan, t).ok)
	check("rejected samples cannot advance endpoint", Servos.sample(plan, 0.5).positions == endpoint.positions)
	var reversed := Servos.prepare(model, state, PackedFloat64Array([0, 0, -1, -1]), endpoint.positions, rates, lags, 0.1)
	close("immediate reversal from achieved position", Servos.sample(reversed.plan, 0.05).positions[0], endpoint.positions[0] - 0.2)
	var short_lag := Servos.prepare(model, state, sticks, rest, rates, PackedFloat64Array([1, 1, 1, 1]), 1.0)
	close("tiny time preserves initial slope", Servos.sample(short_lag.plan, 1.0e-16).positions[0], 1.0e-16, 1.0e-31)


func _near_instant_join() -> void:
	for direction: float in [-1.0, 1.0]:
		var start := PackedFloat64Array([direction, direction, direction, 0.09])
		var command := PackedFloat64Array([0, 0, 0, -0.1 * direction])
		var response := Servos.prepare(model, state, command, start,
			PackedFloat64Array([1, 1, 1, 1]), PackedFloat64Array([1.0e-17, 0, 0, 0]), 2.0)
		var target: float = response.demand.swash_servo_targets[0]
		var join := absf(direction - target)
		for t: float in [join - 1.0e-14, join, join + 1.0e-14]:
			var sample := Servos.sample(response.plan, t)
			check("tiny lag stays on segment", sample.ok and direction * (sample.positions[0] - target) >= 0.0)
			if sample.ok:
				close("tiny lag approaches pure slew", sample.positions[0], sample.positions[1])


func _mixed_controls() -> void:
	var demand := PackedFloat64Array([1.0, 0.0, 0.0, 0.9])
	var pure := PackedFloat64Array([0, 0, 0, 0])
	var clipped := Servos.prepare(model, state, demand, rest, rates, pure, 0.5)
	check("mixed demand has independent travel stops", clipped.demand.servo_travel_limited)
	close("raw front", clipped.demand.swash_servo_commands[0], 1.5)
	close("limited front", clipped.demand.swash_servo_targets[0], 1.0)
	var final := Servos.sample(clipped.plan, 0.5)
	close("mean after clipping", final.collective_75_rad, 0.24 * 2.2 / 3.0)
	close("cyclic after clipping", final.cyclic_forward_rad, 0.05 * 0.8 / 3.0)
	var jammed := Servos.prepare(model, state, sticks, rest, PackedFloat64Array([4, 2, 0, 0]), pure, 0.5)
	var partial := Servos.sample(jammed.plan, 0.125)
	check("separate servo rates and two jams", partial.positions == PackedFloat64Array([0.5, 0.25, 0.0, 0.09]))
	close("uncommanded longitudinal from differential travel", partial.cyclic_forward_rad, 0.0125)
	close("uncommanded lateral from differential travel", partial.cyclic_right_rad, 0.007216878364870323)
	var spinning := state.duplicate()
	spinning[12] = 20.0
	var saturated := Servos.prepare(model, spinning, sticks, rest, rates, pure, 1.0)
	check("tail rate feedback hits negative travel stop", saturated.demand.tail_saturated
		and Servos.sample(saturated.plan, 1.0).tail_collective_rad == -0.30)


func _refine() -> void:
	# Off-grid transition at 0.08 s. Same held input for 0.25 s.
	var lag := PackedFloat64Array([0.12, 0.12, 0.12, 0.1])
	var speed := PackedFloat64Array([5, 5, 5, 1])
	for hz: int in [240, 480, 960]:
		var dt := 1.0 / hz
		var actual := rest.duplicate()
		for i: int in range(hz >> 2):
			var interval := Servos.prepare(model, state, sticks, actual, speed, lag, dt)
			var next := Servos.sample(interval.plan, dt)
			if not next.ok:
				check("refinement step refused at %d Hz" % hz, false)
				return
			actual = next.positions
		close("off-grid main transition %d Hz" % hz, actual[0], 1.0 - 0.6 * exp(-17.0 / 12.0))
		close("tail lag from rest %d Hz" % hz, actual[3], 0.19 - 0.1 * exp(-2.5))


func _rejections() -> void:
	check("unprepared interval", not Servos.sample(Servos.HeldInterval.new(), 0.0).ok)
	var saved := rest.to_byte_array()
	var trainer := Data.load_file("res://data/aircraft/xcell_60_research.json")
	check("trainer cannot use HX bench", not Servos.prepare(trainer.context.electronics_model, state, sticks, rest, rates, lags, 1.0).ok)
	for invalid: float in [0.0, -1.0, NAN, INF]:
		check("invalid hold duration", not Servos.prepare(model, state, sticks, rest, rates, lags, invalid).ok)
	for i: int in 4:
		var bad := rest.duplicate()
		bad[i] = 0.31 if i == 3 else 1.01
		check("travel refused", not Servos.prepare(model, state, sticks, bad, rates, lags, 1.0).ok)
		bad[i] = NAN
		check("nonfinite rate refused", not Servos.prepare(model, state, sticks, rest, bad, lags, 1.0).ok)
		bad[i] = -0.01
		check("negative lag refused", not Servos.prepare(model, state, sticks, rest, rates, bad, 1.0).ok)
	check("missing tail", not Servos.prepare(model, state, sticks, rest.slice(0, 3), rates, lags, 1.0).ok)
	check("invalid radio", not Servos.prepare(model, state, PackedFloat64Array([0, 0, 0, NAN]), rest, rates, lags, 1.0).ok)
	check("no refused plan changes accepted state", saved == rest.to_byte_array())
