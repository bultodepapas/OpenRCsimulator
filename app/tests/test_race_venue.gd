# DR-42: the club's permanent drone race ground. Its data is valid, its courses are clear of its props and of the field,
# what is drawn is what is solid, flight logs rebuild it, and scripts and traces do not get it unless they ask.
# Headless: no claim about its looks or frame cost.
extends SceneTree

const RaceVenue := preload("res://scenery/race_venue.gd")
const Exposure := preload("res://render/world/exposure.gd")
const View := preload("res://render/race_venue/race_venue_view.gd")
const ClubPits := preload("res://scenery/club_pits.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const CarTrack := preload("res://physics/ground_vehicle/airfield_track.gd")
const Quad := preload("res://vehicles/multirotor/multirotor_scene.gd")
const Track := preload("res://sim/race/track.gd")

## A 5-inch quad with propellers, flying 0.5 m off the painted line.
const LINE_CLEARANCE_M := 0.75
const RUNWAY_NORTH_EDGE_M := 21.0

var _count := 0
var _failures := 0


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_count += 1
	if not ok:
		_failures += 1
	print("%s %s %s" % ["ok  " if ok else "FAIL", label, str(detail) if not ok else ""])


func _initialize() -> void:
	var field: Dictionary = FieldLoader.load_from().field
	var loaded := RaceVenue.load_version()
	_check("venue data", loaded.ok, loaded.errors)
	if loaded.ok:
		var venue: Dictionary = loaded.venue
		_data(venue, field)
		_solids(venue, field)
		_selection(field)
		_view(venue, field)
	print("race venue: %d checks, %d failures" % [_count, _failures])
	quit(int(_failures > 0))


func _data(venue: Dictionary, field: Dictionary) -> void:
	_check("the activity flies the venue's own course", str(venue.track.id) == str(Track.load_file(Quad.RACE_TRACK).track.id))
	for path: String in Quad.RACE_TRACKS:
		var loaded := Track.load_file(path)
		var course: Dictionary = Track.prepare(loaded.track, field, RaceVenue.ground_height(field)) if loaded.ok else loaded
		_check("course resolves on the field: " + path.get_file(), course.ok, course.errors)
		_check("both courses share the painted pad", loaded.ok and loaded.track.pad == venue.track.pad)
		var least := INF
		var nearest := ""
		for point: PackedFloat64Array in RaceVenue.racing_line(loaded.track, 24):
			for prop: Dictionary in venue.props:
				for part: Array in RaceVenue.parts(str(prop.kind)):
					var local := View.placement(prop).affine_inverse() * Vector3(point[1], point[2], -point[0])
					var gap := (local - Vector3(part[1], part[2], part[3])).abs() - 0.5 * Vector3(part[4], part[5], part[6])
					var distance := gap.max(Vector3.ZERO).length()
					if distance < least:
						least = distance
						nearest = "%s %s" % [prop.id, part[0]]
		_check("the flying line clears every prop: " + path.get_file(), least >= LINE_CLEARANCE_M, "%.2f m to %s" % [least, nearest])
	var old: Dictionary = Track.load_file("res://data/race/tracks/openrc-practice-oval-1.json").track
	var ids: Array = venue.track.gates.map(func(gate: Dictionary) -> String: return gate.id)
	_check("the first practice oval lives on inside the longer course",
		old.gates.all(func(gate: Dictionary) -> bool: return gate.id in ids) and ids.size() > old.gates.size())
	var bake: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/scenery/race_venue/bake.json"))
	_check("baked ground matches the course and layout (run tools/scenery/race_venue/bake_ground.py)",
		bake.course_sha256 == str(venue.track.source_sha256) and bake.venue_sha256 == FileAccess.get_sha256(RaceVenue.PATHS[1]))
	var region: Array = bake.region_ne_m
	_check("the view lays the bake where it was painted",
		View.REGION == Vector4(region[2], -region[1], region[3] - region[2], region[1] - region[0]))


func _solids(venue: Dictionary, field: Dictionary) -> void:
	var car: Dictionary = CarTrack.load_default().track
	var before: Dictionary = CollisionSetup.build(field, car, {}).world
	var built := CollisionSetup.build(field, car, {race_venue = RaceVenue.record()})
	_check("solid beside the car circuit", built.ok, built.errors)
	if not built.ok:
		return
	var mine: Array = built.world.proxies.filter(func(p: Dictionary) -> bool: return p.kind == "race_venue")
	_check("the rest of the field is untouched", built.world.proxies.size() - mine.size() == before.proxies.size())
	_check("four solid sides for every gate", mine.filter(func(p: Dictionary) -> bool:
		return p.part == "gate_frame").size() == 4 * venue.track.gates.size())
	_check("nothing stands on the runway side", mine.all(func(p: Dictionary) -> bool:
		return p.bounds_north_min > RUNWAY_NORTH_EDGE_M + 5.0))
	var touching: Array = []
	for a: Dictionary in mine:
		for b: Dictionary in before.proxies:
			if a.bounds_north_min < b.bounds_north_max and a.bounds_north_max > b.bounds_north_min \
					and a.bounds_east_min < b.bounds_east_max and a.bounds_east_max > b.bounds_east_min \
					and a.bounds_down_min < b.bounds_down_max and a.bounds_down_max > b.bounds_down_min:
				touching.append([a.id, b.id])
	_check("clear of the car circuit and all scenery", touching.is_empty(), touching)
	# The same bytes a flight log stores.
	var record: Dictionary = JSON.parse_string(JSON.stringify(built.world.club_pits))
	var again := CollisionSetup.build(field, car, record)
	_check("a flight log rebuilds it", again.ok and again.world.identity == built.world.identity)
	var props := CollisionSetup.build(field, car, {race_venue = RaceVenue.record(false)})
	_check("the quad's world leaves the gates to its session", props.ok and props.world.identity != built.world.identity
		and props.world.proxies.all(func(p: Dictionary) -> bool: return p.part != "gate_frame"))
	for bad: Variant in [true, {}, {version = 1}, {version = 99, gates = true}, {version = 1, gates = 1},
			{version = 1, gates = true, extra = 0}]:
		_check("refuses record " + str(bad), not CollisionSetup.build(field, car, {race_venue = bad}).ok)


func _selection(field: Dictionary) -> void:
	_check("a script gets no race ground", not RaceVenue.wanted({}, false, false) and ClubPits.selection(true).is_empty())
	_check("a visit has one", RaceVenue.wanted({}, true, false))
	_check("switches win", not RaceVenue.wanted({race_venue = "off"}, true, false) and RaceVenue.wanted({race_venue = "on", trace = "x"}, false, false))
	for launch: String in RaceVenue.PINNED_LAUNCHES:
		_check("stock obstacles for " + launch, not RaceVenue.wanted({launch: "on"}, true, false))
	ClubPits.next_visit()
	var layout := ClubPits.selection(true)
	_check("the visit's record is complete", layout.has("race_venue") and ClubPits.valid(layout))
	var built := CollisionSetup.build(field, {}, layout)
	_check("parked aircraft and race ground share one record", built.ok and built.world.club_pits == layout, built.errors)


func _view(venue: Dictionary, field: Dictionary) -> void:
	_check("no node without a record", View.build(field, {}) == null)
	var view := View.build(field, RaceVenue.record())
	root.add_child(view)
	_check("drawn gates", view.course_visual != null and view.course_visual.gate_views.size() == venue.track.gates.size())
	_check("few draws for all props", view.get_children().filter(func(node: Node) -> bool: return node is GeometryInstance3D).size() <= 12,
		view.get_children())
	# Every drawn prop fits its solids: no solid air, and no part above ankle height sticking out.
	for kind: String in RaceVenue.SOLIDS:
		var drawn := AABB()
		for surface: Dictionary in View._surfaces(kind):
			for vertex: Vector3 in surface.arrays[Mesh.ARRAY_VERTEX]:
				drawn = AABB(vertex, Vector3.ZERO) if drawn == AABB() else drawn.expand(vertex)
		var solid := AABB()
		for part: Array in RaceVenue.parts(kind):
			var size := Vector3(part[4], part[5], part[6])
			var box := AABB(Vector3(part[1], part[2], part[3]) - 0.5 * size, size)
			solid = box if solid == AABB() else solid.merge(box)
			_check("%s %s stands on or above the ground" % [kind, part[0]], box.position.y > -0.02)
		_check(kind + " solids stay inside the model", drawn.grow(0.12).encloses(solid), [drawn, solid])
		_check(kind + " is as tall as its solids", absf(drawn.end.y - solid.end.y) < 0.2, [drawn.end.y, solid.end.y])
	_gate_light(view)
	view.use_gates_of(null)
	_check("the quad hides them", view.course_visual == null and view.get_node_or_null("RaceCourse") == null)
	_check("no gates, no gate light", view._lit.all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("gate_count") == 0))
	view.free()


