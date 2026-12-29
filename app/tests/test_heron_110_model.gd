## FLP-02. Check the imported blockout in metres against independent assembly targets.
extends SceneTree

const Heron := preload("res://aircraft/heron_110_model.gd")
const Geometry := preload("res://aircraft/heron_110_geometry.gd")
var _failures := 0


func _check(ok: bool, message: String) -> void:
	if not ok:
		print("FAIL ", message)
		_failures += 1


## Test actual trailing edges. A reversed mesh relative to its pivot would
## still pass an assertion on the angle of the transform alone.
func _check_edge(hinge: MeshInstance3D, direction: Vector3) -> void:
	var aft := Vector3.ZERO
	for point: Vector3 in hinge.mesh.get_faces():
		if point.z > aft.z:
			aft = point
	var movement := hinge.basis * aft - aft
	_check(movement.dot(direction) > 0.01, str(hinge.name) + " trailing edge")


func _initialize() -> void:
	_check(Heron.build(0.0).is_empty(), "reject zero installed diameter")
	var model := Heron.build()
	if model.is_empty():
		print("FAIL Heron model or pivot missing")
		quit(1)
		return
	var plane: Node3D = model.root
	_check(plane.name == "airplane" and plane.transform == Transform3D.IDENTITY, "root at LE")
	var prop: Node3D = model.propeller
	_check(prop.position.distance_to(Vector3(0, -0.13, -0.435)) < 0.001, "prop hub")
	var extent := AABB()
	for node: MeshInstance3D in plane.find_children("*", "MeshInstance3D", false, false):
		extent = extent.merge(node.transform * node.get_aabb())
	_check(extent.size.distance_to(Vector3(2.794, 0.810, 2.0857)) < 0.002, "overall dimensions")
	for side in [-1.0, 1.0]:
		var label := "left" if side < 0 else "right"
		var hull := plane.get_node("float_" + label) as MeshInstance3D
		var vertices := hull.mesh.get_faces()
		var volume := 0.0
		for i in range(0, vertices.size(), 3):
			volume += vertices[i].dot(vertices[i+1].cross(vertices[i+2])) / 6.0
		_check(absf(absf(volume) - 0.010859) < 0.00005, label + " float volume")
		for station: Array in Geometry.FLOAT_SECTIONS:
			var keel := Vector3(0.30 * side, -station[2], -station[0])
			var chine := keel + Vector3(station[1], station[1] * 0.3, 0)
			var has_keel := false
			var has_chine := false
			for point: Vector3 in vertices:
				has_keel = has_keel or point.distance_to(keel) < 0.001
				has_chine = has_chine or point.distance_to(chine) < 0.001
			_check(has_keel and has_chine, label + " float station " + str(station[0]))
	Heron.set_surfaces(model, {aileron_left=-10, aileron_right=10, elevator=15, rudder=30})
	Heron.set_flaps(model, 20)
	for key: String in ["rudder", "water_rudder_left", "water_rudder_right"]:
		_check(absf(model.hinges[key].rotation_degrees.y - 30.0) < 0.01, key + " right")
		_check_edge(model.hinges[key], Vector3.RIGHT)
	for key: String in ["flap_left", "flap_right"]:
		_check(absf(model.hinges[key].rotation_degrees.x - 20.0) < 0.01, key + " down")
		_check_edge(model.hinges[key], Vector3.DOWN)
	_check_edge(model.hinges.aileron_left, Vector3.DOWN)
	_check_edge(model.hinges.aileron_right, Vector3.UP)
	_check_edge(model.hinges.elevator, Vector3.UP)
	_check(model.hinges.aileron_left.rotation.x > 0 and model.hinges.aileron_right.rotation.x < 0
			and model.hinges.elevator.rotation.x < 0, "control polarity")
	plane.free()
	print("Heron blockout failures: ", _failures)
	quit(int(_failures > 0))

