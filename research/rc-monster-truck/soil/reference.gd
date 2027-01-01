## RCV-33.6. Reference for soil.hpp. Each cell is [loose depth, packed depth] in metres.
extends RefCounted

const ROWS := 64
const COLS := 32
const LENGTH := 2
const WIDTH := 4
const AREA := 0.02 * 0.02
const LAYER := 0.04
const RIDGE := 0.016
const DENSITY := 1200.0
const YIELD_MODULUS := 80000.0
const ELASTIC_MODULUS := 300000.0
const MAX_STRAIN := 0.25
const CUTTING_J_M3 := 24000.0
const TIRE_PA_M := 6500.0 / (LENGTH * WIDTH * AREA)
const MU := 0.75
const COHESION := 400.0
const TAN_PHI := 0.45
const MOBILIZED_MPS := 0.05


static func fresh() -> PackedFloat64Array:
	var tray := PackedFloat64Array()
	tray.resize(2 * ROWS * COLS)
	for i in range(0, tray.size(), 2):
		tray[i] = LAYER
	return tray


static func _valid(tray: PackedFloat64Array) -> bool:
	if tray.size() != 2 * ROWS * COLS:
		return false
	for i in range(0, tray.size(), 2):
		var loose := tray[i]
		var packed := tray[i + 1]
		if not is_finite(loose) or not is_finite(packed) or loose < 0 or packed < 0 \
				or packed > MAX_STRAIN * loose or loose - packed - LAYER > RIDGE + 1e-14:
			return false
	return true


static func _pressure(tray: PackedFloat64Array, i: int, intrusion: float, result: PackedFloat64Array) -> float:
	var loose := tray[i]
	var old := tray[i + 1]
	var closure := intrusion + (loose - LAYER)
	if closure <= old:
		return 0.0
	var compliance := 1.0 / TIRE_PA_M + loose / ELASTIC_MODULUS
	if loose > 0.0:
		var pressure := closure / (compliance + loose / YIELD_MODULUS)
		var packed := clampf(loose * (pressure / YIELD_MODULUS), old, MAX_STRAIN * loose)
		tray[i + 1] = packed
		result[4] += 0.5 * AREA * YIELD_MODULUS * (packed * packed - old * old) / loose
	return (closure - tray[i + 1]) / compliance


static func _transfer(tray: PackedFloat64Array, source: int, dest: int, depth: float) -> float:
	var moved := minf(depth, tray[source])
	if moved > 0.0:
		var strain := tray[source + 1] / tray[source]
		tray[source] -= moved
		tray[source + 1] = strain * tray[source]
		tray[dest] += moved
	return moved


static func _share(tray: PackedFloat64Array, dest: int, demand: float) -> float:
	if demand == 0:
		return 0.0
	var height := tray[dest] - tray[dest + 1] - LAYER
	return clampf((RIDGE - height) / demand, 0.0, 1.0)


## Returns a detached candidate and [Fn, Ft_north, Ft_east, shear J, compaction J, moved kg].
static func step(tray: PackedFloat64Array, north: int, east: int, intrusion: float,
		slip_n: float, slip_e: float, dt: float) -> Dictionary:
	if north < 1 or north >= ROWS - LENGTH or east < 1 or east >= COLS - WIDTH \
			or not (intrusion >= -0.1 and intrusion <= 0.06) \
			or not (absf(slip_n) <= 40.0 and absf(slip_e) <= 40.0) \
			or not (dt > 0.0 and dt <= 1.0 / 240.0) or not _valid(tray):
		return {}
	var next := tray.duplicate()
	var result := PackedFloat64Array([0, 0, 0, 0, 0, 0])
	var speed := sqrt(slip_n * slip_n + slip_e * slip_e)
	var cuts := PackedFloat64Array()
	var north_demand := PackedFloat64Array()
	var east_demand := PackedFloat64Array()
	cuts.resize(LENGTH * WIDTH)
	north_demand.resize(WIDTH)
	east_demand.resize(LENGTH)
	var weight := absf(slip_n) / (absf(slip_n) + absf(slip_e)) if speed > 0 else 0.0
	for n in range(north, north + LENGTH):
		for e in range(east, east + WIDTH):
			var i := 2 * (n * COLS + e)
			var pressure := _pressure(next, i, intrusion, result)
			result[0] += pressure * AREA
			if speed == 0.0 or pressure <= 0.0:
				continue
			var stress := MU * pressure
			if next[i] > 0.0:
				stress = minf(stress, COHESION + pressure * TAN_PHI)
			stress *= minf(1.0, speed / MOBILIZED_MPS)
			var force := AREA * stress
			result[1] -= force * (slip_n / speed)
			result[2] -= force * (slip_e / speed)
			result[3] += force * speed * dt
			var cut := minf(next[i], stress * speed * dt / CUTTING_J_M3)
			cuts[(n - north) * WIDTH + e - east] = cut
			north_demand[e - east] += cut * weight
			east_demand[n - north] += cut * (1.0 - weight)

	var lip_n := north + (LENGTH if slip_n > 0.0 else -1)
	var lip_e := east + (WIDTH if slip_e > 0.0 else -1)
	for j in LENGTH:
		for k in WIDTH:
			var cut := cuts[j * WIDTH + k]
			if cut == 0.0:
				continue
			var i := 2 * ((north + j) * COLS + east + k)
			var dest_n := 2 * (lip_n * COLS + east + k)
			var dest_e := 2 * ((north + j) * COLS + lip_e)
			var moved_n := _transfer(next, i, dest_n, cut * weight * _share(tray, dest_n, north_demand[k]))
			var moved_e := _transfer(next, i, dest_e, cut * (1.0 - weight) * _share(tray, dest_e, east_demand[j]))
			result[5] += (moved_n + moved_e) * AREA * DENSITY
	return {"tray": next, "result": result} if _valid(next) else {}


## One to four non-overlapping patches with a common time interval.
## Use the single-patch reference on private copies. Disjoint source and
## receiver regions mean no patch can observe another patch's writes.
static func step_patches(tray: PackedFloat64Array, samples: Array[PackedFloat64Array]) -> Dictionary:
	if samples.is_empty() or samples.size() > 4:
		return {}
	var candidate := tray
	var results := PackedFloat64Array()
	for i in samples.size():
		var s := samples[i]
		if s.size() != 6 or s[5] != samples[0][5] or not (s[0] >= 1 and s[0] < ROWS - LENGTH \
				and s[1] >= 1 and s[1] < COLS - WIDTH) or s[0] != floor(s[0]) or s[1] != floor(s[1]):
			return {}
		for j in i:
			if absf(s[0] - samples[j][0]) < LENGTH + 2 and absf(s[1] - samples[j][1]) < WIDTH + 2:
				return {}
		var patch := step(candidate, int(s[0]), int(s[1]), s[2], s[3], s[4], s[5])
		if patch.is_empty():
			return {}
		candidate = patch.tray
		results.append_array(patch.result)
	return {"tray": candidate, "result": results}
