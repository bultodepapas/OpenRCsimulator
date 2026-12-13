# TPD-03 reference fixture. No aircraft scene, input device, world or renderer.
extends SceneTree

const Toy := preload("res://accessories/parachute/toy_parachute.gd")

var _failures := 0
var _checks := 0
var _wind := PackedFloat64Array([0.0, 0.0, 0.0, 1.225])
var _outlet := PackedFloat64Array([0.0, 0.0, -120.0])
var _velocity := PackedFloat64Array([0.4, 10.0, 0.0])
var _air_calls := 0
var _sweeps := 0
var _fault_at := -1


func _initialize() -> void:
	_schedule()
	_transactions()
	_boundary_faults()
	_weather()
	_contact()
	_numerics()
	print("Toy parachute: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)


func _air(_position: PackedFloat64Array, _time: float) -> PackedFloat64Array:
	_air_calls += 1
	if _air_calls == _fault_at:
		return PackedFloat64Array([0.0, NAN, 0.0, 1.225])
	return _wind


func _plane(a: PackedFloat64Array, b: PackedFloat64Array, _t0: float, _t1: float) -> Dictionary:
	_sweeps += 1
	if a[2] < 0.0 and b[2] < 0.0:
		return {ok = true, hit = false}
	var fraction := 0.0 if a[2] >= 0.0 else -a[2] / (b[2] - a[2])
	return {ok = true, hit = true, fraction = fraction, surface_down_m = 0.0, material = "grass"}


func _step(toy: Toy, intent := "none", airborne := true) -> bool:
	return toy.advance(toy.tick + 1, intent, airborne, _outlet, _velocity, _air, _plane)


func _until(toy: Toy, endpoint: int) -> bool:
	while toy.tick < endpoint:
		if not _step(toy):
			return false
	return toy.tick == endpoint


func _batch() -> Toy:
	var toy := Toy.new()
	_check("batch installed", toy.configure(PackedFloat64Array([0.35, 0.55, 0.8, 0.55]), true, 99))
	return toy


func _schedule() -> void:
	var toy := _batch()
	_check("request reserves inventory", _step(toy, "release") and toy.busy and toy.next_due == 148 \
		and toy.remaining == 4 and toy.snapshot().door == 0.0)
	_check("busy press ignored", _step(toy, "release") and _until(toy, 147) and toy.next_due == 148)
	var saved := toy.checkpoint()
	_check("interrupt wins at departure", _step(toy, "cancel") and toy.remaining == 4 \
		and toy.snapshot().events[0].kind == "cancelled" and toy.next_due == -1)
	_check("restore resumes uninterrupted tape", toy.restore(saved) and _step(toy) and toy.tick == 148)
	var departure := toy.snapshot()
	_check("departure at endpoint", departure.door == 1.0 and departure.remaining == 3 \
		and departure.slots[0].age == 0.0 and departure.slots[0].position == _outlet \
		and departure.slots[0].flow == PackedFloat64Array([-0.4, -10.0, 0.0]))
	_check("packed through age 35", _until(toy, 183) and toy.snapshot().slots[0].phase == "packed")
	_check("inflating at age 36", _step(toy) and toy.snapshot().slots[0].phase == "inflating")
	_check("second departure", _until(toy, 208) and toy.remaining == 2 and toy.next_due == 268)
	_check("half fill", _until(toy, 256) and toy.snapshot().slots[0].fill == 0.5)
	_check("third departure", _until(toy, 268) and toy.remaining == 1 and toy.next_due == 328)
	_check("last departure", _until(toy, 328) and toy.remaining == 0 and toy.next_due == -1)
	_check("older toy first on shared endpoint", toy.snapshot().events == [
		{tick = 328, slot = 0, kind = "open"}, {tick = 328, slot = 3, kind = "separated"}])
	_check("close and ignore empty", _until(toy, 376) and toy.snapshot().door == 0.0 \
		and _step(toy, "release") and not toy.busy)
	_check("replay to runway interruption", toy.restore(saved) and _until(toy, 207) \
		and _step(toy, "none", false) and toy.remaining == 3 and toy.next_due == -1)
	_check("new batch retains IDs", _until(toy, 256) and _step(toy, "release") and _until(toy, 305) \
		and toy.snapshot().slots[1].phase == "packed" and toy.remaining == 2)

	_check("single mode", toy.configure(PackedFloat64Array([0.55, 0.8]), false, 0))
	_check("ground press ignored", _step(toy, "release", false) and not toy.busy)
	_check("closing endpoint still busy", _step(toy, "release") and _until(toy, 97) \
		and _step(toy, "release") and not toy.busy and toy.remaining == 1)
	_check("next press allowed", _step(toy, "release") and _until(toy, 147) and toy.remaining == 0)


func _transactions() -> void:
	var toy := _batch()
	_check("advance to shared endpoint", _step(toy, "release") and _until(toy, 327))
	var before := toy.checkpoint()
	var bytes := var_to_bytes(before)
	_fault_at = _air_calls + 4
	_check("invalid final slot rejects earlier candidates and events", not _step(toy) \
		and var_to_bytes(toy.checkpoint()) == bytes and toy.snapshot().events.is_empty())
	_fault_at = -1
	var unresolved := func(_a, _b, _t0, _t1): return {ok = false, hit = false}
	_check("unresolved sweep blocks due release", not toy.advance(328, "none", true, _outlet, _velocity, _air, unresolved) \
		and var_to_bytes(toy.checkpoint()) == bytes)
	_check("invalid cadence and unknown commands rejected", not toy.advance(329, "none", true, _outlet, _velocity, _air, _plane) \
		and not _step(toy, "bad") and toy.tick == 327)
	_check("invalid diameter rejected", not toy.configure(PackedFloat64Array([0.77]), true, 0) and toy.tick == 327)
	var invalid := before.duplicate(true)
	invalid.slots[2].velocity[0] = INF
	_check("reject malformed motion", not toy.restore(invalid))
	invalid = before.duplicate(true)
	invalid.slots[1].separated += 1
	_check("reject broken release ordering", not toy.restore(invalid))
	invalid = before.duplicate(true)
	invalid.cancel = 100
	_check("reject impossible cancellation", not toy.restore(invalid))
	invalid = before.duplicate(true)
	invalid.diameters[0] = 0.8
	_check("pin configuration", not toy.restore(invalid))
	var detached := toy.snapshot()
	detached.slots[0].position[0] = INF
	_check("rejections and detached writes leave accepted bytes intact", var_to_bytes(toy.checkpoint()) == bytes)
	_check("retry same endpoint", _until(toy, 520))
	var result := var_to_bytes(toy.checkpoint())
	_check("restore mid-opening, repeat exactly", toy.restore(before) and _until(toy, 520) \
		and var_to_bytes(toy.checkpoint()) == result)


func _boundary_faults() -> void:
	var toy := _batch()
	_check("stowed is passive", toy.settled and _step(toy, "release") and not toy.settled)
	_check("reach release", _until(toy, 147))
	var prior := toy.checkpoint()
	var nested := func(position: PackedFloat64Array, _t: float) -> PackedFloat64Array:
		position[0] = INF
		_check("recursive tick, configure and restore refused", not _step(toy) and not toy.restore(prior) \
			and not toy.configure(PackedFloat64Array([0.55]), true, 1))
		return _wind
	_check("provider sees detached data", toy.advance(148, "none", true, _outlet, _velocity, nested, _plane) \
		and is_finite(_outlet[0]) and toy.snapshot().slots[0].position == _outlet)
	var before := var_to_bytes(toy.checkpoint())
	var zero_density := func(_p, _t): return PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
	_check("zero density rejects", not toy.advance(149, "none", true, _outlet, _velocity, zero_density, _plane))
	for contact in [{ok = true}, {ok = true, hit = true, fraction = 1.1, material = "water", surface_down_m = 0.0},
			{ok = true, hit = true, fraction = 1.0, material = "water", surface_down_m = INF}]:
		var invalid := func(_a, _b, _t0, _t1): return contact
		_check("malformed contact rejected atomically", not toy.advance(149, "none", true, _outlet, _velocity, _air, invalid) \
			and var_to_bytes(toy.checkpoint()) == before)


func _weather() -> void:
	for diameter in [0.35, 0.55, 0.8]:
		var terminal: float = sqrt(8.0 * 0.075 * 9.80665 / (1.225 * 1.2 * PI * diameter * diameter))
		for east in [-2.25, 0.0, 2.25]:
			var toy := Toy.new()
			_wind = PackedFloat64Array([0.0, east, -3.0 if east != 0.0 else 0.0, 1.225])
			_velocity = PackedFloat64Array([0.0, east, 0.0])
			_check("weather release", toy.configure(PackedFloat64Array([diameter]), false, 0) \
				and _step(toy, "release") and _until(toy, 289))
			_check("co-moving drift at one second", absf(toy.snapshot().slots[0].position[1] - east) < 1e-10)
			_check("settle relative to moving air", _until(toy, 1489) \
				and absf(toy.checkpoint().slots[0].velocity[2] - _wind[2] - terminal) < 0.01 * terminal)


func _contact() -> void:
	_wind = PackedFloat64Array([0.0, 0.0, 0.0, 1.225])
	_velocity = PackedFloat64Array([10.0, 0.0, 30.0])
	_outlet = PackedFloat64Array([0.0, 0.0, -0.095])
	var toy := Toy.new()
	_check("low contact", toy.configure(PackedFloat64Array([0.55]), false, 0) \
		and _step(toy, "release") and _until(toy, 50))
	var slot: Dictionary = toy.checkpoint().slots[0]
	_check("probe chord and partial travel", slot.material == "grass" and absf(slot.fraction - 0.48) < 0.002 \
		and absf(slot.position[0] - 0.02) < 0.0001 and slot.position[2] == -0.035 \
		and slot.velocity == PackedFloat64Array([0.0, 0.0, 0.0]))
	_check("collapse is active", not toy.settled)
	_check("packed touchdown", toy.snapshot().events[0].kind == "touchdown" and toy.snapshot().slots[0].fill == 0.0)
	var calls := _air_calls + _sweeps
	_check("collapse lasts 96 ticks", _until(toy, 145) and toy.snapshot().slots[0].phase == "collapsing" \
		and _step(toy) and toy.snapshot().slots[0].phase == "landed")
	_check("passive settled anchor", _until(toy, 1000) and _air_calls + _sweeps == calls \
		and toy.checkpoint().slots[0] == slot and toy.restore(toy.checkpoint()) and toy.settled)
	_check("line extension freezes at impact", absf(toy.snapshot().slots[0].age - slot.fraction / 240.0) < 1e-12)

	_outlet = PackedFloat64Array([0.0, 0.0, -120.0])
	_check("partial canopy contact fixture", toy.configure(PackedFloat64Array([0.55]), false, 0) \
		and _step(toy, "release") and _until(toy, 156))
	var water := func(a, b, _t0, _t1):
		return {ok = true, hit = true, fraction = 0.5, surface_down_m = 0.5 * (a[2] + b[2]), material = "water"}
	_check("fractional touchdown", toy.advance(157, "none", true, _outlet, _velocity, _air, water))
	var half := toy.snapshot()
	_check("water contact preserves partial inflation", toy.checkpoint().slots[0].material == "water" \
		and half.slots[0].fill < 0.5 and half.slots[0].fill > 0.49 and _until(toy, 253) \
		and toy.snapshot().slots[0].fill == half.slots[0].fill and toy.snapshot().slots[0].collapse == 1.0)
	_check("repeat with contact on opening boundary", toy.configure(PackedFloat64Array([0.55]), false, 0) \
		and _step(toy, "release") and _until(toy, 84) and toy.advance(85, "none", true, _outlet, _velocity, _air, water) \
		and toy.snapshot().events == [{tick = 85, slot = 0, kind = "touchdown"}])


func _numerics() -> void:
	var rest := PackedFloat64Array([0.0, 0.0, 0.0])
	var ballistic := Toy._velocity(rest, _wind, 0.0, Toy.H)
	_check("zero drag", absf(ballistic[2] - 9.80665 / 240.0) < 1e-14)
	var comoving := PackedFloat64Array([0.0, 0.0, -0.5 * 9.80665 * Toy.H])
	_check("zero relative speed in drag substep", Toy._velocity(comoving, _wind, 0.6, Toy.H)[2] == -comoving[2])
	var fast := Toy._velocity(PackedFloat64Array([1000.0, 0.0, 0.0]), _wind, 0.6, Toy.H)
	_check("strong drag dissipates without reversal", fast[0] > 0.0 and fast[0] < 1000.0)
	# Open canopy from rest. Independent analytic distance under quadratic drag.
	var terminal := sqrt(8.0 * 0.075 * 9.80665 / (1.225 * 1.2 * PI * 0.55 * 0.55))
	var expected := terminal * terminal / 9.80665 * log(cosh(30.0 * 9.80665 / terminal))
	var previous := INF
	for hz in [240, 480, 960]:
		var h := 1.0 / float(hz)
		var velocity := rest
		var distance := 0.0
		for i in 30 * hz:
			var next := Toy._velocity(velocity, _wind, 1.2 * PI * 0.55 * 0.55 / 4.0, h)
			distance += (next[2] + velocity[2]) * h * 0.5
			velocity = next
		var error := absf(distance - expected)
		_check("quadratic convergence at %d Hz" % hz, error < 0.1 and error < previous / 3.5)
		previous = error
	# Independent coupled RK4 result from research/toy-parachute/probe.py, 15360 Hz.
	_velocity = PackedFloat64Array([14.0, -3.0, 1.0])
	_outlet = rest
	var toy := Toy.new()
	_check("synthetic shear", toy.configure(PackedFloat64Array([0.55]), false, 0) \
		and _step(toy, "release") and _until(toy, 48))
	var clear := func(_a, _b, _t0, _t1): return {ok = true, hit = false}
	var field := func(p: PackedFloat64Array, t: float) -> PackedFloat64Array:
		return PackedFloat64Array([2.0 + 0.075 * p[2], sin(1.2 * (t - 49.0 / 240.0)) - 0.03 * p[0],
			-1.2 * cos(p[1]), 1.225 * (1.0 + 0.001 * p[2])])
	for endpoint in range(49, 530):
		if not toy.advance(endpoint, "none", true, _outlet, _velocity, field, clear):
			break
	var p: PackedFloat64Array = toy.snapshot().slots[0].position
	_check("midpoint field and inflation within 1 mm", toy.tick == 529 \
		and sqrt(pow(p[0] - 9.36145387, 2) + pow(p[1] + 0.356714003, 2) + pow(p[2] - 3.083621144, 2)) < 0.001)
