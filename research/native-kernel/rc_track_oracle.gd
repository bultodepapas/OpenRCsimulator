## NK-15 oracle: the RC car circuit under aircraft. The shared course sampler, its bounds, the wheel and legacy gear
## laws on it, the hull crossing search and complete flights, byte for byte against the GDScript reference.
## Courses: the stock figure eight with its earthworks, the same course without them, and the older oval fixture.
## The flights take the application's own route (setup_stage_backend, NativeStage.prepare and install) with the
## candidate library in place of the installed one, so every guarded native consumer of a circuit flight runs here.
extends "legacy_ground_oracle.gd"

const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const Crossing := preload("res://physics/rc_track_crossing.gd")
const OVAL := "res://tests/fixtures/rc_track_oval.json"
const P51_SOURCE := "res://data/aircraft/p51d_mustang_120.json"
const COURSES := ["figure-eight", "figure-eight-plain", "oval"]
const GROUNDS := ["field", "lake", "flat"]
const REGIMES := ["low-pass", "ground", "impact"]
## [name, catalog id, battery]; an empty id is a frozen in-memory source.
const FLIGHTS := [["wheel", "jensen-das-ugly-stik-60", ""], ["electric", "turbo-lumber-evolution", ""],
	["electric-wing", "moonrunner-x99", ""], ["liquid-gas", "p51d-mustang-120", ""],
	["liquid-turbine", "sebart-avanti-s-a200-p100rx", ""], ["glow", "stik-glow-61fx-2t", ""],
	["glow-extra", "gp-extra-300s-60", ""], ["legacy", "", ""], ["prescribed", "", ""]]

var _course: Dictionary = {}
var _course_field: Dictionary = {}
var _course_world: Dictionary = {}


func _source_hashes() -> Dictionary:
	var out: Dictionary = super._source_hashes()
	for path: String in ["res://physics/ground_vehicle/airfield_track.gd", "res://physics/rc_track_crossing.gd",
			"res://sim/scenery_collision.gd", OVAL,
			"res://data/aircraft/stik_glow_61fx_2t.json", "res://data/aircraft/turbo_lumber_evolution.json", P51_SOURCE]:
		out[path] = FileAccess.get_sha256(path)
	return out


func _checks() -> void:
	_report.format = "openrc-nk3-rc-track-oracle v1"
	_report.rc_track = {courses = {}, refusals = {}, flights = [], switches = {}}
	var ticks: int = int(_options.get("ticks", "72"))
	if _states < 20 or ticks <= 0:
		_failures.append("the circuit oracle needs at least 20 states and positive ticks")
		return
	var loaded: Dictionary = Track.load_default()
	var oval: Variant = JSON.parse_string(FileAccess.get_file_as_string(OVAL))
	if not loaded.ok or not oval is Dictionary or not Track.valid(oval):
		_failures.append("circuit fixtures did not load")
		return
	# The stock circuit is not a pinned library source: a redesigned course keeps the native stage, because the decoder
	# refuses any key or shape it does not know. The report records which course this run flew.
	_report.rc_track.stock_circuit = Track.identity(loaded.track)
	var plain: Dictionary = loaded.track.duplicate(true)
	for key: String in ["earthworks_source", "berm_back_m", "relief_margin_m", "mound_cap_m", "mounds"]: plain.erase(key)
	var courses := {"figure-eight": loaded.track, "figure-eight-plain": plain, "oval": oval}
	var session := _build_session(AIRCRAFT, "runway", false)
	if session == null: return
	var context := {rest = session.sim.state.duplicate(), surfaces = session.ground_surfaces.duplicate(),
		lake = session._lake.duplicate(true), gear = session.current_landing_gear(session.sim.aux).duplicate(true),
		hull = session.aircraft.model.crash_hull.duplicate()}
	var legacy: Dictionary = AircraftData.validate_and_derive(_legacy_raw(3))
	if not legacy.get("ok", false):
		_failures.append("the legacy gear fixture was not admitted")
		session.free()
		return
	for name: String in COURSES:
		_course = courses[name]
		if not Track.valid(_course):
			_failures.append("invalid circuit variant: " + name)
			continue
		_report.rc_track.courses[name] = {}
		for ground: String in GROUNDS:
			_check_ground(name, ground, context, legacy.model.landing_gear)
	_check_refusals_by_name(loaded.track, context)
	# The complete joint stage and the whole-tick sweep on the stock circuit.
	_course = loaded.track
	if not session.set_rc_track(_course):
		_failures.append("the session refused the stock circuit")
	else:
		session.reset()
		var prepared: Dictionary = _native.prepare_stage(Adapter.config_for(session))
		if not prepared.get("ok", false):
			_failures.append("prepare_stage refused the circuit: " + str(prepared.get("error", "")))
		else:
			_check_stage(session)
			_check_stage_hits(session, context)
	session.free()
	_course_field = FieldLoader.load_from().field
	var built: Dictionary = CollisionSetup.build(_course_field, _course)
	if not built.get("ok", false):
		_failures.append("the circuit's collision world failed")
		return
	_course_world = built.world
	if not _use_candidate_library(): return
	for flight: Array in FLIGHTS:
		for regime: String in REGIMES: _check_flight(flight, regime, ticks)
	_check_switches(ticks)


