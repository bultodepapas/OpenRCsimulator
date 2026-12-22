extends SceneTree

const Adapter = preload("res://vehicles/ground/monster_car_2_model.gd")
const CORNERS := ["FL", "FR", "RL", "RR"]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not _check_track_sharing():
		_fail("Transform tracks must share both sample bytes and sampling metadata")
		return
	var visual: Dictionary = Adapter.build()
	if not visual.get("ok", false):
		_fail("Monster Car 2 visual build failed: " + str(visual.get("error", "unknown error")))
		return
	var source := JSON.parse_string(FileAccess.get_file_as_string("res://data/vehicles/ground/monster_car_2.json")) as Dictionary
	var parameters: Dictionary = source.parameters
	var cg_height := float(parameters.cg_height_above_chassis_datum_m.value)
	visual.cg_offset = Vector3(
		float(parameters.cg_right_from_datum_m.value),
		cg_height,
		-float(parameters.cg_forward_from_datum_m.value),
	)
	root.add_child(visual.root)
	if not _check_springs(visual, cg_height):
		_fail("Nitro coil wire, seat alignment or independent damper fittings failed")
		return
	if not _check_wheel_ends(visual, cg_height, float(parameters.max_steer_angle_rad.value)):
		_fail("Monster Car 2 wheel face, steering sleeve or flexible boot lost its mounting datum")
		return
	var state := PackedFloat64Array()
	state.resize(33)
	state[6] = 1.0
	if not Adapter.draw(visual, state, cg_height):
		_fail("Monster Car 2 neutral pose did not draw")
		return
	var nodes: Dictionary = visual.nodes
	if not nodes.Body is MeshInstance3D or not nodes.Bumper_F is Node3D or not nodes.Bumper_R is Node3D:
		_fail("Monster Car 2 body/bumpers are not bound to authored nodes")
		return
	if visual.body_nodes.size() < 60 or visual.headlight_nodes.size() < 2 or visual.brake_light_nodes.is_empty():
		_fail("Monster Car 2 authored effect bindings are incomplete")
		return

	var expected_x: Array = parameters.corner_y_datum_frd_m.value
	var expected_y: Array = parameters.corner_z_datum_frd_m.value
	var expected_z: Array = parameters.corner_x_datum_frd_m.value
	var wheel_positions: Array[Vector3] = []
	for index in CORNERS.size():
		var wheel := nodes[CORNERS[index] + "_WheelMesh"] as MeshInstance3D
		var local_position: Vector3 = visual.root.to_local(wheel.global_position)
		var physics_datum_position := Vector3(float(expected_x[index]), -float(expected_y[index]), -float(expected_z[index]))
		if local_position.distance_to(physics_datum_position) > 0.001:
			_fail("%s authored wheel center misses the source physics datum by %.6f m" % [CORNERS[index], local_position.distance_to(physics_datum_position)])
			return
		wheel_positions.append(local_position)

	var wheels: Array[MeshInstance3D] = []
	var wheel_rest_transforms: Array[Transform3D] = []
	var wheel_top_vertices: Array[Vector3] = []
	var wheel_top_rest_positions: Array[Vector3] = []
	for index in CORNERS.size():
		var wheel := nodes[CORNERS[index] + "_WheelMesh"] as MeshInstance3D
		wheels.append(wheel)
		wheel_rest_transforms.append(wheel.transform)
		var top_vertex := _top_vertex_in_root(wheel, visual.root)
		wheel_top_vertices.append(top_vertex)
		wheel_top_rest_positions.append(visual.root.to_local(wheel.to_global(top_vertex)))
	var front_left := wheels[0]

	for driven_index in CORNERS.size():
		for index in CORNERS.size():
			state[25 + index] = 0.0
		state[25 + driven_index] = 1.1
		if not Adapter.draw(visual, state, cg_height):
			_fail("Monster Car 2 %s positive wheel-spin pose did not draw" % CORNERS[driven_index])
			return
		var top_after: Vector3 = visual.root.to_local(wheels[driven_index].to_global(wheel_top_vertices[driven_index]))
		var forward_motion: float = wheel_top_rest_positions[driven_index].z - top_after.z
		if forward_motion < 0.005:
			_fail("Monster Car 2 %s positive wheel angle moved its tire top aft/not forward (%.4f m)" % [CORNERS[driven_index], forward_motion])
			return
		if visual.root.to_local(wheels[driven_index].global_position).distance_to(wheel_positions[driven_index]) > 0.0001:
			_fail("Monster Car 2 %s wheel spin moved the tire center" % CORNERS[driven_index])
			return
		for index in CORNERS.size():
			if index != driven_index and not wheels[index].transform.is_equal_approx(wheel_rest_transforms[index]):
				_fail("Monster Car 2 %s wheel spin changed independent %s wheel pose" % [CORNERS[driven_index], CORNERS[index]])
				return
		state[25 + driven_index] = 0.0
		if not Adapter.draw(visual, state, cg_height):
			_fail("Monster Car 2 wheel-spin reset did not draw")
			return

	state[25] = 0.0
	state[13] = 0.03
	if not Adapter.draw(visual, state, cg_height):
		_fail("Monster Car 2 suspension pose did not draw")
		return
	var compressed_position: Vector3 = visual.root.to_local(front_left.global_position)
	if compressed_position.distance_to(wheel_positions[0]) < 0.01:
		_fail("Monster Car 2 authored suspension did not move its front wheel")
		return

	state[13] = 0.0
	var max_steer := float(parameters.max_steer_angle_rad.value)
	var neutral_front_basis: Array[Basis] = []
	for index in 2:
		neutral_front_basis.append(_basis_in_root(wheels[index], visual.root))
	var positive_steer := _measure_front_steer(visual, state, wheels, wheel_rest_transforms, neutral_front_basis, max_steer, cg_height)
	if not positive_steer.get("ok", false):
		_fail(str(positive_steer.get("error", "Positive steering check failed")))
		return
	var negative_steer := _measure_front_steer(visual, state, wheels, wheel_rest_transforms, neutral_front_basis, -max_steer, cg_height)
	if not negative_steer.get("ok", false):
		_fail(str(negative_steer.get("error", "Negative steering check failed")))
		return
	var positive_mean := float(positive_steer.mean)
	var negative_mean := float(negative_steer.mean)
	if positive_mean <= 0.0 or negative_mean >= 0.0:
		_fail("Monster Car 2 steering sign is not positive-right at both physical limits (mean %.4f / %.4f rad)" % [positive_mean, negative_mean])
		return
	if absf(positive_mean - max_steer) > 0.03 or absf(negative_mean + max_steer) > 0.03:
		_fail("Monster Car 2 mean steering angle misses the physical limits (mean %.4f / %.4f, expected ±%.4f rad)" % [positive_mean, negative_mean, max_steer])
		return
	if absf(positive_mean + negative_mean) > 0.015:
		_fail("Monster Car 2 steering angles are not symmetric at the physical limits")
		return
	var engine_mesh := visual._mesh_nodes["Volante_Motor"] as MeshInstance3D
	var engine_rest_basis := engine_mesh.transform.basis
	visual.engine_phase_rad = 1.25
	if not Adapter.draw(visual, state, cg_height):
		_fail("Monster Car 2 engine phase pose did not draw")
		return
	if engine_mesh.transform.basis.is_equal_approx(engine_rest_basis):
		_fail("Monster Car 2 engine phase did not rotate the authored flywheel")
		return
	visual.root.queue_free()
	print("Monster Car 2 visual test passed: bindings, datum fit, four-wheel positive roll, independent wheel poses, suspension, symmetric steering limits, and flywheel phase")
	quit(0)


