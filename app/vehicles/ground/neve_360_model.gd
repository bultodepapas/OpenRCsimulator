## Névé R4. The renderer reads four bogie positions and two independent belt phases.
## All dimensions below match tools/ground/neve360.py, converted to metres.
extends RefCounted

const Lamps := preload("res://vehicles/ground/ground_lamps.gd")
const Frames := preload("res://render/frames.gd")
const VehiclePaint := preload("res://render/vehicle_paint.gd")
const SCENE := "res://assets/vehicles/neve-360/neve_360.glb"
const CORNERS := ["FL", "FR", "RL", "RR"]
const SIDES := ["L", "R"]
const COUNT := 52
const PITCH := 0.014
const RADIUS := PITCH * 12 / TAU
const ROLLER_RADIUS := 0.024
const DATUM := 0.062
const DRIVE := Vector2(0.140, 0.052)
const OFFSET := 0.051
const DROP := 0.028
const ROCKER_SPAN := 0.052
# Keep the walking beams inside the ±0.15 rad sweep of the R4 assembly.
const ROCKER_LIMIT := 0.15
# The spring stops start at -4 and +9 mm. The rig allows another millimetre
# for elastic stop deflection, including droop when a belt unloads.
const MIN_LIFT := -0.005
const MAX_LIFT := 0.010


static func build(skin := "") -> Dictionary:
	var packed := load(SCENE) as PackedScene
	if packed == null:
		return {"ok": false, "error": "Névé chassis unavailable"}
	var root := packed.instantiate() as Node3D
	var nodes := {}
	var rest := {}
	for child in root.get_children():
		if child is MeshInstance3D and child.mesh != null:
			nodes[str(child.name)] = child
			rest[str(child.name)] = child.position
	var required := ["Body", "Frame", "Bumper_F", "Bumper_R", "Shoe"]
	for side: String in SIDES:
		for prefix: String in ["Sprocket_", "Idler_", "Tensioner_"]:
			required.append(prefix + side)
		for station: String in [side + "_front", side + "_rear"]:
			required.append_array(["Arm_" + station, "Rocker_" + station,
				"Roller_" + station + "_A", "Roller_" + station + "_B"])
	for binding: String in required:
		if not nodes.has(binding):
			root.free()
			return {"ok": false, "error": "Missing Névé binding " + binding}
	# All shells use the same datum. Keep the Body node for damage, grime and removal.
	var shell_path := VehiclePaint.body_scene("neve-360", skin)
	if not shell_path.is_empty():
		var scene := load(shell_path) as PackedScene
		var shell := scene.instantiate() if scene != null else null
		var body := shell.get_node_or_null("Body") as MeshInstance3D if shell != null else null
		if body == null or body.mesh == null or not body.transform.is_equal_approx(nodes.Body.transform):
			if shell != null: shell.free()
			root.free()
			return {"ok": false, "error": "Missing or misaligned Névé Body in " + shell_path}
		nodes.Body.mesh = body.mesh
		shell.free()
	var paint := VehiclePaint.apply(root, "neve-360", skin)
	if not paint.ok:
		root.free()
		return {"ok": false, "error": paint.error}
	var lamps := _lights(nodes, not shell_path.is_empty())
	if lamps.is_empty():
		root.free()
		return {"ok": false, "error": "Missing Névé lamp surfaces"}
	if skin == "khepri":
		_fit_eye_rings(nodes.Body, lamps.head)
	var contacts := PackedVector3Array()
	var shoe_poses := {}
	var running_gear: Array[GeometryInstance3D] = []
	for corner: String in CORNERS:
		var station := corner.right(1) + ("_front" if corner.begins_with("F") else "_rear")
		# Dust and spray originate at the measured station between the two axles.
		nodes[corner + "_WheelMesh"] = nodes["Rocker_" + station]
		for suffix: String in ["_A", "_B"]:
			running_gear.append(nodes["Roller_" + station + suffix])
		var contact: Vector3 = rest["Rocker_" + station]
		contact.y = -DATUM
		contacts.append(contact)
	for side: String in SIDES:
		var poses: Array[Transform3D] = []
		poses.resize(COUNT)
		shoe_poses[side] = poses
		var belt := MultiMeshInstance3D.new()
		belt.name = "Belt_" + side
		belt.multimesh = MultiMesh.new()
		belt.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		belt.multimesh.mesh = nodes.Shoe.mesh
		belt.multimesh.instance_count = COUNT
		root.add_child(belt)
		nodes[str(belt.name)] = belt
		running_gear.append(belt)
		running_gear.append(nodes["Sprocket_" + side])
		running_gear.append(nodes["Idler_" + side])
	var belt_width: float = nodes.Shoe.get_aabb().size.x
	nodes.Shoe.free()
	nodes.erase("Shoe")
	var visual := {"ok": true, "root": root, "nodes": nodes, "rest": rest,
		"skin": paint.get("skin", ""), "bumper_lamps": lamps,
		"running_gear": running_gear, "contact_radius_m": DATUM - DROP,
		"belt_width_m": belt_width, "rocker_span_m": ROCKER_SPAN,
		"belt_speed_mps": PackedFloat64Array([0.0, 0.0]),
		"track_contacts": contacts, "shoe_poses": shoe_poses, "travel_outside_art": false}
	var parked := PackedFloat64Array()
	parked.resize(31)
	_pose_side(visual, parked, 0)
	_pose_side(visual, parked, 1)
	return visual