# ---------------------------------------------------------------- ground samples and laws

func _ground_for(ground: String, context: Dictionary) -> Dictionary:
	if ground == "flat": return {surfaces = PackedFloat64Array(), lake = {}}
	if ground == "field": return {surfaces = context.surfaces, lake = {}}
	# The stock lake moved until its bank crosses the course, so both terrains meet under one point.
	var lake: Dictionary = context.lake.duplicate(true)
	for key: String in ["shoreline_ne_m", "bank_ne_m"]:
		var ring: PackedFloat64Array = lake[key]
		for offset: int in range(0, ring.size(), 2):
			ring[offset] -= 71.0
			ring[offset + 1] -= 99.0
		lake[key] = ring
	return {surfaces = context.surfaces, lake = lake}


## A point in and around the course: anywhere, on a feature's own axis, on a clipping plane, or a special value.
func _course_point(i: int) -> PackedFloat64Array:
	var b: PackedFloat64Array = Track.bounds_ne(_course)
	var north := _rng.randf_range(b[0] - 1.0, b[1] + 1.0)
	var east := _rng.randf_range(b[2] - 1.0, b[3] + 1.0)
	match i % 8:
		3:
			var rows: Array = _course.ramps + _course.rollers + _course.get("mounds", [])
			var row: Dictionary = rows[_rng.randi_range(0, rows.size() - 1)]
			north = float(row.north_m) + [0.0, _rng.randf_range(-2.5, 2.5)][_rng.randi_range(0, 1)]
			east = float(row.east_m) + [0.0, _rng.randf_range(-2.5, 2.5)][_rng.randi_range(0, 1)]
		4: # both symmetry axes, and signed zero offsets from them
			if _rng.randf() < 0.5: north = float(_course.center_north_m)
			if _rng.randf() < 0.7: east = float(_course.center_east_m) + _specials[_rng.randi_range(0, 1)]
		5: # one step either side of a clipping plane
			var skirt := maxf(float(_course.shoulder_m), float(_course.get("relief_margin_m", 0.0)))
			var half: float = float(_course.radius_m) + float(_course.lane_width_m) * 0.5 + skirt
			var planes := [float(_course.center_north_m) + half, float(_course.access.north_min_m) - float(_course.shoulder_m)]
			if _rng.randf() < 0.5: north = _beside(planes[_rng.randi_range(0, 1)])
			else: east = _beside(float(_course.center_east_m) + (float(_course.half_straight_m) + half) * [-1.0, 1.0][_rng.randi_range(0, 1)])
		6:
			if _rng.randf() < 0.3:
				north = _special() if _rng.randf() < 0.6 else north
				east = _special() if _rng.randf() < 0.6 else east
	return PackedFloat64Array([north, east])


## x, or one of its neighbours a few representable steps away.
func _beside(x: float) -> float:
	return _from_bits(PackedInt64Array([_bits(x) + _rng.randi_range(-2, 2)]))[0]