func _check_wheel_ends(visual: Dictionary, height: float, lock: float) -> bool:
	var state := PackedFloat64Array()
	state.resize(33)
	state[6] = 1.0
	for step in 3:
		state[29] = (step - 1) * lock
		for i in 4:
			state[13 + i] = -0.044 if (step + i) % 2 == 0 else 0.036
			state[25 + i] = i + step * 1.65
		if not Adapter.draw(visual, state, height):
			return false
		for suffix: String in Adapter.AXLE_SUFFIXES:
			var nodes: Dictionary = visual._mesh_nodes
			var rim: MeshInstance3D = nodes["Rin_" + suffix]
			var ring: MeshInstance3D = nodes["Rin_Beadlock_" + suffix]
			var face := rim.get_node_or_null("WheelFace") as MeshInstance3D
			if face == null or not face.global_transform.is_equal_approx(ring.global_transform):
				return false
			# The ring face must clear the sidewall at the screw circle (40.13 mm).
			if -ring.get_aabb().position.z < 0.043:
				return false
			if suffix.begins_with("Del"):
				var tie: MeshInstance3D = nodes["Bieleta_Direccion_" + suffix.get_slice("_", 1)]
				if not tie.has_node("TieSleeve"):
					return false
			var cup: MeshInstance3D = nodes["Diferencial_Salida_" + suffix]
			var shaft: MeshInstance3D = nodes["Palier_" + suffix]
			var boot := cup.get_node_or_null("DriveBoot") as MeshInstance3D
			if boot == null or not boot.global_position.is_equal_approx(cup.global_position):
				return false
			# Average the small cuff's end ring after applying the imported bend.
			# Its centre must stay inside 0.1 mm of the rotating shaft axis.
			var mesh := boot.mesh as ArrayMesh
			var rest: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var bent: PackedVector3Array = mesh.surface_get_blend_shape_arrays(0)[0][Mesh.ARRAY_VERTEX]
			var centre := Vector3.ZERO
			var count := 0
			for j in rest.size():
				if absf(rest[j].z + 0.0171) < 0.00001:
					centre += rest[j].lerp(bent[j], boot.get_blend_shape_value(0))
					count += 1
			if count == 0:
				return false
			var tip := shaft.to_local(boot.to_global(centre / count))
			if Vector2(tip.x, tip.y).length() > 0.0001 or absf(tip.z + 0.0206) > 0.0006:
				return false
	return true


