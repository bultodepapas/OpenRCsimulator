## TPD. Reference law of the toy parachutes: hatch sequence, descent, contact and resting places.
## The native port (research/native-kernel/src/toy_drop.hpp) repeats every operation in this order.
## float64, world NED. It reads the installed field and weather and never touches the airplane.
extends RefCounted

const Terrain := preload("res://physics/ground_terrain.gd")
const Lake := preload("res://physics/lake_surface.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")

## Raise it with any change of motion, contact or saved layout.
const REVISION := 3
const MAGIC := 0x31445054 # "TPD1"
const H := 1.0 / 240.0
const TICK_LIMIT := 1 << 51 # keeps half a tick exact in the weather clock
const REACH := 100000.0 # largest coordinate, speed or saved value accepted, so the broad search stays small
const MAX_TOYS := 12

# Estimates for a small plastic figure under a cloth canopy.
const MASS_KG := 0.050
const PACKED_CDA := 0.002
const OPEN_CD := 1.2
const GRAVITY := 9.80665
const PROBE_M := 0.035
const SIZES_M: Array[float] = [0.25, 0.35, 0.55, 0.80, 1.10, 1.50]

const OPEN_TICKS := 48
const STAGGER := 60
const CLOSE_TICKS := 48
const PACKED_TICKS := 36
const INFLATE_TICKS := 144
const COLLAPSE_TICKS := 96

const PART_M := 0.02
const MAX_PARTS := 32
const BISECTIONS := 12

# Resting places, drawn and told by presentation. Estimated for play, not measured.
const CATCH_FILL := 0.3 # an unopened toy falls through leaves
const SINK_MIN_M := 0.3
const SINK_RANGE_M := 0.5
const SINK_TICKS := 120
const SLIP_ONE_IN := 4
const SLIP_MIN_TICKS := 720
const SLIP_RANGE_TICKS := 1680
const REST_NORMAL_UP := 0.8
const ROOF_SLIDE_MPS := 0.7
const WALL_SLIDE_MPS := 1.2
const SLIDE_LEAVE_M := 0.03
const DRIFT_SHARE := 0.06
const DRIFT_MAX_MPS := 0.3
const DRIFT_STEP_M := 1.0
const DRIFT_STEPS := 60

# Realism, estimated for a smooth 11 x 7 cm pod.
const POD_MASS_KG := 0.060
const POD_CDA := 0.0017
const HATCH_CDA := 0.0010
const LOAD_ACCEL_LIMIT := 98.0665

enum State { STOWED, AIR, GROUND, TREE, REST, WATER, SLIDE, LOST }
enum Surface { NONE, GROUND, WATER, TREE, ROOF, VEHICLE, OBJECT }
enum Solid { BOX, CAPSULE, CROWN, ROOF }
enum Flag { THROUGH_TREES = 1, REFILLING = 2 }
## Event bits returned by advance().
enum Event { CONTACT = 1, OPENED = 2, LOST = 4, SLIPPED = 8 }

# One solid: type, north, east, down, half x, half up (or half length), half z (or radius), sin, cos, run x, run z, surface.
const SOLID_STRIDE := 12
const CELL_M := 8.0
const MAX_SOLID_REACH_M := 1000.0

# Saved layout, little endian: HEAD int64, REAL float64, then one record per released toy.
const HEAD := 10
const REAL := MAX_TOYS + 4 # diameters, the load's last velocity and whether it is known
const SLOT_INTS := 9
const SLOT_REALS := 18
const HEADER_BYTES := (HEAD + REAL) * 8
const SLOT_BYTES := (SLOT_INTS + SLOT_REALS) * 8

# poses(): header, then one row per toy. See toy_drop.gd for the names.
const POSE_HEAD := 8
const POSE_STRIDE := 28

var _diameters := PackedFloat64Array()
var _release_all := false
var _carried := false # Realism
var _pod_scale := 1.0
var _start := 0
var _tick := 0
var _request := -1
var _first := 0
var _cancel := -1
var _load_velocity := PackedFloat64Array([0.0, 0.0, 0.0])
var _load_known := false
# Released toys are a prefix. A record is replaced, never edited, once it is stored here.
var _slots: Array[Dictionary] = []
var _before: Array[Dictionary] = []
var _door_before := 0.0

var _weather: RefCounted
var _turbulent := false
var _surfaces := PackedFloat64Array()
var _lake := {}
var _track := {}
var _track_bounds := PackedFloat64Array()
var _flat_top := 0.0
var _track_top := 0.0
var _solids := PackedFloat64Array()
var _boxes := PackedFloat64Array() # n min, n max, e min, e max, d min, d max
var _cells := {}
var _gone := PackedByteArray() # solids the airplane has broken


func current_tick() -> int:
	return _tick


func remaining() -> int:
	return _diameters.size() - _slots.size()


func busy() -> bool:
	return _request >= 0 and _tick < _close_start() + CLOSE_TICKS


## The tick at which the next toy leaves, or -1.
func next_due() -> int:
	if _request < 0 or _cancel >= 0 or _slots.size() - _first >= _batch_size():
		return -1
	return _request + OPEN_TICKS + (_slots.size() - _first) * STAGGER