func _check_ground(name: String, ground: String, context: Dictionary, legacy_gear: Dictionary) -> void:
	var under := _ground_for(ground, context)
	var surfaces: PackedFloat64Array = under.surfaces
	var lake: Dictionary = under.lake
	var label := name + "/" + ground
	var count := {states = _states, samples = 0, raised = 0, dirt = 0, lake = 0, malformed = 0, wheel_loaded = 0, wheel_dirt = 0,
		legacy_loaded = 0, crossings = 0, crossing_clear = 0, crossing_hit = 0, crossing_refused = 0}
	if not lake.is_empty() and not LakeSurface.is_valid_definition(lake):
		_failures.append("the moved lake is not a valid definition")
		return
	if not _prepare_circuit(context.gear, surfaces, lake, label): return
	var bounds := PackedFloat64Array([Track.max_height_m(_course)])
	bounds.append_array(Track.bounds_ne(_course))
	bounds.append_array(Track.surface_factors(_course))
	_compare("rc_track_bounds", bounds, _native.rc_track_bounds(), label)
	for i: int in 5 * _states:
		var p := _course_point(i)
		var reference: PackedFloat64Array = Track.composed(Terrain.sample_validated(p[0], p[1], surfaces, lake), _course, p[0], p[1])
		_compare("rc_track_sample", reference, _native.rc_track_sample(p[0], p[1]), [label, p])
		var reach: float = [0.0, _rng.randf_range(0.0, 0.05), _rng.randf_range(0.0, 3.0)][i % 3]
		if i % 97 == 0: reach = _special()
		_compare("rc_track_upper_bound", PackedFloat64Array([Track.height_upper_bound(_course, p[0], p[1], reach)]),
			PackedFloat64Array([_native.rc_track_upper_bound(p[0], p[1], reach)]), [label, p, reach])
		count.samples += 1
		if not (is_finite(p[0]) and is_finite(p[1])): count.malformed += 1
		if reference[3] > 0.0: count.dirt += 1
		if float(Track.sample(_course, p[0], p[1]).height_m) >= 0.05: count.raised += 1
		if not lake.is_empty() and bool(LakeSurface.sample_covered_terrain_validated(lake, p[0], p[1]).get("covered", false)): count.lake += 1
	for i: int in _states:
		var malformed: bool = i % 12 == 0
		var s := _circuit_state(context, surfaces, lake, malformed)
		var steer: float = _special() if i % 23 == 0 else _rng.randf_range(-1.2, 1.2)
		var brake: float = 0.0 if i % 3 else _rng.randf_range(-0.5, 1.5)
		var anchors := PackedFloat64Array()
		var speeds := PackedFloat64Array()
		for contact: Dictionary in context.gear.contacts:
			var f: Dictionary = Wheels.frame(s, contact, steer, surfaces, PackedFloat64Array(), true, lake, _course)
			anchors.append_array(PackedFloat64Array([f.position[0] + _rng.randf_range(-0.02, 0.02),
				f.position[1] + _rng.randf_range(-0.02, 0.02), 1.0 if _rng.randf() < 0.6 else 0.0]))
			speeds.append(f.long_speed + _rng.randf_range(-0.03, 0.03) if _rng.randf() < 0.5 else _rng.randf_range(-30.0, 30.0))
			if f.normal_load > 0.0 and float(f.get("track_coverage", 0.0)) > 0.0: count.wheel_dirt += 1
		var inputs := [label, s, steer, anchors, speeds, brake]
		var reference: Dictionary = Wheels.evaluate(s, context.gear, steer, surfaces, anchors, speeds, brake, false, lake, _course)
		var native: Dictionary = _native.wheels_evaluate(s, steer, anchors, speeds, brake)
		_compare("rc_track_wheel_loads", reference.loads, native.get("loads", null), inputs)
		_compare("rc_track_wheel_derivative", reference.derivative, native.get("derivative", null), inputs)
		_compare("rc_track_compressions", Wheels.compressions(s, context.gear, surfaces, lake, _course), _native.wheels_compressions(s), inputs)
		if reference.loads.size() == 6: count.wheel_loaded += 1
	for i: int in _states:
		var sweep := _crossing_case(i, context, surfaces, lake)
		var budget: int = [1, 40, 400, 400][_rng.randi_range(0, 3)]
		var relief: float = 0.05 if i % 11 else [0.0, 0.3, -0.01, NAN][_rng.randi_range(0, 3)]
		var prove: bool = i % 4 != 0
		Crossing.hull_proof_enabled = prove
		var found: Dictionary = Crossing.first(sweep.a, sweep.b, sweep.hull, _course, surfaces, relief, lake, budget)
		Crossing.hull_proof_enabled = true
		_compare("rc_track_crossing", _packed_crossing(found), _native.rc_track_crossing(sweep.a, sweep.b, sweep.hull, relief, budget, prove),
			[label, sweep.a, sweep.b, sweep.hull, relief, budget, prove])
		count.crossings += 1
		count["crossing_refused" if not found.ok else ("crossing_clear" if int(found.index) < 0 else "crossing_hit")] += 1
	if not _prepare_circuit(legacy_gear, surfaces, lake, label + " legacy"): return
	for i: int in _states:
		var s := _circuit_state(context, surfaces, lake, i % 12 == 0)
		var steer: float = _special() if i % 23 == 0 else _rng.randf_range(-1.2, 1.2)
		var anchors := PackedFloat64Array()
		if legacy_gear.has("breakaway_factor") and i % 4 != 0:
			for contact: Dictionary in legacy_gear.contacts:
				anchors.append_array(PackedFloat64Array([s[0] + _rng.randf_range(-0.3, 0.3), s[1] + _rng.randf_range(-0.3, 0.3), float(i % 2)]))
		var reference: PackedFloat64Array = LegacyGround.loads(s, legacy_gear, steer, surfaces, anchors, PackedFloat64Array(), 0.0, lake, _course)
		_compare("rc_track_legacy_loads", reference, _native.legacy_ground_component(s, steer, anchors), [label, s, steer, anchors])
		if reference.size() == 6: count.legacy_loaded += 1
	_report.rc_track.courses[name][ground] = count
	for key: String in count:
		if int(count[key]) == 0 and not (key == "lake" and ground != "lake"):
			_failures.append("circuit coverage %s has no %s" % [label, key])


