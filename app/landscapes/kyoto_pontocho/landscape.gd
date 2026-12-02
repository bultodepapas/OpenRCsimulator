extends RefCounted

const ID := "kyoto_pontocho"
const DISPLAY_NAME := "Kyoto · Pontocho (experimental)"
const FIELD_PATH := "res://landscapes/kyoto_pontocho/field.json"
const RUNWAY_FIELD_ID := ID
const DISTRICT_PATH := "res://landscapes/kyoto_pontocho/pontocho.glb"
const BUILDINGS_PATH := "res://landscapes/kyoto_pontocho/buildings.json"
const Field := preload("res://render/field.gd")
const CollisionWorld := preload("res://scenery/collision_world.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const Skyline := preload("res://render/sun/skyline.gd")


static func build(field: Dictionary, lighting: Dictionary = {}) -> Node3D:
	return _finish(Field.build(field, lighting), field)


static func build_staged(field: Dictionary, lighting: Dictionary, checkpoint: Callable) -> Node3D:
	var root := await Field.build_staged(field, lighting, [], checkpoint)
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
	# Load the city only when selected. All its meshes use ordinary lit materials.
	var scene := load(DISTRICT_PATH) as PackedScene
	if scene == null:
		root.free()
		return null
	var district := scene.instantiate() as Node3D
	district.name = "Pontocho"
	root.add_child(district)
	# The converter writes one identity-transform mesh per tile, already in field coordinates.
	for tile: MeshInstance3D in district.find_children("*", "MeshInstance3D", true, false):
		Skyline.capture_source(tile, tile.transform)
	for surface: Dictionary in field.surfaces:
		if surface.id == field.runway:
			root.add_child(_runway_paint(surface))
	return root


## Paint lies on the maintained turf. All dimensions follow the same rectangle as the wheels.
static func _runway_paint(runway: Dictionary) -> MultiMeshInstance3D:
	var length: float = runway.length_east_west
	var width: float = runway.width_north_south
	var strokes: Array[Rect2] = []
	for side: float in [-1.0, 1.0]:
		strokes.append(Rect2(0.0, side * (width * 0.5 - 0.24), length - 1.0, 0.20))
		for stripe in 6:
			strokes.append(Rect2(side * (length * 0.5 - 2.8), (float(stripe) - 2.5) * width / 8.0, 3.6, 0.42))
	var dash_count := floori((length - 20.0) / 10.0)
	for dash in dash_count:
		strokes.append(Rect2((dash - (dash_count - 1) * 0.5) * 10.0, 0.0, 4.0, 0.22))
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("#e3dfc9")
	paint.roughness = 1.0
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
	var base := CollisionSetup.build(field)
	if not base.ok:
		return base
	var buildings: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILDINGS_PATH))
	if not buildings is Array or buildings.is_empty():
		return {ok = false, world = {}, errors = PackedStringArray(["Missing Pontocho building envelopes"])}
	return CollisionWorld.with_buildings(base.world, buildings)