## Inspect the actual imported morph vertices, including the parked pose before
## the first draw. Blender's local +Y points down glTF -Z from the moving cup.
func _check_springs(visual: Dictionary, height: float) -> bool:
	var state := PackedFloat64Array()
	state.resize(33)
	state[6] = 1.0
	for step in 3:
		if step > 0:
			for i in 4:
				state[13 + i] = -0.044 if (step + i) % 2 == 0 else 0.036
			if not Adapter.draw(visual, state, height):
				return false
		for suffix: String in Adapter.AXLE_SUFFIXES:
			var prefix := "Amort_" + suffix
			var spring: MeshInstance3D = visual._mesh_nodes[prefix + "_Resorte"]
			var body: MeshInstance3D = visual._mesh_nodes[prefix + "_Cuerpo_Malla"]
			var cup: MeshInstance3D = visual._mesh_nodes[prefix + "_Copa"]
			var rod: MeshInstance3D = visual._mesh_nodes["Varilla_Empuje_" + suffix]
			if not body.has_node("Preload") or not cup.has_node("Retainer") or not rod.has_node("Pushrod"):
				return false
			var bump := spring.get_blend_shape_value(0)
			var droop := spring.get_blend_shape_value(1)
			if (step == 0 and bump + droop != 0.0) or bump * droop != 0.0:
				return false
			var mesh := spring.mesh as ArrayMesh
			var base: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var shapes := mesh.surface_get_blend_shape_arrays(0)
			var target: PackedVector3Array = shapes[0 if bump > 0.0 else 1][Mesh.ARRAY_VERTEX]
			var length := 0.0
			var wire := 0.0
			for j in base.size():
				var point := base[j].lerp(target[j], bump + droop)
				length = maxf(length, -point.z)
				# The first end ring is on the positive X axis at the cup.
				if point.x > 0.0 and absf(point.y) < 0.00001 and -point.z < 0.0026:
					wire = maxf(wire, -point.z)
			if absf(wire * spring.basis.z.length() - 0.0025) > 0.00001:
				return false
			if spring.position.distance_to(cup.transform * (Vector3.UP * 0.028)) > 0.00001:
				return false
			var end := spring.transform * (Vector3.FORWARD * length)
			if end.distance_to(body.transform * (Vector3.UP * 0.032)) > 0.00001:
				return false
	return true


