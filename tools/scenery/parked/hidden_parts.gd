## Triangles that a parked cook leaves out, so the small budgets go to the airframe: wood under an opaque covering,
## and the ducted fans of a jet, which draw_fans() replaces with clean geometry at every tier.
extends RefCounted

const Airplane := preload("res://render/airplane.gd")

## The parked covering is opaque. Only the laminated propeller shows its wood.
const TIMBER := {"impulso-xl": ["birch", "balsa", "oak"]}
const PROPELLER_M := 0.08
const FAN_JET := "a10-thunderbolt"
const FAN_MATERIAL := "hardware"
# Duct and blade sizes of the stock fan, metres from its hub. The lip ahead of LIP_Z stays.
const DUCT_R := 0.1
const LIP_Z := -0.078
const BACK_Z := 0.045
const WALL_R := 0.0865
const HUB_R := 0.028

var timber: Array
var nose_z: float
var fans: Array[Vector3] = []
var to_model: Transform3D

## pitch_deg and bottom frame come from Fleet.snapshot: the mesh is the model turned about X.
func _init(id: String, box: AABB, pitch_deg: float) -> void:
	timber = TIMBER.get(id, [])
	nose_z = box.position.z + PROPELLER_M
	if id != FAN_JET: return
	to_model = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(pitch_deg)), Vector3.ZERO).affine_inverse()
	var airplane := Airplane.build(id)
	for fan: Node3D in airplane.a10_fans: fans.append(fan.position)
	airplane.root.free()


func keep(material: Material, vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedInt32Array:
	var name := material.resource_name if material != null else ""
	var wood := name in timber
	if not wood and (fans.is_empty() or name != FAN_MATERIAL): return indices
	var result := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var hidden := true
		for corner in 3:
			var v := vertices[indices[i + corner]]
			hidden = hidden and (v.z > nose_z if wood else _in_fan(to_model * v))
		if not hidden: result.append_array(indices.slice(i, i + 3))
	return result


func _in_fan(point: Vector3) -> bool:
	for hub in fans:
		var d := point - hub
		if d.z > LIP_Z and d.z < BACK_Z and Vector2(d.x, d.y).length() < DUCT_R: return true
	return false


## What package.gd needs to redraw them. Empty for other airplanes.
func record(shift: Vector3) -> Dictionary:
	if fans.is_empty(): return {}
	var hubs := []
	for hub in fans: hubs.append([hub.x, hub.y, hub.z])
	return {pitch_deg = rad_to_deg(to_model.affine_inverse().basis.get_euler().x), shift = [shift.x, shift.y, shift.z], hubs = hubs}


static func draw_fans(kit: RefCounted, info: Dictionary, segments: int, blades: int) -> void:
	var pose := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(info.pitch_deg)), Vector3(info.shift[0], info.shift[1], info.shift[2]))
	for hub: Array in info.hubs:
		kit.xf = pose * Transform3D(Basis.IDENTITY, Vector3(hub[0], hub[1], hub[2]))
		for i in segments:
			var a := _spoke(i, segments)
			var b := _spoke(i + 1, segments)
			var lip := Vector3(0, 0, LIP_Z - 0.006)
			var seam := Vector3(0, 0, -0.058)
			kit.quad(lip + a * 0.0905, lip + b * 0.0905, seam + b * 0.085, seam + a * 0.085, Color("#323843"))
			kit.quad(seam + a * 0.085, seam + b * 0.085, b * WALL_R + Vector3.BACK * 0.01, a * WALL_R + Vector3.BACK * 0.01, Color("#b4bdc4"))
			kit.tri(Vector3.BACK * 0.01, a * WALL_R + Vector3.BACK * 0.01, b * WALL_R + Vector3.BACK * 0.01, Color("#10131a"))
		for i in blades:
			# Flat blades that overlap by a hair. The step between neighbours draws the edges.
			var lead := _spoke(i, blades)
			var trail := _spoke(i + 1.04, blades)
			var front := Vector3.FORWARD * 0.012
			var back := Vector3.BACK * 0.004
			kit.quad(front + lead * 0.02, front + lead * (WALL_R - 0.001), back + trail * (WALL_R - 0.001), back + trail * 0.02, Color("#5f6872"))
		var sides := maxi(8, segments / 2)
		for i in sides:
			var a := _spoke(i, sides)
			var b := _spoke(i + 1, sides)
			var base := Vector3.FORWARD * 0.010
			var shoulder := Vector3.FORWARD * 0.026
			kit.quad(shoulder + a * 0.021, base + a * HUB_R, base + b * HUB_R, shoulder + b * 0.021, Color("#b4bdc4"))
			kit.tri(Vector3.FORWARD * 0.0355, shoulder + a * 0.021, shoulder + b * 0.021, Color("#b4bdc4"))
	kit.xf = Transform3D.IDENTITY


## Unit vector across the duct. Rising angles run clockwise seen from ahead, so front faces list them in order.
static func _spoke(step: float, count: int) -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.FORWARD, TAU * step / count)
