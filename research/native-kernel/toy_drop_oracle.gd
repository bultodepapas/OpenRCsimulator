## TPD-11/18 oracle: the toy parachutes. OpenRCNativeToyDrop against toy_parachute.gd in six weathers over the stock
## Club, byte for byte on every tick, and complete airplane flights that carry a load (FlightSession.set_carried_load)
## through every fixed-wing stage family. --states is the number of law ticks per weather.
extends "rc_track_oracle.gd"

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const Shapes := preload("res://accessories/parachute/toy_shapes.gd")
const GroundSurfaces := preload("res://physics/ground_surfaces.gd")
const WeatherField := preload("res://physics/wind_field.gd")
const WeatherConfig := preload("res://physics/wind_config.gd")
const WeatherStage := preload("weather_stage_oracle.gd")
const LAW_CLASS := "OpenRCNativeToyDrop"
const ROUND_TICKS := 1200
const SPATIAL := ["wheel", "electric", "electric-wing", "liquid-gas", "liquid-turbine", "glow", "glow-extra"]

var _load_from_tick := 0
var _hard := PackedInt32Array() # where each solid that is not a tree starts


func _checks() -> void:
	_report.format = "openrc-nk3-toy-drop-oracle v1"
	_report.toy_drop = {weathers = [], refusals = {}, flights = [], law_revision = Law.REVISION}
	var ticks: int = int(_options.get("ticks", "72"))
	if _states < ROUND_TICKS or ticks < 64:
		_failures.append("the toy oracle needs at least %d states and 64 flight ticks" % ROUND_TICKS)
		return
	if not ClassDB.class_exists(LAW_CLASS):
		_failures.append("the library has no toy law")
		return
	_course = Track.load_default().track
	_course_field = FieldLoader.load_from().field
	_course_world = CollisionSetup.build(_course_field, _course).world
	var place := {surfaces = GroundSurfaces.build(GroundSurfaces.load_table().table, _course_field).rects,
		lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake, track = _course, solids = Shapes.build(_course_world).solids}
	for at: int in range(0, place.solids.size(), Law.SOLID_STRIDE):
		if int(place.solids[at + 11]) != Law.Surface.TREE: _hard.append(at)
	for weather: Array in _weathers():
		_check_law(weather[0], weather[1], place)
	_check_law_refusals(place)
	if not _use_candidate_library(): return
	for flight: Array in FLIGHTS:
		for regime: String in ["low-pass", "ground"]: _check_carried(flight, regime, {}, ticks)
		if flight[0] in SPATIAL: _check_carried(flight, "low-pass", WeatherConfig.preset("spatial-gusty-v1"), ticks)


# ---------------------------------------------------------------- the law

func _weathers() -> Array:
	var gusty := {format = "openrc-weather v1", speed_mps = 6.0, from_deg = 130.0, gust_mps = 3.0, gust_up_mps = 1.0,
		gust_duration_s = 2.0, gust_period_s = 6.0, gust_delay_s = 1.0}
	var turbulent := gusty.merged({format = "openrc-weather v2", turbulence_rms_mps = [1.2, 1.2, 0.8], turbulence_tau_s = 2.0,
		turbulence_seed = 7}, true)
	var calm := gusty.duplicate()
	calm.merge({speed_mps = 0.0, gust_mps = 0.0, gust_up_mps = 0.0}, true)
	var thermal: Dictionary = WeatherConfig.preset("spatial-thermal-soaring-v2")
	thermal.spatial_wind.thermal_field.cells[0].merge({birth_s = 0.0, duration_s = 120.0, center_ne_m = [60.0, -40.0],
		drift_ne_mps = [0.0, 0.0]}, true)
	return [["calm", calm], ["gusts", gusty], ["spatial-gusty", WeatherConfig.preset("spatial-gusty-v1")], ["thermal", thermal],
		["band", WeatherStage._band_weather()], ["turbulence", turbulent]]


func _check_law(name: String, settings: Dictionary, place: Dictionary) -> void:
	var built: Dictionary = WeatherField.build(settings)
	if not built.ok:
		_failures.append("toy weather %s refused: %s" % [name, str(built.errors)])
		return
	var weather: RefCounted = built.field
	var row := {name = name, ticks = 0, rounds = 0, released = 0, blocked = 0, contacts = 0, opened = 0, lost = 0, slipped = 0,
		in_tree = 0, at_rest = 0, on_ground = 0, in_water = 0, sliding = 0, freed = 0, restored = 0, carried = 0}
	while row.ticks < _states:
		_check_round(row, weather, place)
		row.rounds += 1
	_report.toy_drop.weathers.append(row)