## Home builds its bench, framing and projected shadow from MeshInstance3D
## surfaces. Freeze the parked links into a single surface for that view.
static func park_tracks(visual: Dictionary) -> void:
	var surface := SurfaceTool.new()
	var shoe: Mesh = visual.nodes.Belt_L.multimesh.mesh
	visual.erase("running_gear")
	for side: String in SIDES:
		for pose: Transform3D in visual.shoe_poses[side]:
			surface.append_from(shoe, 0, pose)
		var belt: MultiMeshInstance3D = visual.nodes["Belt_" + side]
		visual.nodes.erase("Belt_" + side)
		belt.free()
	surface.set_material(shoe.surface_get_material(0))
	var parked := MeshInstance3D.new()
	parked.name = "Tracks"
	parked.mesh = surface.commit()
	visual.root.add_child(parked)
	var bottom := parked.get_aabb().position.y
	for i in visual.track_contacts.size():
		var contact: Vector3 = visual.track_contacts[i]
		contact.y = bottom
		visual.track_contacts[i] = contact


static func _lights(nodes: Dictionary, replacement: bool) -> Dictionary:
	var tints := {"head": Color(0.84, 0.95, 1.0), "tail": Lamps.STOP_RED, "backup": Color(0.91, 0.94, 1.0)}
	# The roof bar leaves with the cab. The rear lenses stay on the bumper.
	var pods := {"front_mount": nodes.Body, "front": Vector3(0, 0.213, -0.142), "rear": Vector3(0, 0.039, 0.163)}
	for part: MeshInstance3D in [nodes.Body, nodes.Bumper_R]:
		for i in part.mesh.get_surface_count():
			var surface := part.mesh.surface_get_material(i)
			var key := surface.resource_name.trim_prefix("Neve_Light_").to_lower()
			if not tints.has(key):
				continue
			if replacement and key == "head":
				# Use the forward lenses for the beam. The Páramo roof spots
				# share the circuit but sit further back on the shell.
				var points: PackedVector3Array = part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
				var front := points[0].z
				for point in points:
					front = minf(front, point.z)
				var lower := INF
				var upper := -INF
				for point in points:
					if point.z <= front + 0.003:
						lower = minf(lower, point.y)
						upper = maxf(upper, point.y)
				pods.front = Vector3(0, (lower + upper) * 0.5, front - 0.001)
			var lens := StandardMaterial3D.new()
			lens.emission = tints[key]
			lens.albedo_color = lens.emission.darkened(0.54)
			lens.emission_enabled = true
			lens.emission_energy_multiplier = 0.0
			lens.roughness = 0.2
			part.set_surface_override_material(i, lens)
			pods[key] = lens
	return pods if pods.has_all(tints.keys()) else {}