func _prepare_circuit(gear: Dictionary, surfaces: PackedFloat64Array, lake: Dictionary, label: String) -> bool:
	var prepared: Dictionary = _ground_ready(_native, gear, surfaces, lake)
	if prepared.get("ok", false): prepared = _native.prepare_rc_track(_course)
	if not prepared.get("ok", false): _failures.append("circuit ground %s refused: %s" % [label, prepared.get("error", "")])
	return prepared.get("ok", false)


## The base class's contact state, moved over the course.
func _circuit_state(context: Dictionary, surfaces: PackedFloat64Array, lake: Dictionary, malformed: bool) -> PackedFloat64Array:
	var s: PackedFloat64Array = super._ground_state(context, surfaces, {}, false)
	var p := _course_point(_rng.randi_range(0, 5))
	var clearance: float = context.rest[RB.POS + 2] + Terrain.sample_validated(context.rest[0], context.rest[1], context.surfaces)[0]
	s[RB.POS] = p[0]
	s[RB.POS + 1] = p[1]
	s[RB.POS + 2] = clearance - Track.composed(Terrain.sample_validated(p[0], p[1], surfaces, lake), _course, p[0], p[1])[0] \
		+ _rng.randf_range(-0.08, 0.1)
	if malformed:
		for _k: int in _rng.randi_range(1, 3):
			s[_rng.randi_range(0, 12)] = _special() if _rng.randf() < 0.8 else _rng.randf_range(-1e6, 1e6)
	return s


## stage_oracle's sampled stages: most over the circuit once the session flies with it.
func _ground_state(context: Dictionary, surfaces: PackedFloat64Array, lake: Dictionary, malformed: bool) -> PackedFloat64Array:
	if _course.is_empty() or _rng.randf() < 0.2: return super._ground_state(context, surfaces, lake, malformed)
	return _circuit_state(context, surfaces, lake, malformed)


# ---------------------------------------------------------------- hull crossing