func _pair_of_laws(config: Dictionary, weather: RefCounted) -> Array:
	var slow := Law.new()
	var fast: RefCounted = ClassDB.instantiate(LAW_CLASS)
	var decoded := config.duplicate()
	decoded.weather = WeatherAdapter.snapshot(weather)
	var reasons := [slow.configure(config, weather), fast.configure(decoded)]
	if reasons != ["", ""]: _failures.append("a toy law refused its load: " + str(reasons))
	return [slow, fast]


func _check_round(row: Dictionary, weather: RefCounted, place: Dictionary) -> void:
	var sizes := PackedFloat64Array()
	for i: int in _rng.randi_range(1, Law.MAX_TOYS): sizes.append(Law.SIZES_M[_rng.randi_range(0, Law.SIZES_M.size() - 1)])
	var start := _rng.randi_range(0, 5000)
	var config := {start_tick = start, diameters = sizes, release_all = row.rounds % 2 == 0, carried = row.rounds % 3 != 1,
		pod_scale = _rng.randf_range(0.5, 2.0)}
	config.merge(place)
	var laws := _pair_of_laws(config, weather)
	if not _failures.is_empty(): return
	var slow: RefCounted = laws[0]
	var fast: RefCounted = laws[1]
	var gone_at := _rng.randi_range(500, 1100)
	for tick: int in range(start + 1, start + 1 + ROUND_TICKS):
		var window := PackedFloat64Array()
		if weather.has_turbulence():
			for axis: int in 6: window.append(_rng.randf_range(-2.0, 2.0))
			window.append((tick - 1) * Law.H)
		var events: int = slow.advance(tick, window)
		var answers := PackedInt64Array([events, slow.next_due(), slow.remaining(), int(slow.busy()), slow.current_tick()])
		_compare("toy_answers", answers, PackedInt64Array([fast.advance(tick, window), fast.next_due(), fast.remaining(),
			int(fast.busy()), fast.current_tick()]), [row.name, tick])
		row.contacts += int(events & Law.Event.CONTACT != 0)
		row.opened += int(events & Law.Event.OPENED != 0)
		row.lost += int(events & Law.Event.LOST != 0)
		row.slipped += int(events & Law.Event.SLIPPED != 0)
		if slow.next_due() == tick:
			var outlet := _outlet(place.solids, row.rounds % 5 == 4)
			var clear := _rng.randf() > 0.15
			var left: int = slow.release(tick, outlet, clear)
			_compare("toy_release", PackedInt64Array([left]), PackedInt64Array([fast.release(tick, outlet, clear)]), [row.name, outlet, clear])
			row["released" if left == 1 else "blocked"] += 1
		elif slow.remaining() > 0 and _rng.randf() < 0.1:
			_compare("toy_press", PackedInt64Array([int(slow.press(tick))]), PackedInt64Array([int(fast.press(tick))]), [row.name, tick])
		var seat := PackedFloat64Array([_rng.randf_range(-80.0, 80.0), 0, -30, 18, _rng.randf_range(-0.2, 0.2), _rng.randf_range(-0.1, 0.1)])
		_compare("toy_load", slow.carried_load(tick, seat, window), fast.carried_load(tick, seat, window), [row.name, tick, seat])
		row.carried += int(config.carried)
		_compare("toy_state", slow.snapshot(), fast.snapshot(), [row.name, row.rounds, tick])
		var poses: PackedFloat64Array = slow.poses()
		if tick % 7 == 0: _compare("toy_poses", poses, fast.poses(), [row.name, row.rounds, tick])
		var held := PackedInt32Array()
		for toy: int in sizes.size() - slow.remaining():
			var state := int(poses[Law.POSE_HEAD + Law.POSE_STRIDE * toy])
			var key: String = {Law.State.TREE: "in_tree", Law.State.REST: "at_rest", Law.State.GROUND: "on_ground",
				Law.State.WATER: "in_water", Law.State.SLIDE: "sliding"}.get(state, "")
			if key != "": row[key] += 1
			if state in [Law.State.TREE, Law.State.REST, Law.State.SLIDE]: held.append(int(slow._slots[toy].solid))
		if tick == start + gone_at and not held.is_empty():
			slow.set_gone(held)
			fast.set_gone(held)
			row.freed += held.size()
		if tick == start + 600:
			var bytes: PackedByteArray = slow.snapshot()
			laws = _pair_of_laws(config, weather)
			if not laws[0].restore(fast.snapshot()) or not laws[1].restore(bytes): _failures.append("a toy law refused its own state")
			slow = laws[0]
			fast = laws[1]
			row.restored += 1
		row.ticks += 1


