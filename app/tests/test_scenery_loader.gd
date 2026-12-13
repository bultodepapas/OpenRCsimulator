# SCENERY-PLAN SC-02: the scenery loader accepts the committed layout and refuses every rule violation.
# Run: godot --headless --path . --script res://tests/test_scenery_loader.gd
extends SceneTree

const Loader = preload("res://scenery/scenery_loader.gd")
const FieldLoader = preload("res://data/field_loader.gd")
const Scenery = preload("res://scenery/scenery.gd")
const CollisionWorld = preload("res://scenery/collision_world.gd")

var _failures := 0
var _field: Dictionary
var _raw: Dictionary


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	_field = FieldLoader.load_from(FieldLoader.DEFAULT_PATH).field
	_raw = JSON.parse_string(FileAccess.get_file_as_string(Loader.DEFAULT_PATH))
	var loaded := Loader.validate(_raw.duplicate(true), _field)
	_check("committed default.json validates against the default field", loaded.ok, str(loaded.errors))
	_check("it has groups", loaded.ok and (loaded.scenery.groups as Array).size() >= 30)
	_check("load_from reads the same file", Loader.load_from(Loader.DEFAULT_PATH, _field).ok)
	_check("a missing file is refused", not Loader.load_from("res://data/scenery/missing.json", _field).ok)
	_tree_variant_bounds()
	_mutations()
	_tree_clearance_at_pilot_offsets()
	_switch()
	_layout_current()
	print("all scenery loader checks passed" if _failures == 0 else "%d scenery loader checks failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _group(id: String) -> Dictionary:
	for g: Dictionary in _raw.groups:
		if g.id == id:
			return g
	return {}


func _tree_variant_bounds() -> void:
	var scenery_input := _raw.duplicate(true)
	var ash := _group("hedge-ash").duplicate(true)
	scenery_input.groups = [ash]
	scenery_input.profile.flight_box_depth_m.value = 300.0
	scenery_input.profile.flight_box_max_height_m.value = 14.5
	var installed := Loader.validate(scenery_input, _field)
	_check("the installed ash exceeds a 14.5 m flight-box allowance",
		not installed.ok and str(installed.errors).contains("15.0 m tall"))
	ash.erase("tree_variant")
	var legacy := Loader.validate(scenery_input, _field)
	_check("legacy shade_tree with the same group ID uses its original envelope", legacy.ok, str(legacy.errors))
	ash.tree_variant = "unknown"
	var unknown := Loader.validate(scenery_input, _field)
	_check("unknown tree variant refused", not unknown.ok and str(unknown.errors).contains(".tree_variant"))
	ash.tree_variant = "young_birch"
	ash.prefab = "bush"
	var wrong_role := Loader.validate(scenery_input, _field)
	_check("tree variants require a shade_tree placement", not wrong_role.ok and str(wrong_role.errors).contains(".tree_variant"))


func _tree_clearance_at_pilot_offsets() -> void:
	var field_input: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FieldLoader.DEFAULT_PATH))
	field_input.erase("flight_cues")
	field_input.erase("rotorcraft_pad")
	field_input.surfaces = field_input.surfaces.filter(func(s: Dictionary) -> bool: return s.type != "rotorpad")
	var surfaces: Array = field_input.surfaces.duplicate(true)
	field_input.objects[0].positions.value = [[300.0, 400.0, 0.0]]
	var scenery_input := _raw.duplicate(true)
	var bales := _group("countryside-farm-bales").duplicate(true)
	scenery_input.groups = [bales]
	for origin: Array in [[0.0, 0.0], [10.0, -20.0], [-15.0, 25.0], [900000.013, -800000.007]]:
		field_input.pilot.north.value = origin[0]
		field_input.pilot.east.value = origin[1]
		for i in surfaces.size():
			field_input.surfaces[i].center_north.value = surfaces[i].center_north.value + origin[0]
			field_input.surfaces[i].center_east.value = surfaces[i].center_east.value + origin[1]
		var field := FieldLoader.validate(field_input)
		_check("test field validates at %s" % str(origin), field.ok, str(field.errors))
		if not field.ok:
			continue
		var built := CollisionWorld.build(field.field, {groups = []})
		var tree: Dictionary = {}
		if built.ok:
			for proxy: Dictionary in built.world.proxies:
				if proxy.id == "tree:treeline:0000:trunk":
					tree = proxy
					break
		_check("trunk is at the translated field position", not tree.is_empty()
			and tree.north == origin[0] + 300.0 and tree.east == origin[1] + 400.0)
		if tree.is_empty():
			continue
		bales.zone = "countryside"
		var clear := [310.0, 400.0] if origin == [0.0, 0.0] else [300.0, 400.0]
		bales.placements.value = [[clear[0], clear[1], 0.0]]
		var accepted := Loader.validate(scenery_input, field.field)
		_check("clear bale accepted at %s" % str(clear), accepted.ok, str(accepted.errors))
		var boundary: float = tree.north + scenery_input.profile.tree_clearance_m.value + Loader._prefab_radius(bales.prefab)
		for delta: float in [-0.001, 0.001]:
			bales.placements.value = [[boundary + delta, tree.east, 0.0]]
			var edge := Loader.validate(scenery_input, field.field)
			_check("one millimetre either side of tree clearance at %s" % str(origin), edge.ok == (delta > 0.0), str(edge.errors))
		bales.placements.value = [[tree.north, tree.east, 0.0]]
		var clash := Loader.validate(scenery_input, field.field)
		_check("bale on installed trunk refused at %s" % str(origin), not clash.ok and clash.scenery.is_empty()
			and clash.errors.size() == 1 and clash.errors[0].contains("treeline tree"), str(clash.errors))
		bales.zone = "horizon"
		var zone := Loader.validate(scenery_input, field.field)
		_check("zone refusal precedes tree clearance", not zone.ok and zone.errors.size() == 1
			and zone.errors[0].contains("closer than 1 km"), str(zone.errors))


