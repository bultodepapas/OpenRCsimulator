## Static, visual-only coppice and field margins. See tools/scenery/bake_club_margins.py.
extends RefCounted

const PATH := "res://data/scenery/club_margins.json"
const ATLAS := "res://assets/landscape/trees/atlas.png"
const SHADER := preload("res://render/landscape_upgrade/club_margins.gdshader")
const LIMIT := 9000
const SECTORS := 8


static func plants() -> Array:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary and data.get("format") == "openrc-club-margins v1" \
			and data.get("plants") is Array and data.plants.size() <= LIMIT:
		return data.plants
	push_error("Club field margin data missing or incompatible")
	return []


static func build(points: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "ClubMargins"
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("atlas", load(ATLAS))
	var quad := QuadMesh.new()
	quad.material = material
	var groups: Array[Array] = []
	for index in SECTORS:
		groups.append([])
	for plant: Array in points:
		var sector := floori(atan2(plant[1], plant[0]) * (SECTORS / TAU))
		groups[posmod(sector, SECTORS)].append(plant)
	for group in groups:
		if group.is_empty():
			continue
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_custom_data = true
		mesh.mesh = quad
		mesh.instance_count = group.size()
		var bounds := AABB(Vector3(group[0][1], 0.0, -group[0][0]), Vector3.ZERO)
		for index in group.size():
			var plant: Array = group[index]
			var origin := Vector3(plant[1], 0.0, -plant[0])
			bounds = bounds.expand(origin)
			mesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, origin))
			# Keep all values in [0,1] for Compatibility's packed custom data.
			mesh.set_instance_custom_data(index, Color(plant[2] / 16.0, plant[3] / 16.0,
				plant[4] / 255.0, plant[5] / 255.0))
		mesh.custom_aabb = bounds.grow(16.0)
		var batch := MultiMeshInstance3D.new()
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.multimesh = mesh
		root.add_child(batch)
	return root