## A gate's light on its surroundings has the colour its LEDs show now, and so has the lamp on a passing aircraft.
func _gate_light(view: Node3D) -> void:
	var visual: RefCounted = view.course_visual
	var solid: ShaderMaterial = view._lit.filter(func(m: ShaderMaterial) -> bool: return m.shader.resource_path.ends_with("solid.gdshader"))[0]
	var shown := func(i: int) -> Vector4: return (solid.get_shader_parameter("gate_colour") as PackedVector4Array)[i]
	_check("every surface knows every gate", view._lit.size() >= 6 and view._lit.all(func(m: ShaderMaterial) -> bool:
		return m.get_shader_parameter("gate_count") == visual.gate_frames.size()))
	_check("one gate lights magenta, the next blue", shown.call(0).x > 3.0 * shown.call(0).z and shown.call(1).z > 3.0 * shown.call(1).x,
		[shown.call(0), shown.call(1)])
	visual.set_exposure(1000.0)
	visual.set_next(0)
	view._update_gate_light()
	_check("the next gate lights green", shown.call(0).y > 2.0 * shown.call(0).x and shown.call(0).y > 2.0 * shown.call(0).z, shown.call(0))
	visual.gate_passed(0)
	visual.update(0.01)
	view._update_gate_light()
	_check("a passed gate flashes white on its surroundings", shown.call(0).x > 1.5 and shown.call(0).z > 1.5, shown.call(0))
	visual.update(1.0)
	visual.set_next(-1)
	view._update_gate_light()
	var before := [Exposure.last, Exposure.view_target]
	var gate: Dictionary = visual.gate_frames[1]
	var beside: Vector3 = gate.centre + gate.across * (gate.w + 1.0)
	_check("nearest point of the LED frame", View.frame_point(gate, beside).is_equal_approx(gate.centre + gate.across * gate.w)
		and View.frame_point(gate, gate.centre + gate.up * 9.0).is_equal_approx(gate.centre + gate.up * gate.h))
	Exposure.view_target = beside
	Exposure.last = Exposure.DAY
	view._update_spill()
	_check("no gate lamp by day", not view._spill.visible)
	Exposure.last = 1000.0
	view._update_spill()
	_check("a blue gate lights the aircraft beside it blue", view._spill.visible and view._spill.light_color.b > 2.0 * view._spill.light_color.r
		and view._spill.light_energy > 0.0 and absf(view._spill.spot_range - 1.0 - View.SPILL_MARGIN_M) < 1.0e-4, view._spill.light_color)
	Exposure.view_target = gate.centre + Vector3.UP * 60.0
	view._update_spill()
	_check("and leaves a distant one alone", not view._spill.visible)
	Exposure.last = before[0]
	Exposure.view_target = before[1]
