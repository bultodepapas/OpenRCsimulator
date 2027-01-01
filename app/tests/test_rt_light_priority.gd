extends SceneTree
## FW-95: the traced light list picks by contribution near the pilot. Pure data, headless, no GPU.

const Lights := preload("res://render/ray_tracing/light_selection.gd")

const TEST_CAPACITY := 8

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
	var result := Lights.select_ranked(_scene(), aircraft, pilot, [], TEST_CAPACITY)
	var list: Array = result.list
	var ids := _ids(list)
	check("selection honors the supplied test capacity", list.size() <= TEST_CAPACITY and list.size() == 8)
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
	check("12 candidates give 8 lights", Lights.select(twelve, aircraft, pilot, [], TEST_CAPACITY).size() == 8)
	check("the nearest are kept", _ids(Lights.select(twelve, pilot, pilot, [], TEST_CAPACITY)).slice(0, 3) == ["f00", "f01", "f02"])

	# Determinism and stable ties.
	check("same input, same output", _ids(Lights.select(_scene(), aircraft, pilot, [], TEST_CAPACITY)) == ids)
	var ties: Array = []
	for index in 10:
		ties.append(_lamp("t%d" % (9 - index), Lights.Kind.FIELD, Vector3(10, 1, 0), 1.0, 50.0))
	var tied := _ids(Lights.select(ties, pilot, pilot, [], TEST_CAPACITY))
	var shuffled := ties.duplicate()
	shuffled.reverse()
	check("ties break on id, whatever the input order", tied == _ids(Lights.select(shuffled, pilot, pilot, [], TEST_CAPACITY)) and tied[0] == "t0")

	# Hysteresis.
	var base: Array = []
	for index in 8:
		base.append(_lamp("k%d" % index, Lights.Kind.FIELD, Vector3(10 + index, 1, 0), 1.0, 80.0))
	var challenger := _lamp("new", Lights.Kind.FIELD, Vector3(10, 1, 20), 1.0, 80.0)
	var first := Lights.select_ranked(base, pilot, pilot, [], TEST_CAPACITY)
	var weakest := Lights.contribution(base[7], pilot)
	challenger.energy = 1.1 * weakest / Lights.contribution(_lamp("x", 2, challenger.position, 1.0, 80.0), pilot)
	var held := Lights.select_ranked(base + [challenger], pilot, pilot, first.ids, TEST_CAPACITY)
	check("a small advantage does not swap", not _ids(held.list).has("new") and _ids(held.list).has("k7"))
	check("without history it would swap", _ids(Lights.select(base + [challenger], pilot, pilot, [], TEST_CAPACITY)).has("new"))
	challenger.energy *= 1.5 / 1.1 * 1.1
	var swapped := Lights.select_ranked(base + [challenger], pilot, pilot, first.ids, TEST_CAPACITY)
	check("a large advantage swaps", _ids(swapped.list).has("new") and not _ids(swapped.list).has("k7"))

	# Reach and filters.
	var far := Lights.select([_lamp("far", Lights.Kind.FIELD, Vector3(0, 0, 40), 1.0, 5.0), _lamp("ok", Lights.Kind.FIELD, Vector3(0, 0, 2), 1.0, 5.0)], pilot, pilot, [], TEST_CAPACITY)
	check("lights out of reach are dropped", _ids(far) == ["ok"])
	check("a field lamp is kept near the pilot though far from the aircraft",
		_ids(Lights.select([_lamp("p", Lights.Kind.FIELD, Vector3(0, 0, 1), 1.0, 5.0)], Vector3(0, 0, -100), pilot, [], TEST_CAPACITY)) == ["p"])

	# Format, stops, samples unchanged.
	var packed := Lights.pack(list)
	check("packed format is position and stop", packed.size() == 8 and packed[0].is_equal_approx(Vector4(0, 2, -30, 0.2)))
	check("constants and samples unchanged", Lights.FIELD_STOP_M == 0.20 and Lights.FIELD_RADIUS_M == 60.0
		and Lights.light_samples(16) == 4 and Lights.light_samples(8) == 2 and Lights.light_samples(1) == 1)

	_test_roles()
	_test_managed_reservations()
	_test_strobe_pulse()
	_test_scaling()
	_test_sixteen()
	_test_view()
	_test_moving_observer()
	_test_field_fallback()
	_test_fixture_families()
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
	var field_only := _floods(5, Vector3.ZERO)
	var automatic := Lights.select_ranked(field_only, Vector3.ZERO, null, [], TEST_CAPACITY)
	var managed := Lights.select_ranked(field_only, Vector3.ZERO, null, [], TEST_CAPACITY, true)
	check("field-only fixtures keep automatic reservations and managed rank order",
		automatic.reserved == Lights.reserved_field(TEST_CAPACITY) and managed.reserved == 0
		and managed.list.size() == 5 and automatic.ids == managed.ids)
	var dark := Lights.select_ranked([_lamp("dark", Lights.Kind.FIELD, Vector3.UP, 0.0)],
		Vector3.ZERO, null, automatic.ids, TEST_CAPACITY)
	check("an unlit frame drops the zero-score lamp and clears previous slots",
		dark.list.is_empty() and dark.ids.is_empty() and dark.dropped == 1 and dark.reserved == 0)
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
	var full := Lights.select_ranked(_night_kit(aircraft) + _floods(12, pilot), aircraft, pilot, [], TEST_CAPACITY)
	var list: Array = full.list
	check("N2: a field full of floods keeps the landing light and RESERVED_CARRIED coloured lights",
		list.size() == TEST_CAPACITY and int(list[0].kind) == Lights.Kind.LANDING
		and _count(list, Lights.Kind.NAV) + _count(list, Lights.Kind.STRIP) + _count(list, Lights.Kind.WASH) >= Lights.reserved_carried(TEST_CAPACITY))
	check("N2: the floods still get their reserved slots and win the free ones",
		_count(list, Lights.Kind.FIELD) == TEST_CAPACITY - 1 - Lights.reserved_carried(TEST_CAPACITY))
	# Without floods the aircraft fills free slots; with many carried lights the field keeps RESERVED_FIELD.
	var carried: Array = _night_kit(aircraft)
	for index in 10:
		carried.append(_lamp("strip%02d" % index, Lights.Kind.STRIP, aircraft + Vector3(0.1 * index, 0, 0.1), 5.0, 3.0))
	var crowded := Lights.select_ranked(carried + _floods(3, pilot), aircraft, aircraft, [], TEST_CAPACITY)
	check("N2: many bright aircraft lights cannot starve the field", _count(crowded.list, Lights.Kind.FIELD) == Lights.reserved_field(TEST_CAPACITY))
	var alone := Lights.select_ranked(_night_kit(aircraft) + [_lamp("wash", Lights.Kind.WASH, aircraft, 0.03, 3.0)], aircraft, pilot, [], TEST_CAPACITY)
	check("N2: without competition every aircraft light is listed, landing first",
		alone.list.size() == 5 and int(alone.list[0].kind) == Lights.Kind.LANDING and int(alone.dropped) == 0)
	var dark := _night_kit(aircraft)
	dark.append(_lamp("strobe", Lights.Kind.STROBE, aircraft + Vector3(-0.8, 0, 0.1), 0.0, 3.0, Vector3.LEFT, 75.0))
	dark.append(_lamp("strobe_off", Lights.Kind.STROBE, aircraft + Vector3(0.8, 0, 0.1), 1.0, 3.0, Vector3.RIGHT, 75.0))
	dark[dark.size() - 1].active = false
	check("N2: a dark strobe costs no slot", _ids(Lights.select(dark, aircraft, pilot, [], TEST_CAPACITY)) == _ids(Lights.select(_night_kit(aircraft), aircraft, pilot, [], TEST_CAPACITY)))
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
	var between := Lights.select_ranked(steady, aircraft, pilot, [], TEST_CAPACITY)
	var strobe := _lamp("strobe", Lights.Kind.STROBE, aircraft + Vector3(-0.8, 0, 0.1), 0.08, 3.0, Vector3.LEFT, 75.0)
	var pulse := Lights.select_ranked(steady + [strobe], aircraft, pilot, between.ids, TEST_CAPACITY)
	var before := _ids(between.list)
	var during := _ids(pulse.list)
	var lost := before.filter(func(id: String) -> bool: return not during.has(id))
	check("N2: the lit strobe is listed in its frame", during.has("strobe") and pulse.list.size() == TEST_CAPACITY)
	check("N2: the pulse displaces one free-slot light, never a reserved aircraft light", lost.size() == 1
		and str(lost[0]).begins_with("flood") and during.has("nav_left") and during.has("nav_right") and during.has("landing"))
	check("N2: the displaced light keeps its hysteresis through the pulse", pulse.ids.has(lost[0]))
	var after := Lights.select_ranked(steady, aircraft, pilot, pulse.ids, TEST_CAPACITY)
	check("N2: after the pulse the same lights return", _ids(after.list) == before)
	# A near-tie challenger cannot take the displaced light's slot when the pulse ends.
	var challenger := _lamp("flood_tie", Lights.Kind.FIELD, Vector3(0, 10, 5), 1.0, 80.0, Vector3(0, -1, -0.3), 40.0)
	var weakest := float(between.list[between.list.size() - 1].score)
	challenger.energy = 1.1 * weakest / Lights.contribution(_lamp("x", Lights.Kind.FIELD, challenger.position, 1.0, 80.0,
		challenger.direction, 40.0), pilot)
	var held := Lights.select_ranked(steady + [challenger], aircraft, pilot, pulse.ids, TEST_CAPACITY)
	check("N2: a near-tie light does not take the slot after the pulse", not _ids(held.list).has("flood_tie"))