func _crossing_case(i: int, context: Dictionary, surfaces: PackedFloat64Array, lake: Dictionary) -> Dictionary:
	var hull: PackedFloat64Array = context.hull
	if i % 2 == 0:
		hull = PackedFloat64Array()
		for _k: int in _rng.randi_range(1, 5):
			hull.append_array(PackedFloat64Array([_rng.randf_range(-1.2, 0.8), _rng.randf_range(-1.5, 1.5), _rng.randf_range(-0.4, 0.4)]))
	if i % 5 == 0: hull = PackedFloat64Array([0.0, 0.0, 0.0])
	var p := _course_point(_rng.randi_range(0, 5))
	var top: float = Track.composed(Terrain.sample_validated(p[0], p[1], surfaces, lake), _course, p[0], p[1])[0]
	var up: float = top + [_rng.randf_range(-0.002, 0.004), _rng.randf_range(0.0, 0.8), _rng.randf_range(0.0, 0.1), _rng.randf_range(2.0, 6.0)][i % 4]
	var tilt := 0.15 if _rng.randf() < 0.6 else PI
	var roll := _rng.randf_range(-tilt, tilt)
	var pitch := _rng.randf_range(-tilt, tilt) * 0.5
	var yaw := _rng.randf_range(-PI, PI)
	var fast := 6.0 if i % 9 == 0 else 1.0
	var turn := 0.05 * fast if i % 6 else 0.0
	var a := RB.make_state(PackedFloat64Array([p[0], p[1], -up]), PackedFloat64Array([0.0, 0.0, 0.0]),
		M.q_from_euler(roll, pitch, yaw), PackedFloat64Array([0.0, 0.0, 0.0]))
	var b := RB.make_state(PackedFloat64Array([p[0] + _rng.randf_range(-0.15, 0.15) * fast, p[1] + _rng.randf_range(-0.15, 0.15) * fast,
		-up + _rng.randf_range(-0.05, 0.15) * fast]), PackedFloat64Array([0.0, 0.0, 0.0]),
		M.q_from_euler(roll + _rng.randf_range(-turn, turn), pitch + _rng.randf_range(-turn, turn), yaw + _rng.randf_range(-turn, turn)),
		PackedFloat64Array([0.0, 0.0, 0.0]))
	if i % 13 == 0: b = a.duplicate()
	if i % 7 == 0:
		for axis: int in 4: b[RB.ATT + axis] = -b[RB.ATT + axis]
	if i % 29 == 0:
		var which: PackedFloat64Array = a if _rng.randf() < 0.5 else b
		which[_rng.randi_range(0, 12)] = _special()
	if i % 31 == 0:
		hull = hull.duplicate()
		hull[_rng.randi_range(0, hull.size() - 1)] = _special()
	if i % 37 == 0:
		hull = hull.duplicate()
		hull.resize(_rng.randi_range(0, hull.size() - 1))
	return {a = a, b = b, hull = hull}


static func _packed_crossing(found: Dictionary) -> PackedFloat64Array:
	return PackedFloat64Array([1.0, found.fraction, float(found.index), found.uncertainty]) if found.ok else PackedFloat64Array([0.0])


## FlightSession._rc_track_hit of the reference session against the installed stage's whole-tick answer.
func _check_stage_hits(session: Node, context: Dictionary) -> void:
	var count := {clear = 0, hit = 0, refused = 0}
	for i: int in _states:
		var sweep := _crossing_case(i, context, session.ground_surfaces, session._lake)
		var found: Dictionary = session._rc_track_hit(sweep.a, sweep.b, 1)
		var reference := PackedFloat64Array([0.0])
		if found.ok:
			reference = PackedFloat64Array([1.0, INF, -1.0, 0.0]) if found.impact == null \
				else PackedFloat64Array([1.0, found.fraction, float(found.impact.crossing.point_index), found.uncertainty])
		_compare("rc_track_stage_hit", reference, _native.stage_rc_track_hit(sweep.a, sweep.b, context.hull), [sweep.a, sweep.b])
		count["refused" if not found.ok else ("clear" if found.impact == null else "hit")] += 1
	_report.rc_track.stage_hits = count
	if count.clear == 0 or count.hit == 0 or count.refused == 0: _failures.append("stage hit coverage incomplete: " + str(count))


# ---------------------------------------------------------------- refusals