static func backend() -> String:
	return "reference"


## config: start_tick, diameters, release_all, carried, pod_scale, surfaces, lake, track, solids and weather. `weather` is the
## native snapshot; the reference reads the live provider it came from. Returns a reason, or "" when ready.
func configure(config: Dictionary, weather: RefCounted) -> String:
	_diameters = PackedFloat64Array()
	var sizes: Variant = config.get("diameters")
	var start: Variant = config.get("start_tick")
	if not sizes is PackedFloat64Array or sizes.is_empty() or sizes.size() > MAX_TOYS:
		return "one to twelve sizes are required"
	for size: float in sizes:
		if size not in SIZES_M:
			return "unknown size"
	if not start is int or start < 0 or start >= TICK_LIMIT:
		return "invalid start tick"
	if not config.get("release_all") is bool or not config.get("carried") is bool:
		return "invalid release mode"
	if not config.get("pod_scale") is float or not is_finite(config.pod_scale) or config.pod_scale < 0.5 or config.pod_scale > 5.0:
		return "invalid pod scale"
	if weather == null or not config.get("surfaces") is PackedFloat64Array or not Terrain.is_valid_surface_table(config.surfaces):
		return "invalid weather or ground"
	if not config.get("lake") is Dictionary or not config.get("track") is Dictionary:
		return "invalid lake or circuit"
	if not config.get("solids") is PackedFloat64Array or not _index(config.solids):
		return "invalid collision shapes"
	_weather = weather
	_turbulent = weather.has_turbulence()
	_surfaces = config.surfaces
	_lake = config.lake
	_track = config.track
	_track_bounds = Track.bounds_ne(_track) if not _track.is_empty() else PackedFloat64Array()
	_flat_top = Terrain.max_height_validated(_surfaces)
	_track_top = _flat_top + Track.max_height_m(_track)
	_release_all = config.release_all
	_carried = config.carried
	_pod_scale = config.pod_scale
	_start = start
	_tick = start
	_request = -1
	_first = 0
	_cancel = -1
	_load_velocity = PackedFloat64Array([0.0, 0.0, 0.0])
	_load_known = false
	_slots = []
	_before = []
	_door_before = 0.0
	_diameters = sizes.duplicate()
	return ""


# ---- hatch ----

func _batch_size() -> int:
	return _diameters.size() - _first if _release_all else mini(1, _diameters.size() - _first)


func _close_start() -> int:
	return _cancel if _cancel >= 0 else _request + OPEN_TICKS + (_batch_size() - 1) * STAGGER


func _door() -> float:
	if not busy():
		return 0.0
	var opened := minf(1.0, float((_cancel - 1 if _cancel >= 0 else _tick) - _request) / OPEN_TICKS)
	return opened * (1.0 - float(maxi(0, _tick - _close_start())) / CLOSE_TICKS)


## A press at the current tick. False when the hatch is moving or the pod is empty.
func press(at: int) -> bool:
	if at != _tick or busy() or remaining() == 0:
		return false
	_request = at
	_first = _slots.size()
	_cancel = -1
	return true


## The due toy leaves from `outlet` (position and velocity NED), or the batch ends when it is not clear.
## Returns 1 released, 0 stopped, -1 refused.
func release(at: int, outlet: PackedFloat64Array, clear: bool) -> int:
	if at != _tick or next_due() != at or outlet.size() != 6 or not _within_reach(outlet):
		return -1
	if not clear:
		_cancel = at
		return 0
	var slot := {state = State.AIR, separated = at, from = at, hit = -1, cloth = -1, slip = -1,
		surface = Surface.NONE, solid = -1, flags = 0, fraction = 0.0, fill = 0.0,
		position = outlet.slice(0, 3), velocity = outlet.slice(3, 6),
		flow = PackedFloat64Array([-outlet[3], -outlet[4], -outlet[5]]),
		normal = PackedFloat64Array([0.0, 0.0, -1.0]), extra = PackedFloat64Array([0.0, 0.0, 0.0, 0.0])}
	_slots = _slots.duplicate()
	_slots.append(slot)
	return 1


# ---- one tick ----