## VQ-RT-N2: nothing in the policy is tied to eight lights.
func _test_scaling() -> void:
	check("N2: reservations are shares of MAX_LIGHTS", Lights.reserved_strobe(TEST_CAPACITY) == int(TEST_CAPACITY / 8.0)
		and Lights.reserved_carried(TEST_CAPACITY) == int(TEST_CAPACITY * 3 / 8.0) and Lights.reserved_field(TEST_CAPACITY) == int(TEST_CAPACITY / 4.0)
		and Lights.reserved_strobe(TEST_CAPACITY) + Lights.reserved_carried(TEST_CAPACITY) + Lights.reserved_field(TEST_CAPACITY) < TEST_CAPACITY)


## VQ-RT-N2b (patch 0016): the engine's status gives the limit; with 16 slots the reservations double, the policy holds.
func _test_sixteen() -> void:
	check("N2b: the limit comes from max_lights, 8 without it or for a bad value", Lights.engine_limit({"max_lights": 16}) == 16
		and Lights.engine_limit({}) == 8 and Lights.engine_limit({"max_lights": 0}) == 8
		and Lights.engine_limit({"max_lights": "16"}) == 8 and Lights.engine_limit({"max_lights": 1000}) == 1000
		and Lights.engine_limit({"max_light_sources": 4096, "max_lights": 16}, true) == 4096)
	check("N2b: 16 slots reserve 2 strobes, 6 carried and 4 field lamps", Lights.reserved_strobe(16) == 2
		and Lights.reserved_carried(16) == 6 and Lights.reserved_field(16) == 4 and Lights.reserved_strobe(8) == Lights.reserved_strobe(TEST_CAPACITY)
		and Lights.reserved_carried(8) == Lights.reserved_carried(TEST_CAPACITY) and Lights.reserved_field(8) == Lights.reserved_field(TEST_CAPACITY))
	var pilot := Vector3.ZERO
	var aircraft := Vector3(0, 3, -12)
	var twenty: Array = []
	for index in 20:
		twenty.append(_lamp("f%02d" % index, Lights.Kind.FIELD, Vector3(2 + index, 1, 0), 1.0, 50.0))
	check("N2b: 20 candidates give 16 lights with 16 slots, 8 for the smaller test envelope", Lights.select(twenty, pilot, pilot, [], 16).size() == 16
		and Lights.select(twenty, pilot, pilot, [], TEST_CAPACITY).size() == 8 and Lights.select_ranked(twenty, pilot, pilot, [], 16).dropped == 4)
	check("N2b: the 16 are the 8 plus the next 8 by rank", _ids(Lights.select(twenty, pilot, pilot, [], 16)).slice(0, 8)
		== _ids(Lights.select(twenty, pilot, pilot, [], TEST_CAPACITY)))
	var many: Array = []
	for i in 120:
		many.append(_lamp(str(i), Lights.Kind.FIELD, Vector3(i + 500, 2, 0), 1.0, 5.0))
	var maximum := Lights.select_ranked(many, aircraft, pilot, [], 1024, true, {}, true)
	check("Maximum requests every active light across the field", maximum.list.size() == 120)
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
	check("A zero capacity returns zero entries and a large budget fits every candidate", Lights.select(twenty, pilot, pilot, [], 0).is_empty()
		and Lights.select(twenty, pilot, pilot, [], 100).size() == 20)


