# TPD-03. Fixed-wing accessory reference law. All times are accepted 240 Hz endpoints.
# The owner supplies the outlet frame and the accepted interval's atmosphere and support.
extends RefCounted

const H := 1.0 / 240.0
# Preserve half-tick resolution in the absolute weather clock.
const TICK_LIMIT := 1 << 51
const GRAVITY := 9.80665
const MASS_KG := 0.075
const PACKED_CDA := 0.002
const OPEN_CD := 1.2
const PROBE_M := 0.035
const OPEN_TICKS := 48
const STAGGER := 60
const CLOSE_TICKS := 48
const PACKED_TICKS := 36
const INFLATE_TICKS := 144
const COLLAPSE_TICKS := 96
const FORMAT := "toy-parachute-v1"

var _diameters := PackedFloat64Array()
var _release_all := false
var _start := 0
var _tick := 0
# Keep the last door cycle. The schedule, door angle and reservations derive from it.
var _request := -1
var _first := 0
var _cancel := -1
# Released slots are a prefix. All other slots are implicitly stowed with no mutable state.
var _slots: Array[Dictionary] = []
var _preparing := false

var tick: int:
	get: return _tick
var busy: bool:
	get: return _busy()
var next_due: int:
	get: return _next_due()
var remaining: int:
	get: return _diameters.size() - _slots.size()
var settled: bool:
	get:
		if _busy():
			return false
		for slot in _slots:
			if slot.hit_tick < 0 or _tick - slot.hit_tick < COLLAPSE_TICKS:
				return false
		return true


func configure(diameters: PackedFloat64Array, release_all: bool, start_tick: int) -> bool:
	if _preparing or start_tick < 0 or start_tick >= TICK_LIMIT \
			or diameters.is_empty() or diameters.size() > 4:
		return false
	for diameter in diameters:
		if diameter not in [0.35, 0.55, 0.80]:
			return false
	_diameters = diameters.duplicate()
	_release_all = release_all
	_start = start_tick
	_tick = start_tick
	_request = -1
	_first = 0
	_cancel = -1
	_slots = []
	return true


## Prepare against a detached owner. Slot records are immutable after publication.
## _prepare replaces each moving record and copies the list on the first write.
func fork() -> RefCounted:
	var copy: RefCounted = get_script().new()
	copy._diameters = _diameters
	copy._release_all = _release_all
	copy._start = _start
	copy._tick = _tick
	copy._request = _request
	copy._first = _first
	copy._cancel = _cancel
	copy._slots = _slots
	return copy


func _close_start() -> int:
	if _cancel >= 0:
		return _cancel
	var intervals := _diameters.size() - _first - 1 if _release_all else 0
	return _request + OPEN_TICKS + intervals * STAGGER


func _busy() -> bool:
	return _request >= 0 and _tick < _close_start() + CLOSE_TICKS


func _next_due() -> int:
	if _request < 0 or _cancel >= 0 or _tick >= _close_start():
		return -1
	return _request + OPEN_TICKS + (_slots.size() - _first) * STAGGER


func _door() -> float:
	if not _busy():
		return 0.0
	var opening_age := (_cancel - 1 if _cancel >= 0 else _tick) - _request
	var angle := minf(1.0, float(opening_age) / OPEN_TICKS)
	return angle * (1.0 - float(maxi(0, _tick - _close_start())) / CLOSE_TICKS)


func advance(endpoint: int, intent: String, airborne: bool, exit_ned: PackedFloat64Array,
		velocity_ned: PackedFloat64Array, air: Callable, support: Callable) -> bool:
	if _preparing or _diameters.is_empty() or endpoint != _tick + 1 or endpoint >= TICK_LIMIT \
			or intent not in ["none", "release", "cancel"]:
		return false
	_preparing = true
	var ok := _prepare(endpoint, intent, airborne, exit_ned, velocity_ned, air, support)
	_preparing = false
	return ok


func _prepare(endpoint: int, intent: String, airborne: bool, exit_ned: PackedFloat64Array,
		velocity_ned: PackedFloat64Array, air: Callable, support: Callable) -> bool:
	# Replace whole records on change. No accepted arrays reach provider callbacks.
	var candidate := _slots
	for i in _slots.size():
		if _slots[i].hit_tick >= 0:
			continue
		var next := _fall(_slots[i], _diameters[i], air, support)
		if next.is_empty():
			return false
		if is_same(candidate, _slots):
			candidate = _slots.duplicate()
		candidate[i] = next

	var due := _next_due()
	var interrupted := due >= 0 and (intent == "cancel" or not airborne)
	if endpoint == due and not interrupted:
		if not _finite(exit_ned, 3) or not _finite(velocity_ned, 3):
			return false
		var sample := _sample(air, exit_ned.duplicate(), endpoint * H)
		if sample.is_empty():
			return false
		var flow := _flow(sample, velocity_ned)
		if not _finite(flow, 3):
			return false
		if is_same(candidate, _slots):
			candidate = _slots.duplicate()
		candidate.append({separated = endpoint, position = exit_ned.duplicate(), velocity = velocity_ned.duplicate(),
			flow = flow, hit_tick = -1, fraction = 0.0, material = ""})

	# No callbacks or fallible operations past this point. Ignore presses even on the
	# closing interval's last endpoint; eligibility is evaluated at the previous endpoint.
	if interrupted:
		_cancel = endpoint
	elif not _busy() and airborne and intent == "release" and _slots.size() < _diameters.size():
		_request = endpoint
		_first = _slots.size()
		_cancel = -1
	_slots = candidate
	_tick = endpoint
	return true