## NED position and velocity a few metres above an obstacle or anywhere over the Club; `high`: above the weather's column.
func _outlet(solids: PackedFloat64Array, high: bool) -> PackedFloat64Array:
	var north := _rng.randf_range(-80.0, 130.0)
	var east := _rng.randf_range(-120.0, 120.0)
	var top := 0.0
	var pick := _rng.randf()
	if pick < 0.15:
		var bank: PackedFloat64Array = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake.shoreline_ne_m
		var at := 2 * _rng.randi_range(0, bank.size() / 2 - 1)
		north = bank[at] + _rng.randf_range(-8.0, 8.0)
		east = bank[at + 1] + _rng.randf_range(-8.0, 8.0)
	elif pick < 0.7:
		var at := Law.SOLID_STRIDE * _rng.randi_range(0, solids.size() / Law.SOLID_STRIDE - 1)
		north = solids[at + 1] + _rng.randf_range(-1.0, 1.0)
		east = solids[at + 2] + _rng.randf_range(-1.0, 1.0)
		top = solids[at + 5] - solids[at + 3]
	var height := 4000.0 if high and _rng.randf() < 0.3 else maxf(top, 0.0) + _rng.randf_range(0.5, 9.0)
	var speed := 1.0
	if pick >= 0.7 and pick < 0.85 and not _hard.is_empty(): # low and slow over a roof or a vehicle, to come to rest on it
		var at: int = _hard[_rng.randi_range(0, _hard.size() - 1)]
		north = solids[at + 1]
		east = solids[at + 2]
		height = solids[at + 5] - solids[at + 3] + _rng.randf_range(0.3, 1.0)
		speed = 0.05
	return PackedFloat64Array([north, east, -height, speed * _rng.randf_range(-20.0, 20.0), speed * _rng.randf_range(-20.0, 20.0),
		speed * _rng.randf_range(-6.0, 6.0)])


## What both laws must refuse, with the same answer and an unchanged state.
func _check_law_refusals(place: Dictionary) -> void:
	var weather: RefCounted = WeatherField.build(_weathers()[5][1]).field
	var config := {start_tick = 0, diameters = PackedFloat64Array([0.35, 0.55, 0.8]), release_all = true, carried = true, pod_scale = 1.0}
	config.merge(place)
	var window := PackedFloat64Array([1, 0, 0, 1, 0, 0, 0.0])
	var laws := _pair_of_laws(config, weather)
	for law: RefCounted in laws:
		law.press(0)
		for tick: int in range(1, 200):
			window[6] = (tick - 1) * Law.H
			law.advance(tick, window)
			if law.next_due() == tick: law.release(tick, PackedFloat64Array([0, 0, -20, 15, 0, 0]), true)
	var before: PackedByteArray = laws[0].snapshot()
	var none := PackedFloat64Array()
	var far := PackedFloat64Array([2.0 * Law.REACH, 0, -20, 0, 0, 0])
	var bad := PackedFloat64Array([0, NAN, -20, 0, 0, 0])
	var calls := {
		repeated_tick = func(law: RefCounted) -> Variant: return law.advance(199, window),
		skipped_tick = func(law: RefCounted) -> Variant: return law.advance(201, window),
		no_turbulence = func(law: RefCounted) -> Variant: return law.advance(200, none),
		nan_turbulence = func(law: RefCounted) -> Variant: return law.advance(200, PackedFloat64Array([NAN, 0, 0, 0, 0, 0, 0])),
		early_release = func(law: RefCounted) -> Variant: return law.release(199, PackedFloat64Array([0, 0, -20, 0, 0, 0]), true),
		press_while_busy = func(law: RefCounted) -> Variant: return law.press(199),
		load_without_seat = func(law: RefCounted) -> Variant: return law.carried_load(199, none, window),
		load_nan_seat = func(law: RefCounted) -> Variant: return law.carried_load(199, bad, window),
		load_without_turbulence = func(law: RefCounted) -> Variant: return law.carried_load(199, far, none),
		short_state = func(law: RefCounted) -> Variant: return law.restore(before.slice(0, before.size() - 8)),
		empty_state = func(law: RefCounted) -> Variant: return law.restore(PackedByteArray()),
	}
	var velocity := (Law.HEAD + Law.MAX_TOYS) * 8
	var toy := Law.HEADER_BYTES
	for edit: Array in [["magic", 0, 1], ["revision", 8, 99], ["future_request", 32, 5000], ["count", 56, 2], ["size", 80, 0.8],
			["load_nan", velocity, NAN], ["state", toy, 77], ["solid", toy + 56, 1 << 40], ["far_toy", toy + Law.SLOT_INTS * 8 + 16, 2.0 * Law.REACH]]:
		var changed: PackedByteArray = before.duplicate()
		if edit[2] is float: changed.encode_double(edit[1], edit[2])
		else: changed.encode_s64(edit[1], edit[2])
		calls["state_" + str(edit[0])] = func(law: RefCounted) -> Variant: return law.restore(changed)
	for name: String in calls:
		var answers := [calls[name].call(laws[0]), calls[name].call(laws[1])]
		_compare("toy_refusal", answers[0], answers[1], name)
		var kept: bool = laws[0].snapshot() == before and laws[1].snapshot() == before
		var refused: bool = answers[0] is int and answers[0] <= 0 or answers[0] is bool and not answers[0] \
			or answers[0] is PackedFloat64Array and answers[0].is_empty()
		_report.toy_drop.refusals[name] = refused and kept
		if not refused or not kept: _failures.append("toy law accepted " + name)
	# Loads of the wrong shape: the native decoder refuses each by name and leaves an empty law.
	var decoded := config.duplicate()
	decoded.weather = WeatherAdapter.snapshot(weather)
	var missing := decoded.duplicate()
	missing.erase("solids")
	var too_many := PackedFloat64Array()
	too_many.resize(Law.MAX_TOYS + 1)
	too_many.fill(0.35)
	var changes := {missing_key = missing, extra_key = {camber_m = 0.1}, text_sizes = {diameters = "0.55"}, no_toys = {diameters = none},
		too_many_toys = {diameters = too_many}, odd_size = {diameters = PackedFloat64Array([0.5])},
		float_start = {start_tick = 0.0}, negative_start = {start_tick = -1}, integer_flag = {carried = 1}, nan_scale = {pod_scale = NAN},
		short_solid = {solids = PackedFloat64Array([0, 0, 0])}, huge_solid = {solids = PackedFloat64Array([0, 0, 0, 0, 1.0e6, 1, 1, 0, 1, 0, 0, 4])},
		unknown_solid = {solids = PackedFloat64Array([9, 0, 0, 0, 1, 1, 1, 0, 1, 0, 0, 4])}, bad_weather = {weather = {}},
		bad_track = {track = {format = "x"}}, bad_lake = {lake = {format = "x"}}}
	for name: String in changes:
		var offered: Dictionary = changes[name] if name == "missing_key" else decoded.merged(changes[name], true)
		var law: RefCounted = ClassDB.instantiate(LAW_CLASS)
		var reason: String = law.configure(offered)
		var empty: bool = not law.press(0) and law.advance(1, window) < 0 and not law.restore(before)
		_report.toy_drop.refusals["load_" + name] = not reason.is_empty() and empty
		if reason.is_empty() or not empty: _failures.append("the native toy law started with " + name)


