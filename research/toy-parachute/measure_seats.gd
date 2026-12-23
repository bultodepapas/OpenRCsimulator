## TPD-16a/b. Measures the belly of every airplane where the toy pod sits, on the drawn model itself.
## Rays from below find the lowest surface over the pod's footprint; the wheels give the ground line. Units: model metres,
## +Z aft, +Y up, as in toy_parachute_mount.gd.
## Run: godot --headless --path app --script ../research/toy-parachute/measure_seats.gd [-- --only=<aircraft id> --map --try=<aft>,<pod size>]
extends SceneTree

const Mount := preload("res://accessories/parachute/toy_parachute_mount.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Builder := preload("res://render/airplane.gd")
const HALF_LENGTH := 0.1075
const HALF_WIDTH := 0.054
const HALF_HEIGHT := 0.035
const GROUND_GAP := 0.030

var _skip := RegEx.create_from_string("(?i)prop|blur|disc|shadow|light|glow|pilot_view|smoke")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	var map := false
	var attempt := PackedFloat64Array()
	for argument: String in OS.get_cmdline_user_args():
		only = argument.trim_prefix("--only=") if argument.begins_with("--only=") else only
		map = map or argument == "--map"
		attempt = argument.trim_prefix("--try=").split_floats(",") if argument.begins_with("--try=") else attempt
	for entry: Dictionary in Catalog.flyable_entries():
		var id := str(entry.id)
		if Catalog.is_rotorcraft(id) or (not only.is_empty() and not only in id):
			continue
		_measure(id, map, attempt)
	print("Toy seats: measured")
	quit()


func _measure(id: String, map: bool, attempt: PackedFloat64Array) -> void:
	var built: Dictionary = Builder.build(id)
	var plane: Node3D = built.root
	root.add_child(plane)
	var faces := PackedVector3Array()
	var parts := {}
	_collect(plane, Transform3D.IDENTITY, faces, parts)
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(faces)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.entry(id).data))
	var visual: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/aircraft_models/%s.json" % Catalog.visual_family(id)))
	var le := 0.0
	var thrust := 0.0
	if visual is Dictionary and visual.get("datum") is Dictionary:
		le = visual.datum.get("model_z_le", 0.0)
		thrust = visual.datum.get("model_y_thrust", 0.0)
	var wheels := []
	for contact: Dictionary in data.get("landing_gear", {}).get("contacts", []):
		wheels.append(contact.position.value)
	print("\n%s  le %.4f thrust %.4f  faces %d  wheels %s" % [id, le, thrust, faces.size() / 3, wheels])
	var fit := Mount.resolve(id)
	if not fit.is_empty():
		print("  seat   ", _line(mesh, fit.mount_aft, fit.pod_scale, le, thrust, wheels, fit.mount_up))
		_fit(mesh, parts, fit.mount_aft, fit.pod_scale, fit.mount_up)
	if attempt.size() == 2:
		print("  try    ", _line(mesh, attempt[0], attempt[1], le, thrust, wheels, NAN))
		_fit(mesh, parts, attempt[0], attempt[1], NAN)
	if map or fit.is_empty():
		var z := -0.60
		while z <= 1.00:
			var line := _line(mesh, z, 1.0, le, thrust, wheels, NAN)
			if not line.is_empty():
				print("  z %+.3f " % z, line)
			z += 0.02
	plane.free()


func _collect(node: Node, at: Transform3D, faces: PackedVector3Array, parts: Dictionary) -> void:
	var here := at
	if node is Node3D:
		if not node.visible or _skip.search(node.name) != null:
			return
		here = at * node.transform if node.get_parent() != root else node.transform
	if node is MeshInstance3D and node.mesh != null:
		var own: PackedVector3Array = here * node.mesh.get_faces()
		faces.append_array(own)
		parts["%s#%d" % [node.name, parts.size()]] = own
	for child in node.get_children():
		_collect(child, here, faces, parts)


# The skin at the front and rear edge of the pod roof, and every part that reaches into the closed pod or its doors' way.
func _fit(mesh: TriangleMesh, parts: Dictionary, z: float, size: float, up: float) -> void:
	var edges := []
	for end: float in [-1.0, 1.0]:
		var lowest := INF
		for x: float in [0.0, -0.02, 0.02]:
			var hit: Dictionary = mesh.intersect_ray(Vector3(x * size, -3.0, z + end * HALF_LENGTH * size), Vector3.UP)
			lowest = minf(lowest, hit.position.y) if not hit.is_empty() else lowest
		edges.append(lowest)
	var top := up + HALF_HEIGHT * size if is_finite(up) else minf(edges[0], edges[1])
	print("         roof %+.4f  skin above it: front %+.4f, rear %+.4f" % [top, edges[0] - top, edges[1] - top])
	var half := Vector3(0.055, HALF_HEIGHT - 0.005, HALF_LENGTH) * size # the top centimetre belongs to the skin
	var box := AABB(Vector3(0, top - HALF_HEIGHT * size - 0.005 * size, z) - half, half * 2.0)
	for title: String in parts:
		var own: PackedVector3Array = parts[title]
		var hits := 0
		for i in range(0, own.size(), 3):
			hits += int(box.intersects(AABB(own[i], Vector3.ZERO).expand(own[i + 1]).expand(own[i + 2])))
		if hits:
			print("         reaches in: %s (%d faces)" % [title, hits])


# Lowest skin over the footprint, its spread along the centreline and across, and the closed pod's gap to the ground line.
func _line(mesh: TriangleMesh, z: float, size: float, le: float, thrust: float, wheels: Array, up: float) -> String:
	var centre := PackedFloat64Array()
	var side := PackedFloat64Array()
	for i in 9:
		var at := z + (i / 4.0 - 1.0) * HALF_LENGTH * size
		for x: float in [0.0, -0.02 * size, 0.02 * size, -HALF_WIDTH * size, HALF_WIDTH * size]:
			var hit: Dictionary = mesh.intersect_ray(Vector3(x, -3.0, at), Vector3.UP)
			if hit.is_empty():
				if x == 0.0:
					return ""
				continue
			(centre if absf(x) < 0.03 * size else side).append(hit.position.y)
	var a := Array(centre)
	var low: float = a.min()
	var top := up if is_finite(up) else low - HALF_HEIGHT * size
	var gap := INF
	if wheels.size() >= 3:
		var main: Array = wheels[0]
		var third: Array = wheels[2]
		var slope: float = (third[2] - main[2]) / (third[0] - main[0])
		for end: float in [-HALF_LENGTH, HALF_LENGTH]:
			gap = minf(gap, top - HALF_HEIGHT * size - (thrust + main[2] + slope * (z + end * size - le - main[0])))
	var text := "skin low %+.4f spread %.4f" % [low, float(a.max()) - low]
	if not side.is_empty():
		text += "  sides %+.4f…%+.4f" % [Array(side).min(), Array(side).max()]
	if is_finite(up):
		text += "  pod top %+.4f (skin above it by %+.4f)" % [up + HALF_HEIGHT * size, low - up - HALF_HEIGHT * size]
	return text + "  ground gap %.3f%s" % [gap, "" if gap > GROUND_GAP else " TOO LOW"]
