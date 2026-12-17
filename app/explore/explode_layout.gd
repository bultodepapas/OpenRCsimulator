## XPL-04a: the reference explode layout. Pure functions of the pack and one explode value in [0, 1] (each stage eased):
## assemblies separate over the first half, parts within their assembly over the second half. At 0
## every part sits on its seat; at 1 it is displaced by its full measured offset.
extends RefCounted


## Mean offset of each assembly's parts: the path the assembly takes before its parts separate.
static func assembly_offsets(pack: Dictionary) -> Dictionary:
	var sums := {}
	var counts := {}
	for part: Dictionary in pack.parts:
		var key: String = part.assembly
		sums[key] = sums.get(key, Vector3.ZERO) + _v(part.explode)
		counts[key] = counts.get(key, 0) + 1
	var result := {}
	for key in sums:
		result[key] = sums[key] / float(counts[key])
	return result


## Model-frame position of every part at explode value `amount`, keyed by part ID.
static func positions(pack: Dictionary, amount: float, offsets: Dictionary = {}) -> Dictionary:
	var by_assembly := offsets if not offsets.is_empty() else assembly_offsets(pack)
	var levels: Dictionary = pack.get("explode", {}).get("levels", {"assemblies": [0.0, 0.5], "parts": [0.5, 1.0]})
	var a := _ramp(amount, levels.assemblies)
	var b := _ramp(amount, levels.parts)
	var result := {}
	for part: Dictionary in pack.parts:
		var group: Vector3 = by_assembly.get(part.assembly, Vector3.ZERO)
		result[part.id] = _v(part.seat) + group * a + (_v(part.explode) - group) * b
	return result


## Eased (smoothstep) so each stage starts and settles gently; 0, 1 and the stage ends are unchanged.
static func _ramp(amount: float, span: Array) -> float:
	var low := float(span[0])
	var high := float(span[1])
	var t := clampf((amount - low) / maxf(high - low, 1e-9), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _v(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))