## Applies `edit` to a deep copy and expects the loader to refuse it with an error containing `needle`.
func _refuse(label: String, edit: Callable, needle: String) -> void:
	var copy: Dictionary = _raw.duplicate(true)
	edit.call(copy)
	var r := Loader.validate(copy, _field)
	var hit := false
	for e: String in r.errors:
		if e.contains(needle):
			hit = true
	_check("refused: " + label, not r.ok and hit, "errors: %s" % [r.errors])


func _set_placement(copy: Dictionary, id: String, row: Array) -> void:
	for g: Dictionary in copy.groups:
		if g.id == id:
			g.placements.value = [row]


func _add_test_flowers(copy: Dictionary, row: Array) -> Dictionary:
	var fixture := {
		"id": "test-flowers",
		"type": "flowers",
		"zone": "club",
		"collides": false,
		"positions": {
			"value": [row],
			"unit": "m, m, size m",
			"kind": "estimated",
			"source": "synthetic scenery-loader test fixture",
		},
	}
	copy.groups.append(fixture)
	return fixture


func _mutations() -> void:
	_refuse("pilot bay across the flightline barrier", func(c: Dictionary) -> void: _set_placement(c, "pilots", [4.4, 7.5, 0.0]), "clear footprint")
	_refuse("pilot bay overlapping the player's pad", func(c: Dictionary) -> void: _set_placement(c, "pilots", [0.1, 0.8, 0.0]), "clear footprint")
	_refuse("unknown format", func(c: Dictionary) -> void: c.format = "openrc-scenery v0", "format")
	_refuse("another field's data", func(c: Dictionary) -> void: c.field = "elsewhere", "field")
	_refuse("unknown theme", func(c: Dictionary) -> void: c.theme = "winter", "theme")
	_refuse("unknown prefab", func(c: Dictionary) -> void: c.groups[0].prefab = "castle", "unknown prefab")
	_refuse("collides = true (L14 owns collisions)", func(c: Dictionary) -> void: c.groups[0].collides = true, "visual only")
	_refuse("duplicate group id", func(c: Dictionary) -> void: c.groups[1].id = c.groups[0].id, "duplicate")
	_refuse("no groups", func(c: Dictionary) -> void: c.groups = [], "groups")
	_refuse("wrong unit", func(c: Dictionary) -> void: c.profile.pits_min_behind_m.unit = "ft", "unit")
	_refuse("unknown evidence kind", func(c: Dictionary) -> void: c.profile.approach_slope.kind = "guess", "kind")
	_refuse("missing source", func(c: Dictionary) -> void: c.profile.tree_clearance_m.source = " ", "source")
	_refuse("a non-numeric coordinate", func(c: Dictionary) -> void: _set_placement(c, "pavilion", ["x", 0.0, 0.0]), "non-finite")
	_refuse("a prop on the runway", func(c: Dictionary) -> void: _set_placement(c, "benches", [15.0, 0.0, 0.0]), "runway")
	_refuse("pits too close to the safety line", func(c: Dictionary) -> void: _set_placement(c, "pits-people", [-1.0, -31.0, 0.0]), "pits zone")
	_refuse("pits too close to the take-off path (BMFA)", func(c: Dictionary) -> void: _set_placement(c, "pit-shelters", [-12.0, -31.0, 0.0]), "take-off path")
	_refuse("parking too close", func(c: Dictionary) -> void: _set_placement(c, "cars", [-10.0, 0.0, 180.0]), "parking")
	_refuse("a tall prop in the flight box", func(c: Dictionary) -> void: _set_placement(c, "farm-barn", [120.0, 40.0, 0.0]), "flight box")
	_refuse("above the approach surface", func(c: Dictionary) -> void: _set_placement(c, "farm-silo", [15.0, 80.0, 0.0]), "approach surface")
	_refuse("a landmark closer than 1 km", func(c: Dictionary) -> void: _set_placement(c, "church", [600.0, -100.0, 0.0]), "closer than 1 km")
	_refuse("a landmark beyond 5 km (SC-01 depth rule)", func(c: Dictionary) -> void: _set_placement(c, "church", [0.0, -5600.0, 0.0]), "beyond 5 km")
	var tree: Array = _field.objects[0].positions[0]
	_refuse("a prop on a treeline tree", func(c: Dictionary) -> void: _set_placement(c, "tractor", [tree[0], tree[1], 0.0]), "treeline tree")
	_refuse("an unknown fence style", func(c: Dictionary) -> void:
		for g: Dictionary in c.groups:
			if g.type == "fence":
				g.style = "electric", "style")
	_refuse("an unknown track surface", func(c: Dictionary) -> void:
		for g: Dictionary in c.groups:
			if g.type == "track":
				g.surface = "tarmac", "surface")
	var valid_flowers_case: Dictionary = _raw.duplicate(true)
	_add_test_flowers(valid_flowers_case, [-30.0, 15.0, 0.3])
	var valid_flowers_result := Loader.validate(valid_flowers_case, _field)
	_check("synthetic flower fixture is valid away from the runway", valid_flowers_result.ok,
		str(valid_flowers_result.errors))
	_refuse("flowers on the runway", func(c: Dictionary) -> void:
		var flowers := _add_test_flowers(c, [-30.0, 15.0, 0.3])
		flowers.positions.value = [[15.0, 0.0, 0.3]], "runway")
	_refuse("a fleet aircraft without a baked model", func(c: Dictionary) -> void:
		for g: Dictionary in c.groups:
			if g.type == "fleet":
				g.aircraft = ["unknown-aircraft"], "baked fleet model")
	_refuse("a fractional fleet index", func(c: Dictionary) -> void:
		_set_placement(c, "fleet", [-17.7, -39.5, 0.0, 0.5]), "index out of range")
	for key: String in ["scale", "elevation"]:
		_refuse("oversized parked " + key, func(c: Dictionary) -> void:
			for g: Dictionary in c.groups:
				if g.id == "fleet":
					g[key].value = 20.0, "parked scale")
	_refuse("unavailable maintenance configuration", func(c: Dictionary) -> void:
		for g: Dictionary in c.groups:
			if g.id == "fleet":
				g.configuration = "service", "only for Ugly Stik")