## Moves every toy outside from tick-1 to `at`. `turbulence` is the finished interval's window (start, end, start
## time), or empty. Returns event bits, or -1 when an input or result is invalid.
func advance(at: int, turbulence: PackedFloat64Array) -> int:
	if _diameters.is_empty() or at != _tick + 1 or at >= TICK_LIMIT:
		return -1
	if _turbulent and (turbulence.size() != 7 or not _all_finite(turbulence)):
		return -1
	_before = _slots
	_door_before = _door()
	var next := _slots
	var events := 0
	for i in _slots.size():
		var slot := _slots[i]
		var moved := slot
		if slot.solid >= 0 and _gone[slot.solid] and slot.state in [State.TREE, State.REST, State.SLIDE]:
			moved = _let_go(slot, at, PackedFloat64Array([0.0, 0.0, 0.0]), 0)
			events |= Event.SLIPPED
		else: match slot.state:
			State.AIR:
				moved = _fall(slot, _diameters[i], at, turbulence)
			State.SLIDE:
				moved = _slide(slot, at)
			State.TREE:
				if slot.slip == at:
					moved = _let_go(slot, at, PackedFloat64Array([0.0, 0.0, 0.0]), Flag.THROUGH_TREES)
					events |= Event.SLIPPED
		if moved.is_empty():
			_tick = at # a fault: the caller retires the toys
			return -1
		if is_same(moved, slot):
			continue
		if moved.hit == at and moved.state not in [State.AIR, State.LOST]:
			moved = _settle(moved, i, at)
			events |= Event.CONTACT
		if moved.state == State.LOST and slot.state != State.LOST:
			events |= Event.LOST
		if moved.state == State.AIR and at - moved.from == PACKED_TICKS + INFLATE_TICKS:
			events |= Event.OPENED
		if is_same(next, _slots):
			next = _slots.duplicate()
		next[i] = moved
	_slots = next
	_tick = at
	return events


