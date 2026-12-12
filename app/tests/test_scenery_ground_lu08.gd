extends SceneTree

const MeshKit = preload("res://scenery/mesh_kit.gd")
const GroundFeatures = preload("res://scenery/ground_features.gd")
const Prefabs = preload("res://scenery/prefabs.gd")
const ParkedAircraft = preload("res://scenery/parked_aircraft.gd")
const Verge = preload("res://scenery/pit_shelter_verge.gd")

var failures := 0


func _initialize() -> void:
	_test_apron()
	_test_service_details()
	_test_foam_contact()
	_test_shelter_verge()
	print("LU08 scenery ground checks passed" if failures == 0 else "%d LU08 scenery ground checks failed" % failures)
	quit(1 if failures > 0 else 0)


func _test_apron() -> void:
	var apron := PackedVector2Array([
		Vector2(-33.5, -24.0), Vector2(-33.5, 5.5), Vector2(-35.0, 7.0), Vector2(-44.5, 7.0),
		Vector2(-45.5, 5.5), Vector2(-45.5, -34.5), Vector2(-44.0, -36.0), Vector2(-35.0, -36.0), Vector2(-33.5, -34.0),
	])
	var first := MeshKit.new()
	var repeated := MeshKit.new()
	GroundFeatures.patch(first, apron, "gravel", "temperate", 913)
	GroundFeatures.patch(repeated, apron, "gravel", "temperate", 913)
	_check("car apron remains within the ground triangle budget", first.triangle_count() <= 4000)
	_check("apron triangles remain within clipped tile bounds", _max_triangle_edge(first) <= 2.0)
	_check("sparse aggregate uses sub-metre clipped cells", _small_triangle_count(first) >= 20)
	_check("apron fill is deterministic", first.verts == repeated.verts and first.cols == repeated.cols)
	_check("apron uses only the established shoulder and surface lifts", _has_only_lifts(first, [GroundFeatures.LIFT_WORN, GroundFeatures.LIFT_SURFACE]))
	_check("apron gains fine color variation", _unique_colors(first.cols) >= 6)
	_check("rough edge remains inside the shoulder envelope", _within_apron_envelope(first, apron, 1.1))
	_check("outer shoulder feathers back into field grass", _field_edge_resolves_to_grass(first, apron))


func _test_service_details() -> void:
	var charger := MeshKit.new()
	var fuel_can := MeshKit.new()
	Prefabs._battery_charger(charger, Vector3.ZERO, 913)
	Prefabs._fuel_jug(fuel_can, Vector3.ZERO, 917)
	_check("battery charger stays below the prop budget", charger.triangle_count() > 0 and charger.triangle_count() <= 200)
	_check("fuel can stays below the prop budget", fuel_can.triangle_count() > 0 and fuel_can.triangle_count() <= 200)
	var shelter := MeshKit.new()
	var motion := Prefabs.build("pit_shelter", shelter, 3021, "temperate")
	_check("pit shelter adds no animated parts", motion.is_empty())
	_check("service details remain within the existing shelter bounds", _within_prefab_bounds(shelter, Prefabs.CATALOG["pit_shelter"].size))
	_check("service detail mesh arrays are complete", shelter.verts.size() % 3 == 0 and shelter.norms.size() == shelter.verts.size() and shelter.cols.size() == shelter.verts.size())


func _test_foam_contact() -> void:
	var model := ParkedAircraft.mesh("jensen-das-ugly-stik-60", "service")
	var placement := ParkedAircraft.transform_for({north = 0.0, east = 0.0, elevation = 1.12, heading = 90.0, scale = 1.0})
	var faces := placement * model.get_faces()
	for x: float in [-0.5, 0.5]:
		var support := MeshKit.new()
		Prefabs._pit_cradle(support, Vector3(x, 0.90, 0))
		var point := Vector3(x, 0.0, 0)
		var foam_top := _first_hit(point + Vector3.UP * 2, point, support.verts)
		var belly := _first_hit(point, point + Vector3.UP * 2, faces)
		_check("service fuselage bears on the padded saddle at x = %.1f" % x, absf(foam_top - belly) < 0.004)