## VQ-RT-N2 (review of 2026-12-12): the Club field's lamps at dark night as the census of the flight scene gives them
## (render-space metres): the pilot at the origin, the runway toward -z, the clubhouse and shelters toward +z.
func _club_night() -> Array:
	var lamps: Array = []
	var index := 0
	for x: float in [-0.9, -0.3, 0.3, 0.9]:
		lamps.append(_lamp("flood%d" % index, Lights.Kind.FIELD, Vector3(x, 11.75, 8.0), 0.08, 75.0 if absf(x) > 0.5 else 60.0,
			Vector3(0, -0.45, -1), 35.0))
		index += 1
	lamps.append(_lamp("windsock", Lights.Kind.FIELD, Vector3(-9.5, 1.2, 6.0), 0.025, 15.0, Vector3(0, 1, 0), 30.0))
	lamps.append(_lamp("pilot", Lights.Kind.FIELD, Vector3(-0.6, 1.15, -0.65), 0.05, 4.5))
	lamps.append(_lamp("veranda_west", Lights.Kind.FIELD, Vector3(-4.18, 1.95, 18.68), 0.032, 8.0))
	lamps.append(_lamp("veranda_east", Lights.Kind.FIELD, Vector3(4.18, 1.95, 18.68), 0.032, 8.0))
	lamps.append(_lamp("fire", Lights.Kind.FIELD, Vector3(15.0, 0.62, 24.0), 0.05, 4.2))
	index = 0
	for x: float in [-38.0, -24.0, 24.0, 38.0]:
		lamps.append(_lamp("work%d" % index, Lights.Kind.FIELD, Vector3(x, 2.81, 18.5), 2.0, 7.0, Vector3.DOWN, 65.0))
		index += 1
	lamps.append(_lamp("beacon", Lights.Kind.FIELD, Vector3(8.75, 8.06, 16.25), 0.9, 2.3))
	return lamps


