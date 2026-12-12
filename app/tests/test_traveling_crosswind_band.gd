# M5-W traveling transverse band. Prescribed constant-velocity paths isolate gust
# passage from airplane motion. The 0.2 m frozen-tail fixture remains manufactured.
extends SceneTree

const AircraftData := preload("res://physics/aircraft_data.gd")
const Aero := preload("res://physics/aero.gd")
const Air := preload("res://physics/air_data.gd")
const Dynamics := preload("res://physics/dynamics.gd")
const Flow := preload("res://physics/wind_aircraft_flow.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const SpatialConfig := preload("res://physics/wind_spatial_config.gd")
const SpatialField := preload("res://physics/wind_spatial_field.gd")
const WeatherConfig := preload("res://physics/wind_config.gd")
const STIK := "res://data/aircraft/jensen_ugly_stik_60.json"
const FINAL_WEATHER := "res://data/scenarios/traveling_crosswind_final_v1.json"
const NEUTRAL := {"elevator": 0.0, "rudder": 0.0, "aileron_left": 0.0, "aileron_right": 0.0}
const QUARTER_BELL := 27.0 / 64.0


class TransverseBand extends RefCounted:
	var normal_n := 1.0
	var normal_e := 0.0
	var origin_normal_m := 0.0
	var width_m := 12.0
	var speed_mps := 3.0
	var amplitude_mps := 2.0

	func wind_world(p: PackedFloat64Array, time_s: float) -> PackedFloat64Array:
		var phase := (normal_n * p[0] + normal_e * p[1] - origin_normal_m - speed_mps * time_s) / width_m
		if phase <= 0.0 or phase >= 1.0:
			return M.v3(0.0, 0.0, 0.0)
		var bell := pow(4.0 * phase * (1.0 - phase), 3)
		# The finite spatial gust's quintic wall taper, with a 2 m join on flat ground.
		var h := clampf(-p[2] / 2.0, 0.0, 1.0)
		var taper := h * h * h * (10.0 + h * (-15.0 + 6.0 * h))
		var speed := amplitude_mps * bell * taper
		return M.v3(-normal_e * speed, normal_n * speed, 0.0)


# Subtract matched production fields point by point, retaining a nonzero background.
class ProductionDelta extends RefCounted:
	var field: Variant
	var baseline: Variant

	func wind_world(p: PackedFloat64Array, time_s: float) -> PackedFloat64Array:
		if field == null or baseline == null:
			return M.v3(NAN, NAN, NAN)
		var actual: Dictionary = field.sample_world(p, time_s)
		var base: Dictionary = baseline.sample_world(p, time_s)
		if not actual.ok or not base.ok:
			return M.v3(NAN, NAN, NAN)
		return M.sub(actual.wind_ned_mps, base.wind_ned_mps)


var _checks := 0
var _failures := 0


func _initialize() -> void:
	_schema_checks()
	_epoch_checks()
	_final_scenario()
	var loaded := AircraftData.load_file(STIK)
	_check("Stik loads", loaded.ok, str(loaded.errors))
	if loaded.ok:
		_axis_crossings(loaded.model)
		_tail_wrench(loaded.model)
		for mirror: float in [-1.0, 1.0]:
			_oblique_crossing(loaded.model, mirror)
	print("Traveling crosswind band: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _config_for_band(band: TransverseBand, epoch_offset := 0.0) -> Dictionary:
	var config := SpatialConfig.defaults()
	config.format = SpatialConfig.FORMAT_V3
	config.identity.epoch_offset_s = epoch_offset
	config.domain.ground_transition_height_m = 2.0
	# Nonzero and time-dependent background verifies subtraction against matched v1.
	config.profile.reference_speed_mps = 2.0
	config.profile.reference_from_deg = 30.0
	config.profile.free_air_wind_ned_mps = [-2.0, -1.0, 0.0]
	config.turbulence.rms_mps = 0.1
	config.gusts.events = [{"id": "background", "start_s": 0.0, "duration_s": 10.0,
		"amplitude_ned_mps": [1.0, -0.5, 0.0]}]
	config["traveling_band"] = {
		"law": SpatialConfig.BAND_LAW, "normal_ne": [band.normal_n, band.normal_e],
		"origin_normal_m": band.origin_normal_m, "width_m": band.width_m,
		"speed_mps": band.speed_mps, "amplitude_mps": band.amplitude_mps,
	}
	return config


func _production_environment(band: TransverseBand, epoch_offset := 0.0) -> ProductionDelta:
	var config := _config_for_band(band, epoch_offset)
	var base := config.duplicate(true)
	base.format = SpatialConfig.FORMAT
	base.erase("traveling_band")
	var built: Dictionary = SpatialField.build(config)
	var baseline: Dictionary = SpatialField.build(base)
	_check("production band builds", built.ok and baseline.ok, "%s / %s" % [built.errors, baseline.errors])
	var result := ProductionDelta.new()
	result.field = built.field
	result.baseline = baseline.field
	return result


func _schema_checks() -> void:
	var band := TransverseBand.new()
	var source := _config_for_band(band)
	var resolved: Dictionary = SpatialConfig.resolve(source)
	_check("strict v3 resolves", resolved.ok, str(resolved.errors))
	if not resolved.ok:
		return
	var built: Dictionary = SpatialField.build(source)
	_check("v3 prepared coefficients", built.ok and built.field._band.to_byte_array() == PackedFloat64Array([1, 0, 0, 12, 3, 2]).to_byte_array(), str(built.errors))
	var base := source.duplicate(true)
	base.format = SpatialConfig.FORMAT
	base.erase("traveling_band")
	var v1: Dictionary = SpatialField.build(base)
	var thermal: Dictionary = SpatialConfig.thermal_defaults(base)
	var v2: Dictionary = SpatialField.build(thermal.config) if thermal.ok else {"ok": false, "field": null}
	_check("v1 and v2 keep empty prepared band", v1.ok and v2.ok and v1.field._band.is_empty() and v2.field._band.is_empty(), "")

	var equivalent := source.duplicate(true)
	equivalent.traveling_band.normal_ne = [1, -0.0]
	equivalent.traveling_band.origin_normal_m = -0.0
	equivalent.traveling_band.width_m = 12
	equivalent.traveling_band.speed_mps = 3
	equivalent.traveling_band.amplitude_mps = 2
	var normalized: Dictionary = SpatialConfig.resolve(equivalent)
	_check("canonical numeric and signed-zero hash", normalized.ok and normalized.content_hash == resolved.content_hash, str(normalized.errors))
	var changed := source.duplicate(true)
	changed.traveling_band.amplitude_mps = 2.125
	var changed_hash: Dictionary = SpatialConfig.resolve(changed)
	_check("amplitude changes band identity", changed_hash.ok and changed_hash.content_hash != resolved.content_hash, str(changed_hash.errors))
	changed = source.duplicate(true)
	changed.traveling_band.normal_ne = [0.6, 0.8]
	changed_hash = SpatialConfig.resolve(changed)
	_check("direction changes band identity", changed_hash.ok and changed_hash.content_hash != resolved.content_hash, str(changed_hash.errors))
	for key: String in ["origin_normal_m", "width_m", "speed_mps"]:
		changed = source.duplicate(true)
		changed.traveling_band[key] += 0.125
		changed_hash = SpatialConfig.resolve(changed)
		_check("%s changes band identity" % key, changed_hash.ok and changed_hash.content_hash != resolved.content_hash, str(changed_hash.errors))

	var invalid := source.duplicate(true)
	invalid.erase("traveling_band")
	_reject("missing band", invalid)
	invalid = source.duplicate(true)
	invalid.traveling_band["extra"] = 0
	_reject("unknown band key", invalid)
	invalid = source.duplicate(true)
	invalid.traveling_band.erase("width_m")
	_reject("missing band key", invalid)
	invalid = source.duplicate(true)
	invalid.traveling_band.law = "unknown"
	_reject("unknown band law", invalid)
	invalid = source.duplicate(true)
	invalid["thermal_field"] = {}
	_reject("v3 excludes thermal", invalid)
	invalid = source.duplicate(true)
	invalid.format = SpatialConfig.FORMAT
	_reject("v1 excludes band", invalid)
	for value: Variant in [null, [], [0.0], [1.0, 0.0, 0.0], [0.0, 0.0], [0.6, 0.9], [NAN, 0.0], [INF, 0.0], [true, 0.0], [1.0 + 2.0e-12, 0.0]]:
		invalid = source.duplicate(true)
		invalid.traveling_band.normal_ne = value
		_reject("invalid normal %s" % str(value), invalid)
	var outside := {"origin_normal_m": [-20000.01, 20000.01], "width_m": [0.999, 200.001],
		"speed_mps": [-15.001, 15.001], "amplitude_mps": [-2.501, 2.501]}
	for key: String in outside:
		for value: Variant in outside[key] + [NAN, INF, -INF, "1", true, null]:
			invalid = source.duplicate(true)
			invalid.traveling_band[key] = value
			_reject("invalid %s %s" % [key, str(value)], invalid)
	var edge := source.duplicate(true)
	edge.traveling_band.normal_ne = [1.0 + 0.5e-12, 0.0]
	edge.traveling_band.origin_normal_m = -20000.0
	edge.traveling_band.width_m = 1.0
	edge.traveling_band.speed_mps = -15.0
	edge.traveling_band.amplitude_mps = -2.5
	_check("inclusive lower limits and normal tolerance", SpatialConfig.resolve(edge).ok, "")
	edge.traveling_band.origin_normal_m = 20000.0
	edge.traveling_band.width_m = 200.0
	edge.traveling_band.speed_mps = 15.0
	edge.traveling_band.amplitude_mps = 2.5
	_check("inclusive upper limits", SpatialConfig.resolve(edge).ok, "")

	var zero := source.duplicate(true)
	zero.traveling_band.amplitude_mps = 0.0
	var zero_built: Dictionary = SpatialField.build(zero)
	if zero_built.ok and v1.ok:
		for point: PackedFloat64Array in [M.v3(6, 0, -4), M.v3(100, 0, -4), M.v3(6, 0, 0)]:
			var actual: Dictionary = zero_built.field.sample_world(point, 0.0)
			var baseline: Dictionary = v1.field.sample_world(point, 0.0)
			_check("zero band preserves baseline bytes", actual.ok and baseline.ok and actual.wind_ned_mps.to_byte_array() == baseline.wind_ned_mps.to_byte_array(), "")
		var miss: Dictionary = built.field.sample_world(M.v3(100, 0, -4), 0.0)
		var miss_base: Dictionary = v1.field.sample_world(M.v3(100, 0, -4), 0.0)
		_check("band miss preserves baseline bytes", miss.ok and miss_base.ok and miss.wind_ned_mps.to_byte_array() == miss_base.wind_ned_mps.to_byte_array(), "")
		_check("speed bound includes band amplitude", built.field.absolute_speed_bound_mps() >= v1.field.absolute_speed_bound_mps() + 2.0, "")


func _reject(label: String, raw: Dictionary) -> void:
	var result: Dictionary = SpatialConfig.resolve(raw)
	_check(label + " rejected", not result.ok, str(result.errors))


func _epoch_checks() -> void:
	var band := TransverseBand.new()
	band.origin_normal_m = 5.0
	var at_epoch := _production_environment(band, 7.0)
	var at_zero := _production_environment(band)
	var quarter := M.v3(29.0, 10.0, -4.0)
	_expect3("nonzero epoch uses world time and origin", at_epoch.wind_world(quarter, 0.0), M.v3(0, 2.0 * QUARTER_BELL, 0))
	_expect3("equivalent world epoch sample", at_epoch.wind_world(quarter, 0.0), at_zero.wind_world(quarter, 7.0))
	band.amplitude_mps = -2.0
	var reversed := _production_environment(band, 7.0)
	_expect3("amplitude reversal reverses wind", reversed.wind_world(quarter, 0.0), M.v3(0, -2.0 * QUARTER_BELL, 0))


func _final_scenario() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(FINAL_WEATHER))
	var weather: Dictionary = WeatherConfig.validate(raw)
	_check("traveling final weather validates", weather.ok, str(weather.errors))
	if not weather.ok:
		return
	var spatial: Dictionary = weather.config.spatial_wind
	var base := spatial.duplicate(true)
	base.format = SpatialConfig.FORMAT
	base.erase("traveling_band")
	var built: Dictionary = SpatialField.build(spatial)
	var base_built: Dictionary = SpatialField.build(base)
	_check("traveling final fields build", built.ok and base_built.ok, "")
	if not built.ok or not base_built.ok:
		return
	var background: Dictionary = base_built.field.sample_world(M.v3(15, 0, -6), 0.0)
	if not background.ok:
		_check("final background sample", false, str(background.error))
		return
	var north_wind: float = background.wind_ned_mps[0]
	var along_speed := sqrt(12.0 * 12.0 - north_wind * north_wind)
	# Default runway centre N=15, E=0 and 100 m length; starts are E=±144 m.
	# Prescribe level centerline paths, isolating field reachability from pilot action.
	for direction: float in [-1.0, 1.0]:
		for time_s: float in [0.0, 2.0, 8.0]:
			var position := M.v3(15.0, direction * (-144.0 + along_speed * time_s), -6.0)
			var actual: Dictionary = built.field.sample_world(position, time_s)
			var baseline: Dictionary = base_built.field.sample_world(position, time_s)
			_check("final sample succeeds", actual.ok and baseline.ok, "")
			if actual.ok and baseline.ok:
				var increment: PackedFloat64Array = M.sub(actual.wind_ned_mps, baseline.wind_ned_mps)
				_check("both finals encounter transverse wind by 8 s", increment[0] < -0.5 if time_s == 8.0 else increment[0] == 0.0, str(increment))


func _axis_crossings(model: Dictionary) -> void:
	var band := TransverseBand.new()
	var production := _production_environment(band)
	# At north 18 m the far edge arrives at 2 s and the near edge leaves at 6 s.
	# Query out of order to exercise a stationary mast independently of sampling history.
	var mast := M.v3(18.0, -5.0, -4.0)
	for sample: Array in [[6.1, 0.0], [3.0, 2.0 * QUARTER_BELL], [1.9, 0.0], [4.0, 2.0],
			[2.0, 0.0], [5.0, 2.0 * QUARTER_BELL], [6.0, 0.0], [4.0, 2.0]]:
		_expect3("production mast at %s s" % sample[0], production.wind_world(mast, sample[0]), M.v3(0, sample[1], 0))

	# A 12 m/s northbound datum starts at -9 m. It enters at t=1, peaks at 5/3,
	# leaves at 7/3, and experiences the same band in one third the mast duration.
	for sample: Array in [[1.0, 0.0], [4.0/3.0, 2.0 * QUARTER_BELL], [5.0/3.0, 2.0],
			[2.0, 2.0 * QUARTER_BELL], [7.0/3.0, 0.0]]:
		var t: float = sample[0]
		var state := _state(12.0 * t - 9.0, 0.0, 12.0)
		var stage := Flow.stage_air(state, model, production, t, Air.RHO_SEA_LEVEL, Aero.SPATIAL_CONTINUATION_LAW)
		_check("northbound stage at %s s" % t, stage.ok, str(stage.errors))
		if stage.ok:
			_expect3("datum relative flow at %s s" % t, stage.air.v_air, M.v3(12, -sample[1], 0))

	# A co-moving probe can remain inside at quarter phase or miss forever.
	for t: float in [0.0, 8.0, 1.5]:
		for offset: float in [3.0, -1.0]:
			var expected := 2.0 * QUARTER_BELL if offset > 0.0 else 0.0
			var state := _state(3.0 * t + offset, 0.0, 3.0)
			var stage := Flow.stage_air(state, model, production, t, Air.RHO_SEA_LEVEL, Aero.SPATIAL_CONTINUATION_LAW)
			_check("co-moving stage at %s m, %s s" % [offset, t], stage.ok, str(stage.errors))
			if stage.ok:
				_expect3("co-moving datum at %s m, %s s" % [offset, t], stage.air.v_air, M.v3(3, -expected, 0))

	band.speed_mps = 0.0
	production = _production_environment(band)
	# At the stationary band's center a tangent translation preserves the peak.
	for sample: Array in [[-1.0, 0.0], [0.0, 0.0], [0.5, 2.0 * 53.0/512.0], [1.0, 1.0],
			[2.0, 2.0], [5.0, 2.0]]:
		var p := M.v3(6, 50, -sample[0])
		_expect3("wall taper at %s m AGL" % sample[0], band.wind_world(p, 17), M.v3(0, sample[1], 0))
		if sample[0] >= 0.0:
			_expect3("production wall taper at %s m AGL" % sample[0], production.wind_world(p, 17), M.v3(0, sample[1], 0))
	band.speed_mps = -3.0
	production = _production_environment(band)
	_expect3("southbound band peaks at north -6 m at 4 s", production.wind_world(M.v3(-6, 0, -4), 4), M.v3(0, 2, 0))


func _oblique_crossing(model: Dictionary, mirror: float) -> void:
	var band := TransverseBand.new()
	band.normal_n = 0.6
	band.normal_e = 0.8 * mirror
	band.width_m = 1.05
	band.amplitude_mps = -0.5
	var production := _production_environment(band)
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
			var stage := Flow.stage_air(state, model, production, t, Air.RHO_SEA_LEVEL, Aero.SPATIAL_CONTINUATION_LAW)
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
