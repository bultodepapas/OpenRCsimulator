# Every airplane must draw its propeller turning the way its physics turns it, leading edge first, and push the
# airplane forward. The blade shape is read from the drawn triangles, so a mirrored model fails here too.
extends SceneTree

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")
const Heron := preload("res://aircraft/heron_110_model.gd")
const PropellerBlur := preload("res://render/propeller_blur.gd")

const RINGS := 40
const FORWARD := Vector3(0.0, 0.0, -1.0) # model frame: nose -Z

var checks := 0
var failures := 0


func _check(label: String, passed: bool, detail := "") -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var drawn := 0
	for id: String in Catalog.airplane_flyable_ids():
		var airplane: Dictionary = AirplaneBuilder.build(id)
		_check(id + " builds", not airplane.is_empty())
		if airplane.is_empty():
			continue
		root.add_child(airplane.root)
		if airplane.get("has_propeller", true):
			drawn += 1
			var rotors: Array = airplane.get("visual_propellers", [airplane.propeller])
			_check_airplane(id, airplane, rotors, _data_sense(str(Catalog.entry(id).data)))
		airplane.root.free()
	_check("the fleet has its propeller airplanes", drawn >= 20, str(drawn))
	for electric: bool in [false, true]:
		var label := "heron-110 " + ("electric" if electric else "gasoline")
		var heron: Dictionary = Heron.build(Heron.AUTHORED_DIAMETER_M, electric)
		root.add_child(heron.root)
		heron.propeller = PropellerBlur.shaft_pivot(heron.propeller)
		_check_airplane(label, heron, [heron.propeller], 1.0)
		heron.root.free()
	print("propeller direction: %d checks, %d failures, %d catalog airplanes" % [checks, failures, drawn])
	quit(1 if failures else 0)


## +1 clockwise seen from behind. The flight law has no other direction (Propulsion.loads), and electric files, which
## carry no `rotation` entry, fly that same law.
func _data_sense(path: String) -> float:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var rotation := str(data.propulsion.get("propeller", {}).get("rotation", "clockwise_from_rear"))
	return 1.0 if rotation == "clockwise_from_rear" else -1.0


func _check_airplane(id: String, airplane: Dictionary, rotors: Array, sense: float) -> void:
	var top: Node3D = airplane.root
	# Advance the shaft the way every flight view does, then read which way each drawn rotor really turned.
	var before: Array[Basis] = []
	airplane.propeller.rotation.z = 0.0
	for rotor: Node3D in rotors:
		before.append(PropellerBlur.relative(top, rotor).basis.orthonormalized())
	airplane.propeller.rotation.z = 0.2 * float(airplane.get("propeller_spin_sign", 1.0))
	for i in rotors.size():
		var name := "%s rotor %d" % [id, i]
		var turned := PropellerBlur.relative(top, rotors[i]).basis.orthonormalized() * before[i].transposed()
		var q := turned.get_rotation_quaternion()
		var axis := Vector3(q.x, q.y, q.z) / sin(0.1)
		if q.w < 0.0:
			axis = -axis
		_check(name + " turns with the shaft about its thrust line", absf(axis.length() - 1.0) < 1e-3 and absf(axis.dot(FORWARD)) > 0.97, str(axis))
		_check(name + " turns as the flight model does", signf(axis.dot(FORWARD)) == sense, "about nose %+.3f, data %+.0f" % [axis.dot(FORWARD), sense])
		var blade := blade_shape(rotors[i], top, axis)
		_check(name + " has blades", blade.area > 0.0)
		_check(name + " blades push the airplane forward", blade.pitch > 0.1, "pitch %.3f" % blade.pitch)
		_check(name + " blades do not lead with the sharp edge", blade.edge > -0.1, "edge %.3f" % blade.edge)
		print("%-36s about nose %+.3f  blade pitch %+.3f  blunt edge ahead %+.3f" % [name, axis.dot(FORWARD), blade.pitch, blade.edge])
	airplane.propeller.rotation.z = 0.0


## Reads the working part of the blades (40-92 % of the radius) in the turning direction given by `spin` (unit, model
## frame). `pitch` (-1..1) is positive when both faces lean so that the blade pushes along `push`. `edge`
## (-1..1) is positive when the rounded edge, whose skin faces along the chord, goes first.
static func blade_shape(rotor: Node3D, top: Node3D, spin: Vector3, push := FORWARD) -> Dictionary:
	var hub := PropellerBlur.relative(top, rotor)
	var triangles: Array[PackedVector3Array] = []
	var tip := 0.0
	for item: MeshInstance3D in rotor.find_children("*", "MeshInstance3D", true, false):
		if item.mesh == null: continue
		var t := PropellerBlur.relative(top, item)
		var handed := signf(t.basis.determinant())
		for s in item.mesh.get_surface_count():
			var arrays: Array = item.mesh.surface_get_arrays(s)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var raw: Variant = arrays[Mesh.ARRAY_INDEX]
			var count: int = raw.size() if raw != null and raw.size() > 0 else vertices.size()
			for first in range(0, count - 2, 3):
				var p := PackedVector3Array()
				for k in 3:
					p.append(t * vertices[raw[first + k] if raw != null and raw.size() > 0 else first + k] - hub.origin)
					tip = maxf(tip, (p[k] - spin * p[k].dot(spin)).length())
				# Godot front faces are clockwise.
				p.append((p[2] - p[0]).cross(p[1] - p[0]) * 0.5 * handed)
				triangles.append(p)
	var picked: Array[Array] = [] # [weight, normal, ahead, radius share]
	var facing: Array[Vector2] = [] # mean face direction per ring: x ahead, y along push
	facing.resize(RINGS)
	var area := 0.0
	var pitch := 0.0
	var pitch_total := 0.0
	for p in triangles:
		var middle := (p[0] + p[1] + p[2]) / 3.0
		var radial := middle - spin * middle.dot(spin)
		var share := radial.length() / tip
		var weight := p[3].length()
		if share < 0.4 or share > 0.92 or weight <= 0.0:
			continue
		var normal := p[3] / weight
		var ahead := spin.cross(radial).normalized() # where this piece of blade is going
		var x := normal.dot(ahead)
		var y := normal.dot(push)
		area += weight
		pitch -= weight * x * y
		pitch_total += weight * absf(x * y)
		var ring := int(share * RINGS)
		facing[ring] += weight * Vector2(x, y) * signf(y)
		picked.append([weight, x, y, ring])
	var edge := 0.0
	var edge_total := 0.0
	for one in picked:
		var face: Vector2 = facing[one[3]].normalized()
		var along: float = one[0] * pow(one[1] * face.y - one[2] * face.x, 5.0)
		edge += along
		edge_total += absf(along)
	return {area = area, pitch = pitch / maxf(pitch_total, 1e-12), edge = edge / maxf(edge_total, 1e-12)}
