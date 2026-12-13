## TPD-03c / 06a. Isolate the session interval and exercise the real relief and lake providers.
extends SceneTree

const Field := preload("res://accessories/parachute/toy_parachute_field.gd")
const Terrain := preload("res://physics/ground_terrain.gd")
const Loader := preload("res://data/lake_loader.gd")
const Lake := preload("res://physics/lake_surface.gd")

class Interval extends RefCounted:
	var surfaces := PackedFloat64Array()
	var lake := {}
	var road: Callable
	var terrain_overlay := {}
	var wind_calls := 0
	var atmosphere := {ok = true, rho_kgm3 = 1.17}
	var invalid_wind := false

	func wind_world(p: PackedFloat64Array, t: float) -> PackedFloat64Array:
		wind_calls += 1
		return PackedFloat64Array([p[0], t, NAN if invalid_wind else -3.0])

	func air_world(_p: PackedFloat64Array) -> Dictionary:
		return atmosphere


var _failures := 0
var _count := 0


func _check(label: String, ok: bool) -> void:
	_count += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	_air()
	_ground()
	_lake()
	print("%d field checks passed" % _count if _failures == 0 else "%d of %d failed" % [_failures, _count])
	quit(1 if _failures else 0)


func _air() -> void:
	var field := Field.new()
	var owner := Interval.new()
	var p := PackedFloat64Array([12.0, 7.0, -2.0])
	_check("missing owner", not field.configure(null) and field.air(p, 1.0).is_empty())
	_check("accepted flat field", field.configure(owner))
	_check("one wind query at the toy and absolute time",
		field.air(p, 7.5) == PackedFloat64Array([12.0, 7.5, -3.0, 1.17]) and owner.wind_calls == 1)
	_check("invalid input never reaches the owner", field.air(p, -1.0).is_empty() \
		and field.air(p.slice(1), 7.5).is_empty() and owner.wind_calls == 1)
	owner.invalid_wind = true
	_check("invalid wind cannot turn into calm air", field.air(p, 1.0).is_empty())
	owner.invalid_wind = false
	for density: Variant in [NAN, 0.0, -1.0, INF, "1.2", true]:
		owner.atmosphere.rho_kgm3 = density
		_check("malformed density %s" % density, field.air(p, 1.0).is_empty())
	owner.atmosphere = {ok = false, rho_kgm3 = 1.0}
	_check("owner failure", field.air(p, 1.0).is_empty())


