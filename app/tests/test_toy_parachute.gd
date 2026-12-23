## TPD-10/11/17/18. The toys' reference law, and the native port against it bit by bit when the library has it.
## Run: godot --headless --path app --script res://tests/test_toy_parachute.gd [-- --require-native]
extends SceneTree

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const Drop := preload("res://accessories/parachute/toy_drop.gd")
const Shapes := preload("res://accessories/parachute/toy_shapes.gd")
const WeatherField := preload("res://physics/wind_field.gd")
const Weather := preload("res://sim/native/weather_adapter.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const Surfaces := preload("res://physics/ground_surfaces.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const S := Law.State
const F := Law.Surface

var _checks := 0
var _failures := 0
var _ground := PackedFloat64Array()
var _lake := {}
var _track := {}
var _solids := PackedFloat64Array()
var _calm: RefCounted


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	_calm = _weather({})
	_hatch()
	_settling()
	_drift()
	_places()
	_saved()
	_carried()
	var field: Dictionary = FieldLoader.load_from().field
	_ground = Surfaces.build(Surfaces.load_table().table, field).rects
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	_track = Track.load_default().track
	_solids = Shapes.build(CollisionSetup.build(field, _track).world).solids
	_club()
	_native()
	print("Toy parachute law: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _weather(settings: Dictionary) -> RefCounted:
	var full := {format = "openrc-weather v1", speed_mps = 0.0, from_deg = 0.0, gust_mps = 0.0, gust_up_mps = 0.0,
		gust_duration_s = 2.0, gust_period_s = 6.0, gust_delay_s = 1.0}
	full.merge(settings, true)
	var built: Dictionary = WeatherField.build(full)
	if not built.ok:
		printerr("weather fixture refused: ", built.errors)
	return built.get("field")


func _config(sizes: Array, all := false, extra := {}) -> Dictionary:
	var config := {start_tick = 0, diameters = PackedFloat64Array(sizes), release_all = all, carried = false,
		pod_scale = 1.0, surfaces = PackedFloat64Array(), lake = {}, track = {}, solids = PackedFloat64Array()}
	config.merge(extra, true)
	return config


func _law(config: Dictionary, weather: RefCounted = null) -> RefCounted:
	var law := Law.new()
	var reason := law.configure(config, weather if weather != null else _calm)
	_check("law starts", reason.is_empty(), reason)
	return law


static func _out(n: float, e: float, height: float, vn := 0.0, ve := 0.0, vd := 0.0) -> PackedFloat64Array:
	return PackedFloat64Array([n, e, -height, vn, ve, vd])


## One toy, released at tick 48 from `outlet`; runs `seconds` or until it has settled for `rest` ticks.
func _one(config: Dictionary, outlet: PackedFloat64Array, seconds: float, weather: RefCounted = null) -> RefCounted:
	var law := _law(config, weather)
	law.press(0)
	for tick in range(1, 49):
		law.advance(tick, PackedFloat64Array())
	_check("release", law.release(48, outlet, true) == 1)
	for tick in range(49, 49 + int(seconds * 240.0)):
		if law.advance(tick, PackedFloat64Array()) < 0:
			_check("tick accepted", false, tick)
			break
	return law


static func _row(law: RefCounted, slot: int, at: int, count := 1) -> PackedFloat64Array:
	var first := Law.POSE_HEAD + slot * Law.POSE_STRIDE + at
	return law.poses().slice(first, first + count)


func _hatch() -> void:
	var law := _law(_config([0.55, 0.55, 0.80, 0.35], true))
	for tick in range(1, 101):
		law.advance(tick, PackedFloat64Array())
	_check("press accepted", law.press(100) and not law.press(100) and law.busy())
	var left: Array[int] = []
	var closed := -1
	for tick in range(101, 400):
		_check("tick", law.advance(tick, PackedFloat64Array()) >= 0) if tick % 50 == 0 else law.advance(tick, PackedFloat64Array())
		if law.next_due() == tick:
			_check("released", law.release(tick, _out(0, 0, 100, 15), true) == 1)
			left.append(tick)
		if closed < 0 and not law.busy():
			closed = tick
	_check("batch trace", left == [148, 208, 268, 328] and closed == 376, [left, closed])
	_check("an empty pod ignores a press", law.remaining() == 0 and not law.press(399))
	var full := []
	full.resize(Law.MAX_TOYS)
	full.fill(1.5)
	law = _law(_config(full, true))
	law.press(0)
	for tick in range(1, 49 + 60 * Law.MAX_TOYS):
		law.advance(tick, PackedFloat64Array())
		if law.next_due() == tick:
			law.release(tick, _out(0, 0, 100, 15), true)
	_check("a full pod empties in one go", law.remaining() == 0 and not law.busy())
	var twin := _law(_config(full, true))
	_check("and its state is saved whole", twin.restore(law.snapshot()) and twin.snapshot() == law.snapshot())
	full.append(1.5)
	_check("one more is refused", not Law.new().configure(_config(full), _calm).is_empty())
	law = _law(_config([0.35, 0.55]))
	law.press(0)
	for tick in range(1, 49):
		law.advance(tick, PackedFloat64Array())
	_check("not clear keeps the toy", law.release(48, _out(0, 0, 1), false) == 0 and law.remaining() == 2 and law.busy())
	for tick in range(49, 97):
		law.advance(tick, PackedFloat64Array())
	_check("and closes the hatch", not law.busy() and law.next_due() == -1 and law.press(96))
	_check("a skipped or repeated tick is refused", law.advance(96, PackedFloat64Array()) < 0 and law.advance(98, PackedFloat64Array()) < 0)


func _settling() -> void:
	for size: float in Law.SIZES_M:
		var law := _one(_config([size]), _out(0, 0, 150, 20, 5, -2), 12.0)
		var p := _row(law, 0, 11, 6)
		var speed := (p[5] - p[2]) / Law.H
		var expected := sqrt(2.0 * Law.MASS_KG * Law.GRAVITY / (1.225 * Law.OPEN_CD * PI * size * size / 4.0))
		_check("settling speed %.2f m" % size, absf(speed - expected) < 0.002, [speed, expected])
	var high := _one(_config([0.35]), _out(0, 0, 150), 1.0)
	_check("opens in 0.75 s", _row(high, 0, 8)[0] == 1.0 and _row(high, 0, 0)[0] == S.AIR)


func _drift() -> void:
	var windy := _weather({speed_mps = 4.0, from_deg = 270.0})
	for size: float in Law.SIZES_M:
		var law := _one(_config([size]), _out(0, 0, 100, 0, 4), 10.0, windy)
		var p := _row(law, 0, 14, 3)
		_check("drifts with the wind once", absf(p[1] - 40.0) < 0.05 and absf(p[0]) < 0.001, p)


## Artificial solids on a flat datum: every resting place and the way off it.
func _places() -> void:
	var tree := PackedFloat64Array([Law.Solid.CROWN, 0, 0, -5, 2, 2, 2, 0, 1, 0, 0, F.TREE])
	var hung := 0
	var slipped := 0
	for i in 12:
		var law := _law(_config([0.55], false, {solids = tree, start_tick = i * 7}))
		law.press(i * 7)
		for tick in range(i * 7 + 1, i * 7 + 49):
			law.advance(tick, PackedFloat64Array())
		law.release(i * 7 + 48, _out(0.3, 0.2, 12), true)
		var state := S.AIR
		for tick in range(i * 7 + 49, i * 7 + 49 + 240 * 25):
			law.advance(tick, PackedFloat64Array())
			state = int(_row(law, 0, 0)[0]) if tick % 24 == 0 else state
			if state == S.TREE and tick % 24 == 0:
				hung += 1
		if state == S.GROUND:
			slipped += 1
		else:
			_check("hangs in the leaves", state == S.TREE and _row(law, 0, 16)[0] < -4.0, [state, _row(law, 0, 14, 3)])
	_check("some hang and some slip out", hung > 0 and slipped > 0 and slipped < 9, slipped)
	var unopened := _one(_config([0.55], false, {solids = tree}), _out(0, 0, 9, 0, 0, 20), 3.0)
	_check("an unopened toy falls through leaves", int(_row(unopened, 0, 0)[0]) == S.GROUND, _row(unopened, 0, 0, 4))
	# A hip roof with 27 degree slopes holds; the same roof made steep lets go at the eave.
	var roof := PackedFloat64Array([Law.Solid.ROOF, 0, 0, -3, 5, 1.8, 3.5, 0, 1, 3.43, 3.5, F.ROOF])
	var law := _one(_config([0.80], false, {solids = roof}), _out(1.5, 0, 12), 20.0)
	var p := _row(law, 0, 14, 3)
	_check("rests on the slope", int(_row(law, 0, 0)[0]) == S.REST and int(_row(law, 0, 3)[0]) == F.ROOF
		and absf(-p[2] - (3.0 + 1.8 * (1.0 - 1.5 / 3.5)) - 0.04) < 0.01, p)
	roof[5] = 6.0
	law = _one(_config([0.80], false, {solids = roof}), _out(1.5, 0, 14), 25.0)
	p = _row(law, 0, 14, 3)
	_check("slides off a steep roof", int(_row(law, 0, 0)[0]) == S.GROUND and p[0] > 3.5 and p[0] < 4.5, [_row(law, 0, 0), p])
	# A wall across the wind: the toy loses its sideways speed and goes down along it.
	var wall := PackedFloat64Array([Law.Solid.BOX, 10, 0, -5, 5, 5, 0.5, 0, 1, 0, 0, F.ROOF])
	law = _one(_config([0.55], false, {solids = wall}), _out(0, 0, 8), 25.0, _weather({speed_mps = 5.0, from_deg = 180.0}))
	p = _row(law, 0, 14, 3)
	_check("slides down a wall", int(_row(law, 0, 0)[0]) == S.GROUND and p[0] < 9.5 and p[0] > 9.4, [_row(law, 0, 0), p])
	# Released inside a solid: it leaves the solid instead of sticking to it.
	law = _one(_config([0.55], false, {solids = wall}), _out(10, 0, 5), 8.0)
	_check("a toy released inside a shape falls out of it", int(_row(law, 0, 0)[0]) == S.GROUND, _row(law, 0, 0))
	# The airplane breaks the tree that holds the toy.
	law = _one(_config([0.55], false, {solids = tree}), _out(0.3, 0.2, 9), 2.6)
	if int(_row(law, 0, 0)[0]) == S.TREE:
		law.set_gone(PackedInt32Array([0]))
		_check("a broken tree lets go", law.advance(law.current_tick() + 1, PackedFloat64Array()) & Law.Event.SLIPPED != 0
			and int(_row(law, 0, 0)[0]) == S.AIR)
	else:
		_check("fixture hangs", false, _row(law, 0, 0))
	law = _one(_config([0.55]), _out(0, 0, 4000), 1.0, _scenario("gusty_crosswind_final_v1"))
	_check("outside the weather the toy is lost", int(_row(law, 0, 0)[0]) == S.LOST and law.advance(law.current_tick() + 1, PackedFloat64Array()) == 0)
	law = _one(_config([0.55], false, {lake = {}}), _out(0, 0, -0.4), 0.01, _scenario("gusty_crosswind_final_v1"))
	_check("below the datum the air is still defined", int(_row(law, 0, 0)[0]) == S.GROUND, _row(law, 0, 0))


## A shipped weather: gusty spatial wind, thermals or a travelling wind band.
func _scenario(name: String) -> RefCounted:
	return _weather(JSON.parse_string(FileAccess.get_file_as_string("res://data/scenarios/%s.json" % name)))


func _turbulent() -> RefCounted:
	return _weather({format = "openrc-weather v2", speed_mps = 5.0, from_deg = 40.0, turbulence_rms_mps = [1.2, 1.2, 0.8],
		turbulence_tau_s = 2.0, turbulence_seed = 7})


func _saved() -> void:
	var config := _config([0.35, 0.55, 0.80, 0.55], true)
	var windy := _weather({speed_mps = 3.0, from_deg = 200.0, gust_mps = 2.0})
	var straight := _law(config, windy)
	straight.press(0)
	var split: RefCounted
	for tick in range(1, 2400):
		straight.advance(tick, PackedFloat64Array())
		if split != null:
			split.advance(tick, PackedFloat64Array())
		if straight.next_due() == tick:
			straight.release(tick, _out(tick * 0.1, 0, 8, 20), true)
			if split != null:
				split.release(tick, _out(tick * 0.1, 0, 8, 20), true)
		if tick == 180: # between releases, one toy still opening
			split = _law(config, windy)
			_check("restores mid opening", split.restore(straight.snapshot()) and split.snapshot() == straight.snapshot())
	_check("a restored flight ends in the same bytes", split.snapshot() == straight.snapshot())
	_check("all landed", range(4).all(func(i: int) -> bool: return int(_row(straight, i, 0)[0]) == S.GROUND))
	var bytes: PackedByteArray = straight.snapshot()
	var before: PackedByteArray = bytes.duplicate()
	for edit: Array in [[0, 0], [8, 99], [56, 3], [(Law.HEAD + Law.MAX_TOYS) * 8, NAN], [Law.HEADER_BYTES, 77]]:
		var bad: PackedByteArray = bytes.duplicate()
		if edit[1] is float:
			bad.encode_double(edit[0], edit[1])
		else:
			bad.encode_s64(edit[0], edit[1])
		_check("refuses changed bytes at %d" % edit[0], not straight.restore(bad) and straight.snapshot() == before)
	_check("refuses a short copy", not straight.restore(bytes.slice(0, bytes.size() - 8)))
	_check("refuses another load", not _law(_config([0.35])).restore(bytes))


func _carried() -> void:
	var law := _law(_config([0.55, 0.55, 0.55], false, {carried = true}))
	var level := PackedFloat64Array([0, 0, -50, 20, 0, 0])
	var first: PackedFloat64Array = law.carried_load(0, level, PackedFloat64Array())
	_check("weight and drag at the pod", absf(first[2] - 0.21 * Law.GRAVITY) < 1.0e-9
		and absf(first[0] + 0.5 * 1.225 * Law.POD_CDA * 400.0) < 0.001, first)
	law.advance(1, PackedFloat64Array())
	var pulled: PackedFloat64Array = law.carried_load(1, PackedFloat64Array([0, 0, -50, 20, 0, -2.0 * Law.GRAVITY * Law.H]), PackedFloat64Array())
	_check("three times heavier in a 3 g pull", absf(pulled[2] - 3.0 * 0.21 * Law.GRAVITY) < 0.005, pulled)
	law.advance(2, PackedFloat64Array())
	var hit: PackedFloat64Array = law.carried_load(2, PackedFloat64Array([0, 0, -50, 20, 0, -0.8]), PackedFloat64Array())
	_check("a hard landing is limited to 10 g", absf(hit[2] - 0.21 * (Law.GRAVITY + Law.LOAD_ACCEL_LIMIT)) < 0.05, hit)
	_check("a seat out of the world or without its gusts is refused", law.carried_load(2, PackedFloat64Array([NAN, 0, -50, 20, 0, 0]), PackedFloat64Array()).is_empty()
		and _law(_config([0.55], false, {carried = true}), _turbulent()).carried_load(0, level, PackedFloat64Array()).is_empty())
	_check("a solid larger than the Club is refused", not Law.new().configure(_config([0.55], false,
		{solids = PackedFloat64Array([Law.Solid.BOX, 0, 0, 0, 2.0 * Law.MAX_SOLID_REACH_M, 1, 1, 0, 1, 0, 0, F.ROOF])}), _calm).is_empty())
	law = _law(_config([0.55]))
	law.press(0)
	for tick in range(1, 49):
		law.advance(tick, PackedFloat64Array())
	_check("an outlet out of the world is refused", law.release(48, _out(2.0 * Law.REACH, 0, 10), true) < 0 and law.remaining() == 1)
	_check("Realism off carries nothing", _law(_config([0.55])).carried_load(0, level, PackedFloat64Array()) == PackedFloat64Array([0.0, 0.0, 0.0]))


## The default Club: grass, a mound of the circuit, the lake, its bank, a tree and the clubhouse roof.
func _club() -> void:
	var club := {surfaces = _ground, lake = _lake, track = _track, solids = _solids}
	var law := _one(_config([0.80], false, club), _out(0, 0, 10), 14.0)
	var p := _row(law, 0, 14, 3)
	_check("lands on the runway", int(_row(law, 0, 3)[0]) == F.GROUND and absf(p[2] + Law.PROBE_M) < 0.01, p)
	var best := [0.0, 0.0, 0.0]
	var bounds := Track.bounds_ne(_track)
	for i in 60:
		for j in 60:
			var n := lerpf(bounds[0], bounds[1], i / 59.0)
			var e := lerpf(bounds[2], bounds[3], j / 59.0)
			var height := float(Track.sample(_track, n, e).height_m)
			if height > best[0]:
				best = [height, n, e]
	law = _one(_config([0.80], false, {surfaces = _ground, lake = _lake, track = _track}), _out(best[1], best[2], 10), 14.0)
	p = _row(law, 0, 14, 3)
	_check("lands on the highest dirt", best[0] > 0.5 and absf(-p[2] - Law.PROBE_M - best[0]) < 0.02, [best, p])
	var bank: PackedFloat64Array = _lake.shoreline_ne_m
	var north := 0.0
	var east := 0.0
	for at in range(0, bank.size(), 2):
		north += bank[at] * 2.0 / bank.size()
		east += bank[at + 1] * 2.0 / bank.size()
	law = _one(_config([0.80], false, club), _out(north, east, 10), 16.0, _weather({speed_mps = 3.0, from_deg = 90.0}))
	var early := _row(law, 0, 14, 3)
	_check("floats at the water level", int(_row(law, 0, 0)[0]) == S.WATER
		and absf(early[2] + Law.PROBE_M - float(_lake.water_level_down_m)) < 1.0e-9, early)
	for tick in 240 * 5:
		law.advance(law.current_tick() + 1, PackedFloat64Array())
	p = _row(law, 0, 14, 3)
	_check("and drifts downwind", p[1] < early[1] - 0.3 and absf(p[0] - early[0]) < 0.01, [early, p])
	var seen := {}
	for at in range(0, _solids.size(), Law.SOLID_STRIDE):
		var type := int(_solids[at])
		var surface := int(_solids[at + 11])
		if seen.has([type, surface]) or (type != Law.Solid.CROWN and (type != Law.Solid.ROOF or _solids[at + 5] != 1.8)):
			continue # the clubhouse, not the steep church
		var top := -(_solids[at + 3] - _solids[at + 5])
		law = _one(_config([0.80], false, club), _out(_solids[at + 1] + 0.2, _solids[at + 2] + 0.2, top + 3.0), 6.0)
		seen[[type, surface]] = true
		var state := int(_row(law, 0, 0)[0])
		_check("Club solid type %d holds a toy" % type, state in ([S.TREE, S.AIR, S.GROUND] if type == Law.Solid.CROWN else [S.REST]), [state, _row(law, 0, 14, 3), top])
	_check("the Club has crowns and a roof", seen.size() == 2, seen)


func _native() -> void:
	NativeStage.library_status(true) # loads the installed library, on macOS too
	if not ClassDB.class_exists(Drop.NATIVE_CLASS):
		print("TPD_SKIP the installed library has no toy law")
		_check("native law present", not ("--require-native" in OS.get_cmdline_user_args() or OS.get_environment("OPENRC_REQUIRE_NATIVE") == "1"))
		return
	var club := {surfaces = _ground, lake = _lake, track = _track, solids = _solids}
	var weathers := [_calm, _weather({speed_mps = 6.0, from_deg = 130.0, gust_mps = 3.0, gust_up_mps = 1.0})]
	for name: String in ["gusty_crosswind_final_v1", "convective_core_transect_v1", "traveling_crosswind_final_v1"]:
		weathers.append(_scenario(name))
	weathers.append(_turbulent())
	var ticks := 0
	var same := true
	for which in weathers.size():
		for round_index in 12:
			var rng := RandomNumberGenerator.new()
			rng.seed = which * 1000 + round_index
			var sizes := []
			for i in rng.randi_range(1, Law.MAX_TOYS):
				sizes.append(Law.SIZES_M[rng.randi_range(0, Law.SIZES_M.size() - 1)])
			var config := _config(sizes, round_index % 2 == 0, club)
			config.carried = round_index % 3 == 0
			var slow := _law(config, weathers[which])
			var fast: RefCounted = ClassDB.instantiate(Drop.NATIVE_CLASS)
			var with_weather := config.duplicate()
			with_weather.weather = Weather.snapshot(weathers[which])
			var reason: String = fast.configure(with_weather)
			_check("native law starts", reason.is_empty(), reason)
			var n := rng.randf_range(-70, 110)
			var e := rng.randf_range(-110, 110)
			for tick in range(1, 1200):
				var window := PackedFloat64Array()
				if weathers[which].has_turbulence():
					for axis in 6:
						window.append(sin((tick + axis / 3) * 0.05 + axis % 3))
					window.append((tick - 1) * Law.H)
				if slow.advance(tick, window) != fast.advance(tick, window):
					same = false
				if not slow.busy() and slow.remaining() > 0:
					same = same and slow.press(tick) == fast.press(tick)
				if slow.next_due() == tick:
					var out := _out(n + tick * 0.02, e, rng.randf_range(1.5, 14.0), rng.randf_range(-25, 25), rng.randf_range(-25, 25), rng.randf_range(-8, 8))
					var clear := rng.randf() > 0.1
					same = same and slow.release(tick, out, clear) == fast.release(tick, out, clear)
				if config.carried:
					var seat := _out(n, e, 20, 18, sin(tick * 0.1) * 3.0, cos(tick * 0.07) * 2.0)
					same = same and slow.carried_load(tick, seat, window) == fast.carried_load(tick, seat, window)
				if tick % 97 == 0:
					same = same and slow.snapshot() == fast.snapshot() and slow.poses().to_byte_array() == fast.poses().to_byte_array()
				if tick == 600:
					same = same and fast.restore(slow.snapshot()) and slow.restore(fast.snapshot())
				ticks += 1
				if not same:
					break
			if not same:
				_check("native matches the reference", false, [which, round_index, slow.current_tick()])
				return
	_check("native matches the reference over %d ticks" % ticks, same)
