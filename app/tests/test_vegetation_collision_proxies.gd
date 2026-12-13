extends SceneTree

const CollisionWorld := preload("res://scenery/collision_world.gd")
const ImportedVegetation := preload("res://scenery/imported_vegetation.gd")
const VegetationPlacement := preload("res://scenery/vegetation_placement.gd")
const Palette := preload("res://scenery/palette.gd")
const SceneryCollision := preload("res://sim/scenery_collision.gd")
const RB := preload("res://physics/rigid_body.gd")

var checks := 0
var failures := 0
const TEST_TRUNK_RADIUS_FRACTION := 0.05
const TEST_TRUNK_HEIGHT_FRACTION := 0.355
const TEST_TRUNK_HEIGHT_VARIATION_FRACTION := 0.025
const QUERCUS_SOURCE_LEAF_MIN_FRACTION := 0.22363892800355822 # indexed leaf-triangle bound: 13.3190126/59.5558777
# Lowest indexed leaf-triangle vertex over source height for every LandscapeLab tree (pine is above the trunk top).
const LANDSCAPELAB_SOURCE_LEAF_MIN_FRACTIONS := {
	"landscapelab_quercus": 13.3190126 / 59.5558777,
	"landscapelab_fagus": 0.1272657 / 1.0192933,
	"landscapelab_quercus2": 22.9070053 / 71.8539352,
	"landscapelab_pine": 16.8617477 / 41.1537247,
}
# Lowest alpha-visible leaf triangle centroid relative to source-bounds centre, normalized by source height (x, y, z).
const QUERCUS_LOWEST_VISIBLE_LEAF_CENTROID_FRACTIONS := [0.03102491517, 0.29289864531, 0.16599591254]


