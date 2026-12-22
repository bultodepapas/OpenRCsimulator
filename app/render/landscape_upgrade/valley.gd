## The north face remains the original Club landmark. Wrap a lower, broken
## watershed around the other headings, using the same SRTM samples and light.
## Decorative only. All distances are outside the 1.5 km flat flying area.
extends Node3D

const Ridges := preload("res://render/landscape_upgrade/ridges.gd")
const Detail := preload("res://render/field_detail_preferences.gd")
const SECTORS := 4
const COLUMNS := 48
const ROWS := 36
var _material: ShaderMaterial


static func attach(field: Node, material: ShaderMaterial) -> void:
	var valley := new()
	valley.name = "Valley"
	valley._material = material
	valley.add_to_group(Detail.GROUND_CONSUMERS)
	field.add_child(valley)


func _enter_tree() -> void:
	refresh()


func refresh() -> void:
	var enabled := Detail.ground_detail() == "ultra"
	if enabled == (get_child_count() > 0):
		return
	if not enabled:
		for child in get_children():
			child.free()
		return
	for sector in SECTORS:
		var face := MeshInstance3D.new()
		face.name = "Foothills%d" % sector
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		face.mesh = _sector_mesh(sector)
		face.material_override = _material
		add_child(face)


static func _sector_mesh(sector: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var samples := PackedVector2Array()
	var axes := PackedVector2Array()
	var indices := PackedInt32Array()
	for col in COLUMNS + 1:
		var u := float(sector * COLUMNS + col) / (SECTORS * COLUMNS)
		var azimuth := deg_to_rad(49.0 + 262.0 * u)
		var axis := Vector2(cos(azimuth), sin(azimuth))
		# Let the north range show through at both ends. Bring the east
		# foothills forward, with a low saddle opening onto the south plain.
		var edge := smoothstep(0.0, 0.095, minf(u, 1.0 - u))
		var height := edge * (0.52 + 0.17 * cos(azimuth * 3.0) + 0.075 * sin(azimuth * 7.0))
		var foot := 2550.0 + 580.0 * sin(azimuth * 4.0) + 240.0 * sin(azimuth * 9.0)
		var east := lerpf(Ridges.EAST_MIN, Ridges.EAST_MAX, u)
		for row in ROWS + 1:
			var v := float(row) / ROWS
			var north := lerpf(Ridges.NORTH_MIN, Ridges.NORTH_MAX, v)
			var h := Ridges.height_at(north, east)
			# Fold the front spurs down into a second valley before the main crest.
			var dip := 1.0 - 0.65 * smoothstep(0.22, 0.39, v) * (1.0 - smoothstep(0.39, 0.62, v))
			var radius := lerpf(foot, 9600.0, v)
			vertices.append(Vector3(axis.y * radius, h * height * dip - 1.0, -axis.x * radius))
			samples.append(Vector2(u, v))
			axes.append(axis)
			if col > 0 and row > 0:
				var a := vertices.size() - ROWS - 3
				var b := a + ROWS + 1
				indices.append_array(PackedInt32Array([a, a + 1, b, b, a + 1, b + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = samples
	arrays[Mesh.ARRAY_TEX_UV2] = axes
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
