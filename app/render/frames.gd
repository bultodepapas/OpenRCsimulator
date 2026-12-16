# The one place where world NED / body FRD meet the Y-up render frame.
# Render axes: x = east, y = -down, z = -north. M maps (N, E, D) to (x, y, z).
extends RefCounted

const M := [[0.0, 1.0, 0.0], [0.0, 0.0, -1.0], [-1.0, 0.0, 0.0]]


static func ned_to_render(ned: Array) -> Vector3:
	return Vector3(ned[1], -ned[2], -ned[0])


## Body-to-NED rotation from ZYX Euler angles, expressed in render axes.
static func attitude_to_render(yaw: float, pitch: float, roll: float) -> Basis:
	var cy := cos(yaw)
	var sy := sin(yaw)
	var cp := cos(pitch)
	var sp := sin(pitch)
	var cr := cos(roll)
	var sr := sin(roll)
	var r_ned := [
		[cy * cp, cy * sp * sr - sy * cr, cy * sp * cr + sy * sr],
		[sy * cp, sy * sp * sr + cy * cr, sy * sp * cr - cy * sr],
		[-sp, cp * sr, cp * cr],
	]
	return _ned_matrix_to_basis(r_ned)


## Body-to-NED attitude quaternion [w, x, y, z] (64-bit) → render Basis. Same mapping as attitude_to_render.
static func quat_to_render(q: PackedFloat64Array) -> Basis:
	var w := q[0]
	var x := q[1]
	var y := q[2]
	var z := q[3]
	var r_ned := [
		[1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y)],
		[2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x)],
		[2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)],
	]
	return _ned_matrix_to_basis(r_ned)


## r_render = M · r_ned · Mᵀ, returned as a Basis (columns).
static func _ned_matrix_to_basis(r: Array) -> Basis:
	# M selects E, -D, -N on each axis. Accumulate from +0 as before so
	# signed zeros survive the conversion exactly as in the dense product.
	var n: Array = r[0]
	var e: Array = r[1]
	var d: Array = r[2]
	if not is_finite(n[0] + n[1] + n[2] + e[0] + e[1] + e[2] + d[0] + d[1] + d[2]):
		return _dense_ned_matrix_to_basis(r)
	return Basis(
		Vector3(0.0 + e[1], 0.0 - d[1], 0.0 - n[1]),
		Vector3(0.0 - e[2], 0.0 + d[2], 0.0 + n[2]),
		Vector3(0.0 - e[0], 0.0 + d[0], 0.0 + n[0]),
	)


## Preserve propagation from zero times a non-finite component.
static func _dense_ned_matrix_to_basis(r_ned: Array) -> Basis:
	var r := []
	for i in 3:
		var row := []
		for j in 3:
			var acc := 0.0
			for k in 3:
				for l in 3:
					acc += M[i][k] * r_ned[k][l] * M[j][l]
			row.append(acc)
		r.append(row)
	return Basis(
		Vector3(r[0][0], r[1][0], r[2][0]),
		Vector3(r[0][1], r[1][1], r[2][1]),
		Vector3(r[0][2], r[1][2], r[2][2]),
	)


## Physics positions are the CG. The visual model has its own origin, so place the model root such that the
## model-frame CG point lands on the simulated position: root = Transform3D(basis, pos - basis · cg_model).
static func cg_in_model_frame(cg_le: PackedFloat64Array, leading_z: float, thrust_y: float) -> Vector3:
	# le frame [x_aft, y_right, z_up] from the wing leading edge on the thrust line → model frame (+x right, +y up, −z nose).
	return Vector3(cg_le[1], thrust_y + cg_le[2], leading_z + cg_le[0])


static func root_transform(basis: Basis, cg_position: Vector3, cg_model: Vector3) -> Transform3D:
	return Transform3D(basis, cg_position - basis * cg_model)
