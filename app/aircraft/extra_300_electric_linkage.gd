# The owner's sampled linkage motion follows achieved visual hinge angles.
# Presentation only: this never writes a simulation or command value.
extends RefCounted

const KEY := "extra_300_electric_linkage"
const ROLES := ["aileron_left", "aileron_right", "elevator", "rudder"]
const ZERO_DEG := 0.00001


## Resolve the delivered component nodes once, before applying any poses.
static func bind(model: Dictionary) -> bool:
	if model.has(KEY): return true
	var root := model.get("root") as Node3D
	var geometry: Variant = model.get("data", {})
	var hinges: Variant = model.get("hinges", {})
	if root == null or not geometry is Dictionary or not hinges is Dictionary: return false
	var linkage: Variant = geometry.get("linkage", {})
	if not linkage is Dictionary or not linkage.get("tracks", {}) is Dictionary: return false
	var definitions: Dictionary = linkage.tracks
	var bound := {}
	for role: String in ROLES:
		if not hinges.has(role) or not definitions.has(role): return false
		var hinge: Variant = hinges[role]
		var definition: Variant = definitions[role]
		if not hinge is Dictionary or not definition is Dictionary: return false
		if not hinge.get("node") is Node3D or not hinge.get("rest") is Basis: return false
		var names: Variant = definition.get("nodes", [])
		var samples: Variant = definition.get("samples", [])
		if not names is Array or names.is_empty() or not samples is Array or samples.size() < 2: return false
		var targets: Array[Dictionary] = []
		for target_name: Variant in names:
			if not target_name is String: return false
			var matches := root.find_children(str(target_name), "Node3D", true, false)
			if matches.size() != 1: return false
			var node := matches[0] as Node3D
			var rotations: Array[Quaternion] = []
			targets.append({node = node, rest = node.transform,
				rotation = node.basis.get_rotation_quaternion(), scale = node.basis.get_scale(),
				positions = PackedVector3Array(), rotations = rotations, scales = PackedVector3Array()})
		var angles := PackedFloat64Array()
		for sample: Variant in samples:
			if not sample is Dictionary or not sample.get("poses", []) is Array: return false
			if sample.poses.size() != targets.size(): return false
			angles.append(float(sample.angle_deg))
			for i in targets.size():
				var source: Dictionary = sample.poses[i]
				var target: Dictionary = targets[i]
				if source.has("translation"): target.positions.append(_vector(source.translation))
				if source.has("rotation"): target.rotations.append(_quaternion(source.rotation))
				if source.has("scale"): target.scales.append(_vector(source.scale))
		for target: Dictionary in targets:
			# A channel is either absent or defined at every key, as in the
			# delivered animation. Reject partial channels before publishing.
			for channel: String in ["positions", "rotations", "scales"]:
				var count: int = target[channel].size()
				if count != 0 and count != samples.size(): return false
		# Decode the immutable delivery once. Interpolation uses Godot's native
		# math values in compact channels, without per-pose dictionaries.
		bound[role] = {hinge = hinge, angles = angles, targets = targets,
			rest_inverse = (hinge.rest as Basis).inverse(), last_basis = null, last = null}
	model[KEY] = bound
	return true


## Read each already-applied hinge's actual local rotation and update only
## changed components. This composes with the shared imported-model adapter.
static func apply(model: Dictionary) -> void:
	var bound: Variant = model.get(KEY, {})
	if not bound is Dictionary: return
	for role: String in ROLES:
		if not bound.has(role): continue
		var track: Dictionary = bound[role]
		var hinge: Dictionary = track.hinge
		var node: Node3D = hinge.node
		if not is_instance_valid(node): continue
		var basis := node.basis
		if track.last_basis != null and track.last_basis == basis: continue
		var local: Basis = track.rest_inverse * basis
		var q := local.get_rotation_quaternion().normalized()
		if q.w < 0.0: q = -q
		var angle := rad_to_deg(2.0 * atan2(q.x, q.w))
		if not is_finite(angle): continue
		track.last_basis = basis
		if absf(angle) < ZERO_DEG: angle = 0.0
		if track.last != null and float(track.last) == angle: continue
		if angle == 0.0:
			# The owner's original rest transform is authoritative at neutral.
			if track.last != null:
				for target: Dictionary in track.targets:
					if is_instance_valid(target.node): target.node.transform = target.rest
		else:
			_pose(track, angle)
		track.last = angle


static func _pose(track: Dictionary, degrees: float) -> void:
	var angles: PackedFloat64Array = track.angles
	var upper := 1
	while upper < angles.size() - 1 and angles[upper] < degrees:
		upper += 1
	var fraction := clampf((degrees - angles[upper - 1]) / (angles[upper] - angles[upper - 1]), 0.0, 1.0)
	for target: Dictionary in track.targets:
		var node: Node3D = target.node
		if not is_instance_valid(node): continue
		var rest: Transform3D = target.rest
		var positions: PackedVector3Array = target.positions
		var rotations: Array[Quaternion] = target.rotations
		var scales: PackedVector3Array = target.scales
		var position := rest.origin
		var rotation: Quaternion = target.rotation
		var scale: Vector3 = target.scale
		if not positions.is_empty():
			position = positions[upper - 1].lerp(positions[upper], fraction)
		if not rotations.is_empty():
			rotation = rotations[upper - 1].slerp(rotations[upper], fraction).normalized()
		if not scales.is_empty():
			scale = scales[upper - 1].lerp(scales[upper], fraction)
		node.transform = Transform3D(Basis(rotation).scaled_local(scale), position)


static func _vector(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


static func _quaternion(values: Array) -> Quaternion:
	return Quaternion(float(values[0]), float(values[1]), float(values[2]), float(values[3])).normalized()
