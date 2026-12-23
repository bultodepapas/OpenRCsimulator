## TPD-11. Cost of one tick of the toys' law with a full pod in the air over the stock Club, both laws, in microseconds.
## Meaningful only on a machine with nothing else running.
## Run: godot --headless --path app --script "$PWD/research/toy-parachute/measure_law_cost.gd" [-- --rounds=20 --toys=12]
extends SceneTree

const Law := preload("res://accessories/parachute/toy_parachute.gd")
const Drop := preload("res://accessories/parachute/toy_drop.gd")
const Shapes := preload("res://accessories/parachute/toy_shapes.gd")
const WeatherField := preload("res://physics/wind_field.gd")
const WeatherConfig := preload("res://physics/wind_config.gd")
const Weather := preload("res://sim/native/weather_adapter.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const Surfaces := preload("res://physics/ground_surfaces.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const TICKS := 1200


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	NativeStage.library_status(true)
	var rounds := 20
	var toys := Law.MAX_TOYS
	for argument: String in OS.get_cmdline_user_args():
		rounds = argument.trim_prefix("--rounds=").to_int() if argument.begins_with("--rounds=") else rounds
		toys = argument.trim_prefix("--toys=").to_int() if argument.begins_with("--toys=") else toys
	var field: Dictionary = FieldLoader.load_from().field
	var track: Dictionary = Track.load_default().track
	var sizes := [] # largest first, so that all are still falling when the last one leaves
	for i in toys:
		sizes.append([1.10, 0.80, 0.55, 0.80][i % 4])
	var place := {start_tick = 0, diameters = PackedFloat64Array(sizes), release_all = true, carried = true, pod_scale = 1.0,
		surfaces = Surfaces.build(Surfaces.load_table().table, field).rects, lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake, track = track,
		solids = Shapes.build(CollisionSetup.build(field, track).world).solids}
	var calm := {format = "openrc-weather v1", speed_mps = 4.0, from_deg = 270.0, gust_mps = 0.0, gust_up_mps = 0.0,
		gust_duration_s = 2.0, gust_period_s = 6.0, gust_delay_s = 1.0}
	for scene: Array in [["steady wind, 40 m", calm, 40.0], ["gusty spatial wind, 40 m", WeatherConfig.preset("spatial-gusty-v1"), 40.0],
			["steady wind, among the trees", calm, 9.0]]:
		var weather: RefCounted = WeatherField.build(scene[1]).field
		for kind: String in ["native", "reference"]:
			if kind == "native" and not ClassDB.class_exists(Drop.NATIVE_CLASS):
				print("no native law in this library")
				continue
			var advance := PackedFloat64Array()
			var pull := PackedFloat64Array()
			for round_index in rounds:
				_fly(kind, place, weather, scene[2], round_index, advance, pull)
			print("%-30s %-10s advance p50 %6.1f p95 %6.1f p99 %6.1f | carried_load p50 %5.1f p95 %5.1f  (%d ticks)" % [scene[0], kind,
				_at(advance, 0.5), _at(advance, 0.95), _at(advance, 0.99), _at(pull, 0.5), _at(pull, 0.95), advance.size()])
	print("%s, %s" % [OS.get_processor_name(), Engine.get_version_info().string])
	quit(0)


## Ticks are counted while all toys are in the air.
func _fly(kind: String, place: Dictionary, weather: RefCounted, height: float, seed_value: int, advance: PackedFloat64Array, pull: PackedFloat64Array) -> void:
	var law: RefCounted = Law.new() if kind == "reference" else ClassDB.instantiate(Drop.NATIVE_CLASS)
	var reason: String = law.configure(place, weather) if kind == "reference" \
		else law.configure(place.merged({weather = Weather.snapshot(weather)}))
	if not reason.is_empty():
		printerr("refused: ", reason)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var none := PackedFloat64Array()
	var n := rng.randf_range(-60.0, 60.0)
	var e := rng.randf_range(-80.0, 80.0)
	law.press(0)
	for tick in range(1, TICKS):
		var from := Time.get_ticks_usec()
		law.advance(tick, none)
		var cost := Time.get_ticks_usec() - from
		if law.next_due() == tick:
			law.release(tick, PackedFloat64Array([n + tick * 0.05, e, -height, 12.0, 2.0, 0.0]), true)
		var seat := PackedFloat64Array([n, e, -30.0, 15.0, 0.0, 0.0])
		from = Time.get_ticks_usec()
		law.carried_load(tick, seat, none)
		var load_cost := Time.get_ticks_usec() - from
		if law.remaining() == 0:
			var rows: PackedFloat64Array = law.poses()
			var flying := true
			for slot in int(rows[4]):
				flying = flying and int(rows[Law.POSE_HEAD + Law.POSE_STRIDE * slot]) == Law.State.AIR
			if flying:
				advance.append(cost)
				pull.append(load_cost)


static func _at(values: PackedFloat64Array, share: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[mini(int(sorted.size() * share), sorted.size() - 1)] if not sorted.is_empty() else NAN
