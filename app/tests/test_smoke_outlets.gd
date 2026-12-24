## SM-28. Where the smoke leaves every airplane, measured against the model that the game builds: each outlet sits just
## outside a surface, the wingtip pair mirrors at the trailing edge, nothing stands in the first metre of its jet, and
## an electric airplane has an outlet near a motor.
## Run: godot --headless --path app --script res://tests/test_smoke_outlets.gd [-- --aircraft=<id>]
extends SceneTree

const Airplane := preload("res://render/airplane.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Customization := preload("res://render/aircraft_customization.gd")
## The Big Gasser's estimated exhaust hangs 24 mm under its cowl, and a turbine's pipe is 39 mm from its own wall.
const NEAR_SURFACE_M := 0.045
const JET_M := 1.0

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	for argument: String in OS.get_cmdline_user_args():
		only = argument.trim_prefix("--aircraft=")
	var seen := {}
	for id: String in Catalog.airplane_flyable_ids():
		var family := Catalog.visual_family(id)
		if (only.is_empty() or id == only) and not seen.has(family):
			seen[family] = true
			_measure(id)
	_check("an airplane was measured", not seen.is_empty(), only)
	print("Smoke outlets: %d airplanes, %d checks, %d failed" % [seen.size(), _checks, _failures])
	quit(1 if _failures else 0)


func _measure(id: String) -> void:
	var airplane: Dictionary = Airplane.build(id)
	_check(id + " builds", not airplane.is_empty())
	if airplane.is_empty():
		return
	root.add_child(airplane.root)
	var to_model: Transform3D = airplane.root.global_transform.affine_inverse()
	var faces := PackedVector3Array()
	var motors: Array[Vector3] = []
	for mesh: MeshInstance3D in airplane.root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var place := to_model * mesh.global_transform
		if str(airplane.root.get_path_to(mesh)).to_lower().contains("prop"):
			motors.append(place.origin)
		else:
			faces.append_array(place * mesh.mesh.get_faces())
	var half_span := 0.0
	for corner in faces:
		half_span = maxf(half_span, absf(corner.x))
	var trailing_edge := -INF
	for corner in faces:
		if absf(corner.x) > half_span * 0.975:
			trailing_edge = maxf(trailing_edge, corner.z)

	var outlets: Dictionary = Customization.smoke_transforms(airplane)
	var tips := {}
	var motor_outlets := 0
	for slot: Dictionary in airplane.customization_bindings.smoke_slots:
		var label := "%s %s" % [id, slot.id]
		_check(label + " resolves", outlets.has(slot.id))
		if not outlets.has(slot.id):
			continue
		var outlet: Transform3D = to_model * outlets[slot.id]
		var jet := -outlet.basis.z.normalized()
		var gap := _distance(outlet.origin, faces)
		_check(label + " is at the airplane's surface", gap <= NEAR_SURFACE_M, "%.1f mm away" % (gap * 1000.0))
		_check(label + " blows aft", jet.z > 0.4, jet)
		match slot.role:
			"wing_tip_left", "wing_tip_right":
				tips[slot.role] = outlet.origin
				_check(label + " is at the trailing edge", absf(outlet.origin.z - trailing_edge) < 0.02,
					"%.3f, edge %.3f" % [outlet.origin.z, trailing_edge])
				_check(label + " is at the tip", absf(outlet.origin.x) > half_span * 0.97, outlet.origin)
			"motor":
				motor_outlets += 1
				_check(label + " is near a motor", motors.any(func(at: Vector3) -> bool: return at.distance_to(outlet.origin) < 0.5))
		# The Stik's own silencer blows along its wing, and a stack's anchor lies inside its pipe.
		if slot.role != "exhaust":
			_check(label + " has a free jet", _is_free(outlet.origin, jet, faces))
	_check(id + " has both tips, mirrored", tips.size() == 2
		and (tips.wing_tip_left * Vector3(-1, 1, 1)).distance_to(tips.wing_tip_right) < 0.001, tips)
	if airplane.physical_propulsion_kind == "electric_prop":
		_check(id + " is electric and smokes near the motor", motor_outlets > 0)
	airplane.root.free()


func _distance(point: Vector3, faces: PackedVector3Array) -> float:
	var best := INF
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var low := a.min(b).min(c)
		var high := a.max(b).max(c)
		if point.distance_to(point.clamp(low, high)) >= best:
			continue
		var normal := (b - a).cross(c - a)
		if normal.length_squared() > 1e-20:
			var foot := point - normal * (normal.dot(point - a) / normal.length_squared())
			if (b - a).cross(foot - a).dot(normal) >= 0.0 and (c - b).cross(foot - b).dot(normal) >= 0.0 \
					and (a - c).cross(foot - c).dot(normal) >= 0.0:
				best = minf(best, point.distance_to(foot))
				continue
		for edge: Array in [[a, b], [b, c], [c, a]]:
			best = minf(best, point.distance_to(Geometry3D.get_closest_point_to_segment(point, edge[0], edge[1])))
	return best


func _is_free(from: Vector3, jet: Vector3, faces: PackedVector3Array) -> bool:
	var start := from + jet * 0.005
	var end := from + jet * JET_M
	var low := start.min(end)
	var high := start.max(end)
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var outside := a.min(b).min(c) - high
		var beyond := low - a.max(b).max(c)
		if maxf(maxf(outside.x, outside.y), maxf(outside.z, maxf(beyond.x, maxf(beyond.y, beyond.z)))) > 0.0:
			continue
		if Geometry3D.segment_intersects_triangle(start, end, a, b, c) != null:
			return false
	return true


func _check(label: String, ok: bool, detail: Variant = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)