func _ground() -> void:
	var field := Field.new()
	var owner := Interval.new()
	_check("flat pavement", field.configure(owner))
	var a := PackedFloat64Array([1.0, 2.0, -0.5])
	var b := PackedFloat64Array([1.3, 2.0, 1.5])
	var hit := field.support(a, b, 0.0, 0.01)
	_check("exact flat fraction", hit.ok and hit.hit and hit.fraction == 0.25 \
		and hit.surface_down_m == 0.0 and hit.material == "ground")
	_check("stationary release probe clears", field.support(a, a, 2.0, 2.0) == {ok = true, hit = false})
	_check("initial overlap wins while rising", field.support(b, a, 2.0, 3.0).get("fraction") == 0.0)
	_check("unordered interval", not field.support(a, b, 1.0, 0.0).ok)
	b[2] = INF
	_check("infinite coordinate", not field.support(a, b, 1.0, 2.0).ok)
	owner.surfaces = PackedFloat64Array([-INF, INF, -INF, INF, 0.6, 7.5])
	_check("stale surface binding", not field.support(a, a, 0.0, 1.0).ok)
	_check("qualified GP-01 turf", field.configure(owner))
	# Independent roots of the three GP-01 sines at 6 mm. Both endpoints
	# clear the ridge, and each direction must find its own entry.
	a = PackedFloat64Array([0.2, 0.0, -0.006])
	b = PackedFloat64Array([0.45, 0.0, -0.006])
	hit = field.support(a, b, 0.0, 1.0)
	_check("first crossing from south", hit.ok and hit.hit and absf(hit.fraction - 0.11476285169645445) < 0.00025)
	hit = field.support(b, a, 0.0, 1.0)
	_check("first crossing from north", hit.ok and hit.hit and absf(hit.fraction - 0.1620095795217468) < 0.00025)
	_check("insufficient search cannot certify a miss",
		not field._dry_support(a, PackedFloat64Array([0.25, 0, 0]), 0.0, 1.0, [0]).ok)
	owner.surfaces = PackedFloat64Array([0.3, 1.0, -1.0, 1.0, 0.8, 2.5, -INF, INF, -INF, INF, 0.6, 7.5])
	_check("blended runway seam", field.configure(owner))
	a[2] = -0.1
	b[2] = 0.1
	hit = field.support(a, b, 1.0, 2.0)
	var f: float = hit.get("fraction", NAN)
	var height := Terrain.sample(lerpf(a[0], b[0], f), 0.0, owner.surfaces)
	_check("contact lies on the composed relief", hit.ok and hit.hit and hit.surface_down_m == -height[0] \
		and absf(lerpf(a[2], b[2], f) + height[0]) < 0.0001)
	owner.terrain_overlay = {id = "circuit"}
	_check("unqualified circuit blocks admission", not field.configure(owner) and not field.support(a, b, 0.0, 1.0).ok)
	owner.terrain_overlay = {}
	owner.road = func(): return {}
	_check("road never falls through to pavement", not field.configure(owner))
	owner.road = Callable()
	owner.surfaces = PackedFloat64Array([1.0])
	_check("invalid surface table", not field.configure(owner))


func _lake() -> void:
	var loaded := Loader.load_from()
	_check("load authored lake", loaded.ok)
	if not loaded.ok:
		return
	var owner := Interval.new()
	owner.lake = loaded.lake
	var field := Field.new()
	_check("admit normalized lake", field.configure(owner))
	for east: float in [125.0, 174.0]:
		var a := PackedFloat64Array([110.0, east, -0.5])
		var b := PackedFloat64Array([110.0, east, 1.5])
		var expected := Lake.sweep_probe(owner.lake, a, b, 10.0, 10.1)
		var hit := field.support(a, b, 10.0, 10.1)
		_check("preserve provider event at E=%s" % east, hit.ok and hit.hit and expected.hit \
			and hit.fraction == expected.fraction and hit.surface_down_m == expected.surface_down_m \
			and hit.material == ("water" if east == 125.0 else "bank_ground"))
	var dry := PackedFloat64Array([110.0, 180.0, -0.1])
	var water := PackedFloat64Array([110.0, 125.0, 1.9])
	var first := field.support(dry, water, 1.0, 2.0)
	_check("dry crossing precedes bank entry", first.ok and first.hit and first.material == "ground" \
		and absf(first.fraction - 0.05) < 1e-12)
	var outside := PackedFloat64Array([110.0, 2500.0, 1.0])
	_check("lake sweep failure propagates", not field.support(dry, outside, 0.0, 1.0).ok)
	owner.lake.waves = [{"amplitude_m": 0.03, "wavelength_m": 10.0, "period_s": 2.0,
		"heading_rad": 0.0, "phase_rad": 0.0}]
	_check("wave change needs a fresh binding", not field.support(dry, dry, 0.0, 0.0).ok)
	_check("admit changed wave", field.configure(owner))
	var probe := PackedFloat64Array([110.0, 125.0, 0.43])
	var crest := field.support(probe, probe, 0.0, 2.0)
	_check("wave rises into a stationary probe between clear endpoints", crest.ok and crest.hit \
		and crest.material == "water" and crest.fraction > 0.0 and crest.fraction < 1.0)
	owner.lake = {identity = "incomplete"}
	_check("malformed lake", not field.configure(owner))
