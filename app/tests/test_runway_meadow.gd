## L11a-R3: runway meadow colonies are deterministic, nested by quality, budgeted and keep
## the runway, rotor pad, pilot station and grass masks clear.
extends SceneTree

const FieldLoader := preload("res://data/field_loader.gd")
const Meadow := preload("res://scenery/runway_meadow.gd")
const Palette := preload("res://scenery/palette.gd")
const NearGrass := preload("res://render/near_grass.gd")
const GrassMask := preload("res://render/landscape_upgrade/scenery_grass_mask.gd")
const Clock := preload("res://render/shader_clock.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const Scenery := preload("res://scenery/scenery.gd")
const Frames := preload("res://render/frames.gd")
const PlantLibrary := preload("res://scenery/imported_vegetation.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	Clock.register()
	var loaded: Dictionary = FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	_check("default field loads", bool(loaded.get("ok", false)))
	if not bool(loaded.get("ok", false)):
		quit(1)
		return
	var field: Dictionary = loaded.field
	_test_grass_height_transition()
	Meadow.clear_layout_cache()
	var high := Meadow.layout(field, "high")
	var repeat := Meadow._compute_layout(field, "high", [])
	Meadow.clear_layout_cache()
	var job := Meadow.prepare_layout(field, "high", [])
	await Meadow.finish_layout(job)
	var warm := Meadow.prepare_layout(field, "high", [])
	_check("worker result matches serial layout and avoids a second task", job.task == -1 and warm.task == -1
		and var_to_bytes(Meadow.layout(field, "high")) == var_to_bytes(high))
	var cancelled := Meadow.prepare_layout(field, "balanced", [])
	await Meadow.finish_layout(cancelled, true)
	_check("cancelled work is joined without publication", cancelled.task == -1 and Meadow._layout_cache.size() == 1)
	var balanced := Meadow.layout(field, "balanced")
	var low := Meadow.layout(field, "low")
	_check("layout is non-empty", high.size() > 1000, str(high.size()))
	_check("layout is deterministic", var_to_bytes(high) == var_to_bytes(repeat))
	_check("quality tiers shrink", low.size() < balanced.size() and balanced.size() < high.size(),
		"%d/%d/%d" % [low.size(), balanced.size(), high.size()])
	_check_tier(high, balanced, "balanced")
	_check_tier(high, low, "low")

	var triangles := 0
	var species: Dictionary = {}
	var colonies: Dictionary = {}
	var clear := true
	var sized := true
	var verge_counts := Vector4i.ZERO # west grass, west total, east clover, east total
	var close_grass := 0
	var short_near_pilot := true
	var opaque_max_m := 0.0
	var accents_keep_height := true
	for plant: Dictionary in high:
		triangles += int(plant.source_triangles)
		species[plant.asset_id] = int(species.get(plant.asset_id, 0)) + 1
		colonies[plant.colony] = int(colonies.get(plant.colony, 0)) + 1
		clear = clear and NearGrass.accepts(float(plant.north), float(plant.east), field)
		var west_distance := ((Vector2(plant.north, plant.east) - Vector2(30.0, -33.0)) / Vector2(1.5, 4.5)).length()
		var east_distance := ((Vector2(plant.north, plant.east) - Vector2(32.0, 35.0)) / Vector2(1.5, 4.5)).length()
		if west_distance <= 1.0:
			verge_counts.x += int(plant.asset_id == "grass_lolipop_small")
			verge_counts.y += 1
		if east_distance <= 1.0:
			verge_counts.z += int(plant.asset_id == "clover_1")
			verge_counts.w += 1
		var height := float(plant.height_m)
		if plant.asset_id in PlantLibrary.GRASS_CLUMPS:
			opaque_max_m = maxf(opaque_max_m, height)
		sized = sized and height > 0.03 and height < 0.7 and is_finite(float(plant.ground_up_m))
		var source_range: Vector2 = Meadow.HEIGHT_RANGES[plant.asset_id]
		if str(plant.asset_id).begins_with("grass_"):
			if Vector2(float(plant.north) - float(field.pilot.north), float(plant.east) - float(field.pilot.east)).length() <= 6.0:
				close_grass += 1
				short_near_pilot = short_near_pilot and height <= source_range.y * 0.45 + 0.000001
		else:
			accents_keep_height = accents_keep_height and height >= source_range.x and height <= source_range.y
	_check("west verge favours fine grass and east verge favours clover",
		verge_counts.x >= 4 and verge_counts.x * 2 >= verge_counts.y
		and verge_counts.z >= 4 and verge_counts.z * 2 >= verge_counts.w, str(verge_counts))
	_check("budget holds", triangles <= Meadow.MAX_SOURCE_TRIANGLES, str(triangles))
	_check("runway, rotor pad and pilot station stay clear", clear)
	_check("heights stay within the short-rough envelope", sized)
	_check("opaque blades leave the tall silhouettes to photographic stems",
		opaque_max_m > 0.0 and opaque_max_m <= 0.300001, str(opaque_max_m))
	_check("near-pilot grass uses shorter whole-plant heights", close_grass > 0 and short_near_pilot)
	_check("flowers and clover retain their source height ranges", accents_keep_height)
	_check("photographic cards dominate", int(species.get("grass_lolipop_small", 0)) \
		+ int(species.get("grass_lolipop_tall", 0)) > high.size() * 0.8, str(species))
	for asset_id: String in Meadow.SPECIES_CAPS.keys():
		_check("%s stays inside its cap" % asset_id,
			int(species.get(asset_id, 0)) <= int(Meadow.SPECIES_CAPS[asset_id]), str(species))
	for kind: String in ["tussock", "clover", "flowers", "lip", "scatter"]:
		_check("colony kind %s is present" % kind, int(colonies.get(kind, 0)) > 0, str(colonies))

	# A footprint mask removes every plant inside it.
	var mask := GrassMask._record("probe", "building", PackedVector2Array([
		Vector2(24.0, -10.0), Vector2(24.0, 10.0), Vector2(34.0, 10.0), Vector2(34.0, -10.0)]))
	var masked := Meadow.layout(field, "high", [mask])
	var inside := 0
	for plant: Dictionary in masked:
		if float(plant.north) >= 24.0 and float(plant.north) <= 34.0 \
				and float(plant.east) >= -10.0 and float(plant.east) <= 10.0:
			inside += 1
	_check("exclusion masks are honoured", inside == 0 and masked.size() < high.size(), str(inside))
	_check_tier(masked, Meadow.layout(field, "low", [mask]), "low")

	_test_layout_cache(field)
	var root := Meadow.build(field, "low")
	_check("build creates bounded batches", root.get_child_count() > 0 and root.get_child_count() <= 24,
		str(root.get_child_count()))
	var card_species := {}
	for child: Node in root.get_children():
		if child is MultiMeshInstance3D:
			var batch := child as MultiMeshInstance3D
			_check("%s casts no shadow" % batch.name,
				batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			if str(batch.name).begins_with("grass_lolipop_"):
				var material := batch.multimesh.mesh.surface_get_material(0) as ShaderMaterial
				card_species[str(batch.name).get_slice("_Part_", 0)] = true
				_check("%s keeps tint and filtered normal detail" % batch.name, material != null
					and material.get_shader_parameter("meadow_grass") == true
					and material.get_shader_parameter("use_vertex_color") == true
					and material.get_shader_parameter("use_normal_texture") == true
					and material.get_shader_parameter("normal_texture") is Texture2D
					and is_equal_approx(material.get_shader_parameter("normal_scale"), Meadow.CARD_NORMAL_DEPTH))
	_check("both photographic grasses are present", card_species.size() == 2)
	_check("meadow normal depth retains detail below the source strength",
		Meadow.CARD_NORMAL_DEPTH > 0.0 and Meadow.CARD_NORMAL_DEPTH < 1.0)
	# A later non-meadow batch must still get the unmodified wind template.
	var batches := {}
	PlantLibrary.queue(batches, "grass_lolipop_tall", Transform3D.IDENTITY, 1)
	var other := PlantLibrary.build(batches, true)
	var other_card := other.get_child(0) as MultiMeshInstance3D
	var other_material := other_card.multimesh.mesh.surface_get_material(0) as ShaderMaterial
	_check("meadow depth stays local to its batches", other_material.get_shader_parameter("meadow_grass") != true
		and is_equal_approx(other_material.get_shader_parameter("normal_scale"), 1.0))
	other.free()
	_check("build joins the live-visibility group", root.is_in_group(Meadow.GROUP))
	root.free()
	if DisplayServer.get_name() != "headless":
		await _test_blade_lighting()

	# Graphics setting: display preferences mirror the module, unknown values fall back to on.
	_check("display preference levels mirror the module",
		DisplayPreferences.RUNWAY_MEADOW_LEVELS == Meadow.PREFERENCES
		and DisplayPreferences.DEFAULTS.runway_meadow == Meadow.DEFAULT_PREFERENCE)
	var off_config := DisplayPreferences.DEFAULTS.duplicate(true)
	off_config.runway_meadow = "off"
	var checked: Dictionary = DisplayPreferences.validate(off_config)
	_check("off validates", bool(checked.ok) and checked.config.runway_meadow == "off", str(checked.errors))
	off_config.runway_meadow = "dense"
	_check("unknown level is rejected", not bool(DisplayPreferences.validate(off_config).ok))
	Meadow.set_preference("off")
	_check("scenery options follow the off preference", not bool(Scenery.options().runway_meadow))
	_check("the off preference releases retained layouts", Meadow._layout_cache.is_empty())
	Meadow.set_preference("bogus")
	_check("unknown preference falls back to on", Meadow.preference() == "on" and bool(Scenery.options().runway_meadow))
	print("runway meadow checks: %d checks, %d failures; high plants=%d triangles=%d" % [
		checks, failures, high.size(), triangles])
	quit(1 if failures > 0 else 0)


## Two opposite faces with the same upward canopy normal, as on the opaque clumps.
## A material without meadow lighting must expose the back-face flip in this fixture.
func _test_blade_lighting() -> void:
	var batches := {}
	PlantLibrary.queue(batches, "grass_common_tall", Transform3D.IDENTITY, 1)
	var plants := PlantLibrary.build(batches, true)
	var batch := plants.get_child(0) as MultiMeshInstance3D
	Meadow._enable_instance_tint(batch)
	var material := batch.multimesh.mesh.surface_get_material(0) as ShaderMaterial
	_check("opaque grass uses the canopy normals", material.get_shader_parameter("meadow_grass") == true)
	plants.free()
	material.set_shader_parameter("use_albedo_texture", false)
	material.set_shader_parameter("albedo_color", Color(0.18, 0.42, 0.07))
	var viewport := SubViewport.new()
	viewport.size = Vector2i(192, 96)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var camera := Camera3D.new()
	camera.set_orthogonal(1.0, 0.1, 10.0)
	camera.position.z = 3.0
	camera.environment = Environment.new()
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	camera.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.BLACK
	viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees.x = -55.0
	viewport.add_child(sun)
	var arrays := QuadMesh.new().surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	for side in [-1, 1]:
		var face := MeshInstance3D.new()
		face.mesh = mesh
		face.material_override = material
		face.position.x = side * 0.5
		face.rotation.y = PI if side == 1 else 0.0
		viewport.add_child(face)
	var lit := await _face_samples(viewport)
	material.set_shader_parameter("meadow_grass", false)
	var control := await _face_samples(viewport)
	material.set_shader_parameter("meadow_grass", true)
	sun.visible = false
	var dark := await _face_samples(viewport)
	_check("the control distinguishes the blade faces", absf(control.x - control.y) > 0.10, str(control))
	_check("both blade faces receive the same sunlight", minf(lit.x, lit.y) > 0.10 and absf(lit.x - lit.y) < 0.01, str(lit))
	_check("without light neither face glows", maxf(dark.x, dark.y) < 0.01, str(dark))
	print("blade green, lit / control / dark: ", lit, " / ", control, " / ", dark)
	viewport.free()


func _face_samples(viewport: SubViewport) -> Vector2:
	for frame in 2:
		await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	return Vector2(image.get_pixel(48, 48).g, image.get_pixel(144, 48).g)


## UI-T3: retained layouts are exact, independent copies, bounded, keyed on every input, and reused by build.
func _test_layout_cache(field: Dictionary) -> void:
	for quality: String in ["high", "low"]:
		Meadow.clear_layout_cache()
		var computed := var_to_bytes(Meadow._compute_layout(field, quality, []))
		var cold := var_to_bytes(Meadow.layout(field, quality))
		var warm := var_to_bytes(Meadow.layout(field, quality))
		_check("%s: a retained layout equals a fresh computation byte for byte" % quality,
			cold == computed and warm == computed)
	var first := Meadow.layout(field, "low")
	first[0]["north"] = 9999.0
	_check("a returned layout is an independent copy", float(Meadow.layout(field, "low")[0].north) != 9999.0)
	var moved := field.duplicate(true)
	moved.pilot.north = float(moved.pilot.north) + 1.0
	_check("a changed field is laid out afresh",
		var_to_bytes(Meadow.layout(moved, "low")) == var_to_bytes(Meadow._compute_layout(moved, "low", [])))
	Meadow.layout(field, "balanced")
	Meadow.layout(field, "high")
	_check("retained layouts stay bounded", Meadow._layout_cache.size() == Meadow.LAYOUT_CACHE_SIZE)
	# Headless MultiMesh buffers are empty, so compare the planned instances: cells, transforms, seeds, tints.
	Meadow.clear_layout_cache()
	var cold_plan := Meadow._plan(field, "high", [])
	var warm_plan := Meadow._plan(field, "high", [])
	_check("the first plan lays out and the next reuses it",
		not bool(cold_plan.layout_reused) and bool(warm_plan.layout_reused))
	cold_plan.erase("layout_reused")
	warm_plan.erase("layout_reused")
	_check("a reused layout plans the same instances byte for byte", var_to_bytes(cold_plan) == var_to_bytes(warm_plan))
	var root := Meadow.build(field, "high")
	_check("build reports the reused layout", bool(root.get_meta("layout_reused")))
	root.free()
	# The packed plan must reproduce the plain-record loop it replaced, column for column.
	var probe_mask := GrassMask._record("probe", "building", PackedVector2Array([
		Vector2(24.0, -10.0), Vector2(24.0, 10.0), Vector2(34.0, 10.0), Vector2(34.0, -10.0)]))
	for scenario: Array in [["high", []], ["low", [probe_mask]]]:
		var reference := var_to_bytes(_reference_plan(field, scenario[0], scenario[1]))
		var plan := Meadow._plan(field, scenario[0], scenario[1])
		plan.erase("layout_reused")
		_check("%s: the packed plan equals the plain-record loop byte for byte" % scenario[0],
			var_to_bytes(plan) == reference)


## build()'s loop before UI-T3, over _compute_layout's plain records.
func _reference_plan(field: Dictionary, quality: String, exclusions: Array) -> Dictionary:
	var plants := Meadow._compute_layout(field, quality, exclusions)
	var area := Meadow._area(field)
	var cell_batches: Dictionary = {"": {}}
	var groups: Dictionary = {}
	var colonies: Dictionary = {}
	var triangles := 0
	for plant: Dictionary in plants:
		var cell := ""
		if str(plant.asset_id).begins_with("grass_lolipop_"):
			cell = "_Cell_%d_%d" % [floori((float(plant.north) - float(area.rn)) / Meadow.CULL_CELL_M),
				floori((float(plant.east) - float(area.re)) / Meadow.CULL_CELL_M)]
		if not cell_batches.has(cell):
			cell_batches[cell] = {}
		var batches: Dictionary = cell_batches[cell]
		var asset_id := str(plant.asset_id)
		var origin := Frames.ned_to_render([float(plant.north), float(plant.east), -float(plant.ground_up_m)])
		var placement := Transform3D(Basis(Vector3.UP, float(plant.yaw_rad)), origin)
		placement = PlantLibrary.fit_to_height(asset_id, float(plant.height_m), placement)
		var queued_id := PlantLibrary.queue(batches, asset_id, placement, int(plant.seed), "", plant.tint as Color)
		if queued_id.is_empty():
			continue
		triangles += int(plant.source_triangles)
		var record: Dictionary = groups.get(queued_id, {"plants": 0, "triangles": 0})
		record["plants"] = int(record.plants) + 1
		record["triangles"] = int(record.triangles) + int(plant.source_triangles)
		groups[queued_id] = record
		colonies[str(plant.colony)] = int(colonies.get(str(plant.colony), 0)) + 1
	return {cell_batches = cell_batches, groups = groups, colonies = colonies, triangles = triangles,
		plants = plants.size()}


func _test_grass_height_transition() -> void:
	# Separate the pilot and runway to observe each maintained zone independently.
	var area := {rn = 100.0, re = 0.0, half_n = 5.0, half_e = 5.0, pilot_n = 0.0, pilot_e = 0.0}
	_check("pilot turf keeps grass at 45 percent of its rough height",
		is_equal_approx(Meadow._grass_height_scale(area, 0.0, 0.0), 0.45))
	_check("the mown lip keeps grass at 45 percent of its rough height",
		is_equal_approx(Meadow._grass_height_scale(area, 100.0, 5.7), 0.45))
	_check("outer meadow retains full source-recipe height",
		is_equal_approx(Meadow._grass_height_scale(area, 50.0, 0.0), 1.0))
	var bounded_and_continuous := true
	var previous := 0.45
	for step in 121:
		var value := Meadow._grass_height_scale(area, 6.0 + float(step) * 0.1, 0.0)
		bounded_and_continuous = bounded_and_continuous and value >= previous - 0.000001 \
			and value >= 0.45 and value <= 1.0 and value - previous < 0.01
		previous = value
	_check("pilot grass grades continuously into the rough", bounded_and_continuous and is_equal_approx(previous, 1.0))
	var translated := area.duplicate()
	for key: String in ["rn", "pilot_n"]: translated[key] += 137.25
	for key: String in ["re", "pilot_e"]: translated[key] -= 82.75
	_check("grass maintenance follows a translated field",
		is_equal_approx(Meadow._grass_height_scale(area, 11.0, 0.0),
			Meadow._grass_height_scale(translated, 148.25, -82.75)))


## Recreate the original post-cap filter from High. Colony seeds encode cell * 32 + member.
func _check_tier(high: Array[Dictionary], actual: Array[Dictionary], quality: String) -> void:
	var threshold := sqrt(float(Meadow.QUALITY_FRACTION[quality]))
	var expected: Array[Dictionary] = []
	for plant: Dictionary in high:
		var seed := int(plant.seed) - Meadow.SEED
		var scatter: bool = plant.colony == "scatter"
		var cell := seed if scatter else seed >> 5
		if Palette.hash01(Meadow.SEED, cell, 4) >= threshold:
			continue
		if not scatter and (seed & 31) != 0 and Palette.hash01(Meadow.SEED, seed, 18) >= threshold:
			continue
		expected.append(plant)
	_check("%s keeps the ordered High records after species caps" % quality,
		var_to_bytes(actual) == var_to_bytes(expected))


func _check(label: String, condition: bool, detail: String = "") -> void:
	checks += 1
	if condition:
		return
	failures += 1
	printerr("FAIL: %s %s" % [label, detail])