func _test_shelter_verge() -> void:
	var field := {surfaces = [{type = "rough", center_north = 0.0, center_east = 0.0,
		width_north_south = 300.0, length_east_west = 300.0}]}
	var west := Transform3D(Basis.IDENTITY, Vector3(-31.0, 0, 18.5))
	var east := Transform3D(Basis(Vector3.UP, 0.7), Vector3(31.0, 0, 18.5))
	var shelters := {0: {xf = west, seed = 556310523, footprint_id = "pit-shelters:0:pit_shelter"},
		1: {xf = east, seed = 556318442, footprint_id = "pit-shelters:1:pit_shelter"}}
	var high := {}
	var medium := {}
	var low := {}
	var high_tris := Verge.append(high, shelters, field, {}, {}, "high")
	var medium_tris := Verge.append(medium, shelters, field, {}, {}, "balanced")
	_check("shelter verge density scales with scene detail and skips Low",
		Verge.append(low, shelters, field, {}, {}, "low") == 0 and low.is_empty()
		and high_tris > medium_tris and medium_tris > 0)
	var rows := [0, 0, 0, 0]
	var outside := true
	for batch: Array in high.values():
		for plant: Dictionary in batch:
			var pos: Vector3 = plant.transform.origin
			var side := 0 if pos.x < 0.0 else 1
			var local := (west if side == 0 else east).affine_inverse() * pos
			outside = outside and absf(local.z) > 2.8 and absf(local.z) < 3.2
			rows[2 * side + int(local.z > 0.0)] += 1
	_check("both edges of both slabs have clumps outside the concrete, including rotated placements",
		outside and rows.min() > 0)
	var clear_zone := {north_min = -60.0, north_max = 0.0, east_min = -60.0, east_max = 60.0,
		points = PackedVector2Array([Vector2(-60,-60), Vector2(0,-60), Vector2(0,60), Vector2(-60,60)])}
	var reserved := {}
	_check("field-supplied footprints also exclude hand-placed verge grass",
		Verge.append(reserved, shelters, field, {}, {}, "high", [clear_zone]) == 0 and reserved.is_empty())
	field.surfaces.append({type = "paved", center_north = 0.0, center_east = 0.0,
		width_north_south = 300.0, length_east_west = 300.0})
	var paved := {}
	_check("turf respects the supporting field surface",
		Verge.append(paved, shelters, field, {}, {}, "high") == 0 and paved.is_empty())


func _first_hit(start: Vector3, end: Vector3, vertices: PackedVector3Array) -> float:
	var nearest := INF
	var y := NAN
	for i in range(0, vertices.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(start, end, vertices[i], vertices[i + 1], vertices[i + 2])
		if hit != null and start.distance_squared_to(hit) < nearest:
			nearest = start.distance_squared_to(hit)
			y = hit.y
	return y


func _has_only_lifts(kit: MeshKit, lifts: Array[float]) -> bool:
	for p: Vector3 in kit.verts:
		var found := false
		for lift: float in lifts:
			if absf(p.y - lift) < 0.000001:
				found = true
				break
		if not found:
			return false
	return true


func _unique_colors(colors: PackedColorArray) -> int:
	var unique := {}
	for c: Color in colors:
		unique[c.to_rgba32()] = true
	return unique.size()


func _max_triangle_edge(kit: MeshKit) -> float:
	var longest := 0.0
	for i in range(0, kit.verts.size(), 3):
		longest = maxf(longest, kit.verts[i].distance_to(kit.verts[i + 1]))
		longest = maxf(longest, kit.verts[i + 1].distance_to(kit.verts[i + 2]))
		longest = maxf(longest, kit.verts[i + 2].distance_to(kit.verts[i]))
	return longest


func _small_triangle_count(kit: MeshKit) -> int:
	var count := 0
	for i in range(0, kit.verts.size(), 3):
		var longest := maxf(kit.verts[i].distance_to(kit.verts[i + 1]), maxf(kit.verts[i + 1].distance_to(kit.verts[i + 2]), kit.verts[i + 2].distance_to(kit.verts[i])))
		if longest < 0.7:
			count += 1
	return count


func _within_apron_envelope(kit: MeshKit, poly: PackedVector2Array, shoulder: float) -> bool:
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for p: Vector2 in poly:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.y)
		max_z = maxf(max_z, p.y)
	for v: Vector3 in kit.verts:
		if v.x < min_x - shoulder or v.x > max_x + shoulder or v.z < min_z - shoulder or v.z > max_z + shoulder:
			return false
	return true


func _field_edge_resolves_to_grass(kit: MeshKit, poly: PackedVector2Array) -> bool:
	var samples := 0
	var resolved := 0
	for i in kit.verts.size():
		var p := kit.verts[i]
		var point := Vector2(p.x, p.z)
		if absf(p.y - GroundFeatures.LIFT_WORN) > 0.000001 or Geometry2D.is_point_in_polygon(point, poly) or GroundFeatures._edge_distance(point, poly) < 0.75:
			continue
		samples += 1
		if _color_distance(kit.cols[i], GroundFeatures.PATCH_FIELD_GRASS_COLOR) <= 0.16:
			resolved += 1
	return samples >= 30 and resolved * 2 >= samples


func _color_distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


func _within_prefab_bounds(kit: MeshKit, expected: Vector3) -> bool:
	if kit.verts.is_empty():
		return false
	var min_v := kit.verts[0]
	var max_v := kit.verts[0]
	for v: Vector3 in kit.verts:
		min_v = min_v.min(v)
		max_v = max_v.max(v)
	var size := max_v - min_v
	return absf(size.x - expected.x) <= expected.x * 0.1 and absf(size.y - expected.y) <= expected.y * 0.1 and absf(size.z - expected.z) <= expected.z * 0.1


func _check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)