## A key or shape the kernel does not know must refuse by name; the reference then flies.
func _check_refusals_by_name(track: Dictionary, context: Dictionary) -> void:
	var cases := {}
	for name: String in ["unknown_key", "unknown_ramp_key", "unknown_mound_key", "unknown_access_key", "format", "layout",
			"missing_radius", "text_height", "nan_center", "missing_access", "too_many_ramps", "diagonal"]:
		cases[name] = track.duplicate(true)
	cases.unknown_key.camber_m = 0.1
	cases.unknown_ramp_key.ramps[0].camber_m = 0.1
	cases.unknown_mound_key.mounds[0].camber_m = 0.1
	cases.unknown_access_key.access.camber_m = 0.1
	cases.format.format = "openrc-airfield-track v2"
	cases.layout.layout = "figure_eight_v2"
	cases.missing_radius.erase("radius_m")
	cases.text_height.ramps[0].height_m = "0.4"
	cases.nan_center.center_north_m = NAN
	cases.missing_access.erase("access")
	for _k: int in 17: cases.too_many_ramps.ramps.append(track.ramps[0].duplicate(true))
	cases.diagonal.ramps[0].diagonal = 0.5
	_ground_ready(_native, context.gear, context.surfaces, {})
	for name: String in cases:
		var result: Dictionary = _native.prepare_rc_track(cases[name])
		var error := str(result.get("error", ""))
		_report.rc_track.refusals[name] = {refused = not result.get("ok", true), error = error}
		if result.get("ok", true) or not error.begins_with("RC circuit: ") \
				or (name.begins_with("unknown") and not error.contains("camber_m")):
			_failures.append("circuit refusal %s: %s" % [name, str(result)])


# ---------------------------------------------------------------- flights

## The application's loader, satisfied by the candidate this run loaded and its own build receipt.
func _use_candidate_library() -> bool:
	var receipt: Variant = JSON.parse_string(FileAccess.get_file_as_string(_extension.get_base_dir().path_join("build-receipt.json")))
	if receipt is Dictionary and receipt.has("platforms"): receipt = receipt.platforms.get(OS.get_name().to_lower(), {}) # an installed library (--app-library)
	if not receipt is Dictionary:
		_failures.append("no readable build receipt beside the candidate")
		return false
	var row: Dictionary = receipt.duplicate(true)
	if not row.has("mirrored_sources"): row.mirrored_sources = receipt.get("reference_sources_sha256", {})
	NativeStage._receipt_row = row
	NativeStage._library_error = NativeStage._source_error(row)
	NativeStage._library_checked = true
	if not NativeStage._library_error.is_empty(): _failures.append(NativeStage._library_error)
	return NativeStage._library_error.is_empty()


func _prescribed_flight(backend: String) -> Node:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(P51_SOURCE))
	raw.propulsion.erase("fuel_consumption")
	raw.capabilities.energy = "prescribed_fuel"
	var checked: Dictionary = AircraftData.validate_and_derive(raw)
	if not checked.get("ok", false):
		_failures.append("prescribed circuit source invalid: " + str(checked.get("errors", [])))
		return null
	var profiled: Dictionary = WheelProfiles.apply_to_model(checked.model)
	if not profiled.get("ok", false):
		_failures.append("prescribed circuit wheel profile refused")
		return null
	checked.model = profiled.model
	checked.wheel_profile_identity = profiled.identity
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(JSON.stringify(raw, "", true, true).to_utf8_buffer())
	checked.input_identity = {format = AircraftData.FORMAT, sha256 = digest.finish().hex_encode()}
	var session: Node = Session.new()
	session.crash_auto_restart = false
	session.experimental_native_macos = _experimental_native_macos
	session.setup_stage_backend(backend)
	session.setup("synthetic://rc-track-oracle", raw.id, checked)
	return session


