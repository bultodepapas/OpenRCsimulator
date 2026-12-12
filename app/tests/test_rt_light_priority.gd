extends SceneTree
## FW-95: the traced light list picks by contribution near the pilot. Pure data, headless, no GPU.

const Lights := preload("res://render/ray_tracing/light_selection.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _lamp(id: String, kind: int, at: Vector3, energy := 1.0, reach := 0.0, dir := Vector3.ZERO, cone := 0.0) -> Dictionary:
	return {"id": id, "kind": kind, "position": at, "stop": 0.2, "active": true, "energy": energy, "color": Color.WHITE,
		"range": reach, "direction": dir, "cone_deg": cone}


func _ids(list: Array) -> Array:
	return list.map(func(entry: Dictionary) -> String: return str(entry.id))


## The audit's night scene: pilot at the origin, aircraft over the runway 30 m away along -z.
func _scene() -> Array:
	var scene: Array = [
		_lamp("landing", Lights.Kind.LANDING, Vector3(0, 2, -30), 4.0, 40.0, Vector3(0, 0, -1), 25.0),
		_lamp("wash", Lights.Kind.WASH, Vector3(0, 2, -30), 0.5, 6.0),
		_lamp("pilot", Lights.Kind.FIELD, Vector3(0, 1, 1), 0.8, 10.0),
		_lamp("veranda1", Lights.Kind.FIELD, Vector3(22, 3, 0), 2.0, 12.0),
		_lamp("veranda2", Lights.Kind.FIELD, Vector3(-22, 3, 0), 2.0, 12.0),
		_lamp("fire", Lights.Kind.FIELD, Vector3(0, 1, 28), 2.0, 14.0),
	]
	for index in 5:
		scene.append(_lamp("mast%d" % index, Lights.Kind.FIELD, Vector3(-4 + index * 2, 12, 8), 8.0, 60.0,
			Vector3(0, -0.3, -1), 35.0))
	return scene


func run() -> void:
	var aircraft := Vector3(0, 2, -30)
	var pilot := Vector3.ZERO
	var result := Lights.select_ranked(_scene(), aircraft, pilot)
	var list: Array = result.list
	var ids := _ids(list)
	check("eight lights at most", list.size() <= Lights.MAX_LIGHTS and list.size() == 8)
	check("landing and wash are reserved first", ids[0] == "landing" and ids[1] == "wash" and list[0].reserved and list[1].reserved)
	check("the pilot lamp is chosen", ids.has("pilot"))
	check("two field lamps are reserved, the free slots are not", list[2].reserved and list[3].reserved
		and list[2].kind == Lights.Kind.FIELD and not list[4].reserved and not list[7].reserved)
	check("dropped count covers out-of-reach lights", int(result.dropped) >= 1)
	check("scores descend over the free slots", list[2].score >= list[7].score)

	# A flood aimed away ranks below one aimed at the pilot, at the same place.
	var away := Lights.contribution(_lamp("a", Lights.Kind.FIELD, Vector3(0, 12, 8), 8.0, 60.0, Vector3(0, 0, 1), 35.0), pilot)
	var toward := Lights.contribution(_lamp("b", Lights.Kind.FIELD, Vector3(0, 12, 8), 8.0, 60.0, Vector3(0, -0.8, -0.2), 35.0), pilot)
	check("a flood aimed away ranks below one aimed at R", away < toward and away > 0.0)
	check("a nearer lamp outscores a farther equal one",
		Lights.contribution(_lamp("n", 2, Vector3(0, 0, 5), 1.0, 20.0), pilot) > Lights.contribution(_lamp("f", 2, Vector3(0, 0, 10), 1.0, 20.0), pilot))
	check("a lamp at the pilot's feet stays finite", is_finite(Lights.contribution(_lamp("z", 2, pilot, 1.0, 5.0), pilot)))
	check("out of range scores zero", Lights.contribution(_lamp("r", 2, Vector3(0, 0, 30), 5.0, 10.0), pilot) == 0.0)

	# Twelve candidates: exactly eight.
	var twelve: Array = []
	for index in 12:
		twelve.append(_lamp("f%02d" % index, Lights.Kind.FIELD, Vector3(2 + index, 1, 0), 1.0, 50.0))
	check("12 candidates give 8 lights", Lights.select(twelve, aircraft, pilot).size() == 8)
	check("the nearest are kept", _ids(Lights.select(twelve, pilot, pilot)).slice(0, 3) == ["f00", "f01", "f02"])

	# Determinism and stable ties.
	check("same input, same output", _ids(Lights.select(_scene(), aircraft, pilot)) == ids)
	var ties: Array = []
	for index in 10:
		ties.append(_lamp("t%d" % (9 - index), Lights.Kind.FIELD, Vector3(10, 1, 0), 1.0, 50.0))
	var tied := _ids(Lights.select(ties, pilot, pilot))
	var shuffled := ties.duplicate()
	shuffled.reverse()
	check("ties break on id, whatever the input order", tied == _ids(Lights.select(shuffled, pilot, pilot)) and tied[0] == "t0")

	# Hysteresis.
	var base: Array = []
	for index in 8:
		base.append(_lamp("k%d" % index, Lights.Kind.FIELD, Vector3(10 + index, 1, 0), 1.0, 80.0))
	var challenger := _lamp("new", Lights.Kind.FIELD, Vector3(10, 1, 20), 1.0, 80.0)
	var first := Lights.select_ranked(base, pilot, pilot)
	var weakest := Lights.contribution(base[7], pilot)
	challenger.energy = 1.1 * weakest / Lights.contribution(_lamp("x", 2, challenger.position, 1.0, 80.0), pilot)
	var held := Lights.select_ranked(base + [challenger], pilot, pilot, first.ids)
	check("a small advantage does not swap", not _ids(held.list).has("new") and _ids(held.list).has("k7"))
	check("without history it would swap", _ids(Lights.select(base + [challenger], pilot, pilot)).has("new"))
	challenger.energy *= 1.5 / 1.1 * 1.1
	var swapped := Lights.select_ranked(base + [challenger], pilot, pilot, first.ids)
	check("a large advantage swaps", _ids(swapped.list).has("new") and not _ids(swapped.list).has("k7"))

	# Reach and filters.
	var far := Lights.select([_lamp("far", Lights.Kind.FIELD, Vector3(0, 0, 40), 1.0, 5.0), _lamp("ok", Lights.Kind.FIELD, Vector3(0, 0, 2), 1.0, 5.0)], pilot, pilot)
	check("lights out of reach are dropped", _ids(far) == ["ok"])
	check("a field lamp is kept near the pilot though far from the aircraft",
		_ids(Lights.select([_lamp("p", Lights.Kind.FIELD, Vector3(0, 0, 1), 1.0, 5.0)], Vector3(0, 0, -100), pilot)) == ["p"])

	# Format, stops, samples unchanged.
	var packed := Lights.pack(list)
	check("packed format is position and stop", packed.size() == 8 and packed[0].is_equal_approx(Vector4(0, 2, -30, 0.2)))
	check("constants and samples unchanged", Lights.MAX_LIGHTS == 8 and Lights.FIELD_STOP_M == 0.20 and Lights.FIELD_RADIUS_M == 60.0
		and Lights.light_samples(16) == 4 and Lights.light_samples(8) == 2 and Lights.light_samples(1) == 1)

	_test_roles()
	_test_managed_reservations()
	_test_strobe_pulse()
	_test_scaling()
	_test_sixteen()
	print("RT light priority: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)


func _kinds(list: Array) -> Array:
	return list.map(func(entry: Dictionary) -> int: return int(entry.kind))


func _count(list: Array, kind: int) -> int:
	return list.filter(func(entry: Dictionary) -> bool: return int(entry.kind) == kind).size()


## VQ-RT-N2: the aircraft's coloured lights near a low pass by the pilot, and twelve bright floods around them.
func _night_kit(aircraft: Vector3) -> Array:
	return [
		_lamp("landing", Lights.Kind.LANDING, aircraft + Vector3(-0.3, 0, -0.4), 4.0, 80.0, Vector3(0, -0.1, -1), 16.0),
		_lamp("nav_left", Lights.Kind.NAV, aircraft + Vector3(-0.8, 0, 0), 0.05, 3.0, Vector3.LEFT, 75.0),
		_lamp("nav_right", Lights.Kind.NAV, aircraft + Vector3(0.8, 0, 0), 0.05, 3.0, Vector3.RIGHT, 75.0),
		_lamp("strip_left", Lights.Kind.STRIP, aircraft + Vector3(-0.4, -0.05, 0), 0.04, 2.7),
	]


func _floods(count: int, near: Vector3) -> Array:
	var floods: Array = []
	for index in count:
		floods.append(_lamp("flood%02d" % index, Lights.Kind.FIELD, near + Vector3(-6 + index, 10, 5), 20.0, 80.0,
			Vector3(0, -1, -0.3), 40.0))
	return floods


func _test_managed_reservations() -> void:
	var lamps := _night_kit(Vector3.ZERO)
	for index in 7:
		lamps.append(_lamp("field%d" % index, Lights.Kind.FIELD, Vector3(2 + index, 0, 0), 4.0, 40.0))
	lamps.append(_lamp("weak_strobe", Lights.Kind.STROBE, Vector3(5, 0, 0), 0.00001, 40.0))
	var selection := Lights.select_ranked(lamps, Vector3.ZERO, Vector3.ZERO, [], 8, true)
	check("managed reserves a landing light and three spills, then ranks every other role", selection.reserved == 4
		and selection.list.size() == 8 and not _ids(selection.list).has("weak_strobe"))
	check("managed selection preserves the patched lane's eight-position/stop ABI", Lights.pack(selection.list).size() == 8)


func _test_roles() -> void:
	var pilot := Vector3.ZERO
	var aircraft := Vector3(0, 3, -12)
	var full := Lights.select_ranked(_night_kit(aircraft) + _floods(12, pilot), aircraft, pilot)
	var list: Array = full.list
	check("N2: a field full of floods keeps the landing light and RESERVED_CARRIED coloured lights",
		list.size() == Lights.MAX_LIGHTS and int(list[0].kind) == Lights.Kind.LANDING
		and _count(list, Lights.Kind.NAV) + _count(list, Lights.Kind.STRIP) + _count(list, Lights.Kind.WASH) >= Lights.RESERVED_CARRIED)
	check("N2: the floods still get their reserved slots and win the free ones",
		_count(list, Lights.Kind.FIELD) == Lights.MAX_LIGHTS - 1 - Lights.RESERVED_CARRIED)
	# Without floods the aircraft fills free slots; with many carried lights the field keeps RESERVED_FIELD.
	var carried: Array = _night_kit(aircraft)
	for index in 10:
		carried.append(_lamp("strip%02d" % index, Lights.Kind.STRIP, aircraft + Vector3(0.1 * index, 0, 0.1), 5.0, 3.0))
	var crowded := Lights.select_ranked(carried + _floods(3, pilot), aircraft, aircraft)
	check("N2: many bright aircraft lights cannot starve the field", _count(crowded.list, Lights.Kind.FIELD) == Lights.RESERVED_FIELD)
	var alone := Lights.select_ranked(_night_kit(aircraft) + [_lamp("wash", Lights.Kind.WASH, aircraft, 0.03, 3.0)], aircraft, pilot)
	check("N2: without competition every aircraft light is listed, landing first",
		alone.list.size() == 5 and int(alone.list[0].kind) == Lights.Kind.LANDING and int(alone.dropped) == 0)
	var dark := _night_kit(aircraft)
	dark.append(_lamp("strobe", Lights.Kind.STROBE, aircraft + Vector3(-0.8, 0, 0.1), 0.0, 3.0, Vector3.LEFT, 75.0))
	dark.append(_lamp("strobe_off", Lights.Kind.STROBE, aircraft + Vector3(0.8, 0, 0.1), 1.0, 3.0, Vector3.RIGHT, 75.0))
	dark[dark.size() - 1].active = false
	check("N2: a dark strobe costs no slot", _ids(Lights.select(dark, aircraft, pilot)) == _ids(Lights.select(_night_kit(aircraft), aircraft, pilot)))
	check("N2: role names", Lights.KIND_NAMES.size() == Lights.Kind.size() and Lights.KIND_NAMES[Lights.Kind.STROBE] == "strobe")
	# Stops per role.
	check("N2: aperture stop clears the lens (Stik nav bulb: 0.54 x 25 mm apex)",
		is_equal_approx(Lights.aperture_stop(0.0135), 0.0135 * 1.5 + 0.005) and Lights.aperture_stop(0.0) == Lights.APERTURE_MIN_STOP_M
		and Lights.aperture_stop(1.0) == Lights.APERTURE_MAX_STOP_M and Lights.aperture_stop(NAN) == Lights.APERTURE_MIN_STOP_M)
	check("N2: strip stop is one tape width plus margin, below a wing's thickness",
		is_equal_approx(Lights.strip_stop(0.015), 0.02) and is_equal_approx(Lights.strip_stop(-1.0), 0.02)
		and Lights.strip_stop(0.05) == Lights.STRIP_MAX_STOP_M and Lights.STRIP_MAX_STOP_M < 0.04)
	check("N2: carried role stops stay short of the landing beam's", Lights.APERTURE_MAX_STOP_M < Lights.CARRIED_MIN_STOP_M
		and Lights.STRIP_MAX_STOP_M < Lights.CARRIED_MIN_STOP_M)


## VQ-RT-N2: a strobe pulse takes a slot for its frames and gives it back; the light it displaced keeps its hysteresis.
func _test_strobe_pulse() -> void:
	var pilot := Vector3.ZERO
	var aircraft := Vector3(0, 3, -12)
	var steady: Array = _night_kit(aircraft) + _floods(12, pilot)
	var between := Lights.select_ranked(steady, aircraft, pilot)
	var strobe := _lamp("strobe", Lights.Kind.STROBE, aircraft + Vector3(-0.8, 0, 0.1), 0.08, 3.0, Vector3.LEFT, 75.0)
	var pulse := Lights.select_ranked(steady + [strobe], aircraft, pilot, between.ids)
	var before := _ids(between.list)
	var during := _ids(pulse.list)
	var lost := before.filter(func(id: String) -> bool: return not during.has(id))
	check("N2: the lit strobe is listed in its frame", during.has("strobe") and pulse.list.size() == Lights.MAX_LIGHTS)
	check("N2: the pulse displaces one free-slot light, never a reserved aircraft light", lost.size() == 1
		and str(lost[0]).begins_with("flood") and during.has("nav_left") and during.has("nav_right") and during.has("landing"))
	check("N2: the displaced light keeps its hysteresis through the pulse", pulse.ids.has(lost[0]))
	var after := Lights.select_ranked(steady, aircraft, pilot, pulse.ids)
	check("N2: after the pulse the same lights return", _ids(after.list) == before)
	# A near-tie challenger cannot take the displaced light's slot when the pulse ends.
	var challenger := _lamp("flood_tie", Lights.Kind.FIELD, Vector3(0, 10, 5), 1.0, 80.0, Vector3(0, -1, -0.3), 40.0)
	var weakest := float(between.list[between.list.size() - 1].score)
	challenger.energy = 1.1 * weakest / Lights.contribution(_lamp("x", Lights.Kind.FIELD, challenger.position, 1.0, 80.0,
		challenger.direction, 40.0), pilot)
	var held := Lights.select_ranked(steady + [challenger], aircraft, pilot, pulse.ids)
	check("N2: a near-tie light does not take the slot after the pulse", not _ids(held.list).has("flood_tie"))


## VQ-RT-N2: nothing in the policy is tied to eight lights.
func _test_scaling() -> void:
	check("N2: reservations are shares of MAX_LIGHTS", Lights.RESERVED_STROBE == int(Lights.MAX_LIGHTS / 8.0)
		and Lights.RESERVED_CARRIED == int(Lights.MAX_LIGHTS * 3 / 8.0) and Lights.RESERVED_FIELD == int(Lights.MAX_LIGHTS / 4.0)
		and Lights.RESERVED_STROBE + Lights.RESERVED_CARRIED + Lights.RESERVED_FIELD < Lights.MAX_LIGHTS)


## VQ-RT-N2b (patch 0016): the engine's status gives the limit; with 16 slots the reservations double, the policy holds.
func _test_sixteen() -> void:
	check("N2b: the limit comes from max_lights, 8 without it or for a bad value", Lights.engine_limit({"max_lights": 16}) == 16
		and Lights.engine_limit({}) == 8 and Lights.engine_limit({"max_lights": 0}) == 8
		and Lights.engine_limit({"max_lights": "16"}) == 8 and Lights.engine_limit({"max_lights": 1000}) == Lights.MAX_ENGINE_LIGHTS)
	check("N2b: 16 slots reserve 2 strobes, 6 carried and 4 field lamps", Lights.reserved_strobe(16) == 2
		and Lights.reserved_carried(16) == 6 and Lights.reserved_field(16) == 4 and Lights.reserved_strobe(8) == Lights.RESERVED_STROBE
		and Lights.reserved_carried(8) == Lights.RESERVED_CARRIED and Lights.reserved_field(8) == Lights.RESERVED_FIELD)
	var pilot := Vector3.ZERO
	var aircraft := Vector3(0, 3, -12)
	var twenty: Array = []
	for index in 20:
		twenty.append(_lamp("f%02d" % index, Lights.Kind.FIELD, Vector3(2 + index, 1, 0), 1.0, 50.0))
	check("N2b: 20 candidates give 16 lights with 16 slots, 8 by default", Lights.select(twenty, pilot, pilot, [], 16).size() == 16
		and Lights.select(twenty, pilot, pilot).size() == 8 and Lights.select_ranked(twenty, pilot, pilot, [], 16).dropped == 4)
	check("N2b: the 16 are the 8 plus the next 8 by rank", _ids(Lights.select(twenty, pilot, pilot, [], 16)).slice(0, 8)
		== _ids(Lights.select(twenty, pilot, pilot)))
	var carried: Array = _night_kit(aircraft)
	for index in 10:
		carried.append(_lamp("strip%02d" % index, Lights.Kind.STRIP, aircraft + Vector3(0.1 * index, 0, 0.1), 5.0, 3.0))
	var strobes: Array = []
	for index in 3:
		strobes.append(_lamp("strobe%d" % index, Lights.Kind.STROBE, aircraft + Vector3(-0.8 + 0.8 * index, 0, 0.1), 0.08, 3.0))
	var full := Lights.select_ranked(carried + strobes + _floods(12, pilot), aircraft, pilot, [], 16)
	var list: Array = full.list
	check("N2b: a crowded night with 16 slots: landing first, 2 reserved strobes, 6 carried, 4 field reserved, 16 listed",
		list.size() == 16 and int(list[0].kind) == Lights.Kind.LANDING and _count(list.slice(0, int(full.reserved)), Lights.Kind.STROBE) == 2
		and _count(list.slice(0, int(full.reserved)), Lights.Kind.FIELD) == 4 and int(full.reserved) == 1 + 2 + 6 + 4
		and _count(list, Lights.Kind.FIELD) >= 4)
	var crowded := Lights.select_ranked(carried + _floods(3, pilot), aircraft, aircraft, [], 16)
	check("N2b: bright aircraft lights leave the field its 3 lamps (below its 4 reserved)",
		_count(crowded.list, Lights.Kind.FIELD) == 3 and crowded.list.size() == 16)
	var pulse := Lights.select_ranked(_night_kit(aircraft) + _floods(12, pilot) + [strobes[0]], aircraft, pilot, [], 16)
	check("N2b: with 16 slots a strobe pulse and every carried light fit beside 11 floods",
		_ids(pulse.list).has("strobe0") and _count(pulse.list, Lights.Kind.FIELD) == 11 and pulse.list.size() == 16)
	check("N2b: limits are clamped to 1..MAX_ENGINE_LIGHTS", Lights.select(twenty, pilot, pilot, [], 0).size() == 1
		and Lights.select(twenty, pilot, pilot, [], 100).size() == 20)
