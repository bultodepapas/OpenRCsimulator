## Kawabata-dori on the east side of the Kamo terrace. World x is geographic north, z east.
extends RefCounted

const CONCRETE := "res://assets/landscape/pilot-station/Concrete034_1K-JPG_Color.jpg"
const CARS := ["res://assets/scenery/population/hatch.glb", "res://assets/scenery/population/sedan.glb"]
# [x, road centre z, carriageway half-width]. The event strip narrows the road
# locally; its western sidewalk joins the pilot's towpath at z=-1.
const ALIGNMENT := [
	[-131.0, -2.6, 4.7], [-113.0, 0.7, 4.65], [-92.0, 5.6, 4.55],
	[-84.0, 5.85, 4.55], [-35.0, 5.85, 4.55], [17.0, 6.15, 4.68],
	[69.0, 6.65, 4.8], [116.0, 6.5, 5.4], [166.0, 7.3, 5.85],
	[207.0, 8.1, 6.0], [258.0, 8.6, 6.0], [310.0, 8.9, 6.1],
	[368.0, 9.2, 6.25], [412.0, 9.7, 6.4], [431.0, 10.0, 6.45],
]
# Openings in the eastern curb for side streets, access lanes and the Sanjo parking area.
const MOUTHS := [[-76.0, -69.5], [-17.5, -12.0], [66.0, 74.5], [159.0, 167.0],
	[189.0, 194.5], [292.0, 300.5], [318.0, 326.5], [408.0, 414.0]]
const CROSSWALKS := [-127.8, 426.5]
const WALK_M := 2.22
const KERB_M := 0.16
const LEVEL := 0.008
# Tall fixtures stand on the curb facing the carriageway, outside the flying area.
const LAMP_X := [-110.0, -62.0, -5.0, 48.0, 99.0, 144.0, 217.0, 266.0, 335.0, 386.0]
const SIGNAL_X := [-121.0, 420.0]
# Parked perpendicular to the aisles in the open lot beside Sanjo Station.
const PARKED := [[349.5, 38.0], [352.3, 38.0], [360.7, 38.0], [366.3, 38.0],
	[369.1, 38.0], [357.9, 47.2], [366.3, 47.2]]


static func _at(x: float, component: int) -> float:
	for i in range(1, ALIGNMENT.size()):
		var a: Array = ALIGNMENT[i - 1]
		var b: Array = ALIGNMENT[i]
		if x <= b[0]:
			return lerpf(a[component], b[component], clampf(inverse_lerp(a[0], b[0], x), 0.0, 1.0))
	return ALIGNMENT.back()[component]


static func _edge(x: float, side: int) -> float:
	return _at(x, 1) + side * _at(x, 2)


static func _in_mouth(x: float) -> bool:
	for gap: Array in MOUTHS:
		if x >= gap[0] and x <= gap[1]:
			return true
	return false


static func attach(field: Node3D) -> Node3D:
	var node := Node3D.new()
	node.name = "KawabataDori"
	var surfaces := {}
	for label: String in ["Road", "Sidewalk", "Kerbs", "Gutters", "WhitePaint", "AmberPaint", "Tactile", "Gratings"]:
		var mesh := SurfaceTool.new()
		mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
		surfaces[label] = mesh
	var stations: Array[float] = []
	for row: Array in ALIGNMENT:
		stations.append(row[0])
	for mouth: Array in MOUTHS:
		stations.append_array(mouth)
	stations.sort()
	for i in stations.size() - 1:
		var x0 := stations[i]
		var x1 := stations[i + 1]
		_quad(surfaces.Road, x0, x1, _edge(x0, -1), _edge(x1, -1), _edge(x0, 1), _edge(x1, 1), LEVEL)
		for side: int in [-1, 1]:
			var c0 := _edge(x0, side)
			var c1 := _edge(x1, side)
			_band(surfaces.Gutters, x0, x1, c0 - side * 0.16, c1 - side * 0.16, 0.32, LEVEL + 0.002)
			if side > 0 and _in_mouth((x0 + x1) * 0.5):
				_quad(surfaces.Road, x0, x1, c0, c1, c0 + WALK_M + 0.4, c1 + WALK_M + 0.4, LEVEL)
				continue
			var outer0 := c0 + side * WALK_M
			var outer1 := c1 + side * WALK_M
			_quad(surfaces.Sidewalk, x0, x1, c0, c1, outer0, outer1, KERB_M)
			_band(surfaces.Kerbs, x0, x1, c0 + side * 0.10, c1 + side * 0.10, 0.20, KERB_M + 0.002)
			_face(surfaces.Kerbs, Vector3(x0, LEVEL, c0), Vector3(x1, LEVEL, c1),
				Vector3(x0, KERB_M, c0), Vector3(x1, KERB_M, c1), Vector3.FORWARD * side)
	_markings(surfaces)
	_street_material(surfaces.Road, node, "Road", "#83807b", 0.56)
	_street_material(surfaces.Sidewalk, node, "Sidewalk", "#d6cfc1", 0.85)
	_street_material(surfaces.Kerbs, node, "Kerbs", "#c6c3b3", 0.72)
	_street_material(surfaces.Gutters, node, "Gutters", "#8b8c80", 0.64)
	_street_material(surfaces.WhitePaint, node, "RoadPaint", "#d6d2be")
	_street_material(surfaces.AmberPaint, node, "CentreMarks", "#d6aa62")
	_street_material(surfaces.Tactile, node, "TactilePavers", "#d9b25e", 0.9)
	_street_material(surfaces.Gratings, node, "StormDrains", "#494d48")
	_furniture(node)
	field.add_child(node)
	return node


