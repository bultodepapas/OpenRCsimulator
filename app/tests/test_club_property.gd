# SC-26: the club's own land. Its data is valid, what is drawn is what is solid, every quality has the same solids,
# flight logs rebuild it, and scripts and traces do not get it unless they ask.
# Headless: no claim about its looks or frame cost. Clearances are checked by tools/scenery/property/place.py.
extends SceneTree

const Property := preload("res://scenery/club_property.gd")
const View := preload("res://render/property/property_view.gd")
const HedgeKit := preload("res://render/property/hedge_kit.gd")
const Meadow := preload("res://render/property/meadow.gd")
const ClubPits := preload("res://scenery/club_pits.gd")
const RaceVenue := preload("res://scenery/race_venue.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const CarTrack := preload("res://physics/ground_vehicle/airfield_track.gd")
const Airspace := preload("res://ai/companions/airspace.gd")

## Room kept below the companions' limit for the next scenery change.
const SPARE_PROXIES := 700
## A model that leaves the runway's end climbs over the boundary; see place.py height_limit().
const RUNWAY_HALF := Vector2(6.0, 50.0)
const RUNWAY_NORTH_M := 15.0

var _count := 0
var _failures := 0


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_count += 1
	if not ok:
		_failures += 1
	print("%s %s %s" % ["ok  " if ok else "FAIL", label, str(detail).left(600) if not ok else ""])


func _initialize() -> void:
	var field: Dictionary = FieldLoader.load_from().field
	var loaded := Property.load_version()
	var legacy := Property.load_version(1)
	_check("legacy v1 property data stays valid for replay", legacy.ok, legacy.errors)
	_check("property data", loaded.ok, loaded.errors)
	if loaded.ok:
		_selection()
		_solids(loaded.property, field)
		_view(loaded.property)
	print("club property: %d checks, %d failures" % [_count, _failures])
	quit(int(_failures > 0))


func _selection() -> void:
	_check("a script gets the old boundary", not Property.wanted({}, false, false) and ClubPits.selection(true).is_empty())
	_check("a visit has the property", Property.wanted({}, true, false))
	_check("switches win", not Property.wanted({property = "off"}, true, false) and Property.wanted({property = "on", trace = "x"}, false, false))
	for launch: String in Property.PINNED_LAUNCHES:
		_check("old boundary for " + launch, not Property.wanted({launch: "on"}, true, false))
	ClubPits.next_visit()
	var layout := ClubPits.selection(true)
	_check("the visit's record carries it", layout.get("property") == Property.record() and ClubPits.valid(layout), layout)
	for bad: Variant in [true, {}, {version = 99}, {version = 1.5}, {version = 1, extra = 0}]:
		_check("refuses record " + str(bad), not Property.valid(bad) and not ClubPits.valid({property = bad}))


func _solids(property: Dictionary, field: Dictionary) -> void:
	var car: Dictionary = CarTrack.load_default().track
	var before: Dictionary = CollisionSetup.build(field, car, {}).world
	var built := CollisionSetup.build(field, car, {property = Property.record()})
	_check("solid beside the car circuit", built.ok, built.errors)
	if not built.ok:
		return
	var kept := {}
	for proxy: Dictionary in built.world.proxies:
		kept[proxy.id] = proxy
	var lost := {}
	for proxy: Dictionary in before.proxies:
		if not kept.has(proxy.id):
			# The car circuit renames the hedges it shortens; a tree's id carries its prefab before its group.
			lost[str(proxy.id).get_slice(":", 2 if ":shade-tree:" in str(proxy.id) else 1).trim_prefix("circuit-")] = str(proxy.id)
		elif not str(proxy.id).contains("property"):
			_failures += int(kept[proxy.id].hash() != proxy.hash())
	_check("only the replaced boundary went away", lost.keys().all(func(id: String) -> bool: return property.replaces.has(id)), lost)
	var full := CollisionSetup.build(field, car, {property = Property.record(), race_venue = RaceVenue.record()})
	_check("a full visit stays inside the companions' inventory", full.ok and full.world.proxies.size() <= Airspace.MAX_PROXIES - SPARE_PROXIES,
		full.world.proxies.size() if full.ok else full.errors)
	# The same bytes a flight log stores.
	var record: Dictionary = JSON.parse_string(JSON.stringify(built.world.club_pits))
	var again := CollisionSetup.build(field, car, record)
	_check("a flight log rebuilds it", again.ok and again.world.identity == built.world.identity)
	_check("it is another world than the old boundary", built.world.identity != before.identity)
	var mine: Array = built.world.proxies.filter(func(p: Dictionary) -> bool: return str(p.id).contains("property-"))
	_check("nothing stands on the runway", mine.all(func(p: Dictionary) -> bool:
		return absf(0.5 * (p.bounds_north_min + p.bounds_north_max) - RUNWAY_NORTH_M) > RUNWAY_HALF.x + 0.5 * (p.bounds_north_max - p.bounds_north_min) \
			or absf(0.5 * (p.bounds_east_min + p.bounds_east_max)) > RUNWAY_HALF.y + 0.5 * (p.bounds_east_max - p.bounds_east_min)))
	# One solid at least for every hedge leg, shrub, tree, gate and pole.
	var solid := {}
	for proxy: Dictionary in mine:
		var group := str(proxy.id).get_slice(":", 1)
		solid[group] = solid.get(group, 0) + 1
	for hedge: Dictionary in property.hedges:
		_check("solid hedge " + hedge.id, solid.get("property-hedge-" + hedge.id, 0) >= hedge.points.size() - 1)
	var outer: Array = property.outer_hedges.filter(func(h: Dictionary) -> bool: return solid.get("property-outer-" + h.id, 0) < h.points.size() - 1)
	_check("every outlying hedge is solid", outer.is_empty(), outer)
	for fence: Dictionary in property.fences:
		_check("solid fence " + fence.id, solid.get("property-fence-" + fence.id, 0) > 0)
	for gate: Dictionary in property.gates:
		_check("solid gate " + gate.id, solid.get("property-gate-" + gate.id, 0) > 0)
	_check("every power pole is solid", solid.get("property-poles", 0) >= property.poles.size(), solid.get("property-poles", 0))
	var trees := mine.filter(func(p: Dictionary) -> bool: return p.kind.begins_with("tree") and p.part == "trunk").size()
	_check("every tree has a trunk", trees >= property.trees.size(), [trees, property.trees.size()])


func _view(property: Dictionary) -> void:
	var sounds := Property.sound_groups(Property.record())
	_check("cyclists and gates keep their sounds", sounds[0].points.size() > 100 and sounds.size() == property.gates.size() + 1
		and Property.sound_groups({}).is_empty())
	_check("no node without a record", View.build({}, "high", {}) == null)
	var shapes := {}
	var inward := {}
	var grass := {}
	for quality: String in ["low", "balanced", "high"]:
		var view := View.build(Property.record(), quality, {})
		var bodies := {}
		var draws := {near = 0, always = 0}
		var ids := {}
		var down := 0
		for node: Node in view.find_children("*", "GeometryInstance3D", true, false):
			var label := str(node.name)
			draws["near" if node.visibility_range_end > 0.0 else "always"] += 1
			if label.begins_with("Body"):
				bodies[label] = node.multimesh.instance_count
				inward[label.get_slice("_", 1)] = _facing_in(node.multimesh.mesh)
			for span: Dictionary in node.get_meta("damage_ranges", []):
				ids[str(span.get("id", ""))] = true
			if label.begins_with("Margin") or label in ["Lane", "NearFields", "Ground"]:
				down += _facing_down(node.mesh)
		shapes[quality] = bodies
		grass[quality] = view.get_node("Meadow").get_meta("stats")
		_check(quality + ": ground surfaces face up", down == 0, down)
		_check(quality + ": few draws that never cull by range", draws.always <= 130, draws)
		var missing: Array = property.fences.filter(func(f: Dictionary) -> bool:
			return not ids.keys().any(func(id: String) -> bool: return id.contains("property-fence-" + f.id)))
		_check(quality + ": every fence can break", missing.is_empty(), [missing.map(func(f: Dictionary) -> String: return f.id), ids.keys().slice(0, 4)])
		view.free()
	_check("hedge bodies are closed towards the outside", inward.size() == 4 and inward.values().max() == 0, inward)
	_check("every quality has the same hedges", shapes.low == shapes.high and shapes.balanced == shapes.high)
	_check("the edge of the meadow shows at every quality, its standing grass only from Medium", grass.low.edge > 200
		and grass.low.edge == grass.high.edge and grass.low.standing == 0 and grass.balanced.standing > 1000, grass)
	_meadow(property)
	var fewer := HedgeKit.TIERS
	_check("a lower quality draws fewer separate leaves, nearer", fewer.low.range_m < fewer.balanced.range_m and fewer.balanced.range_m < fewer.high.range_m
		and fewer.low.top_m < fewer.balanced.top_m and fewer.balanced.top_m < fewer.high.top_m
		and fewer.low.side < fewer.balanced.side and fewer.balanced.side < fewer.high.side)
	_check("the lane keeps the meadow off", not View.grass_exclusions(Property.record()).is_empty() and View.grass_exclusions({}).is_empty())


## The club mows what people and models use, and nothing tall may grow there.
func _meadow(property: Dictionary) -> void:
	var tall := func(at: Vector2) -> bool: return Meadow.distance(property.meadow, at) > -1.0
	var used: Array[Vector2] = [Vector2.ZERO, Vector2(-40, -15), Vector2(-22, 0), Vector2(-18, 31), Vector2(-18, -31), Vector2(62, 0), Vector2(20, 24), Vector2(20, -24)]
	for east in range(-70, 71, 10):
		used.append_array([Vector2(3, east), Vector2(15, east), Vector2(35, east)])
	for prop: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/race/venue.json")).props:
		used.append(Vector2(prop.north_m, prop.east_m))
	_check("runway, pits, circuit and race ground are mown", used.filter(tall).is_empty(), used.filter(tall))
	_check("mown paths reach the field gates", not tall.call(Vector2(75, -44)) and not tall.call(Vector2(44, 160)))
	_check("hay stands towards the boundary", Meadow.distance(property.meadow, Vector2(80, -120)) > 5.0 and Meadow.distance(property.meadow, Vector2(0, 160)) > 5.0
		and Meadow.distance(property.meadow, Vector2(500, 0)) < 0.0)
	_check("the edge line lies on the edge", property.meadow.edge.all(func(line: PackedVector2Array) -> bool:
		return Array(line).all(func(at: Vector2) -> bool: return absf(Meadow.distance(property.meadow, at)) < 2.6)))
	# The solid middle keeps the turf below it from being shaded; only a narrow edge may blend.
	var parts := Meadow.build(property.meadow, "low", null, null)
	var mesh: ArrayMesh = (parts.get_node("Ground") as MeshInstance3D).mesh
	_check("most of the meadow is drawn solid", mesh.surface_get_array_index_len(0) > mesh.surface_get_array_index_len(1)
		and not "ALPHA" in (mesh.surface_get_material(0) as ShaderMaterial).shader.code
		and "ALPHA" in (mesh.surface_get_material(1) as ShaderMaterial).shader.code,
		[mesh.surface_get_array_index_len(0), mesh.surface_get_array_index_len(1)])
	parts.free()


static func _facing_down(mesh: ArrayMesh) -> int:
	var wrong := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			# Godot's front faces are clockwise.
			var normal := (at[indices[i + 2]] - at[indices[i]]).cross(at[indices[i + 1]] - at[indices[i]])
			wrong += int(normal.y < -1.0e-6)
	return wrong


## Triangles whose front points against the normals of their corners.
static func _facing_in(mesh: ArrayMesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var wrong := 0
	for i in range(0, indices.size(), 3):
		var front := (at[indices[i + 2]] - at[indices[i]]).cross(at[indices[i + 1]] - at[indices[i]])
		wrong += int(front.dot(normals[indices[i]] + normals[indices[i + 1]] + normals[indices[i + 2]]) < -1.0e-6)
	return wrong
