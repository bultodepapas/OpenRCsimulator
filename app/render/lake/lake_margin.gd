## LU-22-R2. Render-only clusters. Sample the bank once at build time.
extends RefCounted

const Surface := preload("res://physics/lake_surface.gd")
const FLORA := "res://assets/landscape/pond-plants/bank_flora.glb"
const FISH := "res://assets/landscape/pond-plants/shiner.glb"
const SWIM := "res://render/lake/shiner.gdshader"
const SEED := 220420
const SCHOOL_RADIUS := 1.25


static func _batch(root: Node3D, label: String, mesh: Mesh, transforms: Array[Transform3D],
		data: Array[Color] = [], colors: Array[Color] = []) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = not data.is_empty()
	batch.use_colors = not colors.is_empty()
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
		if batch.use_custom_data:
			batch.set_instance_custom_data(i, data[i])
		if batch.use_colors:
			batch.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 85.0
	node.visibility_range_end_margin = 5.0
	node.extra_cull_margin = 0.07
	root.add_child(node)
	return node


static func _pose(rng: RandomNumberGenerator, ne: Vector2, height: float, scale: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf_range(-PI, PI)).scaled(Vector3.ONE * scale),
			Vector3(ne.y, height, -ne.x))


static func add(root: Node3D, lake: Dictionary, records: Dictionary, pigment: ShaderMaterial, detail: String, fish: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var dense := detail != "medium"
	var flora := (load(FLORA) as PackedScene).instantiate()
	var grass: Array[Transform3D] = []
	var spikes: Array[Transform3D] = []
	var drift: Array[Transform3D] = []
	var distances: Array[Color] = []
	var outline: PackedFloat64Array = lake.shoreline_ne_m
	var level := -float(lake.water_level_down_m)
	# Stagger short groups along segments, never a uniform perimeter fence.
	var segments := mini(outline.size() >> 1, 24)
	# Fill selected bends too, including the south cove by the launch.
	for patch in segments + (ceili(segments / 3.0) if dense else 0):
		var bend := patch >= segments
		var i := 3 * (patch - segments) if bend else patch
		var k := 2 * i
		var j := (k + 2) % outline.size()
		var a := Vector2(outline[k], outline[k+1])
		var b := Vector2(outline[j], outline[j+1])
		var tangent := (b - a).normalized()
		var normal := tangent.orthogonal()
		var center := a.lerp(b, 0.09 if bend else rng.randf_range(0.24, 0.76))
		var probe := center + normal * 0.2
		if Surface.shore_distance_validated(lake, probe.x, probe.y) < 0.0:
			normal = -normal
		for n in (19 if bend else 13 if dense else 7):
			var bloom := n < (4 if bend else 2) and i % 3 != 1
			var along := rng.randf_range(-1.0, 1.0) * (1.0 if bloom else 2.7)
			var inset := rng.randf_range(0.25, 0.95) if bloom else rng.randf_range(-0.77, 0.17)
			var point := center + tangent * along + normal * inset
			# Root placement only needs the centre of the terrain stencil.
			# Read [in_water, in_bank, ... , bed_depth, ground_down] once.
			var sample := Surface._terrain_point_state(lake, point.x, point.y)
			if sample[1] < 0.5:
				continue
			if sample[0] < 0.5 and not bloom:
				grass.append(_pose(rng, point, -sample[6], rng.randf_range(0.58, 1.21)))
			elif sample[0] > 0.5 and sample[5] < (0.12 if bloom else 0.025):
				var pose := _pose(rng, point, -sample[6], rng.randf_range(0.72, 1.16))
				if bloom:
					spikes.append(pose)
				else:
					grass.append(pose)
		for n in (3 if dense else 1):
			var point := center + tangent * rng.randf_range(-1.6, 1.6) + normal * rng.randf_range(0.65, 1.85)
			var distance := Surface.shore_distance_validated(lake, point.x, point.y)
			if distance > 0.45 and distance < 2.0:
				drift.append(_pose(rng, point, level + 0.006, rng.randf_range(0.76, 1.16)))
				distances.append(Color(distance, 0, 0))
	if not grass.is_empty():
		_batch(root, "BankSedge", flora.get_node("Sedge").mesh, grass)
	if not spikes.is_empty():
		_batch(root, "Pickerelweed", flora.get_node("Pickerel").mesh, spikes)
	if not drift.is_empty():
		_batch(root, "DriftLeaves", flora.get_node("Drift").mesh, drift, distances).material_override = pigment
	if dense and not records.flowers.is_empty():
		var crowns: Array[Transform3D] = []
		var depths: Array[Color] = []
		for flower: Dictionary in records.flowers:
			var point := Vector2(flower.north, flower.east)
			crowns.append(_pose(rng, point, level + 0.007, rng.randf_range(0.95, 1.14)))
			depths.append(Color(flower.shore_m, 0, 0))
		_batch(root, "Rosettes", flora.get_node("Rosette").mesh, crowns, depths).material_override = pigment
	flora.free()
	_colonies(root, lake, records, dense)
	if fish:
		_schools(root, lake, records.pads, dense)


static func _colonies(root: Node3D, lake: Dictionary, records: Dictionary, dense: bool) -> void:
	var leaves := root.get_node_or_null("NymphaeaLeaves") as MultiMeshInstance3D
	if leaves == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 1
	var starts: Array[Transform3D] = []
	var distances: Array[Color] = []
	var tints: Array[Color] = []
	# Vary arc and count so adjacent pads do not repeat a straight trio.
	for pad: Dictionary in records.pads:
		var center := Vector2(pad.north, pad.east)
		var count := rng.randi_range(0, 3 if dense else 2)
		var spread := rng.randf_range(1.16, 2.25)
		for i in count:
			var axis := Vector2.from_angle(pad.angle + i * spread)
			var radius := rng.randf_range(0.057, 0.092)
			var point := center + axis * (float(pad.diameter_m)*0.5 + radius + rng.randf_range(0.012, 0.064))
			var shore := Surface.shore_distance_validated(lake, point.x, point.y)
			if shore < 1.0 or shore > 9.0:
				continue
			var behind_flower := false
			for flower: Dictionary in records.flowers:
				if point.distance_to(Vector2(flower.north, flower.east)) < radius + 0.064:
					behind_flower = true
					break
			if behind_flower:
				continue
			starts.append(_pose(rng, point, -float(lake.water_level_down_m) + 0.007, radius))
			distances.append(Color(shore, 0, 0))
			tints.append(Color(1.32, 1.06, 0.86) if rng.randf() < 0.32 else Color(0.97, 1.15, 0.92))
	if not starts.is_empty():
		var young := _batch(root, "YoungPads", leaves.multimesh.mesh, starts, distances, tints)
		young.material_override = leaves.material_override


static func _schools(root: Node3D, lake: Dictionary, pads: Array, dense: bool) -> void:
	var spots: Array[Vector2] = []
	for pad: Dictionary in pads:
		# Signed shore distance is 1-Lipschitz. The bed deepens monotonically.
		# Test the shallowest possible edge of the whole animated envelope.
		var distance := float(pad.shore_m)
		if distance < 3.8 or distance > 5.5 or Surface._bed_depth(lake.bed_profile, distance - SCHOOL_RADIUS) < 0.30:
			continue
		var point := Vector2(pad.north, pad.east)
		if point.distance_to(Vector2(90, 125)) < 2.5:
			continue
		var separate := true
		for spot in spots:
			if point.distance_squared_to(spot) < 144.0:
				separate = false
				break
		if separate:
			spots.append(point)
	if spots.is_empty():
		return
	var source := (load(FISH) as PackedScene).instantiate()
	var material := ShaderMaterial.new()
	material.shader = load(SWIM)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 2
	for i in mini(8, spots.size()):
		var transforms: Array[Transform3D] = []
		var data: Array[Color] = []
		var phase := rng.randf_range(0.0, TAU)
		for j in (8 if dense else 5):
			var scale := rng.randf_range(0.82, 1.22)
			var depth := rng.randf_range(0.13, 0.19)
			transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale), Vector3.DOWN*depth))
			data.append(Color(phase + 0.41 * (j >> 1) + rng.randf_range(-0.05, 0.05) + 0.14 * (j % 2),
					0.66 + 0.25 * (j % 2) + rng.randf_range(-0.08, 0.08), 50 + i * 3, rng.randf() * TAU))
		var school := _batch(root, "Shoal%d" % i, source.get_node("Shiner").mesh, transforms, data)
		school.material_override = material
		school.position = Vector3(spots[i].y, -float(lake.water_level_down_m), -spots[i].x)
		school.custom_aabb = AABB(Vector3(-SCHOOL_RADIUS, -0.26, -SCHOOL_RADIUS), Vector3(SCHOOL_RADIUS*2.0, 0.23, SCHOOL_RADIUS*2.0))
		school.visibility_range_end = 22.0
		school.visibility_range_end_margin = 2.0
	source.free()