func _circuit_flight(flight: Array, regime: String, native: bool) -> Node:
	var backend: String = NativeStage.BACKEND_NATIVE if native else NativeStage.BACKEND_REFERENCE
	var session: Node
	if flight[0] == "legacy":
		session = _legacy_flight("lake", 3)
		if session != null:
			session._stage_backend_requested = backend # the base fixture is already set up; its next reset prepares it
			session._stage_backend_explicit = true
	elif flight[0] == "prescribed": session = _prescribed_flight(backend)
	else:
		session = Session.new()
		session.crash_auto_restart = false
		session.experimental_native_macos = _experimental_native_macos
		session.setup_stage_backend(backend)
		session.setup(Catalog.data_for(flight[1], flight[2]) if not str(flight[2]).is_empty() else Catalog.data_for(flight[1]), flight[1])
	if session == null: return null
	session.soft_hull_contacts = true
	var lake: Dictionary = LakeLoader.load_from(LakeLoader.DEFAULT_PATH)
	var ready: bool = session.is_flyable() and session.set_field(_course_field) and session.set_collision_world(_course_world) and session.set_lake_context(lake.lake) \
		and session.set_rc_track(_course)
	if ready:
		var grounded: bool = regime == "ground" and session.wheel_count() + session.anchor_count() > 0
		session.start_choice = Session.START_RUNWAY if grounded else Session.START_AIRBORNE
		if not grounded: session.start.state = _regime_state(session.start.state, regime)
		session.reset()
		if grounded: ready = session.sim.reset(_regime_state(session.sim.state, regime))
	if not ready or not session.is_flyable() or session.sim.paused or not session.sim.fault_reason.is_empty() or not session.crash.is_empty():
		_failures.append("circuit flight %s/%s did not start: %s %s" % [flight[0], regime, session.pause_reason, session.sim.fault_reason])
		session.free()
		return null
	session.input_enabled = true
	session.physics_enabled = true
	session.read_raw = func() -> Dictionary:
		var tick: int = session.sim.tick
		if regime == "ground": return {roll = 0.0, pitch = 0.1, yaw = 0.3 if tick % 80 < 40 else -0.3, throttle = -0.4}
		return {roll = 0.05 if tick % 60 < 30 else -0.05, pitch = 0.03, yaw = 0.0, throttle = 0.1}
	return session


## Over the west half, eastbound: 1.6 m up, or diving into the raised dirt. On the ground: rolling north onto the lane.
func _regime_state(source: PackedFloat64Array, regime: String) -> PackedFloat64Array:
	var s := source.duplicate()
	var q := RB._att(s)
	var heading := 0.0 if regime == "ground" else 0.5 * PI
	q = M.q_mul(M.q_from_axis_angle(PackedFloat64Array([0.0, 0.0, 1.0]), heading - float(M.q_to_euler(q)[0])), q)
	if regime == "impact": q = M.q_mul(q, M.q_from_axis_angle(PackedFloat64Array([0.0, 1.0, 0.0]), -0.45))
	for axis: int in 4: s[RB.ATT + axis] = q[axis]
	if regime == "ground":
		s[RB.POS] = 30.5
		s[RB.POS + 1] = float(_course.access.east_m)
		s[RB.POS + 2] -= Track.composed(Terrain.sample_validated(s[0], s[1], PackedFloat64Array()), _course, s[0], s[1])[0]
		s[RB.VEL] = 4.0
	else:
		s[RB.POS] = float(_course.center_north_m) + 4.0
		s[RB.POS + 1] = float(_course.center_east_m) - 14.0
		s[RB.POS + 2] = -1.6 if regime == "low-pass" else -2.0
	return s


## Plain data of a value for comparison: objects become their script variables.
static func _plain(value: Variant, depth := 0) -> Variant:
	if depth > 8: return "deep"
	if value is Object:
		var fields := {}
		for property: Dictionary in value.get_property_list():
			if int(property.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE: fields[property.name] = _plain(value.get(property.name), depth + 1)
		return fields
	if value is Dictionary:
		var out := {}
		for key: Variant in value: out[key] = _plain(value[key], depth + 1)
		return out
	if value is Array:
		return value.map(func(item: Variant) -> Variant: return _plain(item, depth + 1))
	return value if not value is Callable else null


static func _flight_frame(session: Node) -> PackedByteArray:
	var sim: Node = session.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.aux, sim.continuous, sim.inputs, sim.last_loads, sim.modes,
		_plain(sim.last_events), sim.paused, str(sim.fault_reason), str(session.pause_reason), _plain(session.crash)])