func _initialize() -> void:
	var field := {pilot = {north = 0.0, east = 0.0, down = 0.0}, objects = []}
	var scenery := {groups = [
		{id = "garden", type = "instances", placements = [
			{north = 100.0, east = 50.0, heading = 37.0, prefab = "shade_tree", seed = 31, source_index = 17},
			{north = 40.0, east = -20.0, heading = 123.0, prefab = "bush", seed = 5, source_index = 29},
		]},
		{id = "saplings", type = "instances", placements = [
			{north = 80.0, east = -30.0, heading = 23.0, prefab = "sapling", seed = 12, source_index = 41},
		]},
	]}
	var hedge_trees := {
		"hedge-ash": ["landscapelab_fraxinus", 15.0, "mature_ash"],
		"hedge-birch-small": ["landscapelab_betula", 8.5, "young_birch"],
		"hedge-birch-tall": ["landscapelab_betula", 13.0, "mature_birch"],
	}
	for group_id: String in hedge_trees:
		_check("%s alone preserves the seeded shade tree" % group_id,
			VegetationPlacement.spec("shade_tree", 5, group_id) == VegetationPlacement.spec("shade_tree", 5))
		scenery.groups.append({id = group_id, type = "instances", tree_variant = hedge_trees[group_id][2], placements = [
			{north = 250.0, east = -78.0, heading = 25.0, prefab = "shade_tree", seed = 5},
		]})
	var built: Dictionary = CollisionWorld.build(field, scenery)
	_check("imported vegetation proxy world builds", bool(built.get("ok", false)), str(built.get("errors", [])))
	if not bool(built.get("ok", false)):
		quit(1)
		return
	var world: Dictionary = built.world
	for group_id: String in hedge_trees:
		var hedge_crown := _proxy(world, "tree:shade-tree:%s:00:crown" % group_id)
		var fpv: Array = hedge_crown.get("fpv_tree", [])
		var expected: Array = hedge_trees[group_id]
		_check("%s uses the fitted species and height for collisions and FPV" % group_id,
			fpv.size() == 6 and fpv[0] == expected[0] and fpv[4] == expected[1]
			and is_equal_approx(float(hedge_crown.bounds_down_min), -float(expected[1])))
	var tree_spec: Dictionary = VegetationPlacement.spec("shade_tree", 31)
	var bush_spec: Dictionary = VegetationPlacement.spec("bush", 5)
	var sapling_spec: Dictionary = VegetationPlacement.spec("sapling", 12)
	var trunk := _proxy(world, "tree:shade-tree:garden:00:trunk")
	var crown := _proxy(world, "tree:shade-tree:garden:00:crown")
	var bush := _proxy(world, "vegetation:garden:01:bush")
	var sapling_trunk := _proxy(world, "tree:sapling:saplings:00:trunk")
	var sapling_crown := _proxy(world, "tree:sapling:saplings:00:crown")
	_check("shade-tree source spec resolves", not tree_spec.is_empty())
	_check("bush source spec resolves", not bush_spec.is_empty())
	_check("sapling source spec resolves", not sapling_spec.is_empty())
	_check("stable shade-tree trunk and crown proxy IDs remain present", not trunk.is_empty() and not crown.is_empty())
	_check("stable bush proxy ID remains present", not bush.is_empty())
	_check("sapling reuses the tree trunk/crown proxy profile with a distinct ID",
		not sapling_trunk.is_empty() and not sapling_crown.is_empty()
		and str(sapling_trunk.id) != str(trunk.id) and sapling_trunk.kind == "tree_trunk"
		and sapling_crown.kind == "tree_foliage" and sapling_crown.part == "crown")
	if trunk.is_empty() or crown.is_empty() or bush.is_empty() or sapling_trunk.is_empty() or sapling_crown.is_empty():
		quit(1)
		return

	# The trunk occupies the deterministic lower stem envelope; imported bounds size both parts.
	var expected_trunk_height := float(tree_spec.height) * (TEST_TRUNK_HEIGHT_FRACTION
		+ TEST_TRUNK_HEIGHT_VARIATION_FRACTION * Palette.hash01(31, 2))
	var expected_crown_bottom_height := minf(expected_trunk_height,
		float(tree_spec.height) * _crown_bottom_fraction(str(tree_spec.asset_id)))
	var crown_height := float(tree_spec.height) - expected_crown_bottom_height
	var expected_radius := minf(float(tree_spec.width), float(tree_spec.depth)) \
		* TEST_TRUNK_RADIUS_FRACTION + float(tree_spec.wind_margin)
	_check("trunk width comes from source bounds with its wind allowance",
		is_equal_approx(float(trunk.radius), expected_radius)
		and is_equal_approx(float(trunk.bounds_down_min), -expected_trunk_height)
		and is_equal_approx(float(trunk.bounds_down_max), 0.0))
	_check("crown spans the imported upper uniform-height bounds",
		crown.shape == "box" and crown.kind == "tree_foliage" and crown.part == "crown"
		and is_equal_approx(float(crown.half_x), float(tree_spec.width) * 0.5 + float(tree_spec.wind_margin))
		and is_equal_approx(float(crown.half_z), float(tree_spec.depth) * 0.5 + float(tree_spec.wind_margin))
		and is_equal_approx(float(crown.half_down), crown_height * 0.5)
		and is_equal_approx(float(crown.bounds_down_min), -float(tree_spec.height))
		and is_equal_approx(float(crown.bounds_down_max), -expected_crown_bottom_height))
	_check("shade-tree damage keys remain stable by source placement and part",
		str(trunk.damage_id) == "prop:garden:17:trunk" and str(crown.damage_id) == "prop:garden:17:crown")
	var expected_sapling_trunk_height := float(sapling_spec.height) * (TEST_TRUNK_HEIGHT_FRACTION
		+ TEST_TRUNK_HEIGHT_VARIATION_FRACTION * Palette.hash01(12, 2))
	var expected_sapling_crown_bottom_height := minf(expected_sapling_trunk_height,
		float(sapling_spec.height) * _crown_bottom_fraction(str(sapling_spec.asset_id)))
	var expected_sapling_radius := minf(float(sapling_spec.width), float(sapling_spec.depth)) \
		* TEST_TRUNK_RADIUS_FRACTION + float(sapling_spec.wind_margin)
	_check("sapling stem is bounded from its imported size and wind allowance",
		is_equal_approx(float(sapling_trunk.radius), expected_sapling_radius)
		and is_equal_approx(float(sapling_trunk.bounds_down_min), -expected_sapling_trunk_height)
		and is_equal_approx(float(sapling_trunk.bounds_down_max), 0.0))
	_check("sapling crown spans its imported uniform-height bounds",
		is_equal_approx(float(sapling_crown.half_x), float(sapling_spec.width) * 0.5 + float(sapling_spec.wind_margin))
		and is_equal_approx(float(sapling_crown.half_z), float(sapling_spec.depth) * 0.5 + float(sapling_spec.wind_margin))
		and is_equal_approx(float(sapling_crown.half_down),
			(float(sapling_spec.height) - expected_sapling_crown_bottom_height) * 0.5)
		and is_equal_approx(float(sapling_crown.bounds_down_min), -float(sapling_spec.height))
		and is_equal_approx(float(sapling_crown.bounds_down_max), -expected_sapling_crown_bottom_height))
	_check("sapling damage keys retain the source placement group and part",
		str(sapling_trunk.damage_id) == "prop:saplings:41:trunk"
		and str(sapling_crown.damage_id) == "prop:saplings:41:crown")
	_check("bush box uses imported uniform-height source bounds and wind margin",
		bush.shape == "box" and bush.kind == "tree_foliage" and bush.part == "bush"
		and is_equal_approx(float(bush.half_x), float(bush_spec.width) * 0.5 + float(bush_spec.wind_margin))
		and is_equal_approx(float(bush.half_z), float(bush_spec.depth) * 0.5 + float(bush_spec.wind_margin))
		and is_equal_approx(float(bush.half_down), float(bush_spec.height) * 0.5)
		and is_equal_approx(float(bush.down), -float(bush_spec.height) * 0.5)
		and str(bush.damage_id) == "prop:garden:29")
	var repeated: Dictionary = CollisionWorld.build(field, scenery)
	_check("same imported vegetation records keep collision identity", repeated.ok
		and repeated.world.identity == world.identity)

	var tree_hit: SceneryCollision.Event = _sweep(world, 100.0, 50.0, float(crown.down),
		_crown_sweep_half_length(crown))
	_check("shade-tree imported crown remains a physical soft-contact proxy",
		tree_hit != null and tree_hit.obstacle_id == str(crown.id)
		and tree_hit.obstacle_part == "crown" and not tree_hit.terminal)
	_test_all_tree_sources_hit_crown(field)
	var bush_hit: SceneryCollision.Event = _sweep(world, 40.0, -20.0, float(bush.down))
	_check("bush imported bounds remain a physical soft-contact proxy",
		bush_hit != null and bush_hit.obstacle_part == "bush" and not bush_hit.terminal)
	var sapling_hit: SceneryCollision.Event = _sweep(world, 80.0, -30.0, float(sapling_crown.down))
	_check("sapling imported crown remains a physical soft-contact proxy",
		sapling_hit != null and sapling_hit.obstacle_id == str(sapling_crown.id)
		and sapling_hit.obstacle_part == "crown" and not sapling_hit.terminal)
	print("vegetation collision proxies: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _test_all_tree_sources_hit_crown(field: Dictionary) -> void:
	var expected_tree_ids: Dictionary = {}
	for alias: String in ["shade_tree", "sapling"]:
		for asset_id: String in ImportedVegetation.ALIASES[alias]:
			expected_tree_ids[asset_id] = true
	var source_seeds: Dictionary = {}
	for prefab: String in ["shade_tree", "sapling"]:
		for seed in range(4096):
			var tree: Dictionary = VegetationPlacement.spec(prefab, seed)
			var asset_id := str(tree.get("asset_id", ""))
			if expected_tree_ids.has(asset_id) and not source_seeds.has(asset_id):
				source_seeds[asset_id] = {seed = seed, prefab = prefab}
			if source_seeds.size() == expected_tree_ids.size():
				break
	_check("mature and sapling aliases expose every retained collision source", source_seeds.size() == 5
		and source_seeds.size() == expected_tree_ids.size())
	var source_ids: Array = expected_tree_ids.keys()
	source_ids.sort()
	for index in range(source_ids.size()):
		var asset_id := str(source_ids[index])
		if not source_seeds.has(asset_id):
			_check("%s has an alias seed for collision coverage" % asset_id, false)
			continue
		var north := 100.0 + float(index) * 24.0
		var east := 50.0
		var scenery := {groups = [{id = "tree-variants", type = "instances", placements = [
			{north = north, east = east, heading = 37.0, prefab = str(source_seeds[asset_id].prefab),
				seed = int(source_seeds[asset_id].seed)},
		]}]}
		var built: Dictionary = CollisionWorld.build(field, scenery)
		_check("%s collision world builds" % asset_id, bool(built.get("ok", false)))
		if not bool(built.get("ok", false)):
			continue
		var crown_id := "tree:%s:tree-variants:00:crown" % str(source_seeds[asset_id].prefab).replace("_", "-")
		var crown := _proxy(built.world, crown_id)
		_check("%s has a physical crown proxy" % asset_id, not crown.is_empty())
		if crown.is_empty():
			continue
		if LANDSCAPELAB_SOURCE_LEAF_MIN_FRACTIONS.has(asset_id):
			var placed := VegetationPlacement.spec(str(source_seeds[asset_id].prefab), int(source_seeds[asset_id].seed))
			_check("%s crown contains its full pinned leaf-triangle lower bound" % asset_id,
				float(crown.bounds_down_max) >= -float(placed.height) * float(LANDSCAPELAB_SOURCE_LEAF_MIN_FRACTIONS[asset_id]))
		if asset_id == "maple_tree":
			var maple := VegetationPlacement.spec(str(source_seeds[asset_id].prefab), int(source_seeds[asset_id].seed))
			var source_bounds: Dictionary = ImportedVegetation.get_asset(asset_id).source_bounds_m
			var c := cos(deg_to_rad(37.0))
			var s := sin(deg_to_rad(37.0))
			var covers_source := true
			for x: float in [float(source_bounds.min[0]), float(source_bounds.max[0])]:
				for z: float in [float(source_bounds.min[2]), float(source_bounds.max[2])]:
					var n := north - (s * x + c * z) * float(maple.scale)
					var e := east + (c * x - s * z) * float(maple.scale)
					covers_source = covers_source and n >= float(crown.bounds_north_min) and n <= float(crown.bounds_north_max) \
						and e >= float(crown.bounds_east_min) and e <= float(crown.bounds_east_max)
			_check("asymmetric maple crown bounds cover its rotated source footprint", covers_source)
		elif asset_id == "landscapelab_quercus":
			var quercus := VegetationPlacement.spec(str(source_seeds[asset_id].prefab), int(source_seeds[asset_id].seed))
			var height := float(quercus.height)
			_check("Quercus crown contains the full pinned leaf-triangle lower bound",
				float(crown.bounds_down_max) >= -height * QUERCUS_SOURCE_LEAF_MIN_FRACTION)
			var trunk_id := "tree:%s:tree-variants:00:trunk" % str(source_seeds[asset_id].prefab).replace("_", "-")
			var trunk := _proxy(built.world, trunk_id)
			var lower_foliage_up_fraction := float(QUERCUS_LOWEST_VISIBLE_LEAF_CENTROID_FRACTIONS[1])
			var local_leaf_x := height * float(QUERCUS_LOWEST_VISIBLE_LEAF_CENTROID_FRACTIONS[0])
			var local_leaf_z := height * float(QUERCUS_LOWEST_VISIBLE_LEAF_CENTROID_FRACTIONS[2])
			var heading_radians := deg_to_rad(37.0)
			var heading_cos := cos(heading_radians)
			var heading_sin := sin(heading_radians)
			var lower_foliage_north := float(crown.north) - (heading_sin * local_leaf_x + heading_cos * local_leaf_z)
			var lower_foliage_east := float(crown.east) + (heading_cos * local_leaf_x - heading_sin * local_leaf_z)
			var lower_foliage_down := -height * lower_foliage_up_fraction
			var trunk_north_offset := lower_foliage_north - north
			var trunk_east_offset := lower_foliage_east - east
			var off_axis_distance := sqrt(trunk_north_offset * trunk_north_offset
				+ trunk_east_offset * trunk_east_offset)
			var expected_trunk_height := height * (TEST_TRUNK_HEIGHT_FRACTION
				+ TEST_TRUNK_HEIGHT_VARIATION_FRACTION * Palette.hash01(int(source_seeds[asset_id].seed), 2))
			_check("Quercus witness lies below the old crown edge and outside its trunk capsule",
				not trunk.is_empty() and lower_foliage_up_fraction < expected_trunk_height / height
				and off_axis_distance > float(trunk.get("radius", INF)))
			var lower_foliage_hit: SceneryCollision.Event = _sweep(built.world,
				lower_foliage_north, lower_foliage_east, lower_foliage_down,
				_crown_sweep_half_length(crown))
			_check("Quercus lower off-axis foliage sweep hits the soft crown",
				lower_foliage_hit != null and lower_foliage_hit.obstacle_id == crown_id
				and lower_foliage_hit.obstacle_part == "crown"
				and lower_foliage_hit.response_class == "soft_foliage_impulse" and not lower_foliage_hit.terminal)
		var hit: SceneryCollision.Event = _sweep(built.world, north, east, float(crown.down),
			_crown_sweep_half_length(crown))
		_check("%s crown responds as soft foliage without trunk contact" % asset_id,
			hit != null and hit.obstacle_id == crown_id and hit.obstacle_part == "crown"
			and hit.response_class == "soft_foliage_impulse" and not hit.terminal)


func _crown_bottom_fraction(asset_id: String) -> float:
	return float(CollisionWorld.LANDSCAPELAB_CROWN_BOTTOM_FRACTIONS.get(asset_id, 1.0))


func _crown_sweep_half_length(crown: Dictionary) -> float:
	# Start beyond the proxy's full horizontal bounding radius so broad source crowns begin outside contact.
	return Vector2(float(crown.get("half_x", 0.0)), float(crown.get("half_z", 0.0))).length() + 0.25


func _sweep(world: Dictionary, north: float, east: float, down: float,
		half_length_m: float = 3.0) -> SceneryCollision.Event:
	var previous := _state(north - half_length_m, east, down, 20.0)
	var candidate := _state(north + half_length_m, east, down, 20.0)
	return SceneryCollision.first_hit(previous, candidate, PackedFloat64Array([0.0, 0.0, 0.0]),
		world, 1, 1.0, PackedFloat64Array([1.0, 1.0, 1.0, 0.0, 0.0, 0.0]))


func _state(north: float, east: float, down: float, speed: float) -> PackedFloat64Array:
	return RB.make_state(PackedFloat64Array([north, east, down]), PackedFloat64Array([speed, 0.0, 0.0]),
		PackedFloat64Array([1.0, 0.0, 0.0, 0.0]), PackedFloat64Array([0.0, 0.0, 0.0]))


func _proxy(world: Dictionary, id: String) -> Dictionary:
	for proxy: Dictionary in world.get("proxies", []):
		if str(proxy.get("id", "")) == id:
			return proxy
	return {}


func _check(label: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if condition:
		print("ok ", label)
	else:
		failures += 1
		printerr("FAIL ", label, " ", detail)