## The recessed seven-LED clusters are too small to read from the pilot station.
## Use their existing circuit for two thin running lights around the black bezels.
static func _fit_eye_rings(body: MeshInstance3D, lens: Material) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.016
	ring.outer_radius = 0.019
	ring.rings = 32
	ring.ring_segments = 6
	ring.material = lens
	for side in [-1.0, 1.0]:
		var light := MeshInstance3D.new()
		light.name = "EyeRingL" if side < 0.0 else "EyeRingR"
		light.mesh = ring
		light.rotation.x = PI / 2.0
		light.position = Vector3(side * 0.061, 0.149, -0.1785)
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(light)


static func draw(visual: Dictionary, state: PackedFloat64Array, cg_height_m: float,
		road := Callable(), drawn_pose := Transform3D.IDENTITY, contacts := PackedByteArray()) -> bool:
	if state.size() != 31 or not visual.get("ok", false) or not is_finite(cg_height_m):
		return false
	for value in state:
		if not is_finite(value):
			return false
	if road.is_valid():
		visual.root.transform = drawn_pose
	else:
		var rotation := Frames.quat_to_render(state.slice(6, 10))
		var position := Frames.ned_to_render([state[0], state[1], state[2]])
		visual.root.transform = Frames.root_transform(rotation, position, Vector3.UP * cg_height_m)
	visual.travel_outside_art = false
	_pose_side(visual, state, 0, road, contacts)
	_pose_side(visual, state, 1, road, contacts)
	return true


## Sample at the two shoe footprints. Resolve their chord in the interpolated
## chassis frame so an aligned hill produces zero rotation relative to the cab.
static func _rocker_angle(road: Callable, pose: Transform3D, pivot: Vector3) -> float:
	var centre := pose * (pivot - Vector3.UP * (DATUM - DROP))
	var chord := -pose.basis.z * ROCKER_SPAN
	var rear := centre - chord * 0.5
	var front := centre + chord * 0.5
	var a: Dictionary = road.call(-rear.z, rear.x)
	var b: Dictionary = road.call(-front.z, front.x)
	chord.y = float(b.get("height_m", NAN)) - float(a.get("height_m", NAN))
	if not is_finite(chord.y):
		return 0.0
	var angle := atan2(chord.dot(pose.basis.y), -chord.dot(pose.basis.z))
	return clampf(angle, -ROCKER_LIMIT, ROCKER_LIMIT)


static func _pose_side(visual: Dictionary, state: PackedFloat64Array, index: int,
		road := Callable(), contacts := PackedByteArray()) -> void:
	var side: String = SIDES[index]
	var nodes: Dictionary = visual.nodes
	var rest: Dictionary = visual.rest
	var phase := state[25 + index]
	var advance := phase * RADIUS
	visual.belt_speed_mps[index] = state[21 + index] * RADIUS
	var sprocket: Node3D = nodes["Sprocket_" + side]
	sprocket.basis = Basis(Vector3.RIGHT, -fmod(phase, TAU))
	var rollers := PackedVector2Array()
	# The measured lift controls the fulcrum. Only the visual rocker angle
	# follows the local terrain. An unsupported station returns to neutral.
	for corner: int in [index + 2, index]:
		var station := side + ("_rear" if corner >= 2 else "_front")
		var lift := clampf(state[13 + corner], MIN_LIFT, MAX_LIFT)
		if lift != state[13 + corner]:
			visual.travel_outside_art = true
		var drop := DROP - lift
		var offset := sqrt(OFFSET * OFFSET + DROP * DROP - drop * drop)
		var delta := Vector3(0, lift, offset - OFFSET)
		nodes["Arm_" + station].basis = Basis(Vector3.RIGHT, atan2(drop, offset) - atan2(DROP, OFFSET))
		var fulcrum: Vector3 = rest["Rocker_" + station]
		var pivot := fulcrum + delta
		var angle := 0.0
		if contacts.size() == 4 and contacts[corner] != 0 and road.is_valid():
			angle = _rocker_angle(road, visual.root.transform, pivot)
		var rocker := Basis(Vector3.RIGHT, angle)
		nodes["Rocker_" + station].transform = Transform3D(rocker, pivot)
		for suffix: String in ["_A", "_B"]:
			var key := "Roller_" + station + suffix
			var origin: Vector3 = rest[key]
			var center := pivot + rocker * (origin - fulcrum)
			var rotation := Basis(Vector3.RIGHT, -fmod((advance - (center.z - origin.z)) / ROLLER_RADIUS, TAU))
			nodes[key].transform = Transform3D(rotation, center)
			rollers.append(Vector2(-center.z, center.y + DATUM))
	var idler: Node3D = nodes["Idler_" + side]
	var neutral: Vector3 = rest["Idler_" + side]
	var hull := _belt_hull(rollers, neutral.z)
	var shift := -hull[0].x - neutral.z
	idler.position = neutral + Vector3.BACK * shift
	idler.basis = Basis(Vector3.RIGHT, -fmod((advance + shift) / RADIUS, TAU))
	nodes["Tensioner_" + side].position = rest["Tensioner_" + side] + Vector3.BACK * shift
	var poses: Array[Transform3D] = visual.shoe_poses[side]
	_place_shoes(poses, sprocket.position.x, hull, advance)
	var belt: MultiMesh = nodes["Belt_" + side].multimesh
	for i in COUNT:
		belt.set_instance_transform(i, poses[i])