## Equal samples at different offsets can drive several meshes. A different grid, axis,
## correction or value must still produce an independent pose.
func _check_track_sharing() -> bool:
	var matrix := [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0]
	var bytes := PackedFloat32Array(matrix + matrix + matrix).to_byte_array()
	bytes.encode_float(2 * 48 + 36, 0.25)
	var track := {"offset": 0, "float_count": 12, "correction": matrix,
		"axes": ["steer"], "ranges": [[0.0, 0.0, 0.0, 1]]}
	var pool := {}
	var grids := {}
	var original := Adapter._compile_track(track, bytes, pool, grids)
	var duplicate := track.duplicate(true)
	duplicate.offset = 48
	if Adapter._compile_track(duplicate, bytes, pool, grids) != original:
		return false
	for change in [{"offset": 96}, {"axes": ["h_FL"]}, {"ranges": [[1.0, 1.0, 0.0, 1]]},
			{"correction": matrix.slice(0, 11) + [0.1]}]:
		var changed := track.duplicate(true)
		changed.merge(change, true)
		if Adapter._compile_track(changed, bytes, pool, grids) == original:
			return false
	# Sample and correction changes share interpolation weights. Axes and ranges do not.
	if pool.size() != 5 or grids.size() != 3:
		return false
	var sampled := 0
	for grid in grids.values():
		if not Adapter._sample_grid(grid, {}):
			return false
		sampled += grid.samplers.size()
	return sampled == pool.size()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _top_vertex_in_root(wheel: MeshInstance3D, visual_root: Node3D) -> Vector3:
	var top_vertex := Vector3.ZERO
	var highest_y := -INF
	for surface in wheel.mesh.get_surface_count():
		var arrays: Array = wheel.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for vertex: Vector3 in vertices:
			var root_position := visual_root.to_local(wheel.to_global(vertex))
			if root_position.y > highest_y:
				highest_y = root_position.y
				top_vertex = vertex
	return top_vertex


func _basis_in_root(node: Node3D, visual_root: Node3D) -> Basis:
	return (visual_root.global_transform.affine_inverse() * node.global_transform).basis


func _measure_front_steer(visual: Dictionary, state: PackedFloat64Array, wheels: Array[MeshInstance3D], rest_transforms: Array[Transform3D], neutral_basis: Array[Basis], steer_angle: float, cg_height: float) -> Dictionary:
	state[29] = steer_angle
	if not Adapter.draw(visual, state, cg_height):
		return {"ok": false, "error": "Monster Car 2 steering pose did not draw"}
	if visual.travel_outside_art:
		return {"ok": false, "error": "Monster Car 2 physical steering limit mapped outside the authored art range"}
	var mean_yaw := 0.0
	for index in 2:
		var rest_forward := neutral_basis[index] * Vector3.FORWARD
		var steered_forward := _basis_in_root(wheels[index], visual.root) * Vector3.FORWARD
		rest_forward.y = 0.0
		steered_forward.y = 0.0
		rest_forward = rest_forward.normalized()
		steered_forward = steered_forward.normalized()
		var dot := clampf(rest_forward.dot(steered_forward), -1.0, 1.0)
		var right_positive_cross := rest_forward.x * steered_forward.z - rest_forward.z * steered_forward.x
		mean_yaw += atan2(right_positive_cross, dot) / 2.0
	for index in range(2, CORNERS.size()):
		if not wheels[index].transform.is_equal_approx(rest_transforms[index]):
			return {"ok": false, "error": "Front steering changed independent rear %s wheel pose" % CORNERS[index]}
	return {"ok": true, "mean": mean_yaw}
