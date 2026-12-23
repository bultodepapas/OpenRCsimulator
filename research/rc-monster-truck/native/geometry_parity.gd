## Exact airfield geometry parity. `run(native)` is also called by the native build harness.
## The standalone entry point additionally checks the installed backend and complete road samples.
extends SceneTree

const VehicleDynamics := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")


static func run(native: Object) -> Dictionary:
	return GeometrySuite.new().run_core(native)


func _initialize() -> void:
	var native := VehicleDynamics._load_native_backend()
	if native == null or not native.has_method("sample_airfield_geometry") \
			or not native.has_method("prepare_sculpted_eight_geometry") \
			or not native.has_method("prepare_airfield_geometry") or not native.has_method("prepare_lake_geometry"):
		push_error("OPENRC_NATIVE_GEOMETRY_PARITY: verified installed backend or geometry method unavailable")
		quit(1)
		return
	var core: Dictionary = run(native)
	var course: Dictionary = GeometrySuite.new().run_course(native)
	var checks := int(core.checks) + int(course.checks)
	var failures := int(core.failures) + int(course.failures)
	if failures == 0:
		print("OPENRC_NATIVE_GEOMETRY_PARITY_OK checks=%d core=%d course=%d" % [
			checks, int(core.checks), int(course.checks)])
		quit(0)
	else:
		push_error("OPENRC_NATIVE_GEOMETRY_PARITY_FAILED checks=%d failures=%d" % [checks, failures])
		quit(1)


## The proxy only counts dispatches; all calculations still use the verified installed object.
class NativeProbe extends RefCounted:
	var native: Object
	var prepare_calls := 0
	var geometry_calls := 0
	var dry_calls := 0
	var lake_calls := 0
	var lake_override: Array = []
	var dry_override: Array = []
	var geometry_refusals := 0

	func prepare_airfield_geometry(surfaces: PackedFloat64Array, track: Dictionary) -> Variant:
		return _counting(native.call("prepare_airfield_geometry", surfaces, track))

	func prepare_banked_eight_geometry(surfaces: PackedFloat64Array, track: Dictionary) -> Variant:
		return _counting(native.call("prepare_banked_eight_geometry", surfaces, track))

	func prepare_sculpted_eight_geometry(surfaces: PackedFloat64Array, track: Dictionary) -> Variant:
		return _counting(native.call("prepare_sculpted_eight_geometry", surfaces, track))

	func prepare_lake_geometry(surfaces: PackedFloat64Array, track: Dictionary, lake: Dictionary) -> Variant:
		return _counting(native.call("prepare_lake_geometry", surfaces, track, lake))

	func _counting(context: Variant) -> Variant:
		prepare_calls += 1
		if context == null: return null
		var counting := CountingContext.new()
		counting.native = context
		counting.probe = self
		return counting

	func sample_lake_terrain(lake: Dictionary, north: float, east: float,
			base: PackedFloat64Array) -> Variant:
		if not native.has_method("sample_lake_terrain"):
			return PackedFloat64Array()
		return native.call("sample_lake_terrain", lake, north, east, base)


class CountingContext extends RefCounted:
	var native: Object
	var probe: NativeProbe

	func sample_dry(north: float, east: float, pavement: float, mu: float, rolling: float) -> Variant:
		probe.dry_calls += 1
		probe.geometry_calls += 1
		if not probe.dry_override.is_empty(): return probe.dry_override
		return native.call("sample_dry", north, east, pavement, mu, rolling)

	func sample_lake(north: float, east: float, pavement: float, mu: float, rolling: float) -> Variant:
		probe.lake_calls += 1
		probe.geometry_calls += 1
		if not probe.lake_override.is_empty(): return probe.lake_override
		var result: Array = native.call("sample_lake", north, east, pavement, mu, rolling)
		if result.is_empty(): probe.geometry_refusals += 1
		return result

	func sample(north: float, east: float) -> Variant:
		probe.geometry_calls += 1
		var result: Variant = native.call("sample", north, east)
		if typeof(result) != TYPE_DICTIONARY or result.is_empty(): probe.geometry_refusals += 1
		return result


## These stand in for an older extension and a faulty prepared context at the adapter boundary.
class OldNativeProbe extends RefCounted:
	var calls := 0

	func prepare_airfield_geometry(_surfaces: PackedFloat64Array, _track: Dictionary) -> Object:
		calls += 1
		return null


class MalformedContext extends RefCounted:
	var output: Variant
	var calls := 0

	func sample(_north: float, _east: float) -> Variant:
		calls += 1
		return output


class MalformedNativeProbe extends RefCounted:
	var context: MalformedContext
	var output: Variant

	func prepare_banked_eight_geometry(surfaces: PackedFloat64Array, track: Dictionary) -> Object:
		return prepare_airfield_geometry(surfaces, track)

	func prepare_sculpted_eight_geometry(surfaces: PackedFloat64Array, track: Dictionary) -> Object:
		return prepare_airfield_geometry(surfaces, track)

	func prepare_airfield_geometry(_surfaces: PackedFloat64Array, _track: Dictionary) -> Object:
		context = MalformedContext.new()
		context.output = output
		return context