func _fly_pair(name: String, reference: Node, native: Node, ticks: int) -> Dictionary:
	var row := {name = name, requested_ticks = ticks, ticks_run = 0, first_divergence = -1, owned_ticks = 0, over_circuit = 0,
		grounded_ticks = 0, crashed = false}
	var kernel: Object = native._native_stage._native if native._native_stage != null else null
	if kernel != null: kernel.reset_stage_stats(false)
	if not _compare("rc_track_flight_tick", _flight_frame(reference), _flight_frame(native), [name, 0]): row.first_divergence = 0
	var bounds: PackedFloat64Array = Track.bounds_ne(_course)
	for i: int in ticks:
		var advanced := [false, false]
		for k: int in 2:
			var session: Node = [reference, native][k]
			var before: int = session.sim.tick
			session._physics_process(session.sim.dt())
			session.sim._physics_process(session.sim.dt())
			advanced[k] = session.sim.tick == before + 1
		if native._native_stage != null and native._native_stage.owns_stage(native) and native._native_circuit_ready: row.owned_ticks += 1
		if not _compare("rc_track_flight_tick", _flight_frame(reference), _flight_frame(native), [name, i + 1]) and row.first_divergence < 0:
			row.first_divergence = i + 1
		if not advanced[0] or not advanced[1]: break
		row.ticks_run += 1
		var s: PackedFloat64Array = reference.sim.state
		if s[0] >= bounds[0] and s[0] <= bounds[1] and s[1] >= bounds[2] and s[1] <= bounds[3]: row.over_circuit += 1
		for depth: float in Session.Ground.compressions(s, reference.current_landing_gear(reference.sim.aux), reference.ground_surfaces, reference._lake, _course):
			if depth > 0.0:
				row.grounded_ticks += 1
				break
		if row.first_divergence >= 0 or not reference.crash.is_empty() or not native.crash.is_empty(): break
	row.crashed = not reference.crash.is_empty()
	row.fault = str(reference.sim.fault_reason)
	row.stage_calls = int(kernel.stage_stats().stage_calls) if kernel != null else 0
	row.context_calls = int(kernel.stage_stats().context_calls) if kernel != null else 0
	row.sweep = {eligible = native.native_rc_track_sweep_eligible, answers = native.native_rc_track_sweep_answers}
	row.clear_marker = {eligible = native.native_clear_marker_eligible, answers = native.native_clear_marker_answers,
		disabled = native.native_clear_marker_disabled.duplicate()}
	row.complete = row.first_divergence < 0 and row.fault == "" and (row.ticks_run == ticks or row.crashed)
	return row


func _check_flight(flight: Array, regime: String, ticks: int) -> void:
	var name: String = flight[0] + "/" + regime
	var reference := _circuit_flight(flight, regime, false)
	var native := _circuit_flight(flight, regime, true)
	if reference != null and native != null:
		var row := _fly_pair(name, reference, native, ticks)
		row.backend = str(native.stage_backend_identity().get("backend", ""))
		row.reason = str(native.stage_backend_error)
		_report.rc_track.flights.append(row)
		if not row.complete or row.owned_ticks < row.ticks_run or row.ticks_run == 0 or row.over_circuit == 0 \
				or row.sweep.answers != row.sweep.eligible or row.clear_marker.disabled.has("rc_track"):
			_failures.append("circuit flight incomplete: " + str(row))
	if reference != null: reference.free()
	if native != null: native.free()


## Every switch off flies the reference law with the same bits; a circuit changed behind the guard refuses the tick.
func _check_switches(ticks: int) -> void:
	var off := _circuit_flight(FLIGHTS[0], "low-pass", true)
	if off == null: return
	off.native_rc_track_enabled = false
	off.reset()
	_report.rc_track.switches.stage_off = {refused = off._native_stage == null, reason = str(off.stage_backend_error)}
	if off._native_stage != null: _failures.append("the circuit switch left the native stage installed")
	off.free()
	var reference := _circuit_flight(FLIGHTS[0], "impact", false)
	var native := _circuit_flight(FLIGHTS[0], "impact", true)
	if reference != null and native != null:
		native.native_rc_track_sweep_enabled = false
		var row := _fly_pair("wheel/impact/reference-sweep", reference, native, ticks)
		_report.rc_track.switches.sweep_off = row
		if not row.complete or row.sweep.answers != 0 or row.sweep.eligible == 0: _failures.append("sweep switch flight: " + str(row))
	if reference != null: reference.free()
	if native != null: native.free()
	var changed := _circuit_flight(FLIGHTS[0], "low-pass", true)
	if changed == null: return
	changed.sim.step()
	var other: Dictionary = _course.duplicate(true)
	other.pad_height_m = float(other.pad_height_m) + 0.001
	var before: int = changed.sim.tick
	changed._rc_track = other
	changed.sim.step()
	_report.rc_track.switches.changed_circuit = {started = before == 1, refused = changed.sim.tick == before, reason = str(changed.sim.fault_reason)}
	if before != 1 or changed.sim.tick != before: _failures.append("a circuit changed in flight was accepted")
	changed.free()
