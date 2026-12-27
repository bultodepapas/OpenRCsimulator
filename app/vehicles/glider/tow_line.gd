## SG-08. Trial hook coordinates are FRD relative to each centre of mass.
extends RefCounted

const M := preload("res://physics/math3d.gd")
const Sim := preload("res://sim/simulation.gd")


static func _finite(values: PackedFloat64Array) -> bool:
	for value in values:
		if not is_finite(value): return false
	return true


static func hook(body: PackedFloat64Array, arm: PackedFloat64Array) -> Dictionary:
	if arm.size() != 3 or not _finite(arm) or not Sim.state_is_valid(body): return {}
	var q := M.q_normalized(body.slice(6, 10))
	var velocity := M.add(body.slice(3, 6), M.cross(body.slice(10), arm))
	return {q = q, arm = arm, position = M.add(body.slice(0, 3), M.q_rotate(q, arm)),
		velocity = M.q_rotate(q, velocity)}


static func wrench(point: Dictionary, world: PackedFloat64Array) -> PackedFloat64Array:
	var force := M.q_rotate(M.q_conj(point.q), world)
	return force + M.cross(point.arm, force)


## Empty result rejects the whole stage, including invalid inputs on a slack line.
static func evaluate(t: PackedFloat64Array, g: PackedFloat64Array, ta: PackedFloat64Array,
		ga: PackedFloat64Array, length_m: float, stiffness: float, damping: float, attached: bool) -> Dictionary:
	if length_m <= 0.0 or stiffness < 0.0 or damping < 0.0 or not is_finite(length_m) \
			or not is_finite(stiffness) or not is_finite(damping): return {}
	var a := hook(t, ta)
	var b := hook(g, ga)
	if a.is_empty() or b.is_empty(): return {}
	var d := M.sub(a.position, b.position)
	var distance := M.norm(d)
	if not is_finite(distance): return {}
	var axis := M.scale(d, 1.0 / distance) if distance > 0 else M.v3(0, 0, 0)
	var rate := M.dot(axis, M.sub(a.velocity, b.velocity))
	var stretch := maxf(distance - length_m, 0.0) if attached else 0.0
	var raw := stiffness * stretch + damping * rate if stretch > 0.0 else 0.0
	var energy := 0.5 * stiffness * stretch * stretch
	if not is_finite(rate) or not is_finite(raw) or not is_finite(energy): return {}
	var tension := maxf(0.0, raw)
	var force := M.scale(axis, tension)
	var tug := wrench(a, M.scale(force, -1))
	var glider := wrench(b, force)
	if not _finite(tug) or not _finite(glider): return {}
	return {a = a.position, b = b.position, attached = attached, length_m = length_m,
		tension = tension, distance = distance, rate = rate, energy = energy, tug = tug, glider = glider}
