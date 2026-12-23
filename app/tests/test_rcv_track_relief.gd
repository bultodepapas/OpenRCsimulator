## RCV-52: the circuit's banks and mounds stay off the driven line and the equipment, their slopes are
## exact, the contact envelope covers them, and the plants keep clear of the lane.
extends SceneTree

const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const Vegetation := preload("res://vehicles/ground/track_vegetation.gd")
const EARTHWORKS: Array[String] = ["berm_back_m", "relief_margin_m", "mound_cap_m", "mounds"]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var loaded := Track.load_default()
	_check("the shipped circuit loads with earthworks", loaded.ok and Track.sculpted(loaded.track))
	if not loaded.ok:
		quit(1)
		return
	var track: Dictionary = loaded.track
	var plain := track.duplicate(true)
	for key in EARTHWORKS: plain.erase(key)
	_check("recorded circuits without earthworks stay valid", Track.valid(plain) and not Track.sculpted(plain))
	_lane(track, plain)
	_equipment(track)
	_slopes_and_envelope(track)
	_validation(track)
	_plants(track)
	print("RCV track relief: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _lane(track: Dictionary, plain: Dictionary) -> void:
	var centre := 0.0
	var edge := 0.0
	var apron := 0.0
	var no_access := track.duplicate(true)
	no_access.access.north_min_m = -100.0
	no_access.access.north_max_m = -99.0
	var coverage := 0.0
	for ni in 330:
		for ei in 440:
			var n := 21.0 + ni * 0.1
			var e := -22.0 + ei * 0.1
			var lane := Vegetation.lane_distance(track, n, e)
			if lane > 1.6: continue
			var now := Track.sample(track, n, e)
			var before := Track.sample(plain, n, e)
			var change := absf(now.height_m - before.height_m)
			coverage = maxf(coverage, absf(now.coverage - before.coverage))
			lane = Vegetation.lane_distance(no_access, n, e)
			if lane > 1.6: apron = maxf(apron, change)
			else: edge = maxf(edge, change)
			if lane < 1.0: centre = maxf(centre, change)
	_check("the inner 2 m of the lane keeps its height (%.4f m)" % centre, centre == 0.0)
	_check("mounds stay below 45 mm at the lane edge (%.4f m)" % edge, edge < 0.045)
	_check("the west bank only cambers the access path (%.3f m)" % apron, apron < 0.16)
	_check("earthworks add no dirt grip", coverage == 0.0)


func _equipment(track: Dictionary) -> void:
	var worst := 0.0
	for item: Dictionary in Track.dressing(track):
		if item.part in ["bridge_deck", "bridge_curb"]: continue
		for x: float in [-0.5, 0.0, 0.5]:
			for z: float in [-0.5, 0.0, 0.5]:
				worst = maxf(worst, Track._mound_sample(track, item.north + z * item.length, item.east + x * item.width)[0])
	_check("no mound lifts a barrier, tyre, post, tape or cabinet (%.4f m)" % worst, worst < 0.002)
	for spawn: Dictionary in track.spawns:
		_check("%s starts on unchanged ground" % spawn.id, Track._mound_sample(track, spawn.north_m, spawn.east_m)[0] == 0.0)


func _slopes_and_envelope(track: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 52
	var slope_error := 0.0
	var below := 0
	var outside := 0.0
	var steepest := 0.0
	var bounds := Track.bounds_ne(track)
	var cap := Track.max_height_m(track)
	for i in 6000:
		var n := rng.randf_range(20.0, 56.0)
		var e := rng.randf_range(-28.0, 28.0)
		var sample := Track.sample(track, n, e)
		const STEP := 1.0e-5
		var dn := (float(Track.sample(track, n + STEP, e).height_m) - float(Track.sample(track, n - STEP, e).height_m)) / (2.0 * STEP)
		var de := (float(Track.sample(track, n, e + STEP).height_m) - float(Track.sample(track, n, e - STEP).height_m)) / (2.0 * STEP)
		slope_error = maxf(slope_error, maxf(absf(dn - sample.dn), absf(de - sample.de)))
		if float(sample.coverage) == 0.0:
			steepest = maxf(steepest, sqrt(sample.dn * sample.dn + sample.de * sample.de))
		if n < bounds[0] or n > bounds[1] or e < bounds[2] or e > bounds[3]:
			outside = maxf(outside, absf(sample.height_m))
		var reach := rng.randf_range(0.0, 0.5)
		var near := Track.sample(track, n + rng.randf_range(-reach, reach), e + rng.randf_range(-reach, reach))
		if float(near.height_m) > Track.height_upper_bound(track, n, e, reach) + 1.0e-9 or float(near.height_m) > cap: below += 1
	_check("slopes equal the height's derivative (%s)" % String.num_scientific(slope_error), slope_error < 2.0e-3)
	_check("contact envelopes contain the relief", below == 0)
	_check("the field is untouched outside the declared bounds", outside == 0.0)
	_check("grassed slopes stay below 52 degrees (%.1f)" % rad_to_deg(atan(steepest)), steepest < tan(deg_to_rad(52.0)))


func _validation(track: Dictionary) -> void:
	for change: Array in [["mounds", []], ["mound_cap_m", 0.1], ["relief_margin_m", 1.0], ["berm_back_m", NAN], ["mound_cap_m", null]]:
		var edited := track.duplicate(true)
		if change[1] == null: edited.erase(change[0])
		else: edited[change[0]] = change[1]
		_check("%s = %s" % [change[0], change[1]], Track.valid(edited) == (change[0] == "mounds"))
	var far := track.duplicate(true)
	far.mounds[0].north_m = 60.0
	_check("a mound outside the declared relief is refused", not Track.valid(far))
	var skewed := track.duplicate(true)
	skewed.mounds[0].dir_north = 0.9
	_check("a mound axis must be a unit vector", not Track.valid(skewed))


func _plants(track: Dictionary) -> void:
	var road := func(n: float, e: float) -> Dictionary:
		var sample := Track.sample(track, n, e)
		var scale := 1.0 / sqrt(1.0 + sample.dn * sample.dn + sample.de * sample.de)
		return {height_m = sample.height_m, track_coverage = sample.coverage,
			normal_ned = PackedFloat64Array([-sample.dn * scale, -sample.de * scale, -scale])}
	var high := Vegetation.layout(track, road, "high")
	var low := Vegetation.layout(track, road, "low")
	_check("a full verge grows (%d plants, %d flowers)" % [high.plants.size(), high.blooms.size()],
		high.plants.size() > 3000 and high.blooms.size() > 300)
	_check("plants stay inside the budget (%d triangles)" % high.triangles, high.triangles < Vegetation.MAX_TRIANGLES)
	_check("Low detail thins the verge", low.triangles < 0.5 * high.triangles)
	_check("the layout is deterministic", var_to_bytes(high) == var_to_bytes(Vegetation.layout(track, road, "high")))
	var nearest := INF
	var floating := 0.0
	for plant: Dictionary in high.plants + high.blooms:
		nearest = minf(nearest, Vegetation.lane_distance(track, plant.north, plant.east))
		floating = maxf(floating, absf(plant.up - float(Track.sample(track, plant.north, plant.east).height_m)))
	_check("no plant stands on the driven lane (%.2f m)" % nearest, nearest > 1.55)
	_check("roots follow the slope (%.3f m)" % floating, floating < 0.09)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok: _failures += 1
	print("%s: %s" % ["PASS" if ok else "FAIL", label])
