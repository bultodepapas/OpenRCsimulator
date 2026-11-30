extends SceneTree

const FieldLoader := preload("res://data/field_loader.gd")
const SceneryLoader := preload("res://scenery/scenery_loader.gd")
const CollisionWorld := preload("res://scenery/collision_world.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.size() != 2:
		printerr("Pass the absolute paths to field.json and scenery.json after --.")
		quit(2)
		return
	var field_source := _read_dict(paths[0])
	var scenery_source := _read_dict(paths[1])
	if field_source.is_empty() or scenery_source.is_empty():
		quit(2)
		return
	if float(field_source.pilot.north.value) != 10.0 or float(scenery_source.groups[0].placements.value[0][0]) != 310.0:
		printerr("Fixture inputs do not have the declared primary coordinates.")
		quit(2)
		return
	for row: Array in [[10.0, 310.0, true], [10.0, 300.0, false], [0.0, 300.0, false], [0.0, 310.0, true]]:
		_check_case(field_source, scenery_source, row[0], row[1], row[2])
	print("tree-offset fixture failures=", _failures)
	quit(0 if _failures == 0 else 1)


func _read_dict(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		printerr("Could not open ", path)
		return {}
	var parser := JSON.new()
	var status := parser.parse(file.get_as_text())
	file.close()
	if status != OK or typeof(parser.data) != TYPE_DICTIONARY:
		printerr("Invalid JSON dictionary in ", path, " ", parser.get_error_message())
		return {}
	return parser.data


func _check_case(field_source: Dictionary, scenery_source: Dictionary, pilot_n: float, bale_n: float, accepts: bool) -> void:
	var field_input := field_source.duplicate(true)
	var scenery_input := scenery_source.duplicate(true)
	field_input.pilot.north.value = pilot_n
	scenery_input.groups[0].placements.value[0][0] = bale_n
	var field_result: Dictionary = FieldLoader.validate(field_input)
	if not field_result.ok:
		_fail("field refused: " + str(field_result.errors))
		return
	var local_points := SceneryLoader._tree_points(field_result.field)
	if local_points != PackedVector2Array([Vector2(300.0, 400.0)]):
		_fail("unexpected normalized/scenery tree coordinates: " + str(local_points))
		return
	var checked: Dictionary = SceneryLoader.validate(scenery_input, field_result.field)
	var receipt := {"pilot_n": pilot_n, "bale_n": bale_n, "field_ok": true, "scenery_ok": checked.ok,
		"scenery_errors": Array(checked.errors), "tree_n_raw": local_points[0].x}
	if bool(checked.ok) != accepts:
		_fail("unexpected scenery decision: " + JSON.stringify(receipt))
		return
	if not accepts:
		var expected := PackedStringArray(["groups[0][0] round_bale at (%.1f, 400.0): within 3.0 m of a treeline tree" % bale_n])
		if checked.errors != expected or not checked.scenery.is_empty():
			_fail("unexpected scenery refusal: " + JSON.stringify(receipt))
			return
	else:
		var built: Dictionary = CollisionWorld.build(field_result.field, checked.scenery)
		if not built.ok:
			_fail("collision world refused: " + str(built.errors))
			return
		var centers := {}
		for proxy: Dictionary in built.world.proxies:
			if proxy.id in ["tree:trees:0000:trunk", "equipment:bales:00:bale"]:
				centers[proxy.id] = [float(proxy.north), float(proxy.east)]
		var expected_centers := {"tree:trees:0000:trunk": [300.0 + pilot_n, 400.0],
			"equipment:bales:00:bale": [bale_n, 400.0]}
		if centers != expected_centers:
			_fail("unexpected production proxy centers: " + str(centers))
			return
		receipt["world_centers_ne"] = centers
	print(JSON.stringify(receipt))


func _fail(reason: String) -> void:
	_failures += 1
	printerr(reason)