func _view(from: Vector3, toward: Vector3, fov := 60.0) -> Dictionary:
	return Lights.view_volume(Transform3D(Basis.IDENTITY, from).looking_at(toward, Vector3.UP), fov, 16.0 / 9.0)


func _test_view() -> void:
	var eye := Vector3(0, 1.7, 0)
	var runway_aircraft := Vector3(-47.0, 0.24, -15.0) # on the runway, as in the reviewed capture
	var kit: Array = [_lamp("landing", Lights.Kind.LANDING, runway_aircraft + Vector3(0, 0.1, -0.3), 4.0, 40.0, Vector3(-1, -0.1, 0), 25.0)]
	var pavilion := _view(eye, Vector3(0, 1.9, 18.7))
	var runway := _view(eye, runway_aircraft)

	# The volume and the point near a lamp.
	check("N2 view: a view volume needs a finite perspective", not pavilion.is_empty() and Lights.view_volume(Transform3D.IDENTITY, 0.0, 1.0).is_empty()
		and Lights.view_volume(Transform3D.IDENTITY, 60.0, 0.0).is_empty() and Lights.view_volume(Transform3D.IDENTITY, NAN, 1.0).is_empty()
		and Lights.view_volume(Transform3D(Basis.IDENTITY, Vector3(INF, 0, 0)), 60.0, 1.0).is_empty())
	var inside := Vector3(1.0, 2.0, 15.0)
	check("N2 view: a point inside the view is its own nearest point", Lights.nearest_in_view(pavilion, inside).is_equal_approx(inside))
	check("N2 view: a point behind the camera maps to the camera", Lights.nearest_in_view(pavilion, Vector3(0, 1.7, -30)).distance_to(eye) < 0.5)
	var beside := Lights.nearest_in_view(pavilion, Vector3(60, 1.7, 10))
	check("N2 view: a point beside the view maps onto its side at the same depth", absf(beside.z - 10.0) < 1e-4 and beside.x < 60.0 and beside.x > 5.0)
	check("N2 view: a point beyond the far limit is clamped to that depth",
		absf((Lights.nearest_in_view(pavilion, Vector3(0, 1.7, 500)) - eye).dot(pavilion.forward) - Lights.VIEW_RADIUS_M) < 1e-3)
	check("N2 view: no view scores nothing", Lights.view_contribution(_lamp("v", Lights.Kind.FIELD, inside, 1.0, 8.0), {}) == 0.0)
	var near_pool := Lights.view_contribution(_lamp("n", Lights.Kind.FIELD, Vector3(0, 2, 6), 1.0, 8.0), pavilion)
	var far_pool := Lights.view_contribution(_lamp("f", Lights.Kind.FIELD, Vector3(0, 2, 60), 1.0, 8.0), pavilion)
	check("N2 view: of two equal lamps in view the one whose pool looks larger scores higher", near_pool > far_pool and far_pool > 0.0)
	check("N2 view: a lamp whose range ends short of the view scores 0",
		Lights.view_contribution(_lamp("b", Lights.Kind.FIELD, Vector3(0, 2, -30), 1.0, 8.0), pavilion) == 0.0)
	var edge_in := Lights.view_contribution(_lamp("e", Lights.Kind.FIELD, Vector3(19.9, 1.7, 20), 1.0, 8.0), pavilion)
	var edge_out := Lights.view_contribution(_lamp("e", Lights.Kind.FIELD, Vector3(26.5, 1.7, 20), 1.0, 8.0), pavilion)
	check("N2 view: the score falls off beside the view instead of stepping to 0", edge_out > 0.0 and edge_out < edge_in)

	# The reviewed defect: without the view the clubhouse's lamps are out of reach of the pilot and the aircraft.
	var blind := Lights.select_ranked(kit + _club_night(), runway_aircraft, eye, [], 16)
	var blind_ids := _ids(blind.list)
	check("N2 view: without a view the veranda, shelter, fire and beacon lamps are dropped (the reviewed defect)",
		not blind_ids.has("veranda_west") and not blind_ids.has("work1") and not blind_ids.has("fire") and not blind_ids.has("beacon")
		and int(blind.dropped) == 8 and blind.list.size() == 7)

	# Looking at the clubhouse.
	var seen := Lights.select_ranked(kit + _club_night(), runway_aircraft, eye, [], 16, false, pavilion)
	var seen_ids := _ids(seen.list)
	check("N2 view: looking at the clubhouse lists its veranda lamps, the fire, the beacon and the two work lights beside the view",
		seen_ids.has("veranda_west") and seen_ids.has("veranda_east") and seen_ids.has("fire") and seen_ids.has("beacon")
		and seen_ids.has("work1") and seen_ids.has("work2"))
	check("N2 view: the clubhouse view lists 13 of 16; the two work lights whose pools end outside the view are dropped",
		seen.list.size() == 13 and int(seen.dropped) == 2 and not seen_ids.has("work0") and not seen_ids.has("work3"))
	check("N2 view: the lamps near the pilot and the aircraft still hold the field's reserved slots",
		_ids(seen.list.slice(1, 5)).all(func(id: String) -> bool: return id.begins_with("flood") or id in ["pilot", "windsock"])
		and seen.list.slice(1, 5).all(func(entry: Dictionary) -> bool: return bool(entry.reserved)))
	for entry: Dictionary in seen.list:
		if str(entry.id) == "veranda_west":
			check("N2 view: a view-listed lamp reports its view score", float(entry.view_score) > 0.0 and float(entry.near_score) == 0.0)

	# Looking down the runway at the aircraft: the clubhouse behind the pilot costs no slot.
	var approach := Lights.select_ranked(kit + _club_night(), runway_aircraft, eye, [], 16, false, runway)
	var approach_ids := _ids(approach.list)
	check("N2 view: looking at the runway lists the floods and the pilot lamp, not the clubhouse behind",
		approach_ids.has("flood0") and approach_ids.has("flood3") and approach_ids.has("pilot") and not approach_ids.has("veranda_east")
		and not approach_ids.has("veranda_west") and not approach_ids.has("work2") and not approach_ids.has("work3")
		and not approach_ids.has("fire") and not approach_ids.has("beacon") and approach.list.size() == 9 and int(approach.dropped) == 6)

	# Eight slots (an engine without patch 0016): the reserved field slots stay with the aircraft's and pilot's lamps.
	var eight := Lights.select_ranked(kit + _club_night(), runway_aircraft, eye, [], 8, false, pavilion)
	var eight_ids := _ids(eight.list)
	check("N2 view: with 8 slots the list holds 8 and the two reserved field slots are not view-only lamps",
		eight.list.size() == 8 and float(eight.list[1].near_score) > 0.0 and float(eight.list[2].near_score) > 0.0
		and bool(eight.list[1].reserved) and bool(eight.list[2].reserved))
	check("N2 view: with 8 slots the free slots go to the lamps in view by score", eight_ids.has("beacon")
		and eight_ids.has("veranda_west") and eight_ids.has("veranda_east") and eight_ids.has("fire") and int(eight.dropped) == 7)
	var away := Lights.select_ranked(kit + _club_night(), runway_aircraft, eye, eight.ids, 8, false, runway)
	check("N2 view: turning to the runway drops the clubhouse lamps from the list",
		not _ids(away.list).has("veranda_west") and not _ids(away.list).has("fire") and _ids(away.list).has("flood0"))

	# Hysteresis: two equal lamps, one slot. The listed one stays while the head turns until the other leads by more
	# than HYSTERESIS; the expected holder is computed from the two view scores at each turn.
	var lamp_a := _lamp("a", Lights.Kind.FIELD, Vector3(-3, 2, 20), 1.0, 8.0)
	var lamp_b := _lamp("b", Lights.Kind.FIELD, Vector3(3, 2, 20), 1.0, 8.0)
	var far_aircraft := Vector3(0, 30, -300)
	var first := Lights.select_ranked([lamp_a, lamp_b], far_aircraft, eye, [], 1, false, _view(eye, Vector3(0, 2, 20)))
	check("N2 view: two equal lamps in view tie on score and the first id holds the slot", _ids(first.list) == ["a"]
		and is_equal_approx(Lights.view_contribution(lamp_a, _view(eye, Vector3(0, 2, 20))), Lights.view_contribution(lamp_b, _view(eye, Vector3(0, 2, 20)))))
	var holds := true
	var held := 0
	var replaced := 0
	for degrees: float in [10.0, 30.0, 41.0, 41.5, 42.0, 42.5, 43.0, 44.0, 46.0, 55.0]:
		var turn := _view(eye, eye + Vector3(sin(deg_to_rad(degrees)), 0.0, cos(deg_to_rad(degrees))) * 20.0)
		var score_a := Lights.view_contribution(lamp_a, turn)
		var score_b := Lights.view_contribution(lamp_b, turn)
		var expected := "a" if score_a * (1.0 + Lights.HYSTERESIS) >= score_b else "b"
		var picked := _ids(Lights.select_ranked([lamp_a, lamp_b], far_aircraft, eye, ["a"], 1, false, turn).list)
		holds = holds and picked == [expected]
		if expected == "a":
			held += 1
			if score_b > score_a:
				replaced += 1 # held although the other already scores higher
	check("N2 view: the listed lamp keeps its slot until the other leads by more than the hysteresis", holds and held >= 3 and held <= 9)
	var none := _view(eye, eye + Vector3(sin(deg_to_rad(80.0)), 0.0, cos(deg_to_rad(80.0))) * 20.0)
	check("N2 view: with both pools out of the view neither lamp is listed",
		Lights.select_ranked([lamp_a, lamp_b], far_aircraft, eye, ["a"], 1, false, none).list.is_empty())
	check("N2 view: within the hysteresis band the listed lamp stays though the other scores higher", replaced >= 1)

	# The limit holds for every list length, with and without a view.
	var many: Array = kit + _club_night()
	for extra in 30:
		many.append(_lamp("extra%02d" % extra, Lights.Kind.FIELD, Vector3(-20 + extra, 2.5, 22), 1.0, 9.0))
	var within := true
	for limit: int in [1, 2, 7, 8, 9, 16, 17, 64, 1000]:
		for volume: Dictionary in [{}, pavilion, runway]:
			within = within and Lights.select_ranked(many, runway_aircraft, eye, [], limit, false, volume).list.size() <= limit
	check("N2 view: the list never exceeds the limit in use", within)
	var managed := Lights.select_ranked(many, runway_aircraft, eye, [], 16, true, pavilion)
	check("N2 view: the managed policy takes the view too and keeps its limit", managed.list.size() == 16
		and _ids(managed.list).has("extra20") and float(managed.list[managed.list.size() - 1].view_score) > 0.0)

	# A lamp far from everything is not listed even in view; one within the view radius is.
	var distant := _view(eye, Vector3(0, 1.7, 200))
	check("N2 view: a field lamp beyond the view radius is not a candidate, one inside it is",
		Lights.select_ranked([_lamp("far", Lights.Kind.FIELD, Vector3(0, 3, 150), 5.0, 20.0)], runway_aircraft, eye, [], 16, false, distant).list.is_empty()
		and _ids(Lights.select_ranked([_lamp("mid", Lights.Kind.FIELD, Vector3(0, 3, 100), 5.0, 20.0)], runway_aircraft, eye, [], 16, false, distant).list) == ["mid"])
	check("N2 view: an aircraft light takes no view score",
		float(Lights.select_ranked([_lamp("nav", Lights.Kind.NAV, Vector3(0, 2, 15), 1.0, 3.0)], Vector3(0, 2, 15), eye, [], 16, false, pavilion).list[0].view_score) == 0.0)


