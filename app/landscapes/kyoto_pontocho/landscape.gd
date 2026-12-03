extends RefCounted

const ID := "kyoto_pontocho"
const DISPLAY_NAME := "Kyoto · Pontocho (experimental)"
const FIELD_PATH := "res://landscapes/kyoto_pontocho/field.json"
const RUNWAY_FIELD_ID := ID
const DISTRICT_PATH := "res://landscapes/kyoto_pontocho/pontocho.glb"
const BUILDINGS_PATH := "res://landscapes/kyoto_pontocho/buildings.json"
const BASIN_PATH := "res://landscapes/kyoto_pontocho/basin.glb"
const CITY_PATH := "res://landscapes/kyoto_pontocho/city_context.glb"
const CITY_BUILDINGS_PATH := "res://landscapes/kyoto_pontocho/city_context.json"
const SKYLINE_PATH := "res://landscapes/kyoto_pontocho/pilot_skyline.res"
const CONTACTS_PATH := "res://landscapes/kyoto_pontocho/city_contacts.res"
const Field := preload("res://render/field.gd")
const CollisionWorld := preload("res://scenery/collision_world.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const Skyline := preload("res://render/sun/skyline.gd")
const River := preload("res://landscapes/kyoto_pontocho/river.gd")
const EastBank := preload("res://landscapes/kyoto_pontocho/east_bank.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const Turf := preload("res://landscapes/kyoto_pontocho/terrace_turf.gdshader")
const Terrace := preload("res://landscapes/kyoto_pontocho/river_terrace.gdshader")
const CityPhoto := preload("res://landscapes/kyoto_pontocho/city_photo.gdshader")


static func build(field: Dictionary, lighting: Dictionary = {}) -> Node3D:
	return _finish(Field.build(field, lighting, [], {}, false, false), field)


static func build_staged(field: Dictionary, lighting: Dictionary, checkpoint: Callable) -> Node3D:
	var root := await Field.build_staged(field, lighting, [], checkpoint, {}, false)
	if root == null:
		return null
	if checkpoint.is_valid() and not await checkpoint.call("Preparing Pontocho"):
		root.free()
		return null
	var started := Time.get_ticks_usec()
	root = _finish(root, field)
	if root != null:
		root.set_meta("field_build_ms", float(root.get_meta("field_build_ms")) + (Time.get_ticks_usec() - started) / 1000.0)
	return root


static func _finish(root: Node3D, field: Dictionary) -> Node3D:
	# From the apron, look across the aircraft toward the Pontochō riverfront.
	root.set_meta("home_view_azimuth_deg", 204.0)
	var lake := LakeLoader.load_from(River.LAKE_PATH)
	if not lake.ok:
		root.free()
		return null
	var skyline := load(SKYLINE_PATH) as Resource if ResourceLoader.exists(SKYLINE_PATH) else null
	for path: String in [BASIN_PATH, CITY_PATH, DISTRICT_PATH]:
		var scene := load(path) as PackedScene
		if scene == null:
			root.free()
			return null
		var layer := scene.instantiate() as Node3D
		layer.name = {BASIN_PATH: "KyotoBasin", CITY_PATH: "KyotoCity", DISTRICT_PATH: "Pontocho"}[path]
		root.add_child(layer)
		if skyline != null:
			layer.set_meta(Skyline.PROFILE_META, {eye = skyline.get_meta("eye"), bins = skyline.get_meta(layer.name)})
		var adjusted := {}
		for tile: MeshInstance3D in layer.find_children("*", "MeshInstance3D", true, false):
			# The surveys already contain sun and sky highlights. Keep them matte in the sim's daylight.
			for i in tile.mesh.get_surface_count():
				var original := tile.mesh.surface_get_material(i) as StandardMaterial3D
				if original == null or original.albedo_texture == null:
					continue
				if not adjusted.has(original):
					adjusted[original] = _photo_material(original, path)
				tile.set_surface_override_material(i, adjusted[original])
	River.attach(root, lake.lake)
	EastBank.attach(root)
	for surface: Dictionary in field.surfaces:
		if surface.id == field.runway:
			root.add_child(_turf(surface))
			root.add_child(_runway_paint(surface))
			root.add_child(_towpath(surface))
	return root


static func _photo_material(original: StandardMaterial3D, path: String) -> Material:
	if path == BASIN_PATH and original.resource_name == "PontochoStreets":
		var terrace := ShaderMaterial.new()
		terrace.shader = Terrace
		terrace.set_shader_parameter("aerial", original.albedo_texture)
		terrace.set_shader_parameter("pebbles", load(River.RIVER_STONES))
		terrace.set_shader_parameter("sward", load("res://assets/landscape/rc-ground/grass-albedo.jpg"))
		return terrace
	if path == CITY_PATH:
		var walls := ShaderMaterial.new()
		walls.shader = CityPhoto
		walls.set_shader_parameter("atlas", original.albedo_texture)
		return walls
	var matte := original.duplicate() as StandardMaterial3D
	matte.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	matte.metallic_specular = 0.0
	matte.albedo_color *= Color(0.61, 0.62, 0.61) if path == BASIN_PATH else Color(0.83, 0.83, 0.83)
	return matte


static func _turf(runway: Dictionary) -> MeshInstance3D:
	var half_extent := Vector2(runway.length_east_west, runway.width_north_south) * 0.5
	var material := ShaderMaterial.new()
	material.shader = Turf
	material.set_shader_parameter("half_extent", half_extent)
	material.set_shader_parameter("sward", load("res://assets/landscape/rc-ground/grass-albedo.jpg"))
	material.set_shader_parameter("soil", load("res://assets/landscape/rc-ground/dirt-albedo.jpg"))
	var plane := PlaneMesh.new()
	plane.size = (half_extent + Vector2(2.5, 2.0)) * 2.0
	plane.material = material
	var node := MeshInstance3D.new()
	node.name = "TurfStrip"
	node.mesh = plane
	node.position = Vector3(runway.center_east, 0.0, -runway.center_north)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _towpath(runway: Dictionary) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/landscape/pilot-station/Concrete034_1K-JPG_Color.jpg")
	material.albedo_color = Color(0.69, 0.66, 0.60)
	material.roughness = 1.0
	var plane := PlaneMesh.new()
	plane.size = Vector2(runway.length_east_west + 10.0, 3.0)
	material.uv1_scale = Vector3(plane.size.x / 3.0, 1, 1)
	plane.material = material
	var node := MeshInstance3D.new()
	node.name = "PilotFootpath"
	node.mesh = plane
	node.position = Vector3(runway.center_east, 0.0, -runway.center_north + runway.width_north_south * 0.5 + 3.5)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Paint lies on the maintained turf. All dimensions follow the same rectangle as the wheels.
static func _runway_paint(runway: Dictionary) -> MultiMeshInstance3D:
	var length: float = runway.length_east_west
	var width: float = runway.width_north_south
	var strokes: Array[Rect2] = []
	for side: float in [-1.0, 1.0]:
		strokes.append(Rect2(0.0, side * (width * 0.5 - 0.24), length - 1.0, 0.13))
		for stripe in 6:
			strokes.append(Rect2(side * (length * 0.5 - 2.8), (float(stripe) - 2.5) * width / 8.0, 3.6, 0.42))
		# Paired marks twenty metres inside each end give the pilot a touchdown reference.
		for lateral: float in [-1.0, 1.0]:
			strokes.append(Rect2(side * (length * 0.5 - 20.0), lateral * width * 0.27, 3.0, 0.72))
	var dash_count := floori((length - 20.0) / 10.0)
	for dash in dash_count:
		strokes.append(Rect2((dash - (dash_count - 1) * 0.5) * 10.0, 0.0, 4.0, 0.22))
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#c9c4ad")
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = paint
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = plane
	batch.instance_count = strokes.size()
	for i in strokes.size():
		var stroke := strokes[i]
		batch.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(stroke.size.x, 1.0, stroke.size.y)),
			Vector3(stroke.position.x, 0.0, stroke.position.y)))
	var node := MultiMeshInstance3D.new()
	node.name = "RunwayMarkings"
	node.position = Vector3(runway.center_east, 0.012, -runway.center_north)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh = batch
	return node