static func _markings(s: Dictionary) -> void:
	var start: float = ALIGNMENT[0][0]
	var end: float = ALIGNMENT.back()[0]
	for i in 55:
		var x0 := start + i * 10.0 + 5.0
		var x1 := minf(x0 + 4.0, end)
		if x0 < -115 or x1 > 415:
			continue
		_band(s.WhitePaint, x0, x1, _at(x0, 1), _at(x1, 1), 0.13, LEVEL + 0.008)
		if x0 > 157.0:
			for side: int in [-1, 1]:
				_band(s.WhitePaint, x0, x1, _at(x0, 1) + side * 3.1, _at(x1, 1) + side * 3.1, 0.12, LEVEL + 0.008)
	for line: Array in [[-125.0, -105.0], [402.0, 423.0]]:
		_band(s.AmberPaint, line[0], line[1], _at(line[0], 1), _at(line[1], 1), 0.16, LEVEL + 0.009)
	for x: float in CROSSWALKS:
		var west := _edge(x, -1)
		var east := _edge(x, 1)
		var count := floori((east - west - 0.5) / 0.9)
		for j in count:
			var z := (east + west) * 0.5 + (j - (count - 1) * 0.5) * 0.90
			_band(s.WhitePaint, x - 1.65, x + 1.65, z, z, 0.42, LEVEL + 0.009)
		for side: int in [-1, 1]:
			var z := _edge(x, side) + side * 0.67
			_band(s.Tactile, x - 1.25, x + 1.25, z, z, 0.48, KERB_M + 0.007)
		var stop_x := x + 5.5 if x < 0.0 else x - 5.5
		var edge_side := -1 if x > 0 else 1
		_quad(s.WhitePaint, stop_x - 0.17, stop_x + 0.17, _at(stop_x, 1), _at(stop_x, 1),
			_edge(stop_x, edge_side) - edge_side * 0.4, _edge(stop_x, edge_side) - edge_side * 0.4, LEVEL + 0.009)
	for j in 40:
		var x := start + j * 13.8 + 9.0
		for side: int in [-1, 1]:
			if side > 0 and _in_mouth(x):
				continue
			var z := _edge(x, side) - side * 0.19
			_band(s.Gratings, x - 0.32, x + 0.32, z, z, 0.28, LEVEL + 0.006)
			for k in 5:
				var slot := x - 0.25 + k * 0.12
				_band(s.Gutters, slot, slot + 0.045, z, z, 0.22, LEVEL + 0.008)


static func _quad(s: SurfaceTool, x0: float, x1: float, z0: float, z1: float, w0: float, w1: float, y: float) -> void:
	_face(s, Vector3(x0, y, z0), Vector3(x1, y, z1), Vector3(x0, y, w0), Vector3(x1, y, w1), Vector3.UP)


static func _face(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	var front := (c - a).cross(b - a).dot(normal) > 0.0
	var points := [a, b, c, b, d, c] if front else [a, c, b, b, c, d]
	for p: Vector3 in points:
		s.set_normal(normal)
		s.set_uv(Vector2(p.x, p.z + p.y))
		s.add_vertex(p)


static func _band(s: SurfaceTool, x0: float, x1: float, z0: float, z1: float, w: float, y: float) -> void:
	_quad(s, x0, x1, z0 - w * 0.5, z1 - w * 0.5, z0 + w * 0.5, z1 + w * 0.5, y)


static func _street_material(s: SurfaceTool, root: Node3D, label: String, color: String, tiling := 0.0) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color)
	material.roughness = 1.0
	if tiling > 0.0:
		material.albedo_texture = load(CONCRETE)
		material.uv1_scale = Vector3.ONE * tiling
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var model := MeshInstance3D.new()
	model.name = label
	model.mesh = s.commit()
	model.material_override = material
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(model)