# ---------------------------------------------------------------- the load on the airplane

## Held from before_step like the follower does: a pull that swings and jumps, cleared and set again on the way.
func _hold(session: Node, tick: int) -> void:
	var k := tick - _load_from_tick
	if k in [30, 31, 32]:
		session.set_carried_load(PackedFloat64Array(), PackedFloat64Array())
	elif k >= 4:
		session.set_carried_load(PackedFloat64Array([-1.5 + sin(k * 0.7), 0.8 * cos(k * 0.4), 3.0 + (12.0 if k == 20 else 0.0)]),
			PackedFloat64Array([-0.04, 0.01, 0.12]))


func _check_carried(flight: Array, regime: String, weather: Dictionary, ticks: int) -> void:
	var name: String = flight[0] + "/" + regime + ("/spatial" if not weather.is_empty() else "")
	var sessions: Array[Node] = []
	for k: int in 3: # reference, native, and the reference without the load
		var session := _circuit_flight(flight, regime, k == 1)
		if session == null: break
		sessions.append(session)
		if not weather.is_empty():
			if not session.setup_weather(weather):
				_failures.append("carried flight weather refused: " + name)
				break
			session.reset()
		_load_from_tick = session.sim.tick
		if k < 2: session.sim.before_step.connect(func(tick: int) -> void: _hold(session, tick))
	if sessions.size() == 3:
		var row := _fly_pair(name, sessions[0], sessions[1], ticks)
		row.backend = str(sessions[1].stage_backend_identity().get("backend", ""))
		row.reason = str(sessions[1].stage_backend_error)
		for tick: int in row.ticks_run:
			sessions[2]._physics_process(sessions[2].sim.dt())
			sessions[2].sim._physics_process(sessions[2].sim.dt())
		row.load_changed_flight = sessions[2].sim.tick == sessions[0].sim.tick and sessions[2].sim.state != sessions[0].sim.state
		_report.toy_drop.flights.append(row)
		if not row.complete or row.owned_ticks < row.ticks_run or row.ticks_run == 0 or not row.load_changed_flight:
			_failures.append("carried flight incomplete: " + str(row))
	for session: Node in sessions: session.free()
