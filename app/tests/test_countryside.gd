## LU-28: bounded static surfaces, world-local light and field eligibility.
extends SceneTree

const Detail := preload("res://render/field_detail_preferences.gd")
const Cover := preload("res://render/treeline_ground.gd")
const Margins := preload("res://render/landscape_upgrade/club_margins.gd")
const Valley := preload("res://render/landscape_upgrade/valley.gd")
const Countryside := preload("res://render/landscape_upgrade/countryside.gd")
const FieldBuilder := preload("res://render/field.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const World := preload("res://render/world/world.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const LightingConfig := preload("res://environment/time_of_day_config.gd")
const Lighting := preload("res://render/time_of_day_lighting.gd")
const CollisionWorld := preload("res://scenery/collision_world.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL ", label)


func _run() -> void:
	check("field script does not preload optional gravel photo", not ResourceLoader.has_cached(
		"res://assets/landscape/airfield_detail/river_small_rocks/river_small_rocks_Diffuse_2k.jpg"))
	var previous := {}
	for key: String in ["OPENRC_SCENERY", "OPENRC_SCENERY_FILE", "OPENRC_LANDSCAPE_UPGRADE", "OPENRC_SCENERY_QUALITY",
			"OPENRC_CLUB_UNDERSTORY"]:
		previous[key] = OS.get_environment(key)
	OS.set_environment("OPENRC_CLUB_UNDERSTORY", "")
	OS.set_environment("OPENRC_SCENERY", "on")
	OS.set_environment("OPENRC_SCENERY_FILE", "")
	OS.set_environment("OPENRC_LANDSCAPE_UPGRADE", "on")
	OS.set_environment("OPENRC_SCENERY_QUALITY", "high")
	var field: Dictionary = FieldLoader.load_from().field
	var noon := Lighting.snapshot(LightingConfig.preset(LightingConfig.defaults(), "noon").config)
	var night := Lighting.snapshot(LightingConfig.preset(LightingConfig.defaults(), "night").config)
	var built := FieldBuilder.build(field, noon)
	root.add_child(built)
	var plain := built.get_node_or_null("Countryside")
	check("Club attaches countryside", plain != null)
	if plain != null:
		var stats: Dictionary = plain.get_meta("stats")
		check("spatial batch budget", stats.cells > 0 and stats.cells <= 40)
		check("surface triangle budget", stats.triangles > 0 and stats.triangles <= 14000)
		check("agricultural parcels and connected accesses exist", stats.parcels >= 20 and stats.roads >= 10)
		var mat: ShaderMaterial = plain.get_meta("lighting_material")
		for key: String in stats.style:
			check(key + " matches the validated bake", is_equal_approx(
				float(mat.get_shader_parameter(key)), float(stats.style[key])))
		check("registered in field light updates", built.get_meta("lighting_materials").has(mat))
		check("registered once in flowing haze collection", World.haze_materials(built).count(mat) == 1)
		var indices := 0
		var static_batches := not plain.is_processing() and not plain.is_physics_processing()
		for child: MeshInstance3D in plain.get_children():
			var arrays := child.mesh.surface_get_arrays(0)
			indices += arrays[Mesh.ARRAY_INDEX].size()
			static_batches = static_batches and child.mesh.surface_get_material(0) == mat \
				and child.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF \
				and not child.is_processing() and not child.is_physics_processing()
		check("all surfaces share material, disable shadows and callbacks", static_batches)
		check("loaded topology matches budget metadata", indices / 3 == stats.triangles)
		for texture_name: String in ["grass_tex", "soil_tex", "asphalt_tex", "gravel_tex"]:
			var texture: Texture2D = mat.get_shader_parameter(texture_name)
			check(texture_name + " has mipmaps", texture != null and texture.get_image().has_mipmaps())
		var second := Countryside.build(noon)
		var other: ShaderMaterial = second.get_meta("lighting_material")
		check("separate worlds own separate mutable material", other != mat)
		(stats.style as Dictionary)["headland_m"] = 1.0
		check("world metadata does not alias the cached style", float(second.get_meta("stats").style.headland_m) != 1.0)
		check("time update succeeds", FieldBuilder.update_lighting(built, night))
		check("night sun follows shared field lighting",
			(mat.get_shader_parameter("sun_lin") as Vector3).distance_to(Atmosphere.sun_linear(night)) < .00001)
		check("other world retains noon light",
			(other.get_shader_parameter("sun_lin") as Vector3).distance_to(Atmosphere.sun_linear(noon)) < .00001)
		second.free()
	_check_crop_proxies(field, built.get_node("Scenery"))
	_check_valley(field, built)
	built.free()
	OS.set_environment("OPENRC_SCENERY", "off")
	var disabled := FieldBuilder.build(field)
	check("scenery off omits countryside", disabled.get_node_or_null("Countryside") == null)
	disabled.free()
	OS.set_environment("OPENRC_SCENERY", "on")
	var custom: Dictionary = field.duplicate(true)
	custom.objects = []
	custom.pilot.north += 10.0
	var custom_world := FieldBuilder.build(custom)
	check("ineligible custom field omits countryside", custom_world.get_node_or_null("Countryside") == null)
	custom_world.free()
	OS.set_environment("OPENRC_LANDSCAPE_UPGRADE", "off")
	var baseline := FieldBuilder.build(field)
	check("comparison switch omits countryside", baseline.get_node_or_null("Countryside") == null)
	baseline.free()
	for key: String in previous:
		OS.set_environment(key, previous[key])
	print("LU-28 countryside: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _check_valley(field: Dictionary, built: Node3D) -> void:
	var valley := built.get_node("Valley")
	var cover := built.get_node("TreelineGround")
	var trees := built.get_node(NodePath(field.objects[0].id)) as Node3D
	var mat: ShaderMaterial = built.get_node("Countryside").get_meta("lighting_material")
	check("Full enables valley foothills while omitting extra understory",
		valley.get_child_count() == Valley.SECTORS and cover.get_child_count() == 0)
	Detail.apply(self, {ground_detail = "simple"})
	check("Simple omits valley foothills and understory",
		valley.get_child_count() == 0 and cover.get_child_count() == 0)
	Detail.apply(self, {ground_detail = "ultra"})
	var ridges: ShaderMaterial = built.get_node("DistantRidges").get_meta("lighting_material")
	var faces := valley.get_child_count() == Valley.SECTORS
	var triangles := 0
	var last := PackedVector3Array()
	for chunk: MeshInstance3D in valley.get_children():
		var arrays := chunk.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		triangles += indices.size() / 3
		faces = faces and chunk.material_override == ridges and not chunk.is_processing() \
			and chunk.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for v in verts:
			faces = faces and v.is_finite() and Vector2(v.x, v.z).length() > 1500.0
		for i in range(0, indices.size(), 3):
			var a := verts[indices[i]]
			faces = faces and (verts[indices[i+1]] - a).cross(verts[indices[i+2]] - a).y < 0.0
		if not last.is_empty():
			faces = faces and last == verts.slice(0, Valley.ROWS + 1)
		last = verts.slice(verts.size() - Valley.ROWS - 1)
	check("backdrop joins cleanly, faces up and reuses live haze outside flying area",
		faces and triangles > 0 and triangles <= 14000)
	var margin := cover.get_node("ClubMargins") as Node3D
	var plants := Margins.plants()
	var bounds := Cover.footprint(field.objects[0].positions, plants)
	var fits := true
	for plant: Array in plants:
		fits = fits and bounds.grow(-10.0).has_point(Vector2(plant[1], -plant[0]))
	check("even the outermost shrub stamps have a black filtering margin", fits)
	var count := 0
	var batches := margin.get_child_count() <= 8
	for batch: MultiMeshInstance3D in margin.get_children():
		count += batch.multimesh.instance_count
		batches = batches and not batch.is_processing() and batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check("bounded batches match the retained layout", batches and count == plants.size() and count > 0)
	var map := mat.get_shader_parameter("grove_map") as Texture2D
	check("crops receive packed contact cover", map != null and map.get_width() <= 2048 and map.get_height() <= 2048)
	built.hide()
	check("hiding a field also hides the margins", not margin.is_visible_in_tree())
	built.show()
	Detail.apply(self, {ground_detail = "ultra", tree_detail = "simple"})
	check("simple trees release shrubs only", cover.get_child_count() == 0 and valley.get_child_count() > 0
		and mat.get_shader_parameter("grove_map") != null)
	root.remove_child(built)
	Detail.apply(self, {ground_detail = "ultra", tree_detail = "off"})
	root.add_child(built)
	check("detached trees and cover follow settings on return", not trees.visible
		and mat.get_shader_parameter("grove_map") == null and cover.get_child_count() == 0)
	Detail.apply(self, {ground_detail = "ultra", tree_detail = "full"})
	check("tree detail returns planting exactly once", cover.get_child_count() == 1 and trees.visible)
	root.remove_child(built)
	Detail.apply(self, {ground_detail = "full"})
	root.add_child(built)
	check("leaving Ultra releases understory while keeping valley foothills on Full",
		cover.get_child_count() == 0 and valley.get_child_count() == Valley.SECTORS
		and mat.get_shader_parameter("grove_map") == null)
	Detail.apply(self, {ground_detail = "simple"})
	check("switching to Simple releases valley foothills", valley.get_child_count() == 0)
	Detail.apply(self, {ground_detail = "full"})


func _check_crop_proxies(field: Dictionary, scenery: Node3D) -> void:
	var collision := CollisionWorld.build(field, scenery.get_meta("source_definition"))
	check("expanded scenery collision world builds", collision.ok)
	if not collision.ok:
		return
	var crop_proxies := {}
	for proxy: Dictionary in collision.world.proxies:
		if str(proxy.damage_id).begins_with("prop:countryside-orchard:"):
			crop_proxies[proxy.damage_id] = proxy
	var state: Dictionary = scenery.get_node("ImportedVegetationBatches").get_meta("_imported_vegetation_state")
	var count := 0
	var contained := true
	var retained_source := true
	for record: Dictionary in state.bounds:
		if not str(record.damage_id).begins_with("prop:countryside-orchard:"):
			continue
		count += 1
		retained_source = retained_source and record.asset_id == "forest_leafy_shrub"
		var proxy: Dictionary = crop_proxies.get(record.damage_id, {})
		if proxy.is_empty():
			contained = false
			continue
		var bounds: AABB = record.bounds
		var transform: Transform3D = record.transform
		for corner in 8:
			var point: Vector3 = transform * bounds.get_endpoint(corner)
			contained = contained and -point.z >= proxy.bounds_north_min - .01 \
				and -point.z <= proxy.bounds_north_max + .01 \
				and point.x >= proxy.bounds_east_min - .01 and point.x <= proxy.bounds_east_max + .01 \
				and -point.y >= proxy.bounds_down_min - .01 and -point.y <= proxy.bounds_down_max + .01
	check("all twelve crop shrubs retain render and collision entries", count == 12 and crop_proxies.size() == 12)
	check("crop rows use the retained low shrub source", retained_source)
	check("crop collision bounds contain actual transformed source bounds", contained)