## Equal pitch radii let us use the lower convex hull of the roller centres.
## All arcs together make one turn. Moving the idler changes both straight runs.
static func _belt_hull(rollers: PackedVector2Array, rear: float) -> PackedVector2Array:
	var hull := PackedVector2Array()
	rollers.append(DRIVE)
	for iteration in 4:
		hull.clear()
		hull.append(Vector2(-rear, DRIVE.y))
		for point in rollers:
			while hull.size() > 1 and (hull[-1] - hull[-2]).cross(point - hull[-1]) <= 0.0:
				hull.resize(hull.size() - 1)
			hull.append(point)
		var length := rear + DRIVE.x + TAU * RADIUS
		for i in range(1, hull.size()):
			length += hull[i - 1].distance_to(hull[i])
		rear += 0.5 * (COUNT * PITCH - length)
	return hull


## Start at the first shoe past the top tangent and walk the loop once.
## The instance index follows the physical shoe through reverse and wrap.
static func _place_shoes(poses: Array[Transform3D], x: float, hull: PackedVector2Array, advance: float) -> void:
	var distance := fposmod(advance, COUNT * PITCH)
	var first := ceili(distance / PITCH)
	var along := first * PITCH - distance
	var placed := 0
	var angle := PI * 0.5
	var start := DRIVE + Vector2(0, RADIUS)
	var tangent := Vector2.LEFT
	var span := DRIVE.x - hull[0].x
	for i in hull.size():
		while along < span and placed < COUNT:
			var p := start + tangent * along
			var pose := Transform3D(Basis(Vector3.RIGHT, angle - PI * 0.5), Vector3(x, p.y - DATUM, -p.x))
			poses[(first + placed) % COUNT] = pose
			placed += 1
			along += PITCH
		along -= span
		var last := i == hull.size() - 1
		var edge := Vector2.ZERO if last else hull[i + 1] - hull[i]
		var end := 2.5 * PI if last else edge.angle() + 1.5 * PI
		var arc := (end - angle) * RADIUS
		while (along < arc or last) and placed < COUNT:
			var a := angle + along / RADIUS
			var p := hull[i] + Vector2.from_angle(a) * RADIUS
			var pose := Transform3D(Basis(Vector3.RIGHT, a - PI * 0.5), Vector3(x, p.y - DATUM, -p.x))
			poses[(first + placed) % COUNT] = pose
			placed += 1
			along += PITCH
		along -= arc
		angle = end
		start = hull[i] + Vector2.from_angle(angle) * RADIUS
		tangent = edge.normalized()
		span = edge.length()
