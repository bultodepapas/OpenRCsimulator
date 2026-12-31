## FWU-48: the wing's roll and yaw rate derivatives of a coefficient table, read back into stability axes, where wing
## theory states them. It measures the loads, takes the fin and fuselage off and undoes the rotation, so it does not
## share code with the generators (research/aero/wing_axes.py).
extends RefCounted

const Aero := preload("res://physics/aero.gd")
const RB := preload("res://physics/rigid_body.gd")
const RHO := 1.225
const RATE := 0.1


## `speed` is the level-flight speed whose lift the generator used; `body_cnr` is the fuselage's yaw damping in body axes.
## Returns {cl, clp, clr, cnp, cnr}; clp includes the stabiliser.
static func in_stability_axes(model: Dictionary, speed: float, body_cnr: float) -> Dictionary:
	var ref: Dictionary = model.reference
	var fin: Dictionary = model.surfaces.vertical
	var span: float = ref.b
	var x: float = (float(fin.position[0]) - float(model.cg_le[0])) / span
	var z: float = (float(fin.position[2]) - float(model.cg_le[2])) / span
	var side: float = -2.0 * float(fin.lift_slope) * float(fin.area) / float(ref.S)
	var clp: float = _derivative(model, speed, 0, 3) - side * z * z
	var cnp: float = _derivative(model, speed, 0, 5) + side * x * z
	var clr: float = _derivative(model, speed, 2, 3) + side * x * z
	var cnr: float = _derivative(model, speed, 2, 5) - side * x * x - body_cnr
	var cl: float = float(model.mass_kg) * 9.80665 / (0.5 * RHO * speed * speed * float(ref.S))
	var alpha: float = (cl - float(model.aero.CL0)) / float(model.aero.CLa)
	var s := sin(alpha)
	var c := cos(alpha)
	return {cl = cl,
		clp = c * c * clp + s * s * cnr + s * c * (clr + cnp),
		clr = c * c * clr - s * s * cnp + s * c * (cnr - clp),
		cnp = c * c * cnp - s * s * clr + s * c * (cnr - clp),
		cnr = c * c * cnr + s * s * clp - s * c * (clr + cnp)}


## Moment coefficient about the CG per unit of rate * span / (2 * speed).
static func _derivative(model: Dictionary, speed: float, axis: int, moment: int) -> float:
	var air := {alpha = 0.0, beta = 0.0, V = speed, qbar = 0.5 * RHO * speed * speed,
		v_air = PackedFloat64Array([speed, 0.0, 0.0])}
	var neutral := {aileron_left = 0.0, aileron_right = 0.0, elevator = 0.0, rudder = 0.0}
	var state := PackedFloat64Array()
	state.resize(RB.SIZE)
	state[RB.VEL] = speed
	state[RB.ATT] = 1.0
	state[RB.RATE + axis] = RATE
	var plus: PackedFloat64Array = Aero._global_loads(state, air, neutral, model, RHO)
	state[RB.RATE + axis] = -RATE
	var minus: PackedFloat64Array = Aero._global_loads(state, air, neutral, model, RHO)
	var ref: Dictionary = model.reference
	return (plus[moment] - minus[moment]) / (2.0 * RATE) * 2.0 * speed / (float(air.qbar) * float(ref.S) * float(ref.b) ** 2)
