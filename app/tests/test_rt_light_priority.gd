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
		_lamp("wash", Lights.Kind.SPILL, Vector3(0, 2, -30), 0.5, 6.0),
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
	check("free slots are not marked reserved", not list[2].reserved and not list[7].reserved)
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

	print("RT light priority: %d passed, %d failed" % [checks - failures, failures])
	quit(1 if failures else 0)