## Scalar definitions in the physical frame are shared with the rendered street furniture.
static func obstacle_boxes() -> Array[Dictionary]:
	var boxes: Array[Dictionary] = []
	for x: float in LAMP_X:
		var z := _edge(x, 1) + 0.65
		boxes.append(_box_data("Lamp", x, z, 0.23, 0.23, 0.0, 5.7))
		boxes.append(_box_data("LampArm", x, z - 0.80, 0.25, 1.82, 5.48, 5.76))
	for x: float in SIGNAL_X:
		var z := _edge(x, -1) - 0.65
		boxes.append(_box_data("Signal", x, z, 0.26, 0.26, 0.0, 5.1))
		boxes.append(_box_data("SignalArm", x, z + 1.1, 0.30, 2.40, 4.66, 5.16))
	for i in PARKED.size():
		var size := _car_size(i)
		boxes.append(_box_data("Parked%d" % i, PARKED[i][0], PARKED[i][1], size[0], size[1], 0.0, size[2]))
	return boxes


static func _box_data(part: String, x: float, z: float, width: float, length: float,
		bottom: float, top: float) -> Dictionary:
	return {id = "kawabata:%s:%d" % [part, roundi(x)], kind = "street", part = part, north = -z, east = x,
		width = width, length = length, height = top - bottom, down = -(top + bottom) * 0.5, heading = 0.0}


static func _car_size(i: int) -> Array:
	return [2.13, 4.30, 1.60] if i % 2 == 0 else [2.20, 4.87, 1.56]


static func _furniture(root: Node3D) -> void:
	var batches := {}
	for x: float in LAMP_X:
		var z := _edge(x, 1) + 0.65
		_place(batches, "Galvanised", Vector3(x, 2.87, z), Vector3(0.135, 5.66, 0.135))
		_place(batches, "Galvanised", Vector3(x, 5.57, z - 0.56), Vector3(0.11, 0.13, 1.15))
		_place(batches, "DarkMetal", Vector3(x, 5.62, z - 1.45), Vector3(0.27, 0.15, 0.76))
		_place(batches, "Lens", Vector3(x, 5.535, z - 1.46), Vector3(0.20, 0.045, 0.58))
	for x: float in SIGNAL_X:
		var z := _edge(x, -1) - 0.65
		_place(batches, "Galvanised", Vector3(x, 2.54, z), Vector3(0.16, 5.08, 0.16))
		_place(batches, "DarkMetal", Vector3(x, 4.95, z + 0.82), Vector3(0.14, 0.14, 1.70))
		_place(batches, "DarkMetal", Vector3(x, 4.90, z + 1.82), Vector3(0.24, 0.46, 0.99))
		var face := 0.136 if x < 0 else -0.136
		for j in 3:
			_place(batches, ["Green", "UnlitAmber", "UnlitRed"][j],
				Vector3(x + face, 4.88, z + 1.51 + j * 0.31), Vector3(0.055, 0.21, 0.21))
	var colors := {Galvanised = "#989c9b", DarkMetal = "#485350", Lens = "#d4d4bd",
		Green = "#4a9885", UnlitAmber = "#695b3c", UnlitRed = "#693e3c"}
	for key: String in batches:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(colors[key])
		material.roughness = 0.76
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh.material = material
		_instances(root, key, mesh, batches[key])
	# Both stock car resources contain one mesh. Preserve its imported frame
	# and draw each parking row's material surfaces in two instanced groups.
	for kind in CARS.size():
		var scene := (load(CARS[kind]) as PackedScene).instantiate() as Node3D
		var body := scene as MeshInstance3D
		if body == null:
			body = scene.find_children("*", "MeshInstance3D", true, false).front() as MeshInstance3D
		var frame := body.transform
		var ancestor := body.get_parent_node_3d()
		while ancestor != null:
			frame = ancestor.transform * frame
			ancestor = ancestor.get_parent_node_3d()
		var parked: Array[Transform3D] = []
		for i in range(kind, PARKED.size(), CARS.size()):
			var basis := Basis(Vector3.UP, PI if i % 3 == 0 else 0.0)
			parked.append(Transform3D(basis, Vector3(PARKED[i][0], 0, PARKED[i][1])) * frame)
		_instances(root, "ParkedCars%d" % kind, body.mesh, parked)
		scene.free()


static func _instances(root: Node3D, label: String, mesh: Mesh, placements: Array) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = placements.size()
	for i in batch.instance_count:
		batch.set_instance_transform(i, placements[i])
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = batch
	root.add_child(node)


static func _place(batches: Dictionary, key: String, at: Vector3, size: Vector3) -> void:
	if not batches.has(key):
		batches[key] = []
	batches[key].append(Transform3D(Basis.from_scale(size), at))
