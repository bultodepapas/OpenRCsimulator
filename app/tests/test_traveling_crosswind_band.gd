# M5-W traveling transverse band. Prescribed constant-velocity paths isolate gust
# passage from airplane motion. The manufactured field exists only in this test.
extends SceneTree

const AircraftData := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const Dynamics := preload("res://physics/dynamics.gd")
const Flow := preload("res://physics/wind_aircraft_flow.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const STIK := "res://data/aircraft/jensen_ugly_stik_60.json"
const NEUTRAL := {"elevator": 0.0, "rudder": 0.0, "aileron_left": 0.0, "aileron_right": 0.0}
const QUARTER_BELL := 27.0 / 64.0


class TransverseBand extends RefCounted:
	var normal_n := 1.0
	var normal_e := 0.0
	var width_m := 12.0
	var speed_mps := 3.0
	var amplitude_mps := 2.0

	func wind_world(p: PackedFloat64Array, time_s: float) -> PackedFloat64Array:
		var phase := (normal_n * p[0] + normal_e * p[1] - speed_mps * time_s) / width_m
		if phase <= 0.0 or phase >= 1.0:
			return M.v3(0.0, 0.0, 0.0)
		var bell := pow(4.0 * phase * (1.0 - phase), 3)
		# The finite spatial gust's quintic wall taper, with a 2 m join on flat ground.
		var h := clampf(-p[2] / 2.0, 0.0, 1.0)
		var taper := h * h * h * (10.0 + h * (-15.0 + 6.0 * h))
		var speed := amplitude_mps * bell * taper
		return M.v3(-normal_e * speed, normal_n * speed, 0.0)


var _checks := 0
var _failures := 0


func _initialize() -> void:
	var loaded := AircraftData.load_file(STIK)
	_check("Stik loads", loaded.ok, str(loaded.errors))
	if loaded.ok:
		_axis_crossings(loaded.model)
		_tail_wrench(loaded.model)
		for mirror: float in [-1.0, 1.0]:
			_oblique_crossing(loaded.model, mirror)
	print("Traveling crosswind band: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _axis_crossings(model: Dictionary) -> void:
	var band := TransverseBand.new()
	# At north 18 m the far edge arrives at 2 s and the near edge leaves at 6 s.
	# Query out of order to exercise a stationary mast independently of sampling history.
	var mast := M.v3(18.0, -5.0, -4.0)
	for sample: Array in [[6.1, 0.0], [3.0, 2.0 * QUARTER_BELL], [1.9, 0.0], [4.0, 2.0],
			[2.0, 0.0], [5.0, 2.0 * QUARTER_BELL], [6.0, 0.0], [4.0, 2.0]]:
		_expect3("mast at %s s" % sample[0], band.wind_world(mast, sample[0]), M.v3(0, sample[1], 0))

	# A 12 m/s northbound datum starts at -9 m. It enters at t=1, peaks at 5/3,
	# leaves at 7/3, and experiences the same band in one third the mast duration.
	for sample: Array in [[1.0, 0.0], [4.0/3.0, 2.0 * QUARTER_BELL], [5.0/3.0, 2.0],
			[2.0, 2.0 * QUARTER_BELL], [7.0/3.0, 0.0]]:
		var t: float = sample[0]
		var state := _state(12.0 * t - 9.0, 0.0, 12.0)
		var stage := Flow.stage_air(state, model, band, t, Air.RHO_SEA_LEVEL, Aero.SPATIAL_CONTINUATION_LAW)
		_check("northbound stage at %s s" % t, stage.ok, str(stage.errors))
		if stage.ok:
			_expect3("datum relative flow at %s s" % t, stage.air.v_air, M.v3(12, -sample[1], 0))

	# A co-moving probe can remain inside at quarter phase or miss forever.
	for t: float in [0.0, 8.0, 1.5]:
		for offset: float in [3.0, -1.0]:
			var expected := 2.0 * QUARTER_BELL if offset > 0.0 else 0.0
			var state := _state(3.0 * t + offset, 0.0, 3.0)
			var stage := Flow.stage_air(state, model, band, t, Air.RHO_SEA_LEVEL, Aero.SPATIAL_CONTINUATION_LAW)
			_check("co-moving stage at %s m, %s s" % [offset, t], stage.ok, str(stage.errors))
			if stage.ok:
				_expect3("co-moving datum at %s m, %s s" % [offset, t], stage.air.v_air, M.v3(3, -expected, 0))

	band.speed_mps = 0.0
	# At the stationary band's center a tangent translation preserves the peak.
	for sample: Array in [[-1.0, 0.0], [0.0, 0.0], [0.5, 2.0 * 53.0/512.0], [1.0, 1.0],
			[2.0, 2.0], [5.0, 2.0]]:
		var p := M.v3(6, 50, -sample[0])
		_expect3("wall taper at %s m AGL" % sample[0], band.wind_world(p, 17), M.v3(0, sample[1], 0))
	band.speed_mps = -3.0
	_expect3("southbound band peaks at north -6 m at 4 s", band.wind_world(M.v3(-6, 0, -4), 4), M.v3(0, 2, 0))


func _oblique_crossing(model: Dictionary, mirror: float) -> void:
	var band := TransverseBand.new()
	band.normal_n = 0.6
	band.normal_e = 0.8 * mirror
	band.width_m = 1.05
	band.amplitude_mps = -0.5
	# Fly the Stik's wing centre north along N = 12t - 7, E = 0. It enters at
	# t = 1 s. The relative normal speed is 0.6 * 12 - 3 = 4.2 m/s. A complete
	# crossing takes 0.25 s (60 production ticks) at every station.
	var cg: PackedFloat64Array = model.cg_le
	var wing_forward := cg[0] - 0.0844 # Stik wing ARP, metres aft of leading edge.
	# From the 1.524 m rectangular span's equal-area centroids and authored
	# horizontal/vertical tail locations. Independent of Flow's station geometry.
	var right_m := [-0.635, -0.381, -0.127, 0.127, 0.381, 0.635, 0.0, 0.0]
	var aft_of_wing_m := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.8409 - 0.0844, 0.8609 - 0.0844]
	for station in right_m.size():
		var entry := 1.0 + (0.6 * float(aft_of_wing_m[station]) - mirror * 0.8 * float(right_m[station])) / 4.2
		for sample: Array in [[-0.01, 0.0], [0.0, 0.0], [0.0625, QUARTER_BELL], [0.125, 1.0],
				[0.1875, QUARTER_BELL], [0.25, 0.0], [0.26, 0.0]]:
			var t: float = entry + sample[0]
			var state := _state(12.0 * t - 7.0 - wing_forward, cg[1], 12.0)
			var stage := Flow.stage_air(state, model, band, t, Air.RHO_SEA_LEVEL, Aero.SPATIAL_CONTINUATION_LAW)
			var label := "oblique %+.0f, station %d at %.8f s" % [mirror, station, t]
			_check(label + " stage air", stage.ok, str(stage.errors))
			if not stage.ok:
				continue
			# e = (-/+0.8, 0.6), A = -0.5. Check signed local air at the
			# load boundary, including its subtraction from ground velocity.
			var wind := M.v3(mirror * 0.4 * sample[1], -0.3 * sample[1], 0.0)
			var i := 3 * station
			var delta: PackedFloat64Array = stage.air.aero_station_delta_body.slice(i, i + 3)
			_expect3(label + " local flow", M.add(stage.air.v_air, delta), M.sub(M.v3(12, 0, 0), wind))
			if sample[0] == 0.125:
				var loads := Dynamics.loads_from_air(state, model, NEUTRAL, 0.0, Air.RHO_SEA_LEVEL, stage.air)
				var finite := loads.size() == 6
				for component in loads:
					finite = finite and is_finite(component)
				_check(label + " finite peak wrench", finite, str(loads))


# Frozen nose-north bench. Put the tail inside a 0.2 m band and keep the wing,
# datum and prop outside. Wind towards the right pushes the fin right and yaws the nose left.
func _tail_wrench(model: Dictionary) -> void:
	var band := TransverseBand.new()
	band.speed_mps = 0.0
	band.width_m = 0.2
	var fin_arm: float = model.cg_le[0] - 0.8609
	var state := _state(0.5 * band.width_m - fin_arm, 0.0, 12.0)
	var baseline := PackedFloat64Array()
	for amplitude: float in [0.0, 0.5, -0.5]:
		band.amplitude_mps = amplitude
		var stage := Flow.stage_air(state, model, band, 0.0, Air.RHO_SEA_LEVEL, Aero.SPATIAL_CONTINUATION_LAW)
		_check("tail-only stage", stage.ok, str(stage.errors))
		if not stage.ok:
			return
		var loads := Dynamics.loads_from_air(state, model, NEUTRAL, 0.0, Air.RHO_SEA_LEVEL, stage.air)
		if amplitude == 0.0:
			baseline = loads
			continue
		_expect3("tail-only datum remains in undisturbed air", stage.air.v_air, M.v3(12, 0, 0))
		_check("positive fin side force for rightward gust", (loads[1] - baseline[1]) * amplitude > 1e-6, str(loads))
		_check("aft side force yaws nose into wind", (loads[5] - baseline[5]) * amplitude < -1e-6, str(loads))


func _state(north: float, east: float, speed: float) -> PackedFloat64Array:
	return RB.make_state(M.v3(north, east, -4), M.v3(speed, 0, 0), M.q_identity(), M.v3(0, 0, 0))


func _expect3(label: String, actual: PackedFloat64Array, expected: PackedFloat64Array) -> void:
	var near := actual.size() == 3
	for axis in actual.size():
		near = near and absf(actual[axis] - expected[axis]) <= 1.0e-10
	_check(label, near, "%s vs %s" % [actual, expected])


func _check(label: String, passed: bool, detail: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL %s: %s" % [label, detail])