func _test_moving_observer() -> void:
	# The camera moved since the controller last refreshed the view. Only the
	# pool's apparent size still uses that old origin.
	var view := _view(Vector3.ZERO, Vector3.FORWARD)
	var eye := Vector3(0, 0, -8)
	var lamp := _lamp("spot@1", Lights.Kind.FIELD, Vector3(0, 0, -10), 2.0, 5.0, Vector3.BACK * 3.0, 20.0)
	lamp.color = Color.RED
	lamp.fixture_id = "spot"
	lamp.binding_revision = 1
	var first := Lights.select_ranked([lamp], Vector3.ZERO, eye, [], 1, true, view)
	var spot: Dictionary = first.list[0]
	check("moving observer uses current near distance and cached view distance",
		is_equal_approx(spot.near_score, 2.0 * 0.2126 * 0.6 * 0.6 / 4.0)
		and is_equal_approx(spot.view_score, 2.0 * 0.2126 * 4.0 * 0.5 * 0.5)
		and spot.distance == 10.0)

	# Rebind the same sample and follow the aircraft with the camera.
	lamp.id = "spot@2"
	lamp.binding_revision = 2
	lamp.direction = Vector3.FORWARD
	lamp.color = Color.BLUE
	var second := Lights.select_ranked([lamp], eye, eye, first.ids, 1, true, view)
	var rebound: Dictionary = second.list[0]
	check("a rebound spot samples its new beam and color without inheriting the old rank",
		second.ids == ["spot@2"] and rebound.fixture_id == "spot" and rebound.binding_revision == 2
		and rebound.rank == rebound.score and rebound.distance == 2.0
		and is_equal_approx(rebound.near_score, 2.0 * 0.0722 * 0.6 * 0.6 * Lights.CONE_FLOOR / 4.0)
		and spot.binding_revision == 1 and spot.id == "spot@1")


