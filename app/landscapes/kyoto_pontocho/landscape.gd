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
const Treeline := preload("res://render/treeline.gd")
const Skyline := preload("res://render/sun/skyline.gd")
const River := preload("res://landscapes/kyoto_pontocho/river.gd")
const EastBank := preload("res://landscapes/kyoto_pontocho/east_bank.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const Turf := preload("res://landscapes/kyoto_pontocho/terrace_turf.gdshader")
const Terrace := preload("res://landscapes/kyoto_pontocho/river_terrace.gdshader")
const SceneLoad := preload("res://ui/flight_scene_load.gd")
const LAYERS := {BASIN_PATH: "KyotoBasin", CITY_PATH: "KyotoCity", DISTRICT_PATH: "Pontocho"}
const CityPhoto := preload("res://landscapes/kyoto_pontocho/city_photo.gdshader")


## A checkpoint can itself be suspended inside the departing AppRoot. Release
## its caller on tree exit even when that checkpoint can never return.
class _PendingField extends RefCounted:
	signal answered
	var checkpoint: Callable
	var field: Node3D
	var job: SceneLoad
	var waiting := false
	var approved := false
	var cancelled := false

	func check(stage: String) -> bool:
		if cancelled or not checkpoint.is_valid():
			return false
		waiting = true
		_request(stage)
		if waiting:
			await answered
		return approved and not cancelled

	func _request(stage: String) -> void:
		var result: Variant = await checkpoint.call(stage)
		if waiting:
			approved = result is bool and result
			waiting = false
			answered.emit()

	func discard() -> void:
		cancelled = true
		if is_instance_valid(job):
			job.abandon()
			job = null
		if is_instance_valid(field):
			field.queue_free()
			field = null
		if waiting:
			waiting = false
			answered.emit()


static func build(field: Dictionary, lighting: Dictionary = {}, _rc_track: Dictionary = {},
		standalone_ambience := true, home_view := false) -> Node3D:
	var root := Field.build(field, lighting, [], {}, false, false, standalone_ambience, home_view)
	var started := Time.get_ticks_usec()
	var skyline := _skyline_profile()
	for path: String in LAYERS:
		var scene := load(path) as PackedScene
		if scene == null:
			root.free()
			return null
		_attach_layer(root, path, scene, skyline)
	root.set_meta("field_build_ms", float(root.get_meta("field_build_ms")) + (Time.get_ticks_usec() - started) / 1000.0)
	return _finish(root, field)


static func build_staged(field: Dictionary, lighting: Dictionary, checkpoint: Callable,
		rc_track: Dictionary = {}, standalone_ambience := true, home_view := false) -> Node3D:
	if not checkpoint.is_valid():
		return build(field, lighting, rc_track, standalone_ambience, home_view)
	var pending := _PendingField.new()
	pending.checkpoint = checkpoint
	var owner := checkpoint.get_object() as Node
	if owner != null:
		owner.tree_exiting.connect(pending.discard, CONNECT_ONE_SHOT)
	pending.field = await Field.build_staged(field, lighting, [], pending.check, {}, false, false, standalone_ambience, home_view)
	if pending.field == null:
		return null
	var tree := Engine.get_main_loop() as SceneTree
	var skyline := _skyline_profile()
	for path: String in LAYERS:
		var label := "Preparing " + str(LAYERS[path]).capitalize()
		if not await pending.check(label):
			pending.discard()
			return null
		var scene: PackedScene
		if ResourceLoader.has_cached(path):
			scene = load(path) as PackedScene
		else:
			pending.job = SceneLoad.new()
			tree.root.add_child(pending.job)
			if pending.job.start(path) != OK:
				pending.discard()
				return null
			while not pending.job.complete:
				await tree.process_frame
				if not await pending.check(label):
					pending.discard()
					return null
			scene = pending.job.take_scene()
			pending.job = null
		if scene == null:
			pending.discard()
			return null
		var started := Time.get_ticks_usec()
		_attach_layer(pending.field, path, scene, skyline)
		pending.field.set_meta("field_build_ms", float(pending.field.get_meta("field_build_ms")) + (Time.get_ticks_usec() - started) / 1000.0)
	if not await pending.check("Preparing river and runway"):
		pending.discard()
		return null
	if is_instance_valid(owner) and owner.tree_exiting.is_connected(pending.discard):
		owner.tree_exiting.disconnect(pending.discard)
	return _finish(pending.field, field)


static func _skyline_profile() -> Resource:
	return load(SKYLINE_PATH) as Resource if ResourceLoader.exists(SKYLINE_PATH) else null


static func _attach_layer(root: Node3D, path: String, scene: PackedScene, skyline: Resource) -> void:
	var layer := scene.instantiate() as Node3D
	layer.name = LAYERS[path]
	root.add_child(layer)
	if skyline != null and skyline.has_meta("eye") and skyline.has_meta(layer.name):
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


static func _finish(root: Node3D, field: Dictionary) -> Node3D:
	var started := Time.get_ticks_usec()
	# From the apron, look across the aircraft toward the Pontochō riverfront.
	root.set_meta("home_view_azimuth_deg", 204.0)
	var lake := LakeLoader.load_from(River.LAKE_PATH)
	if not lake.ok:
		root.free()
		return null
	River.attach(root, lake.lake)
	EastBank.attach(root)
	for surface: Dictionary in field.surfaces:
		if surface.id == field.runway:
			root.add_child(_turf(surface))
			root.add_child(_runway_paint(surface))
			root.add_child(_towpath(surface))
	root.set_meta("field_build_ms", float(root.get_meta("field_build_ms")) + (Time.get_ticks_usec() - started) / 1000.0)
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
	if base.world.proxies.is_empty():
		var encoded := baked_contact_bytes()
		if not encoded.is_empty():
			var world: Variant = bytes_to_var(encoded)
			if world is Dictionary and world.get("format") == CollisionWorld.FORMAT:
				return {ok = true, errors = PackedStringArray(), world = world}
	return build_contacts(base.world)


static func baked_contact_bytes() -> PackedByteArray:
	if not ResourceLoader.exists(CONTACTS_PATH):
		return PackedByteArray()
	var baked := load(CONTACTS_PATH) as Resource
	if baked == null or not baked.has_meta("world_bytes"):
		return PackedByteArray()
	var encoded: Variant = baked.get_meta("world_bytes")
	return encoded if encoded is PackedByteArray else PackedByteArray()


## Independent bakes can differ in the last bits of trigonometry across OS libraries.
## Allow only bounded generated geometry roundoff. Replay uses the exact shipped identity.
static func contacts_match_source(packed: Dictionary, rebuilt: Dictionary) -> bool:
	if packed.size() != rebuilt.size() or packed.get("format") != rebuilt.format \
			or packed.get("cell_size_m") != rebuilt.cell_size_m:
		return false
	var proxies: Variant = packed.get("proxies")
	if not proxies is Array or proxies.size() != rebuilt.proxies.size():
		return false
	# Bounds and bins can move by a last bit with the heading. Reindex the packed
	# proxies to prove that their broadphase and replay identity describe those bytes.
	var indexed := CollisionWorld.with_city_obstacles({proxies = proxies.duplicate(true)}, [], [], [])
	if not indexed.ok or var_to_bytes(packed) != var_to_bytes(indexed.world) \
			or not _packed_river_trees_are_coherent(proxies):
		return false
	for index in proxies.size():
		var expected: Dictionary = rebuilt.proxies[index]
		var actual: Variant = proxies[index]
		if not actual is Dictionary or actual.size() != expected.size():
			return false
		var expected_bytes := var_to_bytes(expected)
		if var_to_bytes(actual) == expected_bytes:
			continue
		if str(expected.id).begins_with("tree:river_tree:"):
			if not _river_tree_proxy_matches(actual, expected):
				return false
			continue
		if expected.shape != "box":
			return false
		var aligned: Dictionary = actual.duplicate()
		for key: String in ["sin_heading", "cos_heading"]:
			var component: Variant = actual.get(key)
			if not component is float or not is_finite(component) or absf(component - expected[key]) > 1e-12:
				return false
			aligned[key] = expected[key]
		var bounds_tolerance: float = 1e-12 * (1.0 + expected.half_x + expected.half_z)
		for key: String in ["bounds_north_min", "bounds_north_max", "bounds_east_min", "bounds_east_max"]:
			var component: Variant = actual.get(key)
			if not component is float or not is_finite(component) or absf(component - expected[key]) > bounds_tolerance:
				return false
			aligned[key] = expected[key]
		if var_to_bytes(aligned) != expected_bytes:
			return false
	return true


static func _river_tree_proxy_matches(actual: Dictionary, expected: Dictionary) -> bool:
	# The generated cursor, bank interpolation and height use trigonometry. A tiny
	# cross-platform difference may reach every derived field, but a changed tree
	# site, species or descriptor must still fail source verification.
	var fields: Array[String] = ["north", "east", "bounds_north_min", "bounds_north_max",
		"bounds_east_min", "bounds_east_max"]
	if expected.part == "trunk" and expected.shape == "capsule":
		fields.append_array(["down", "half_length", "bounds_down_min", "bounds_down_max"])
	elif expected.part == "crown" and expected.shape == "box":
		fields.append_array(["down", "half_x", "half_down", "half_z", "bounds_down_min", "bounds_down_max"])
	else:
		return false
	var aligned := actual.duplicate(true)
	for key: String in fields:
		var component: Variant = actual.get(key)
		if not component is float or not is_finite(component) or absf(component - expected[key]) > 1e-9:
			return false
		aligned[key] = expected[key]
	if expected.part == "crown":
		var descriptor: Variant = actual.get("fpv_tree")
		if not descriptor is Array or descriptor.size() != 6:
			return false
		var aligned_descriptor: Array = descriptor.duplicate()
		for index: int in [1, 2, 4]:
			var component: Variant = descriptor[index]
			if not component is float or not is_finite(component) or absf(component - expected.fpv_tree[index]) > 1e-9:
				return false
			aligned_descriptor[index] = expected.fpv_tree[index]
		aligned.fpv_tree = aligned_descriptor
	return var_to_bytes(aligned) == var_to_bytes(expected)


static func _packed_river_trees_are_coherent(proxies: Array) -> bool:
	var packed_trees: Array[Dictionary] = []
	var sites: Array[Dictionary] = []
	for proxy: Dictionary in proxies:
		if not str(proxy.id).begins_with("tree:river_tree:"):
			continue
		packed_trees.append(proxy)
		if proxy.part != "crown":
			continue
		var descriptor: Variant = proxy.get("fpv_tree")
		if not descriptor is Array or descriptor.size() != 6 or \
				proxy.id != "tree:river_tree:%03d:crown" % sites.size():
			return false
		var species := Treeline.DETAIL_ASSETS.find(descriptor[0])
		if species not in [0, 1] or descriptor[3] != 0.0 or descriptor[5] != 0.0:
			return false
		for index: int in [1, 2, 4]:
			if not descriptor[index] is float or not is_finite(descriptor[index]):
				return false
		sites.append({north = descriptor[1], east = descriptor[2],
			height = descriptor[4], species = species})
	if packed_trees.is_empty():
		return true
	var reconstructed := CollisionWorld.with_city_obstacles({proxies = []}, [], [], sites)
	if not reconstructed.ok or packed_trees.size() != reconstructed.world.proxies.size():
		return false
	for index in packed_trees.size():
		if var_to_bytes(packed_trees[index]) != var_to_bytes(reconstructed.world.proxies[index]):
			return false
	return true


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