static func _finite(values: Variant, count: int) -> bool:
	if not values is PackedFloat64Array or values.size() != count:
		return false
	for component in values:
		if not is_finite(component):
			return false
	return true


static func _sample(air: Callable, position: PackedFloat64Array, time: float) -> PackedFloat64Array:
	if air.is_valid() and _finite(position, 3):
		var sample: Variant = air.call(position, time)
		if _finite(sample, 4) and sample[3] > 0.0:
			return sample
	return PackedFloat64Array()


static func _flow(wind: PackedFloat64Array, velocity: PackedFloat64Array) -> PackedFloat64Array:
	return PackedFloat64Array([wind[0] - velocity[0], wind[1] - velocity[1], wind[2] - velocity[2]])


static func _fill(age_ticks: float) -> float:
	var x := clampf((age_ticks - PACKED_TICKS) / INFLATE_TICKS, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


# Split gravity around exact quadratic drag in the frozen midpoint air frame.
static func _velocity(v: PackedFloat64Array, sample: PackedFloat64Array, cda: float, h: float) -> PackedFloat64Array:
	var half_g := 0.5 * GRAVITY * h
	var n := v[0] - sample[0]
	var e := v[1] - sample[1]
	var d := v[2] + half_g - sample[2]
	var k := sample[3] * cda / (2.0 * MASS_KG)
	var divisor := 1.0 + k * sqrt(n*n + e*e + d*d) * h
	if not is_finite(divisor):
		return PackedFloat64Array()
	return PackedFloat64Array([sample[0] + n / divisor, sample[1] + e / divisor,
		sample[2] + d / divisor + half_g])


func _fall(slot: Dictionary, diameter: float, air: Callable, support: Callable) -> Dictionary:
	var p: PackedFloat64Array = slot.position
	var v: PackedFloat64Array = slot.velocity
	var mid := p.duplicate()
	for i in 3:
		mid[i] += v[i] * (H * 0.5)
	var sample := _sample(air, mid, (_tick + 0.5) * H)
	if sample.is_empty() or not support.is_valid():
		return {}
	var fill := _fill(_tick - slot.separated + 0.5)
	var cda := PACKED_CDA + fill * (OPEN_CD * PI * diameter * diameter / 4.0 - PACKED_CDA)
	var velocity := _velocity(v, sample, cda, H)
	if not _finite(velocity, 3):
		return {}
	var position := p.duplicate()
	for i in 3:
		position[i] += (v[i] + velocity[i]) * (H * 0.5)
	var flow := _flow(sample, velocity)
	if not _finite(position, 3) or not _finite(flow, 3):
		return {}
	var from := p.duplicate()
	var to := position.duplicate()
	from[2] += PROBE_M
	to[2] += PROBE_M
	var contact: Variant = support.call(from, to, _tick * H, (_tick + 1) * H)
	if not contact is Dictionary or not is_same(contact.get("ok"), true) or not contact.get("hit") is bool:
		return {}
	var result := {separated = slot.separated, position = position, velocity = velocity, flow = flow,
		hit_tick = -1, fraction = 0.0, material = ""}
	if contact.hit:
		if not _valid_hit(contact.get("fraction"), contact.get("material")) \
				or not contact.get("surface_down_m") is float or not is_finite(contact.surface_down_m):
			return {}
		for i in 2:
			position[i] = lerpf(p[i], position[i], contact.fraction)
		position[2] = contact.surface_down_m - PROBE_M
		velocity.fill(0.0)
		result.hit_tick = _tick + 1
		result.fraction = contact.fraction
		result.material = contact.material
	return result


static func _valid_hit(fraction: Variant, material: Variant) -> bool:
	return fraction is float and fraction >= 0.0 and fraction <= 1.0 and material is String and not material.is_empty()


func snapshot() -> Dictionary:
	var slots: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	for i in _diameters.size():
		if i >= _slots.size():
			slots.append({phase = "stowed", age = 0.0, fill = 0.0, collapse = 0.0,
				position = PackedFloat64Array([0.0, 0.0, 0.0]), flow = PackedFloat64Array([0.0, 0.0, 0.0])})
			continue
		var slot := _slots[i]
		var age: float = _tick - slot.separated
		var phase := "packed"
		var collapse := 0.0
		var event := ""
		if slot.hit_tick >= 0:
			var elapsed: int = _tick - slot.hit_tick
			phase = "landed" if elapsed >= COLLAPSE_TICKS else "collapsing"
			collapse = minf(1.0, float(elapsed) / COLLAPSE_TICKS)
			age = slot.hit_tick - 1 - slot.separated + slot.fraction
			if elapsed == 0:
				event = "touchdown"
			elif elapsed == COLLAPSE_TICKS:
				event = "landed"
		elif age >= PACKED_TICKS + INFLATE_TICKS:
			phase = "open"
			if age == PACKED_TICKS + INFLATE_TICKS:
				event = "open"
		elif age >= PACKED_TICKS:
			phase = "inflating"
			if age == PACKED_TICKS:
				event = "inflating"
		elif age == 0:
			event = "separated"
		slots.append({phase = phase, age = age * H, fill = _fill(age), collapse = collapse,
			position = slot.position.duplicate(), flow = slot.flow.duplicate()})
		if not event.is_empty():
			events.append({tick = _tick, slot = i, kind = event})
	if _tick == _request:
		events.append({tick = _tick, slot = -1, kind = "opening"})
	elif _tick == _cancel:
		events.append({tick = _tick, slot = -1, kind = "cancelled"})
	elif _request >= 0 and _tick == _close_start() + CLOSE_TICKS:
		events.append({tick = _tick, slot = -1, kind = "closed"})
	return {tick = _tick, door = _door(), remaining = remaining,
		slots = slots, events = events, busy = busy, next_due = next_due}


func checkpoint() -> Dictionary:
	return {format = FORMAT, diameters = _diameters.duplicate(), release_all = _release_all,
		start = _start, tick = _tick, request = _request, first = _first, cancel = _cancel,
		slots = _slots.duplicate(true)}


func restore(record: Dictionary) -> bool:
	if _preparing or _diameters.is_empty() or record.size() != 9 or not record.get("format") is String \
			or record.format != FORMAT or not record.get("diameters") is PackedFloat64Array \
			or record.diameters != _diameters or not is_same(record.get("release_all"), _release_all) \
			or not is_same(record.get("start"), _start) or not record.get("slots") is Array:
		return false
	for key in ["tick", "request", "first", "cancel"]:
		if not record.get(key) is int:
			return false
	if record.tick < _start or record.tick >= TICK_LIMIT or record.slots.size() > _diameters.size() or record.first < 0 \
			or record.first >= _diameters.size() or record.first > record.slots.size():
		return false
	var prior := _start
	var restored: Array[Dictionary] = []
	for i in record.slots.size():
		var slot: Variant = record.slots[i]
		if not slot is Dictionary or not _valid_slot(slot, record.tick):
			return false
		var gap: int = slot.separated - prior
		# Within a batch departures are exactly STAGGER apart. A fresh batch
		# first needs an interruption after the preceding departure.
		var earliest := OPEN_TICKS + 1
		if i > 0:
			earliest += CLOSE_TICKS + (1 if _release_all else 0)
		if gap < earliest and not (i > 0 and _release_all and gap == STAGGER):
			return false
		restored.append(slot.duplicate(true))
		prior = slot.separated
	if not _valid_cycle(record):
		return false
	_tick = record.tick
	_request = record.request
	_first = record.first
	_cancel = record.cancel
	_slots = restored
	return true


func _valid_cycle(record: Dictionary) -> bool:
	var request: int = record.request
	var cancel: int = record.cancel
	var first: int = record.first
	if request == -1:
		return record.slots.is_empty() and first == 0 and cancel == -1
	if request <= _start or request > record.tick:
		return false
	if first > 0 and request - record.slots[first - 1].separated <= CLOSE_TICKS + (1 if _release_all else 0):
		return false
	var end := _diameters.size() if _release_all else first + 1
	var final_due := request + OPEN_TICKS + (end - first - 1) * STAGGER
	if cancel != -1 and (cancel <= request or cancel > record.tick or cancel > final_due):
		return false
	var last: int = record.tick if cancel == -1 else cancel - 1
	for i in range(first, _diameters.size()):
		var due := request + OPEN_TICKS + (i - first) * STAGGER
		var released := i < end and due <= last
		if released != (i < record.slots.size()) or (released and record.slots[i].separated != due):
			return false
	return true


static func _valid_slot(slot: Dictionary, endpoint: int) -> bool:
	if slot.size() != 7 or not slot.get("separated") is int or not slot.get("hit_tick") is int \
			or slot.separated < 0 or slot.separated > endpoint or not _finite(slot.get("position"), 3) \
			or not _finite(slot.get("velocity"), 3) or not _finite(slot.get("flow"), 3):
		return false
	if slot.hit_tick == -1:
		return is_same(slot.get("fraction"), 0.0) and is_same(slot.get("material"), "")
	return slot.hit_tick > slot.separated and slot.hit_tick <= endpoint \
		and _valid_hit(slot.get("fraction"), slot.get("material")) \
		and slot.velocity == PackedFloat64Array([0.0, 0.0, 0.0])