static func collision_world(field: Dictionary) -> Dictionary:
	# The aerial-colour crown estimates are optional graphic detail. Only the surveyed
	# riverbank obstacles have permanent tree silhouettes and matching physical envelopes.
	var physical_field := field.duplicate()
	physical_field.objects = field.objects.filter(func(object: Dictionary) -> bool: return object.id != "street_trees")
	var base := CollisionSetup.build(physical_field)
	if not base.ok:
		return base
	# Custom scenery still joins the authoritative sorted inventory. For ordinary starts
	# the packed index decodes into a private world, including fresh bins and damage data.
	if base.world.proxies.is_empty() and ResourceLoader.exists(CONTACTS_PATH):
		var baked := load(CONTACTS_PATH) as Resource
		var world: Variant = bytes_to_var(baked.get_meta("world_bytes"))
		if world is Dictionary and world.get("format") == CollisionWorld.FORMAT:
			return {ok = true, errors = PackedStringArray(), world = world}
	return build_contacts(base.world)


static func build_contacts(base_world: Dictionary) -> Dictionary:
	var buildings := []
	for path: String in [BUILDINGS_PATH, CITY_BUILDINGS_PATH]:
		var records: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not records is Array or records.is_empty():
			return {ok = false, world = {}, errors = PackedStringArray(["Missing building envelopes: " + path])}
		buildings.append_array(records)
	var lake := LakeLoader.load_from(River.LAKE_PATH)
	if not lake.ok:
		return {ok = false, world = {}, errors = lake.errors}
	var structures := River.bridge_boxes()
	structures.append_array(EastBank.obstacle_boxes())
	return CollisionWorld.with_city_obstacles(base_world, buildings, structures, River.tree_sites(lake.lake))