## The committed layout must be what tools/scenery/place.py writes today (no hand edits to generated data).
func _layout_current() -> void:
	var tool := ProjectSettings.globalize_path("res://").path_join("../tools/scenery/place.py").simplify_path()
	if not FileAccess.file_exists(tool):
		_check("tools/scenery/place.py present", false, tool)
		return
	var out: Array = []
	# The checked runner knows its interpreter even on Windows workers without a python3 alias.
	var python := OS.get_environment("OPENRC_CHECK_PYTHON")
	var code := OS.execute("python3" if python.is_empty() else python, ["-X", "utf8", tool, "--check"], out, true)
	_check("app/data/scenery/default.json matches tools/scenery/place.py", code == 0, str(out))


func _switch() -> void:
	var previous_scenery := OS.get_environment("OPENRC_SCENERY")
	var previous_quality := OS.get_environment("OPENRC_SCENERY_QUALITY")
	OS.unset_environment("OPENRC_SCENERY")
	_check("scenery is on by default (SC-02a)", Scenery.enabled())
	OS.set_environment("OPENRC_SCENERY", "off")
	_check("OPENRC_SCENERY=off turns it off", not Scenery.enabled())
	OS.set_environment("OPENRC_SCENERY", "on")
	_check("OPENRC_SCENERY=on turns it on", Scenery.enabled())
	OS.set_environment("OPENRC_SCENERY_QUALITY", "low")
	_check("OPENRC_SCENERY_QUALITY is read", Scenery.options().quality == "low")
	OS.unset_environment("OPENRC_SCENERY")
	OS.unset_environment("OPENRC_SCENERY_QUALITY")
	_check("and on again without it", Scenery.enabled())
	if not previous_scenery.is_empty():
		OS.set_environment("OPENRC_SCENERY", previous_scenery)
	if not previous_quality.is_empty():
		OS.set_environment("OPENRC_SCENERY_QUALITY", previous_quality)