class GeometrySuite extends RefCounted:
	const GroundTerrain := preload("res://physics/ground_terrain.gd")
	const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
	const MAX_REPORTED_FAILURES := 8
	var _native: Object
	var _prepared: Object
	var _checks := 0
	var _failures := 0
	var _reported := 0
	var _geometry_points := 0
	var _road_points := 0


	func run_core(native: Object) -> Dictionary:
		_native = native
		if _native == null or not _native.has_method("sample_airfield_geometry") \
				or not _native.has_method("prepare_sculpted_eight_geometry") \
				or not _native.has_method("prepare_airfield_geometry"):
			_fail("native geometry methods unavailable")
			return _result()
		var loaded: Dictionary = Track.load_default()
		if not bool(loaded.get("ok", false)):
			_fail("default track did not load: " + str(loaded.get("errors", [])))
			return _result()
		var track: Dictionary = loaded.track
		# A valid three-row table exercises different relief amplitudes and overlapping rectangles.
		var surfaces := PackedFloat64Array([
			9.0, 21.0, -50.0, 50.0, 1.0, 2.5,
			4.0, 32.0, -80.0, 80.0, 0.9, 5.0,
			-INF, INF, -INF, INF, 0.8, 7.5,
		])
		if not GroundTerrain.is_valid_surface_table(surfaces) or not Track.valid(track):
			_fail("invalid core fixtures")
			return _result()
		var points := _points(track, surfaces, true)
		_set_context(surfaces, track)
		_batch_core(track, points)
		for point: Dictionary in points:
			_geometry(point, surfaces, track)
		# Explicit flat and no-track cases distinguish an accepted empty fixture from refusal.
		_set_context(surfaces, {})
		for index in range(0, points.size(), 11):
			_geometry(points[index], surfaces, {})
		_set_context(PackedFloat64Array(), {})
		for index in range(0, points.size(), 11):
			_geometry(points[index], PackedFloat64Array(), {})
		var alternate := PackedFloat64Array([
			-2.0, 2.0, -2.0, 2.0, 0.8, 0.5,
			1.0, 3.0, -1.0, 1.0, 0.9, 3.33,
			-INF, INF, -INF, INF, 0.8, 7.5,
		])
		_set_context(alternate, {})
		for ni in 17:
			for ei in 17:
				_geometry({"label": "alternate-overlap", "n": -4.0 + ni * 0.5,
					"e": -4.0 + ei * 0.5}, alternate, {})
		_set_context(surfaces, track)
		for point: Dictionary in [
			{"label": "large-finite", "n": 1.0e9, "e": -1.0e9},
			{"label": "large-finite", "n": -1.0e9, "e": 1.0e9},
		]:
			_geometry(point, surfaces, track)
		var changed := _changed_track(track)
		if not Track.valid(changed):
			_fail("changed track must satisfy Track.valid")
		else:
			var changed_points := _points(changed, surfaces, false)
			_set_context(surfaces, changed)
			for point: Dictionary in changed_points:
				_geometry(point, surfaces, changed)
			var overlap := {"label": "overlap-last-feature", "n": float(changed.ramps[0].north_m),
				"e": float(changed.ramps[0].east_m)}
			_checks += 1
			if str(Track.sample(changed, overlap.n, overlap.e).feature_id) != str(changed.rollers.back().id):
				_fail("overlapping ramp/roller fixture does not establish last-feature precedence")
			_geometry(overlap, surfaces, changed)
		var limit_track: Dictionary = track.duplicate(true)
		limit_track.erase("bridge")
		for group: String in ["ramps", "rollers"]:
			var source: Dictionary = limit_track[group][0]
			var features: Array = []
			for index in 16:
				var feature: Dictionary = source.duplicate(true)
				feature.id = "%s-limit-%02d" % [group, index]
				feature.height_m = 0.01 + float(index) * 0.001
				features.append(feature)
			limit_track[group] = features
		if not Track.valid(limit_track):
			_fail("maximum-count feature fixture must satisfy Track.valid")
		else:
			_set_context(surfaces, limit_track)
			for group: String in ["ramps", "rollers"]:
				var feature: Dictionary = limit_track[group][0]
				_geometry({"label": "maximum-feature-count", "n": feature.north_m,
					"e": feature.east_m}, surfaces, limit_track)
		var tie := _tie_track(track)
		if not Track.valid(tie):
			_fail("coverage-tie track must satisfy Track.valid")
		else:
			_set_context(surfaces, tie)
			for point: Dictionary in _points(tie, surfaces, false):
				_geometry(point, surfaces, tie)
			var tie_point := {"label": "coverage-tie", "n": float(tie.center_north_m) + float(tie.radius_m),
				"e": float(tie.center_east_m)}
			_checks += 1
			if str(Track.sample(tie, tie_point.n, tie_point.e).feature_id) != "dirt_loop":
				_fail("coverage tie fixture does not establish strict-increase precedence")
			_geometry(tie_point, surfaces, tie)
		var zero_track: Dictionary = track.duplicate(true)
		zero_track.erase("bridge")
		zero_track.mounds = [] # their absolute positions belong to the installed centre
		zero_track.center_north_m = 0.0
		zero_track.center_east_m = 0.0
		zero_track.access.north_min_m = -10.0
		zero_track.access.north_max_m = 10.0
		zero_track.ramps[0].north_m = 0.0
		zero_track.ramps[0].east_m = 0.0
		if not Track.valid(zero_track):
			_fail("signed-zero track must satisfy Track.valid")
		else:
			_set_context(surfaces, zero_track)
			for north: float in [0.0, _negative_zero()]:
				for east: float in [0.0, _negative_zero()]:
					_geometry({"label": "active-ramp-signed-zero", "n": north, "e": east}, surfaces, zero_track)
		# Recorded circuits without RCV-52 earthworks keep their original embankments.
		var plain: Dictionary = track.duplicate(true)
		for key: String in ["berm_back_m", "relief_margin_m", "mound_cap_m", "mounds"]: plain.erase(key)
		if not Track.valid(plain) or Track.sculpted(plain):
			_fail("a circuit without earthworks must stay valid")
		else:
			_set_context(surfaces, plain)
			for point: Dictionary in _points(plain, surfaces, false):
				_geometry(point, surfaces, plain)
		_set_context(surfaces, track)
		_invalids(surfaces, track)
		_prepared_invalids(surfaces, track)
		_context_detachment(surfaces, track, alternate, changed)
		print("OPENRC_NATIVE_GEOMETRY_CORE points=%d checks=%d failures=%d" % [
			_geometry_points, _checks, _failures])
		return _result()


	func _batch_core(track: Dictionary, points: Array) -> void:
		if _prepared == null or not _prepared.has_method("sample_dry_batch"):
			_fail("missing prepared contact batch")
			return
		var empty := PackedFloat64Array()
		for start in range(0, points.size(), 13):
			var xy := PackedFloat64Array()
			var expected := PackedFloat64Array()
			for i in range(start, mini(start + 13, points.size())):
				var point: Dictionary = points[i]
				xy.append(point.n)
				xy.append(point.e)
				var one: Array = _prepared.sample_dry(point.n, point.e, 0.85, track.mu, track.rolling)
				expected.append_array(one[0].slice(0, 6))
			_equal("ordered dry contacts", expected, _prepared.sample_dry_batch(xy, 0.85, track.mu, track.rolling, empty))
		for bad in [PackedFloat64Array([0.0]), PackedFloat64Array([0, 1, NAN, 2]), PackedFloat64Array([INF, 0])]:
			_equal("refuse malformed coordinates", null, _prepared.sample_dry_batch(bad, 0.85, track.mu, track.rolling, empty))
		var limit := PackedFloat64Array()
		limit.resize(2 * (4 + 64))
		_equal("wheel and hull batch capacity", 68 * 6, _prepared.sample_dry_batch(limit, 0.85, 0.8, 1.0, empty).size())
		limit.append_array(PackedFloat64Array([1, 2]))
		_equal("oversized contact batch", null, _prepared.sample_dry_batch(limit, 0.85, 0.8, 1.0, empty))


	func run_course(native: Object) -> Dictionary:
		_native = native
		# Kept dynamic so the native build harness only needs the independent core dependencies.
		var field_loader = load("res://data/field_loader.gd")
		var airfield_course = load("res://physics/ground_vehicle/airfield_course.gd")
		var lake_loader = load("res://data/lake_loader.gd")
		if field_loader == null or airfield_course == null or lake_loader == null:
			_fail("course parity requires the production field, course and lake scripts")
			return _result()
		var field_result: Dictionary = field_loader.load_from()
		var built: Dictionary = airfield_course.build(field_result)
		if not bool(built.get("ok", false)):
			_fail("production airfield did not build: " + str(built.get("errors", [])))
			return _result()
		var course: Dictionary = built.course
		var track: Dictionary = course.get("track", {})
		var rects: PackedFloat64Array = course.surface_rects
		if track.is_empty() or not Track.valid(track) or not GroundTerrain.is_valid_surface_table(rects):
			_fail("production airfield did not install the validated default track and surfaces")
			return _result()
		var points := _points(track, rects, true)
		_set_context(rects, track)
		for point: Dictionary in points:
			_geometry(point, rects, track)
		_course_sweep(airfield_course, course, points, "dry")
		var no_track: Dictionary = course.duplicate(true)
		no_track.erase("track")
		var sparse: Array = []
		for index in range(0, points.size(), 7): sparse.append(points[index])
		_course_sweep(airfield_course, no_track, sparse, "no-track")
		var changed_course: Dictionary = course.duplicate(true)
		changed_course.track = _changed_track(track)
		_course_sweep(airfield_course, changed_course, _points(changed_course.track, rects, false), "changed")
		_course_fallbacks(airfield_course, course)
		var lake_result: Dictionary = lake_loader.load_from()
		if not bool(lake_result.get("ok", false)):
			_fail("lake fixture did not load: " + str(lake_result.get("errors", [])))
		else:
			var wet_built: Dictionary = airfield_course.build(field_result, {}, lake_result.lake)
			if not bool(wet_built.get("ok", false)):
				_fail("lake course did not build: " + str(wet_built.get("errors", [])))
			else:
				_lake_context(airfield_course, wet_built.course)
				_contact_batches(airfield_course, wet_built.course)
				_course_detachment(airfield_course, wet_built.course)
				var wet_points: Array = []
				for north_index in 21:
					for east_index in 21:
						wet_points.append({"label": "lake-grid", "n": 105.0 + north_index * 2.5,
							"e": 100.0 + east_index * 2.5})
				for key in ["shoreline_ne_m", "bank_ne_m"]:
					var polygon: PackedFloat64Array = wet_built.course.lake[key]
					for i in range(0, polygon.size(), 2):
						for offset in [-0.000001, 0.0, 0.000001]:
							wet_points.append({"label": key, "n": polygon[i] + offset, "e": polygon[i + 1]})
				# Perpendicular offsets from a shore-edge midpoint straddle the mud and query margins.
				var shore: PackedFloat64Array = wet_built.course.lake.shoreline_ne_m
				var dn := shore[2] - shore[0]
				var de := shore[3] - shore[1]
				var length := sqrt(dn*dn + de*de)
				for distance in [0.0, 0.9, 2.0]:
					for delta in [-0.000001, 0.0, 0.000001]:
						wet_points.append({"label": "shore margin", "n": (shore[0] + shore[2]) * 0.5 - de * (distance + delta) / length,
							"e": (shore[1] + shore[3]) * 0.5 + dn * (distance + delta) / length})
				wet_points.append_array(sparse)
				_course_sweep(airfield_course, wet_built.course, wet_points, "lake")
		# Always restore automatic selection, even if a check failed.
		if not VehicleDynamics.set_backend_override_for_tests(""):
			_fail("could not restore automatic backend selection")
		print("OPENRC_NATIVE_GEOMETRY_COURSE geometry_points=%d road_points=%d checks=%d failures=%d" % [
			_geometry_points, _road_points, _checks, _failures])
		return _result()


	func _course_sweep(course_script: Script, course: Dictionary, points: Array, label: String) -> void:
		if points.is_empty():
			_fail(label + " course fixture has no samples")
			return
		_checks += 1
		if not VehicleDynamics.set_backend_override_for_tests(VehicleDynamics.BACKEND_GDSCRIPT_REFERENCE):
			_fail("reference backend override unavailable (debug engine required)")
			return
		var reference_context := VehicleDynamics.prepare_airfield_geometry(course.surface_rects, course.get("track", {}))
		_checks += 1
		if reference_context != null: _fail("reference override did not disable native geometry preparation")
		var expected: Array = []
		for point: Dictionary in points:
			expected.append(course_script.call("sample", course, float(point.n), float(point.e)))
		_checks += 1
		if not VehicleDynamics.set_backend_override_for_tests(VehicleDynamics.BACKEND_NATIVE):
			_fail("verified native backend could not be selected")
			return
		var probe := NativeProbe.new()
		probe.native = _native
		VehicleDynamics._native_backend_instance = probe
		var road: Callable = course_script.call("prepare_road", course)
		_checks += 1
		if not road.is_valid(): _fail(label + " prepared road is invalid")
		for index in points.size():
			var point: Dictionary = points[index]
			var actual: Dictionary = road.call(float(point.n), float(point.e))
			_checks += 1
			_road_points += 1
			var diff := _diff(expected[index], actual, "road")
			if not diff.is_empty():
				_fail("%s %s N=%s E=%s %s" % [label, point.label, _number(point.n), _number(point.e), diff])
		VehicleDynamics._native_backend_instance = _native
		if label == "lake": _wet_batches(course_script, course, points, expected)
		_checks += 1
		if (label == "lake") != (probe.lake_calls > 0):
			_fail(label + " unexpected prepared lake dispatch count " + str(probe.lake_calls))
		if probe.prepare_calls != 1 or probe.dry_calls == 0 or probe.geometry_calls != points.size() or probe.geometry_refusals != 0:
			_fail("%s prepared %d times and dispatched %d calls for %d samples; %d refusals" % [
				label, probe.prepare_calls, probe.geometry_calls, points.size(), probe.geometry_refusals])
		probe.native = null


	func _contact_batches(course_script: Script, course: Dictionary) -> void:
		var road: Callable = course_script.call("prepare_road", course)
		var provider := VehicleDynamics.ContactRoad.from_road(road)
		if provider.is_empty():
			_fail("prepared road lost its contact capability")
			return
		var wall: Dictionary = course.track.walls[0]
		var dry := PackedFloat64Array([39, -9, wall.north_min_m, wall.east_min_m,
			_negative_zero(), 0, 0, _negative_zero(), 39, -9])
		var samples := VehicleDynamics._sample_road_batch(VehicleDynamics._evaluation_road(road), dry)
		_equal("exact repeated and signed-zero pairs", samples.samples, provider.batch.call(dry))
		_equal("immutable capability", true, provider.is_read_only())
		var reversed := PackedFloat64Array([0, _negative_zero(), _negative_zero(), 0])
		_equal("opposite signed-zero order", VehicleDynamics._sample_road_batch(
			VehicleDynamics._evaluation_road(road), reversed).samples, provider.batch.call(reversed))
		var wet: PackedFloat64Array = course.wet_bounds
		var bank: PackedFloat64Array = course.lake.bank_ne_m
		for point in [[wet[0], wet[2]], [bank[0], bank[1]], [course.lake.origin_north_m, course.lake.origin_east_m]]:
			var mixed := PackedFloat64Array([39, -9, point[0], point[1], 40, -8])
			_equal("mixed batch refusal", PackedFloat64Array(), provider.batch.call(mixed))
			var expected := VehicleDynamics._sample_road_batch(road, mixed)
			var actual := VehicleDynamics._contact_samples(provider, VehicleDynamics._evaluation_road(road),
				mixed, PackedFloat64Array([39, -8]))
			_equal("mixed batch fallback", expected, actual)
		var crowded := course.duplicate(true)
		crowded.scenery_walls = []
		# The three bridge parts overlap in east. The tunnel and slalom
		# clusters sit outside that interval and cannot use those slots.
		_equal("separated circuit wall allowance", 3, course_script.call("_wall_reserve",
			course.track, Track.wall_query_bounds(course.track), Track.bridge_parts(course.track).size()))
		var touching := PackedFloat64Array([0, 1, 0, 2, 0, 1, 0, 1, 0, 1, 1, 2])
		_equal("touching expanded walls both reserve a slot", 2, course_script.call("_wall_reserve", {}, touching, 0))
		for i in VehicleDynamics.MAX_WALL_CONTACT_BOXES - 3:
			crowded.scenery_walls.append(course.track.walls[0])
		var scenery = load("res://physics/ground_vehicle/scenery_walls.gd")
		crowded.scenery_bins = scenery._bins(crowded.scenery_walls)
		var safe := VehicleDynamics.ContactRoad.from_road(course_script.call("prepare_road", crowded))
		crowded.scenery_walls.append(course.track.walls[0])
		crowded.scenery_bins = scenery._bins(crowded.scenery_walls)
		_equal("full bin before overflow and source mutation", samples.samples, safe.batch.call(dry))
		var guarded := VehicleDynamics.ContactRoad.from_road(course_script.call("prepare_road", crowded))
		if guarded.is_empty():
			_fail("scenery course lost its contact capability")
			return
		_equal("potentially overflowing negative-east bin refuses the entire batch", PackedFloat64Array(), guarded.batch.call(dry))
		var clear := PackedFloat64Array([0, 0, -8, -8])
		_equal("possible overflow declines the wet cache", [], guarded.lake_batch.call(dry))
		_equal("clear bins retain ordered batches", VehicleDynamics._sample_road_batch(road, clear).samples,
			guarded.batch.call(clear))
		_equal("malformed coordinates in a scenery course", PackedFloat64Array(), guarded.batch.call(PackedFloat64Array([1])))
		var before := VehicleDynamics.native_contact_batches
		var center := PackedFloat64Array([39, -9])
		var cached := VehicleDynamics._evaluation_road(road)
		cached.call(center[0], center[1])
		_equal("center cache fallback", samples, VehicleDynamics._contact_samples(provider, cached, dry, center))
		var tick := VehicleDynamics.ContactRoad.create(road, provider.batch, center[0], center[1])
		var stage := PackedFloat64Array([42, 12])
		_equal("initial center fallback", samples, VehicleDynamics._contact_samples(
			VehicleDynamics.ContactRoad.from_road(tick), cached, dry, stage))
		_equal("center hits stay on cached route", before, VehicleDynamics.native_contact_batches)
		_equal("ordered native batch", samples.samples, VehicleDynamics._contact_samples(provider, cached, dry, stage).samples)
		_equal("batched solver request", before + 1, VehicleDynamics.native_contact_batches)
		crowded.scenery_bins[scenery._bin_key(5, -1)] = PackedInt32Array([99])
		var broken: Callable = course_script.call("prepare_road", crowded)
		_equal("invalid bin away from center rejects preparation", true, is_nan(broken.call(15, 0).height_m))
		_contact_faults(road, provider)


	func _contact_faults(road: Callable, provider: Dictionary) -> void:
		var data = load("res://physics/ground_vehicle/vehicle_data.gd")
		for id in ["mt8-bisonte", "monster-car-2"]:
			var model: Dictionary = data.load_vehicle(id).model
			var pose := {"id": "start", "north_m": 15.0, "east_m": 0.0, "heading_rad": 0.0, "vehicle_up_m": 0.5}
			var state := VehicleDynamics.make_terrain_state(model, pose, road)
			if state.is_empty():
				_fail("could not initialize contact fixture " + id)
				continue
			state[VehicleDynamics.RATE] = 0.2
			state[VehicleDynamics.ATT + 1] = 0.02
			state[VehicleDynamics.ATT] = sqrt(1.0 - 0.02 * 0.02)
			var original := state.duplicate()
			var controls := VehicleDynamics.DEFAULT_CONTROLS
			var before := VehicleDynamics.native_contact_batches
			var actual := VehicleDynamics.step(state, model, controls, 1.0 / 240.0, road)
			_equal(id + " batched body tick", before + 4, VehicleDynamics.native_contact_batches)
			var expected := VehicleDynamics.step(state, model, controls, 1.0 / 240.0, provider.point)
			_equal(id + " same tick as scalar provider", expected, actual)
			for fault in ["null", "truncated", "normal", "mu", "nonfinite"]:
				var invalid := func(xy: PackedFloat64Array) -> Variant:
					var result: PackedFloat64Array = provider.batch.call(xy)
					match fault:
						"null": return null
						"truncated": return result.slice(1)
						"normal": result[3] = -result[3]
						"mu": result[4] = 0.0
						"nonfinite": result[0] = NAN
					return result
				var bad := VehicleDynamics.ContactRoad.create(provider.point, invalid)
				_equal(id + " reject " + fault + " batch", PackedFloat64Array(),
					VehicleDynamics.step(state, model, controls, 1.0 / 240.0, bad))
			_equal(id + " refusal preserves input", original, state)


	func _wet_batches(course_script: Script, course: Dictionary, points: Array, reference: Array) -> void:
		var road: Callable = course_script.call("prepare_road", course)
		var provider := VehicleDynamics.ContactRoad.from_road(road)
		if provider.is_empty() or not provider.lake_batch.is_valid():
			_fail("missing prepared wet batch")
			return
		# Compare mixed groups to the independent script sweep, including polygon vertices.
		for start in range(0, points.size(), 8):
			var xy := PackedFloat64Array()
			var expected: Array = []
			for i in range(start, mini(start + 8, points.size())):
				xy.append(points[i].n)
				xy.append(points[i].e)
				var row := {}
				for key in ["height_m", "normal_ned", "mu", "rolling", "wet_zone", "water_height_m", "water_depth_m", "mud_fraction"]:
					if reference[i].has(key): row[key] = reference[i][key]
				expected.append(row)
			_equal("wet and dry physical channels", expected, provider.lake_batch.call(xy))

		var repeated := PackedFloat64Array([_negative_zero(), 0, 0, _negative_zero(), 138, 125, 138, 125])
		var cache := {}
		_equal("populate exact wet keys", true, VehicleDynamics._prime_wet_cache(provider, cache, repeated))
		_equal("first equal coordinate wins", 2, cache.size())
		var cached := VehicleDynamics._evaluation_road(Callable(), cache)
		_equal("reuse without scalar calls", VehicleDynamics._sample_road_batch(VehicleDynamics._evaluation_road(road),
			repeated), VehicleDynamics._sample_road_batch(cached, repeated))
		var initial := VehicleDynamics.ContactRoad.create(road, provider.batch, 138, 125, provider.lake_batch)
		var fresh := {}
		_equal("decline initial center", true, VehicleDynamics._prime_wet_cache(
			VehicleDynamics.ContactRoad.from_road(initial), fresh, repeated))
		_equal("no partial cache on decline", {}, fresh)
		_equal("truncated wet channels", null, course_script.call("_cell_samples", course,
			repeated, PackedFloat64Array([0, 0, 0, -1, 1, 0, 0])))
		for channel in 7:
			var invalid := PackedFloat64Array([0, 0, 0, -1, 1, 0, 0])
			invalid[channel] = NAN
			_equal("reject nonfinite wet batch", null, course_script.call("_cell_samples", course,
				PackedFloat64Array([138, 125]), invalid))
		for id in ["mt8-bisonte", "monster-car-2"]:
			_wet_step(id, road, provider)


	func _wet_step(id: String, road: Callable, provider: Dictionary) -> void:
		var data = load("res://physics/ground_vehicle/vehicle_data.gd")
		var model: Dictionary = data.load_vehicle(id).model
		var pose := {"id": "start", "north_m": 15.0, "east_m": 0.0, "heading_rad": 0.0, "vehicle_up_m": 0.5}
		var state := VehicleDynamics.make_terrain_state(model, pose, road)
		if state.is_empty():
			_fail("could not initialize wet fixture " + id)
			return
		state[VehicleDynamics.POS] = 110.0
		state[VehicleDynamics.POS + 1] = 125.0
		state[VehicleDynamics.POS + 2] = -float(road.call(110.0, 125.0).water_height_m)
		state[VehicleDynamics.VEL] = 2.0
		state[VehicleDynamics.WHEEL_SPIN] = 12.0
		var calls: Array = []
		var counted := func(xy: PackedFloat64Array) -> Variant:
			calls.append(xy.duplicate())
			return provider.lake_batch.call(xy)
		var batched := VehicleDynamics.ContactRoad.create(provider.point, provider.batch, NAN, NAN, counted)
		var controls := VehicleDynamics.DEFAULT_CONTROLS
		var oracle := VehicleDynamics._evaluate_active(state, model, controls, provider.point)
		var actual := VehicleDynamics._evaluate_active(state, model, controls, batched)
		_equal(id + " immersed evaluation", oracle, actual)
		if not actual.ok or actual.environment.body_submersion <= 0.0 or actual.environment.drag_power_w >= 0.0 \
				or calls.size() != 2 or calls[0].size() != 16:
			_fail(id + " must exercise immersed drag, eight cells and subsequent contact misses")
			return
		for i in range(0, calls[1].size(), 2):
			for j in range(0, calls[0].size(), 2):
				if calls[1][i] == calls[0][j] and calls[1][i + 1] == calls[0][j + 1]:
					_fail(id + " contact query repeated a cell coordinate")
		calls.clear()
		var expected := VehicleDynamics.step(state, model, controls, 1.0 / 240.0, provider.point)
		_equal(id + " wet RK stages", expected, VehicleDynamics.step(state, model, controls, 1.0 / 240.0, batched))
		_equal(id + " both passes at all eight stages", 16, calls.size())
		_equal(id + " accepted scalar wet tick", VehicleDynamics.STATE_SIZE, expected.size())
		var before := state.duplicate()
		for failing_pass in [1, 2]:
			calls.clear()
			var fault := func(xy: PackedFloat64Array) -> Variant:
				calls.append(xy)
				if calls.size() == failing_pass: return null if failing_pass == 1 else [{}]
				return provider.lake_batch.call(xy)
			var bad := VehicleDynamics.ContactRoad.create(provider.point, provider.batch, NAN, NAN, fault)
			_equal(id + " reject wet batch fault", PackedFloat64Array(),
				VehicleDynamics.step(state, model, controls, 1.0 / 240.0, bad))
			_equal(id + " stop at fault", failing_pass, calls.size())
			_equal(id + " preserve input", before, state)


	func _lake_context(course_script: Script, course: Dictionary) -> void:
		var lake: Dictionary = course.lake.duplicate(true)
		var args := [course.surface_rects, course.track, lake]
		var context: Object = _native.callv("prepare_lake_geometry", args)
		if context == null or not context.has_method("sample_lake"):
			_fail("missing prepared lake context")
			return
		var point := [float(lake.origin_north_m), float(lake.origin_east_m), 0.85, course.track.mu, course.track.rolling]
		var before: Array = context.callv("sample_lake", point)
		_checks += 1
		if before.is_empty(): _fail("empty lake sample")
		lake.bed_profile[-1].depth_m += 0.25
		_equal("detached bed", before, context.callv("sample_lake", point))
		var changed: Object = _native.callv("prepare_lake_geometry", args)
		_checks += 1
		if changed == null or _diff(before, changed.callv("sample_lake", point), "bed").is_empty():
			_fail("changed lake bed must affect a newly prepared context")
		lake.bed_profile = []
		_checks += 1
		if _native.callv("prepare_lake_geometry", args) != null: _fail("invalid lake bed accepted")
		point[0] = NAN
		_equal("invalid lake coordinate refused", [], context.callv("sample_lake", point))

		var expected: Dictionary = course_script.call("sample", course, 138.0, 125.0)
		var probe := NativeProbe.new()
		probe.native = _native
		VehicleDynamics._native_backend_instance = probe
		var road: Callable = course_script.call("prepare_road", course)
		for invalid: Array in [[PackedFloat64Array([0, 0, 0, -1, 1, 1, 0, 0]), ""],
				[PackedFloat64Array([0, 0, 0, -1, 1, 1, 0, 0, NAN]), ""]]:
			probe.lake_override = invalid
			_equal("malformed lake sample fallback", expected, road.call(138.0, 125.0))
		VehicleDynamics._native_backend_instance = _native
		_checks += 1
		if probe.lake_calls != 2 or probe.geometry_calls != 4:
			_fail("each malformed lake query must fall back exactly once")


	func _course_fallbacks(course_script: Script, original: Dictionary) -> void:
		var course: Dictionary = original.duplicate(true)
		course.lake = {}
		course.wet_bounds = PackedFloat64Array()
		var n := float(course.track.ramps[0].north_m)
		var e := float(course.track.ramps[0].east_m)
		var expected: Dictionary = course_script.call("sample", course, n, e)
		var old := OldNativeProbe.new()
		VehicleDynamics._native_backend_instance = old
		var old_road: Callable = course_script.call("prepare_road", course)
		_equal("old extension fallback", expected, old_road.call(n, e))
		_equal("legacy oval decoder never receives an eight", 0, old.calls)
		var probe := NativeProbe.new()
		probe.native = _native
		VehicleDynamics._native_backend_instance = probe
		var dry_road: Callable = course_script.call("prepare_road", course)
		for invalid: Array in [
			[PackedFloat64Array([0.0]), ""],
			[PackedFloat64Array([NAN, 0, 0, -1, 1, 1, 1, 0]), ""],
			[PackedFloat64Array([0, 0, 0, 0, 1, 1, 1, 0]), ""],
			[PackedFloat64Array([0, 0, 0, -1, 1, 1, 1, course.surface_rows.size()]), ""],
			[PackedFloat64Array([0, 0, 0, -1, 1, 1, 1, 0.5]), ""],
		]:
			probe.dry_override = invalid
			_equal("malformed dry sample fallback", expected, dry_road.call(n, e))
		_checks += 1
		if probe.dry_calls == 0 or probe.geometry_calls != 2 * probe.dry_calls:
			_fail("malformed dry queries must use the full geometry once each")
		var good_overlay := {"height_m": 0.0, "dn": 0.0, "de": 0.0, "coverage": 0.0, "feature_id": ""}
		var bad_coverage: Dictionary = good_overlay.duplicate()
		bad_coverage.coverage = 1.5
		for output: Variant in [null, [], {},
				{"terrain": PackedFloat64Array([0.0, 0.0]), "overlay": good_overlay},
				{"terrain": PackedFloat64Array([NAN, 0.0, 0.0]), "overlay": good_overlay},
				{"terrain": PackedFloat64Array([0.0, 0.0, 0.0]), "overlay": bad_coverage}]:
			var bad := MalformedNativeProbe.new()
			bad.output = output
			VehicleDynamics._native_backend_instance = bad
			var bad_road: Callable = course_script.call("prepare_road", course)
			_equal("malformed context fallback", expected, bad_road.call(n, e))
			_checks += 1
			if bad.context == null or bad.context.calls != 1:
				_fail("malformed prepared context was not sampled once")
		VehicleDynamics._native_backend_instance = _native


	func _course_detachment(course_script: Script, original: Dictionary) -> void:
		var course: Dictionary = original.duplicate(true)
		var probe := NativeProbe.new()
		probe.native = _native
		VehicleDynamics._native_backend_instance = probe
		var road: Callable = course_script.call("prepare_road", course)
		var road_calls := 0
		var surface_before: Dictionary = course_script.call("sample", course, 15.0, 0.0)
		var ramp_n := float(course.track.ramps[0].north_m)
		var ramp_e := float(course.track.ramps[0].east_m)
		var feature_before: Dictionary = course_script.call("sample", course, ramp_n, ramp_e)
		_equal("prepared surface before mutation", surface_before, road.call(15.0, 0.0))
		_equal("prepared feature before mutation", feature_before, road.call(ramp_n, ramp_e))
		road_calls += 2
		var lake_points: Array = []
		var lake_before: Array = []
		for ni in 25:
			for east: float in [120.0, 125.0, 130.0]:
				var north := 135.0 + float(ni) * 0.5
				lake_points.append([north, east])
				lake_before.append(course_script.call("sample", course, north, east))
		var rects: PackedFloat64Array = course.surface_rects
		var offset := -1
		for index in range(0, rects.size() - 6, 6):
			if 15.0 >= rects[index] and 15.0 <= rects[index + 1] \
					and 0.0 >= rects[index + 2] and 0.0 <= rects[index + 3]:
				offset = index
				break
		_checks += 1
		if offset < 0:
			_fail("could not find the runway surface in the mutation fixture")
		else:
			rects[offset + 4] = 0.5
			rects[offset + 5] = 7.5
			course.surface_rects = rects
		course.track.ramps[0].id = "mutated-tabletop"
		course.track.ramps[0].height_m = 0.71
		var bank: PackedFloat64Array = course.lake.bank_ne_m
		for index in range(0, bank.size(), 2): bank[index] += 3.0
		course.lake.bank_ne_m = bank
		var surface_after: Dictionary = course_script.call("sample", course, 15.0, 0.0)
		var feature_after: Dictionary = course_script.call("sample", course, ramp_n, ramp_e)
		_checks += 2
		if _diff(surface_before, surface_after, "surface mutation").is_empty():
			_fail("public sample did not observe the mutated surface table")
		if _diff(feature_before, feature_after, "track mutation").is_empty() \
				or str(feature_after.feature_id) != "mutated-tabletop":
			_fail("public sample did not observe nested ramp and feature-id mutations")
		_equal("prepared surface after mutation", surface_before, road.call(15.0, 0.0))
		_equal("prepared feature after mutation", feature_before, road.call(ramp_n, ramp_e))
		road_calls += 2
		var changed_bank_samples := 0
		for index in lake_points.size():
			var point: Array = lake_points[index]
			var current: Dictionary = course_script.call("sample", course, point[0], point[1])
			if not _diff(lake_before[index], current, "bank mutation").is_empty(): changed_bank_samples += 1
			_equal("prepared lake after mutation", lake_before[index], road.call(point[0], point[1]))
			road_calls += 1
		_checks += 2
		if changed_bank_samples == 0: _fail("public sample did not observe the mutated lake bank polygon")
		if probe.prepare_calls != 1 or probe.geometry_calls != road_calls or probe.geometry_refusals != 0:
			_fail("detachment road did not prepare once and dispatch every sample")
		VehicleDynamics._native_backend_instance = _native
		probe.native = null


	func _set_context(surfaces: PackedFloat64Array, track: Dictionary) -> void:
		var method := "prepare_banked_eight_geometry" if Track.is_eight(track) else "prepare_airfield_geometry"
		if Track.sculpted(track): method = "prepare_sculpted_eight_geometry"
		var result: Variant = _native.call(method, surfaces, track)
		_checks += 1
		if typeof(result) != TYPE_OBJECT or result == null or not result.has_method("sample"):
			_prepared = null
			_fail("valid geometry could not be prepared")
		else:
			_prepared = result


	func _geometry(point: Dictionary, surfaces: PackedFloat64Array, track: Dictionary) -> void:
		var north := float(point.n)
		var east := float(point.e)
		var expected := {"terrain": GroundTerrain.sample_validated(north, east, surfaces),
			"overlay": Track.sample(track, north, east)}
		var actual: Variant = _native.call("sample_airfield_geometry", north, east, surfaces, track)
		_checks += 1
		_geometry_points += 1
		var diff := _diff(expected, actual, "geometry")
		if not diff.is_empty():
			_fail("%s N=%s E=%s %s" % [point.label, _number(north), _number(east), diff])
		if _prepared != null:
			var prepared: Variant = _prepared.call("sample", north, east)
			_checks += 1
			var prepared_diff := _diff(expected, prepared, "prepared")
			if not prepared_diff.is_empty():
				_fail("%s N=%s E=%s %s" % [point.label, _number(north), _number(east), prepared_diff])


	func _points(track: Dictionary, surfaces: PackedFloat64Array, dense: bool) -> Array:
		var result: Array = []
		var cn := float(track.center_north_m)
		var ce := float(track.center_east_m)
		if dense:
			for ni in 41:
				for ei in 49:
					_add(result, "grid", cn - 25.0 + ni * 1.25, ce - 30.0 + ei * 1.25)
			var rng := RandomNumberGenerator.new()
			rng.seed = 0x48504649454c44
			for _i in 600:
				_add(result, "seeded", rng.randf_range(cn - 35.0, cn + 35.0),
					rng.randf_range(ce - 35.0, ce + 35.0))
		var bounds: PackedFloat64Array = Track.bounds_ne(track)
		for axis in 4:
			for value: float in _neighbors(bounds[axis]):
				if axis < 2: _add(result, "track-bound", value, ce)
				else: _add(result, "track-bound", cn, value)
		var half := float(track.lane_width_m) * 0.5
		var shoulder := float(track.shoulder_m)
		var length := float(track.half_straight_m)
		var radius := float(track.radius_m)
		# Straights and turn/bank transitions on both sides, including feather boundaries.
		for sign_n: float in [-1.0, 1.0]:
			for lateral: float in [-half - shoulder, -half, 0.0, half, half + shoulder]:
				for east_offset: float in [-length - radius, -length - 1.5, -length + 2.0,
						0.0, length - 2.0, length + 1.5, length + radius]:
					var north := cn + sign_n * (radius + lateral)
					for value: float in _neighbors(north):
						_add(result, "loop-bank-shoulder", value, ce + east_offset)
					for value: float in _neighbors(ce + east_offset):
						_add(result, "loop-bank-shoulder", north, value)
		for sign_n: float in [-1.0, 1.0]:
			for sign_e: float in [-1.0, 1.0]:
				for direction: Array in [[1.0, 0.0], [0.9238795325112867, 0.3826834323650898],
						[0.7071067811865476, 0.7071067811865476], [0.3826834323650898, 0.9238795325112867], [0.0, 1.0]]:
					for lateral: float in [-half - shoulder, -half, 0.0, half, half + shoulder]:
						var distance := radius + lateral
						var north := cn + sign_n * distance * float(direction[0])
						var east := ce + sign_e * (length + distance * float(direction[1]))
						for value: float in _neighbors(north): _add(result, "corner", value, east)
						for value: float in _neighbors(east): _add(result, "corner", north, value)
		var access: Dictionary = track.access
		var access_n := (float(access.north_min_m) + float(access.north_max_m)) * 0.5
		var access_e := float(access.east_m)
		var access_half := float(access.width_m) * 0.5
		for edge: float in [float(access.north_min_m) - shoulder, float(access.north_min_m),
				float(access.north_max_m), float(access.north_max_m) + shoulder]:
			for value: float in _neighbors(edge): _add(result, "access-n", value, access_e)
		for edge: float in [access_e - access_half - shoulder, access_e - access_half,
				access_e + access_half, access_e + access_half + shoulder]:
			for value: float in _neighbors(edge): _add(result, "access-e", access_n, value)
		var sine := radius / length if Track.is_eight(track) else 0.0
		var cosine := sqrt(1.0 - sine * sine)
		if Track.is_eight(track):
			# Neighbours on both sides of the tangent joins and the overlapping shoulders.
			for side: float in [-1.0, 1.0]:
				for along: float in [-length * cosine, 0.0, length * cosine]:
					for across: float in [-half - shoulder, -half, 0.0, half, half + shoulder]:
						var n := cn + along * side * sine + across * cosine
						var e := ce + along * cosine - across * side * sine
						for value: float in _neighbors(n): _add(result, "tangent", value, e)
						for value: float in _neighbors(e): _add(result, "tangent", n, value)
				var mid := half + 0.5 * shoulder
				for value: float in _neighbors(cn + side * mid / cosine): _add(result, "crossing", value, ce)
				for value: float in _neighbors(ce + side * mid / sine): _add(result, "crossing", cn, value)
		else:
			var technical_half := float(track.technical_width_m) * 0.5
			for edge: float in [cn - technical_half - shoulder, cn - technical_half,
					cn + technical_half, cn + technical_half + shoulder]:
				for value: float in _neighbors(edge): _add(result, "technical-n", value, ce)
		# Feature starts are -(deck/2 + approach), not simply -approach.
		for group: String in ["ramps", "rollers"]:
			for feature: Dictionary in track[group]:
				var fh := float(feature.width_m) * 0.5
				var fd := float(feature.deck_m) * 0.5
				var slope := sine * float(feature.get("diagonal", 0.0))
				for along: float in [-fd - float(feature.approach_m), -fd, fd,
						fd + float(feature.descent_m)]:
					for across: float in [-fh - shoulder, -fh, 0.0, fh, fh + shoulder]:
						var east := float(feature.east_m) + along * cosine - across * slope
						var north := float(feature.north_m) + along * slope + across * cosine
						for e: float in _neighbors(east):
							for n: float in _neighbors(north):
								_add(result, group + "-transition", n, e)
		# Mound centres, rims on both axes and points between them.
		for mound: Dictionary in track.get("mounds", []):
			for along: float in [-1.0, -0.6, 0.0, 0.45, 1.0]:
				for across: float in [-1.0, -0.35, 0.0, 0.7, 1.0]:
					var a := along * float(mound.along_m)
					var b := across * float(mound.across_m)
					var mound_n := float(mound.north_m) + a * float(mound.dir_north) - b * float(mound.dir_east)
					var mound_e := float(mound.east_m) + a * float(mound.dir_east) + b * float(mound.dir_north)
					for value: float in _neighbors(mound_n): _add(result, "mound", value, mound_e)
					for value: float in _neighbors(mound_e): _add(result, "mound", mound_n, value)
		if track.has("berm_back_m"):
			var foot := half + float(track.berm_back_m)
			for sign_e: float in [-1.0, 1.0]:
				for value: float in _neighbors(ce + sign_e * (length + radius + foot)): _add(result, "berm-foot", cn, value)
				for value: float in _neighbors(cn + radius + foot): _add(result, "berm-foot", value, ce + sign_e * length)
		# Surface endpoints and both ends of the 0.5 m feather on each finite rectangle.
		for row in range(0, surfaces.size() - 6, 6):
			var mid_n := (surfaces[row] + surfaces[row + 1]) * 0.5
			var mid_e := (surfaces[row + 2] + surfaces[row + 3]) * 0.5
			for edge: float in [surfaces[row], surfaces[row] + 0.5, surfaces[row + 1] - 0.5, surfaces[row + 1]]:
				for value: float in _neighbors(edge): _add(result, "surface-n", value, mid_e)
			for edge: float in [surfaces[row + 2], surfaces[row + 2] + 0.5, surfaces[row + 3] - 0.5, surfaces[row + 3]]:
				for value: float in _neighbors(edge): _add(result, "surface-e", mid_n, value)
		var negative_zero := _negative_zero()
		for north: float in [0.0, negative_zero]:
			for east: float in [0.0, negative_zero]: _add(result, "signed-zero", north, east)
		return result


	func _changed_track(track: Dictionary) -> Dictionary:
		var changed: Dictionary = track.duplicate(true)
		changed.erase("bridge")
		changed.pad_height_m = 0.052
		changed.bank_height_m = 0.96
		changed.lane_width_m = 3.45
		changed.shoulder_m = 1.07
		changed.technical_width_m = 4.2
		var ramp: Dictionary = changed.ramps[0]
		ramp.approach_m = 1.25
		ramp.deck_m = 0.3
		ramp.descent_m = 1.45
		ramp.height_m = 0.31
		# Both groups overlap; the last roller has final feature-id precedence.
		var roller: Dictionary = changed.rollers.back()
		roller.north_m = ramp.north_m
		roller.east_m = ramp.east_m
		roller.deck_m = ramp.deck_m
		roller.width_m = ramp.width_m
		return changed


	func _tie_track(track: Dictionary) -> Dictionary:
		var tie: Dictionary = track.duplicate(true)
		# Legacy oval descriptors lack a layout key and retain the technical lane.
		tie.erase("layout")
		tie.erase("east_lip_m")
		for key: String in ["berm_back_m", "relief_margin_m", "mound_cap_m", "mounds"]: tie.erase(key)
		tie.erase("bridge")
		tie.technical_width_m = 20.0
		tie.access = {"north_min_m": 35.0, "north_max_m": 55.0, "east_m": 0.0, "width_m": 10.0}
		tie.ramps = []
		tie.rollers = []
		return tie


	func _prepared_invalids(surfaces: PackedFloat64Array, track: Dictionary) -> void:
		for wrong: Variant in [[], {}, PackedFloat32Array([0.0]), "surfaces", null]:
			_prepare_refused("wrong surface type", wrong, track)
		for wrong: Variant in [[], "track", true, null]:
			_prepare_refused("wrong track type", surfaces, wrong)
		_prepare_refused("short surface", PackedFloat64Array([0.0, 1.0]), track)
		var bad_rects := surfaces.duplicate()
		bad_rects[1] = bad_rects[0]
		_prepare_refused("invalid surface rectangle", bad_rects, track)
		var bad_track: Dictionary = track.duplicate(true)
		bad_track.layout = "unknown"
		_prepare_refused("unknown layout", surfaces, bad_track)
		bad_track = track.duplicate(true)
		bad_track.radius_m = bad_track.half_straight_m
		_prepare_refused("degenerate tangent", surfaces, bad_track)
		bad_track.half_straight_m = 10.0
		bad_track.radius_m = 9.0
		_prepare_refused("overlapping arc shoulders", surfaces, bad_track)
		bad_track.radius_m = 2.5
		_prepare_refused("covered arc centre", surfaces, bad_track)
		bad_track = track.duplicate(true)
		bad_track.ramps[0].diagonal = 0.0
		_prepare_refused("invalid ramp orientation", surfaces, bad_track)
		bad_track = track.duplicate(true)
		bad_track.center_north_m = "45"
		_prepare_refused("nonnumeric center", surfaces, bad_track)
		bad_track = track.duplicate(true)
		bad_track.ramps[0].approach_m = 0.0
		_prepare_refused("zero ramp approach", surfaces, bad_track)
		bad_track = track.duplicate(true)
		while bad_track.rollers.size() <= 16:
			bad_track.rollers.append(bad_track.rollers[0].duplicate(true))
		_prepare_refused("too many rollers", surfaces, bad_track)
		var context: Variant = _native.call("prepare_airfield_geometry", surfaces, track)
		if context == null or not context.has_method("sample"):
			_fail("could not prepare coordinate-refusal context")
		else:
			for coords: Array in [[NAN, 0.0], [INF, 0.0], [-INF, 0.0], [0.0, NAN], [0.0, INF],
					[0.0, -INF], ["0", 0.0], [0.0, true], [null, 0.0], [0.0, []]]:
				_sample_refused("invalid prepared coordinates", context, coords[0], coords[1])
		_checks += 1
		if not ClassDB.class_exists("OpenRCAirfieldGeometry"):
			_fail("prepared geometry class is not registered")
		else:
			var unprepared: Object = ClassDB.instantiate("OpenRCAirfieldGeometry")
			if unprepared == null or not unprepared.has_method("sample"):
				_fail("directly constructed geometry object has no sample method")
			else:
				_sample_refused("directly constructed unprepared object", unprepared, 0.0, 0.0)


	func _prepare_refused(label: String, surfaces: Variant, track: Variant) -> void:
		var result: Variant = _native.call("prepare_airfield_geometry", surfaces, track)
		_checks += 1
		if result != null: _fail(label + " did not refuse preparation")


	func _sample_refused(label: String, context: Object, north: Variant, east: Variant) -> void:
		var result: Variant = context.call("sample", north, east)
		_checks += 1
		if typeof(result) != TYPE_DICTIONARY or not result.is_empty():
			_fail(label + " did not return an empty dictionary")


	func _context_detachment(surfaces: PackedFloat64Array, track: Dictionary,
			other_surfaces: PackedFloat64Array, other_track: Dictionary) -> void:
		var input_rects := surfaces.duplicate()
		var input_track: Dictionary = track.duplicate(true)
		var context_a: Variant = _native.call("prepare_airfield_geometry", input_rects, input_track)
		var context_b: Variant = _native.call("prepare_airfield_geometry", other_surfaces, other_track)
		_checks += 1
		if context_a == null or context_b == null or not context_a.has_method("sample") \
				or not context_b.has_method("sample"):
			_fail("independent geometry contexts could not be prepared")
			return
		var points := [[15.0, 0.0], [track.ramps[0].north_m, track.ramps[0].east_m],
			[track.center_north_m, track.center_east_m]]
		var expected_a: Array = []
		var expected_b: Array = []
		for point: Array in points:
			expected_a.append({"terrain": GroundTerrain.sample_validated(point[0], point[1], input_rects),
				"overlay": Track.sample(input_track, point[0], point[1])})
			expected_b.append({"terrain": GroundTerrain.sample_validated(point[0], point[1], other_surfaces),
				"overlay": Track.sample(other_track, point[0], point[1])})
		for index in points.size():
			var point: Array = points[index]
			_equal("context A before source mutation", expected_a[index], context_a.call("sample", point[0], point[1]))
			_equal("context B before source mutation", expected_b[index], context_b.call("sample", point[0], point[1]))
		_checks += 1
		if _diff(expected_a[1], expected_b[1], "contexts").is_empty():
			_fail("independent context fixture does not distinguish A from B")
		input_rects[5] = 7.5
		input_track.ramps[0].height_m = 0.71
		input_track.ramps[0].id = "mutated-tabletop"
		_checks += 2
		var changed_surface: PackedFloat64Array = GroundTerrain.sample_validated(15.0, 0.0, input_rects)
		if _diff(expected_a[0].terrain, changed_surface, "mutated surface").is_empty():
			_fail("packed surface mutation was not discriminating")
		var changed_feature: Dictionary = Track.sample(input_track, points[1][0], points[1][1])
		if _diff(expected_a[1].overlay, changed_feature, "mutated feature").is_empty() \
				or str(changed_feature.feature_id) != "mutated-tabletop":
			_fail("nested track and feature-id mutations were not discriminating")
		for index in points.size():
			var point: Array = points[index]
			_equal("context A after source mutation", expected_a[index], context_a.call("sample", point[0], point[1]))
			_equal("context B after A source mutation", expected_b[index], context_b.call("sample", point[0], point[1]))


	func _equal(label: String, expected: Variant, actual: Variant) -> void:
		_checks += 1
		var diff := _diff(expected, actual, label)
		if not diff.is_empty(): _fail(diff)


	func _invalids(surfaces: PackedFloat64Array, track: Dictionary) -> void:
		for bad_value: Variant in ["0", true, null, [], {}]:
			_refused("wrong coordinate type", bad_value, 0.0, surfaces, track)
			_refused("wrong coordinate type", 0.0, bad_value, surfaces, track)
		for bad_surfaces: Variant in [[], {}, PackedFloat32Array([0.0]), "surfaces", null]:
			_refused("wrong surface type", 0.0, 0.0, bad_surfaces, track)
		for bad_track: Variant in [[], "track", true, null]:
			_refused("wrong track type", 0.0, 0.0, surfaces, bad_track)
		for coords: Array in [[NAN, 0.0], [INF, 0.0], [-INF, 0.0], [0.0, NAN], [0.0, INF], [0.0, -INF]]:
			_refused("nonfinite coordinates", coords[0], coords[1], surfaces, track)
		var short := PackedFloat64Array([0.0, 1.0, 0.0])
		_refused("short surface", 0.0, 0.0, short, track)
		var bad_bounds := surfaces.duplicate()
		bad_bounds[1] = bad_bounds[0]
		_refused("invalid surface rectangle", 0.0, 0.0, bad_bounds, track)
		var bad_surface := surfaces.duplicate()
		bad_surface[5] = NAN
		_refused("nonfinite surface property", 0.0, 0.0, bad_surface, track)
		var no_catchall := surfaces.duplicate()
		no_catchall[no_catchall.size() - 6] = -1000.0
		_refused("missing catchall", 0.0, 0.0, no_catchall, track)
		for bad_value: Variant in ["45", true, NAN, INF, null]:
			var bad_track: Dictionary = track.duplicate(true)
			bad_track.center_north_m = bad_value
			_refused("nonnumeric/nonfinite track center", 0.0, 0.0, surfaces, bad_track)
		for key: String in ["approach_m", "descent_m", "width_m"]:
			var bad_track: Dictionary = track.duplicate(true)
			bad_track.ramps[0][key] = 0.0
			_refused("nonpositive ramp " + key, 0.0, 0.0, surfaces, bad_track)
		var bad_deck: Dictionary = track.duplicate(true)
		bad_deck.ramps[0].deck_m = -0.01
		_refused("negative deck", 0.0, 0.0, surfaces, bad_deck)
		for group: String in ["ramps", "rollers"]:
			var too_many: Dictionary = track.duplicate(true)
			while too_many[group].size() <= 16:
				too_many[group].append(too_many[group][0].duplicate(true))
			_refused("too many " + group, 0.0, 0.0, surfaces, too_many)
			var bad_group: Dictionary = track.duplicate(true)
			bad_group[group] = "not an array"
			_refused("non-array " + group, 0.0, 0.0, surfaces, bad_group)
			var bad_feature: Dictionary = track.duplicate(true)
			bad_feature[group][0].height_m = "0.2"
			_refused("nonnumeric " + group + " height", 0.0, 0.0, surfaces, bad_feature)
		var bad_access: Dictionary = track.duplicate(true)
		bad_access.access.north_max_m = bad_access.access.north_min_m
		_refused("invalid access rectangle", 0.0, 0.0, surfaces, bad_access)


	func _refused(label: String, north: Variant, east: Variant, surfaces: Variant, track: Variant) -> void:
		var result: Variant = _native.call("sample_airfield_geometry", north, east, surfaces, track)
		_checks += 1
		if typeof(result) != TYPE_DICTIONARY or not result.is_empty():
			_fail("%s was not refused with an empty dictionary: %s" % [label, str(result)])


	func _diff(expected: Variant, actual: Variant, path: String) -> String:
		if typeof(expected) != typeof(actual):
			return "%s type expected=%s actual=%s" % [path, type_string(typeof(expected)), type_string(typeof(actual))]
		match typeof(expected):
			TYPE_FLOAT:
				if _bits(expected) != _bits(actual):
					return "%s expected=%s actual=%s" % [path, _number(expected), _number(actual)]
			TYPE_PACKED_FLOAT64_ARRAY:
				if expected.size() != actual.size():
					return "%s size expected=%d actual=%d" % [path, expected.size(), actual.size()]
				for i in expected.size():
					var diff := _diff(float(expected[i]), float(actual[i]), "%s[%d]" % [path, i])
					if not diff.is_empty(): return diff
			TYPE_DICTIONARY:
				if expected.size() != actual.size():
					return "%s key-count expected=%d actual=%d" % [path, expected.size(), actual.size()]
				for key: Variant in expected:
					if not actual.has(key): return "%s missing key %s" % [path, str(key)]
					var diff := _diff(expected[key], actual[key], path + "." + str(key))
					if not diff.is_empty(): return diff
			TYPE_ARRAY:
				if expected.size() != actual.size():
					return "%s size expected=%d actual=%d" % [path, expected.size(), actual.size()]
				for i in expected.size():
					var diff := _diff(expected[i], actual[i], "%s[%d]" % [path, i])
					if not diff.is_empty(): return diff
			_:
				if expected != actual: return "%s expected=%s actual=%s" % [path, str(expected), str(actual)]
		return ""


	func _bits(value: float) -> String:
		return PackedFloat64Array([value]).to_byte_array().hex_encode()


	func _number(value: float) -> String:
		return "%s[%s]" % [str(value), _bits(value)]


	func _add(points: Array, label: String, north: float, east: float) -> void:
		points.append({"label": label, "n": north, "e": east})


	func _negative_zero() -> float:
		var bytes := PackedByteArray()
		bytes.resize(8)
		bytes.encode_double(0, 0.0)
		bytes[7] = 0x80
		return bytes.decode_double(0)


	func _neighbor(value: float, up: bool) -> float:
		var bytes := PackedByteArray()
		bytes.resize(8)
		if value == 0.0:
			bytes[0] = 1
			if not up: bytes[7] = 0x80
			return bytes.decode_double(0)
		bytes.encode_double(0, value)
		var bits := bytes.decode_s64(0)
		bits += 1 if (value > 0.0) == up else -1
		bytes.encode_s64(0, bits)
		return bytes.decode_double(0)


	func _neighbors(value: float) -> PackedFloat64Array:
		return PackedFloat64Array([_neighbor(value, false), value, _neighbor(value, true)])


	func _result() -> Dictionary:
		return {"checks": _checks, "failures": _failures}


	func _fail(message: String) -> void:
		_failures += 1
		if _reported < MAX_REPORTED_FAILURES:
			push_error("NATIVE AIRFIELD GEOMETRY: " + message)
			_reported += 1