static func _fill(age_ticks: float) -> float:
	var x := clampf((age_ticks - PACKED_TICKS) / INFLATE_TICKS, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## Wind (three) and density at a point, never sampled below the field datum. Empty outside the weather's domain.
func _air(position: PackedFloat64Array, time_s: float, turbulence: PackedFloat64Array) -> PackedFloat64Array:
	var at := PackedFloat64Array([position[0], position[1], minf(position[2], 0.0)])
	var wind: PackedFloat64Array = _weather.sample_world(at, time_s)
	if wind.size() != 3 or not _all_finite(wind):
		return PackedFloat64Array()
	if _turbulent:
		var share := clampf((time_s - turbulence[6]) / H, 0.0, 1.0)
		for axis: int in 3:
			wind[axis] += turbulence[axis] + share * (turbulence[3 + axis] - turbulence[axis])
	var density: float = _weather.air_density(at[2])
	if not is_finite(density) or density <= 0.0:
		return PackedFloat64Array()
	return PackedFloat64Array([wind[0], wind[1], wind[2], density])


# Gravity split around exact quadratic drag in the midpoint's frozen air.
func _fall(slot: Dictionary, diameter: float, at: int, turbulence: PackedFloat64Array) -> Dictionary:
	var p: PackedFloat64Array = slot.position
	var v: PackedFloat64Array = slot.velocity
	var half := H * 0.5
	var mid := PackedFloat64Array([p[0] + v[0] * half, p[1] + v[1] * half, p[2] + v[2] * half])
	var air := _air(mid, (_tick + 0.5) * H, turbulence)
	if air.is_empty():
		return _lost(slot, at)
	var fill := _fill(_tick - slot.from + 0.5)
	var cda := PACKED_CDA + fill * (OPEN_CD * PI * diameter * diameter / 4.0 - PACKED_CDA)
	var half_g := 0.5 * GRAVITY * H
	var n := v[0] - air[0]
	var e := v[1] - air[1]
	var d := v[2] + half_g - air[2]
	var k := air[3] * cda / (2.0 * MASS_KG)
	var divisor := 1.0 + k * sqrt(n * n + e * e + d * d) * H
	var velocity := PackedFloat64Array([air[0] + n / divisor, air[1] + e / divisor, air[2] + d / divisor + half_g])
	var to := PackedFloat64Array([p[0] + (v[0] + velocity[0]) * half, p[1] + (v[1] + velocity[1]) * half,
		p[2] + (v[2] + velocity[2]) * half])
	if not _all_finite(velocity) or not _all_finite(to):
		return {}
	var next := slot.duplicate()
	next.position = to
	next.velocity = velocity
	next.flow = PackedFloat64Array([air[0] - velocity[0], air[1] - velocity[1], air[2] - velocity[2]])
	var catches: bool = fill >= CATCH_FILL and not (slot.flags & Flag.THROUGH_TREES)
	var hit := _first_hit(p, to, catches, -1)
	if hit.is_empty():
		return next
	next.fraction = hit.fraction
	next.fill = _fill(_tick - slot.from + hit.fraction)
	next.position = hit.position
	next.flow = PackedFloat64Array([air[0], air[1], air[2]])
	next.velocity = PackedFloat64Array([0.0, 0.0, 0.0])
	next.hit = at
	next.cloth = at
	next.surface = hit.surface
	next.solid = hit.solid
	next.normal = hit.normal
	next.state = hit.state
	return next


func _lost(slot: Dictionary, at: int) -> Dictionary:
	var next := slot.duplicate()
	next.state = State.LOST
	next.hit = at
	next.fill = _fill(_tick - slot.from)
	next.velocity = PackedFloat64Array([0.0, 0.0, 0.0])
	return next


func _let_go(slot: Dictionary, at: int, velocity: PackedFloat64Array, flag: int) -> Dictionary:
	var next := slot.duplicate()
	next.position = _place(slot, at)
	next.velocity = velocity
	next.state = State.AIR
	next.from = at
	next.slip = -1
	next.solid = -1
	next.surface = Surface.NONE
	next.normal = PackedFloat64Array([0.0, 0.0, -1.0])
	next.flags = slot.flags | flag | Flag.REFILLING
	return next


# Down a wall or a steep roof at a steady speed until the surface ends or something else holds the toy.
func _slide(slot: Dictionary, at: int) -> Dictionary:
	var p: PackedFloat64Array = slot.position
	var x: PackedFloat64Array = slot.extra
	var step := x[3] * H
	var to := PackedFloat64Array([p[0] + x[0] * step, p[1] + x[1] * step, p[2] + x[2] * step])
	var hit := _first_hit(p, to, false, slot.solid)
	var next := slot.duplicate()
	if not hit.is_empty():
		next.position = hit.position
		next.hit = at
		next.fraction = hit.fraction
		next.surface = hit.surface
		next.solid = hit.solid
		next.normal = hit.normal
		next.state = hit.state
		return next
	next.position = to
	if _distance(slot.solid, to)[0] > PROBE_M + SLIDE_LEAVE_M:
		return _let_go(next, at, PackedFloat64Array([x[0] * x[3], x[1] * x[3], x[2] * x[3]]), 0)
	return next


# Decides once, at contact, how the toy spends the rest of its time there.
func _settle(slot: Dictionary, index: int, at: int) -> Dictionary:
	var next := slot.duplicate()
	var p: PackedFloat64Array = slot.position
	match slot.state:
		State.TREE:
			var dice := _random(index, slot.separated)
			var sink := SINK_MIN_M + SINK_RANGE_M * (float(dice & 0xffff) / 65535.0)
			var ground := _ground(p[0], p[1])
			sink = clampf(-ground[0] - PROBE_M - p[2], 0.0, sink)
			next.extra = PackedFloat64Array([sink, 0.0, 0.0, 0.0])
			if (dice >> 16) % SLIP_ONE_IN == 0:
				next.slip = at + SLIP_MIN_TICKS + (dice >> 18) % SLIP_RANGE_TICKS
		State.WATER:
			var speed := sqrt(slot.flow[0] * slot.flow[0] + slot.flow[1] * slot.flow[1])
			var drift := minf(DRIFT_MAX_MPS, DRIFT_SHARE * speed)
			if drift > 0.001:
				var north: float = slot.flow[0] / speed
				var east: float = slot.flow[1] / speed
				var reach := 0.0
				for step in DRIFT_STEPS:
					var ahead := reach + DRIFT_STEP_M
					if not _in_water(p[0] + north * ahead, p[1] + east * ahead):
						break
					reach = ahead
				next.extra = PackedFloat64Array([north * drift, east * drift, reach / drift, 0.0])
			else:
				next.extra = PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
		State.SLIDE:
			var normal: PackedFloat64Array = slot.normal
			var n := -normal[2] * normal[0]
			var e := -normal[2] * normal[1]
			var d := 1.0 - normal[2] * normal[2]
			var length := sqrt(n * n + e * e + d * d)
			if normal[2] < -0.1 and length > 0.0:
				next.extra = PackedFloat64Array([n / length, e / length, d / length, ROOF_SLIDE_MPS])
			else:
				next.extra = PackedFloat64Array([0.0, 0.0, 1.0, WALL_SLIDE_MPS])
	return next


## Where a resting toy is at `at`; only leaves and water move it.
func _place(slot: Dictionary, at: int) -> PackedFloat64Array:
	var p: PackedFloat64Array = slot.position
	if slot.state == State.TREE:
		var x := clampf(float(at - slot.hit) / SINK_TICKS, 0.0, 1.0)
		return PackedFloat64Array([p[0], p[1], p[2] + slot.extra[0] * (x * x * (3.0 - 2.0 * x))])
	if slot.state == State.WATER:
		var time := minf((at - slot.hit) * H, slot.extra[2])
		return PackedFloat64Array([p[0] + slot.extra[0] * time, p[1] + slot.extra[1] * time, p[2]])
	return p


## The same number for the same toy and release, in both laws and in replay (Murmur3 finalizer, 32 bits).
static func _random(index: int, separated: int) -> int:
	var h := ((index + 1) * 73856093) ^ ((separated & 0xffffffff) * 19349663)
	h &= 0xffffffff
	h ^= h >> 16
	h = (h * 0x85ebca6b) & 0xffffffff
	h ^= h >> 13
	h = (h * 0xc2b2ae35) & 0xffffffff
	return h ^ (h >> 16)


# ---- ground, water and solids ----

func _ground(north: float, east: float) -> PackedFloat64Array:
	var sample := Terrain.sample_validated(north, east, _surfaces, _lake)
	return sample if _track.is_empty() else Track.composed(sample, _track, north, east).slice(0, 3)


func _in_water(north: float, east: float) -> bool:
	return not _lake.is_empty() and float(Lake.sample_covered_terrain_validated(_lake, north, east) \
		.get("signed_shore_distance_m", -1.0)) >= 0.0


func _ground_top(from: PackedFloat64Array, to: PackedFloat64Array) -> float:
	if _track.is_empty() or maxf(from[0], to[0]) < _track_bounds[0] or minf(from[0], to[0]) > _track_bounds[1] \
			or maxf(from[1], to[1]) < _track_bounds[2] or minf(from[1], to[1]) > _track_bounds[3]:
		return _flat_top
	return _track_top


## First contact on the straight path, or {}. Parts of at most 2 cm, then bisection. A solid that already holds the
## start point is ignored for this tick, so a toy released inside a shape simply leaves it.
func _first_hit(from: PackedFloat64Array, to: PackedFloat64Array, catches: bool, skip: int) -> Dictionary:
	var low := maxf(from[2], to[2]) + PROBE_M >= -_ground_top(from, to)
	var near := _near(from, to, catches, skip)
	if not low and near.is_empty():
		return {}
	var dn := to[0] - from[0]
	var de := to[1] - from[1]
	var dd := to[2] - from[2]
	if low and _touches_ground(from):
		return _hit_at(from, 0.0, low, near)
	var parts := clampi(ceili(sqrt(dn * dn + de * de + dd * dd) / PART_M), 1, MAX_PARTS)
	for part in range(1, parts + 1):
		var high := float(part) / parts
		if not _touches(from, dn, de, dd, high, low, near):
			continue
		var free := float(part - 1) / parts
		for pass_index in BISECTIONS:
			var middle := 0.5 * (free + high)
			if _touches(from, dn, de, dd, middle, low, near):
				high = middle
			else:
				free = middle
		return _hit_at(PackedFloat64Array([from[0] + dn * high, from[1] + de * high, from[2] + dd * high]), high, low, near)
	return {}


func _touches(from: PackedFloat64Array, dn: float, de: float, dd: float, f: float, low: bool, near: PackedInt32Array) -> bool:
	var p := PackedFloat64Array([from[0] + dn * f, from[1] + de * f, from[2] + dd * f])
	if low and _touches_ground(p):
		return true
	for index: int in near:
		if _distance(index, p)[0] <= PROBE_M:
			return true
	return false


## Height above the datum of the ground or still water under a point.
func _support(p: PackedFloat64Array) -> float:
	var height := _ground(p[0], p[1])[0]
	if not _lake.is_empty() and height < -float(_lake.water_level_down_m) and _in_water(p[0], p[1]):
		return -float(_lake.water_level_down_m)
	return height


func _touches_ground(p: PackedFloat64Array) -> bool:
	return p[2] + PROBE_M >= -_support(p)


func _hit_at(p: PackedFloat64Array, fraction: float, low: bool, near: PackedInt32Array) -> Dictionary:
	if low and _touches_ground(p):
		var ground := _ground(p[0], p[1])
		var height := _support(p)
		var wet := height != ground[0]
		var length := sqrt(1.0 + ground[1] * ground[1] + ground[2] * ground[2])
		return {fraction = fraction, solid = -1, state = State.WATER if wet else State.GROUND,
			surface = Surface.WATER if wet else Surface.GROUND,
			position = PackedFloat64Array([p[0], p[1], -height - PROBE_M]),
			normal = PackedFloat64Array([0.0, 0.0, -1.0]) if wet \
				else PackedFloat64Array([-ground[1] / length, -ground[2] / length, -1.0 / length])}
	var best := -1
	var least := INF
	var normal := PackedFloat64Array()
	for index: int in near:
		var found := _distance(index, p)
		if found[0] < least:
			least = found[0]
			best = index
			normal = found.slice(1, 4)
	var surface := int(_solids[best * SOLID_STRIDE + 11])
	var state := State.TREE if surface == Surface.TREE else State.REST if normal[2] <= -REST_NORMAL_UP else State.SLIDE
	return {fraction = fraction, solid = best, state = state, surface = surface, position = p, normal = normal}


# Solids whose bounds the path crosses, in ascending order, without those that already hold its start.
func _near(from: PackedFloat64Array, to: PackedFloat64Array, catches: bool, skip: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if _cells.is_empty():
		return out
	var lo := PackedFloat64Array([minf(from[0], to[0]) - PROBE_M, minf(from[1], to[1]) - PROBE_M, minf(from[2], to[2]) - PROBE_M])
	var hi := PackedFloat64Array([maxf(from[0], to[0]) + PROBE_M, maxf(from[1], to[1]) + PROBE_M, maxf(from[2], to[2]) + PROBE_M])
	for north in range(floori(lo[0] / CELL_M), floori(hi[0] / CELL_M) + 1):
		for east in range(floori(lo[1] / CELL_M), floori(hi[1] / CELL_M) + 1):
			for index: int in _cells.get((north + 32768) * 65536 + east + 32768, PackedInt32Array()):
				var b := index * 6
				if index == skip or _gone[index] or _boxes[b] > hi[0] or _boxes[b + 1] < lo[0] or _boxes[b + 2] > hi[1] \
						or _boxes[b + 3] < lo[1] or _boxes[b + 4] > hi[2] or _boxes[b + 5] < lo[2] or index in out:
					continue
				var leaves := int(_solids[index * SOLID_STRIDE + 11]) == Surface.TREE
				if leaves and not catches:
					continue
				if not leaves and _distance(index, from)[0] <= PROBE_M:
					continue
				out.append(index)
	out.sort()
	return out


## Signed distance from a point to a solid, and the outward normal: [distance, n, e, d]. Corners round outwards.
func _distance(index: int, p: PackedFloat64Array) -> PackedFloat64Array:
	var at := index * SOLID_STRIDE
	var dn := p[0] - _solids[at + 1]
	var de := p[1] - _solids[at + 2]
	var up := _solids[at + 3] - p[2]
	var hx := _solids[at + 4]
	var hy := _solids[at + 5]
	var hz := _solids[at + 6]
	var type := int(_solids[at])
	if type == Solid.CAPSULE:
		var over := up - clampf(up, -hy, hy)
		var length := sqrt(dn * dn + de * de + over * over)
		if length <= 1.0e-9:
			return PackedFloat64Array([-hz, 0.0, 0.0, -1.0])
		return PackedFloat64Array([length - hz, dn / length, de / length, -over / length])
	var s := _solids[at + 7]
	var c := _solids[at + 8]
	var x := -s * dn + c * de
	var z := -c * dn - s * de
	if type == Solid.CROWN:
		# An egg inside the box, wide at the bottom. The value is a share, scaled to metres by the smallest half axis.
		var wide := 1.0 - 0.25 * clampf(up / hy, -1.0, 1.0)
		var q := sqrt((x * x) / (hx * hx * wide) + (up * up) / (hy * hy) + (z * z) / (hz * hz * wide))
		return PackedFloat64Array([(q - 1.0) * minf(hx, minf(hy, hz)) + PROBE_M, 0.0, 0.0, -1.0])
	var ax := absf(x)
	var az := absf(z)
	var side := 1.0 if x >= 0.0 else -1.0
	var front := 1.0 if z >= 0.0 else -1.0
	if type == Solid.BOX:
		var gx := ax - hx
		var gy := absf(up) - hy
		var gz := az - hz
		if gy >= gx and gy >= gz:
			return PackedFloat64Array([gy, 0.0, 0.0, -1.0 if up >= 0.0 else 1.0])
		if gx >= gz:
			return PackedFloat64Array([gx, -s * side, c * side, 0.0])
		return PackedFloat64Array([gz, -c * front, -s * front, 0.0])
	# Hip or gable roof on its eaves: hy is the rise and run x / run z the horizontal length of each slope.
	var run_x := _solids[at + 9]
	var run_z := _solids[at + 10]
	var lx := sqrt(hy * hy + run_x * run_x)
	var lz := sqrt(hy * hy + run_z * run_z)
	var fx := (hy * ax + run_x * up - hy * hx) / lx
	var fz := (hy * az + run_z * up - hy * hz) / lz
	if -up >= fx and -up >= fz:
		return PackedFloat64Array([-up, 0.0, 0.0, 1.0])
	if fx >= fz:
		return PackedFloat64Array([fx, -s * side * hy / lx, c * side * hy / lx, -run_x / lx])
	return PackedFloat64Array([fz, -c * front * hy / lz, -s * front * hy / lz, -run_z / lz])


func _index(solids: PackedFloat64Array) -> bool:
	_solids = PackedFloat64Array()
	_boxes = PackedFloat64Array()
	_cells = {}
	_gone = PackedByteArray()
	if solids.size() % SOLID_STRIDE != 0 or solids.size() > SOLID_STRIDE * 65536 or not _all_finite(solids):
		return false
	for at in range(0, solids.size(), SOLID_STRIDE):
		var type := int(solids[at])
		if solids[at] != type or type < 0 or type > Solid.ROOF or solids[at + 4] < 0.0 or solids[at + 5] < 0.0 \
				or solids[at + 6] <= 0.0 or (type != Solid.CAPSULE and (solids[at + 4] <= 0.0 or solids[at + 5] <= 0.0)) \
				or int(solids[at + 11]) < Surface.TREE or int(solids[at + 11]) > Surface.OBJECT \
				or solids[at + 9] < 0.0 or solids[at + 10] < 0.0 \
				or absf(solids[at + 1]) > REACH or absf(solids[at + 2]) > REACH:
			return false
		var hx := solids[at + 4]
		var hz := solids[at + 6]
		var reach_n := hz
		var reach_e := hz
		var top := solids[at + 3] - solids[at + 5]
		var bottom := solids[at + 3] + solids[at + 5]
		if type == Solid.CAPSULE:
			top -= hz
			bottom += hz
		else:
			# The egg is up to 12 % wider than its half axes at the bottom.
			var grow := 1.12 if type == Solid.CROWN else 1.0
			reach_n = (absf(solids[at + 7]) * hx + absf(solids[at + 8]) * hz) * grow
			reach_e = (absf(solids[at + 8]) * hx + absf(solids[at + 7]) * hz) * grow
			if type == Solid.ROOF:
				bottom = solids[at + 3]
		if reach_n > MAX_SOLID_REACH_M or reach_e > MAX_SOLID_REACH_M:
			return false
		var box := PackedFloat64Array([solids[at + 1] - reach_n, solids[at + 1] + reach_n,
			solids[at + 2] - reach_e, solids[at + 2] + reach_e, top, bottom])
		_boxes.append_array(box)
		var index := at / SOLID_STRIDE
		for north in range(floori(box[0] / CELL_M), floori(box[1] / CELL_M) + 1):
			for east in range(floori(box[2] / CELL_M), floori(box[3] / CELL_M) + 1):
				var key := (north + 32768) * 65536 + east + 32768
				if not _cells.has(key):
					_cells[key] = PackedInt32Array()
				_cells[key].append(index)
	_solids = solids
	_gone.resize(solids.size() / SOLID_STRIDE)
	return true


## Broken scenery no longer stops or holds a toy. Give the whole list each time.
func set_gone(indices: PackedInt32Array) -> void:
	_gone.fill(0)
	for index: int in indices:
		if index >= 0 and index < _gone.size():
			_gone[index] = 1


# ---- Realism ----

## Weight and drag of the pod and the toys aboard, as one NED force at the pod, held for the next tick.
## seat: position and velocity NED of the pod. Zeros when Realism is off.
func carried_load(at: int, seat: PackedFloat64Array, turbulence: PackedFloat64Array) -> PackedFloat64Array:
	var none := PackedFloat64Array([0.0, 0.0, 0.0])
	if not _carried:
		return none
	if at != _tick or seat.size() != 6 or not _all_finite(seat) \
			or (_turbulent and (turbulence.size() != 7 or not _all_finite(turbulence))):
		return PackedFloat64Array()
	var air := _air(seat.slice(0, 3), at * H, turbulence)
	var velocity := seat.slice(3, 6)
	var pull := PackedFloat64Array([0.0, 0.0, 0.0])
	if _load_known:
		for axis in 3:
			pull[axis] = (velocity[axis] - _load_velocity[axis]) / H
		var size := sqrt(pull[0] * pull[0] + pull[1] * pull[1] + pull[2] * pull[2])
		if size > LOAD_ACCEL_LIMIT:
			for axis in 3:
				pull[axis] *= LOAD_ACCEL_LIMIT / size
	_load_velocity = velocity
	_load_known = true
	var mass := POD_MASS_KG + MASS_KG * remaining()
	var force := PackedFloat64Array([-mass * pull[0], -mass * pull[1], mass * (GRAVITY - pull[2])])
	if not air.is_empty():
		var n := air[0] - velocity[0]
		var e := air[1] - velocity[1]
		var d := air[2] - velocity[2]
		var area := (POD_CDA + HATCH_CDA * _door()) * _pod_scale * _pod_scale
		var push := 0.5 * air[3] * area * sqrt(n * n + e * e + d * d)
		force = PackedFloat64Array([force[0] + push * n, force[1] + push * e, force[2] + push * d])
	return force if _all_finite(force) else PackedFloat64Array()


## Mass still aboard, for the start trim and the HUD.
func carried_mass() -> float:
	return POD_MASS_KG + MASS_KG * remaining() if _carried else 0.0


# ---- drawing ----

func poses() -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(POSE_HEAD + POSE_STRIDE * _diameters.size())
	out[0] = _tick
	out[1] = _door_before
	out[2] = _door()
	out[3] = remaining()
	out[4] = _diameters.size()
	out[5] = 1.0 if busy() else 0.0
	out[6] = next_due()
	out[7] = 1.0 if _cancel >= 0 else 0.0
	for i in _slots.size():
		var now := _slots[i]
		var old := _before[i] if i < _before.size() else now
		var was := _tick - 1 if i < _before.size() else _tick
		var at := POSE_HEAD + POSE_STRIDE * i
		out[at] = now.state
		out[at + 1] = now.separated
		out[at + 2] = now.hit
		out[at + 3] = now.surface
		out[at + 4] = now.flags
		out[at + 5] = (was - old.separated) * H
		out[at + 6] = (_tick - now.separated) * H
		out[at + 7] = _shown_fill(old, was)
		out[at + 8] = _shown_fill(now, _tick)
		out[at + 9] = _shown_fold(old, was)
		out[at + 10] = _shown_fold(now, _tick)
		var a := _place(old, was)
		var b := _place(now, _tick)
		for axis in 3:
			out[at + 11 + axis] = a[axis]
			out[at + 14 + axis] = b[axis]
			out[at + 17 + axis] = old.flow[axis]
			out[at + 20 + axis] = now.flow[axis]
			out[at + 23 + axis] = now.normal[axis]
		out[at + 26] = 0.0 if old.state == State.AIR else (was - old.hit) * H
		out[at + 27] = 0.0 if now.state == State.AIR else (_tick - now.hit) * H
	return out


static func _shown_fill(slot: Dictionary, at: int) -> float:
	return _fill(at - slot.from) if slot.state == State.AIR else float(slot.fill)


static func _shown_fold(slot: Dictionary, at: int) -> float:
	if slot.state == State.AIR:
		return 1.0 - minf(1.0, float(at - slot.from) / PACKED_TICKS) if slot.flags & Flag.REFILLING else 0.0
	return minf(1.0, float(at - slot.cloth) / COLLAPSE_TICKS) if slot.cloth >= 0 else 0.0


# ---- saved state ----

func snapshot() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(HEADER_BYTES + SLOT_BYTES * _slots.size())
	var head := [MAGIC, REVISION, _tick, _start, _request, _first, _cancel, _slots.size(), _diameters.size(),
		int(_release_all) | (int(_carried) << 1)]
	for i in HEAD:
		out.encode_s64(i * 8, head[i])
	for i in MAX_TOYS:
		out.encode_double((HEAD + i) * 8, _diameters[i] if i < _diameters.size() else 0.0)
	for axis in 3:
		out.encode_double((HEAD + MAX_TOYS + axis) * 8, _load_velocity[axis])
	out.encode_double((HEAD + MAX_TOYS + 3) * 8, 1.0 if _load_known else 0.0)
	for i in _slots.size():
		var slot := _slots[i]
		var at := HEADER_BYTES + SLOT_BYTES * i
		var ints := [slot.state, slot.separated, slot.from, slot.hit, slot.cloth, slot.slip, slot.surface, slot.solid, slot.flags]
		for k in SLOT_INTS:
			out.encode_s64(at + k * 8, ints[k])
		var reals := PackedFloat64Array([slot.fraction, slot.fill])
		reals.append_array(slot.position)
		reals.append_array(slot.velocity)
		reals.append_array(slot.flow)
		reals.append_array(slot.normal)
		reals.append_array(slot.extra)
		for k in SLOT_REALS:
			out.encode_double(at + (SLOT_INTS + k) * 8, reals[k])
	return out


## Continues a snapshot of the same load. Refuses anything else and then changes nothing.
func restore(bytes: PackedByteArray) -> bool:
	if _diameters.is_empty() or bytes.size() < HEADER_BYTES or (bytes.size() - HEADER_BYTES) % SLOT_BYTES != 0:
		return false
	var head := PackedInt64Array()
	for i in HEAD:
		head.append(bytes.decode_s64(i * 8))
	var count := (bytes.size() - HEADER_BYTES) / SLOT_BYTES
	if head[0] != MAGIC or head[1] != REVISION or head[7] != count or head[8] != _diameters.size() or count > head[8] \
			or head[9] != int(_release_all) | (int(_carried) << 1) or head[2] < 0 or head[2] >= TICK_LIMIT \
			or head[3] < 0 or head[3] > head[2] or head[4] < -1 or head[4] > head[2] or head[5] < 0 or head[5] > count \
			or head[6] < -1 or head[6] > head[2]:
		return false
	var reals := PackedFloat64Array()
	for i in REAL:
		reals.append(bytes.decode_double((HEAD + i) * 8))
	if not _all_finite(reals):
		return false
	for i in MAX_TOYS:
		if reals[i] != (_diameters[i] if i < _diameters.size() else 0.0):
			return false
	var slots: Array[Dictionary] = []
	for i in count:
		var at := HEADER_BYTES + SLOT_BYTES * i
		var n := PackedInt64Array()
		for k in SLOT_INTS:
			n.append(bytes.decode_s64(at + k * 8))
		var r := PackedFloat64Array()
		for k in SLOT_REALS:
			r.append(bytes.decode_double(at + (SLOT_INTS + k) * 8))
		if not _within_reach(r) or n[0] < State.AIR or n[0] > State.LOST or n[1] < head[3] or n[1] > head[2] \
				or n[2] < n[1] or n[2] > head[2] or n[3] > head[2] or n[4] > n[3] or n[6] < 0 or n[6] > Surface.OBJECT \
				or n[7] < -1 or n[7] >= _solids.size() / SOLID_STRIDE or n[8] < 0 or n[8] > 3 \
				or (n[0] != State.AIR and n[3] < 0) or (n[0] == State.SLIDE and n[7] < 0):
			return false
		slots.append({state = n[0], separated = n[1], from = n[2], hit = n[3], cloth = n[4], slip = n[5],
			surface = n[6], solid = n[7], flags = n[8], fraction = r[0], fill = r[1], position = r.slice(2, 5),
			velocity = r.slice(5, 8), flow = r.slice(8, 11), normal = r.slice(11, 14), extra = r.slice(14, 18)})
	_tick = head[2]
	_start = head[3]
	_request = head[4]
	_first = head[5]
	_cancel = head[6]
	_load_velocity = reals.slice(MAX_TOYS, MAX_TOYS + 3)
	_load_known = reals[MAX_TOYS + 3] != 0.0
	_slots = slots
	_before = slots
	_door_before = _door()
	return true


static func _within_reach(values: PackedFloat64Array) -> bool:
	for value: float in values:
		if not absf(value) <= REACH:
			return false
	return true


static func _all_finite(values: PackedFloat64Array) -> bool:
	for value: float in values:
		if not is_finite(value):
			return false
	return true