func _test_field_fallback() -> void:
	# One near lamp and two view-only lamps compete for two field reservations.
	var lamps := [
		_lamp("near", Lights.Kind.FIELD, Vector3(0, 0, -1), 4.0, 4.0),
		_lamp("visible", Lights.Kind.FIELD, Vector3(0, 0, -10), 1.0, 2.0),
		_lamp("next", Lights.Kind.FIELD, Vector3(0, 0, -20), 1.0, 2.0),
	]
	var original := lamps.duplicate(true)
	var result := Lights.select_ranked(lamps, Vector3.ZERO, Vector3.ZERO, [], TEST_CAPACITY, false,
		_view(Vector3.ZERO, Vector3.FORWARD))
	check("field fallback skips the near lamp and leaves the last lamp free",
		result.ids == ["near", "visible", "next"] and _ids(result.list) == result.ids
		and result.reserved == 2 and result.dropped == 0
		and result.list[0].reserved and result.list[1].reserved and not result.list[2].reserved)
	check("reservations never change the candidate lamps", lamps == original)


## VQ-RT-N2: stops by fixture family, from the role meta or the fixture builders' node names.
func _test_fixture_families() -> void:
	check("N2 families: the role meta wins, then the builders' node names", Lights.field_family("pilot_station", "WorkLight") == "pilot_station"
		and Lights.field_family("", "WorkLight") == "work_light" and Lights.field_family("", "WorkLight2") == "work_light"
		and Lights.field_family("", "FlagBeacon") == "flag_beacon" and Lights.field_family("", "VerandaPool_West") == "veranda"
		and Lights.field_family("", "WarmFireLight") == "campfire" and Lights.field_family("", "flood_west") == "")
	check("N2 families: stops per family; a flood or an unknown lamp keeps 0.20 m", Lights.field_stop("pilot_station") == Lights.BARE_LAMP_STOP_M
		and Lights.field_stop("work_light") == Lights.WORK_LIGHT_STOP_M and Lights.field_stop("flag_beacon") == Lights.BEACON_STOP_M
		and Lights.field_stop("veranda") == Lights.FIELD_STOP_M and Lights.field_stop("campfire") == Lights.FIELD_STOP_M
		and Lights.field_stop("runway_flood") == Lights.FIELD_STOP_M and Lights.field_stop("") == Lights.FIELD_STOP_M)
	# The beacon's light is the centre of its lens (radius 0.046 m) over a holder whose far corner is 0.076 m away.
	check("N2 families: the beacon stop leaves its lens and holder, the work-light stop its diffuser gap",
		Lights.BEACON_STOP_M > 0.076 and Lights.BEACON_STOP_M < 0.10 and Lights.WORK_LIGHT_STOP_M > 0.012 and Lights.WORK_LIGHT_STOP_M < 1.0)
