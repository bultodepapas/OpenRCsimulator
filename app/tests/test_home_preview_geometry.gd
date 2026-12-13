extends SceneTree

const Broker := preload("res://ui/home_preview_geometry.gd")
const Lights := preload("res://render/world/aircraft_lights.gd")
const Projected := preload("res://render/projected_shadow.gd")
const DEADLINE_MS := 10000

var checks := 0
var failures := 0


class CallbackTarget extends Node:
	var events: Array

	func _init(sink: Array) -> void:
		events = sink

	func receive(layout: Dictionary) -> void:
		events.append({layout = layout, main = Thread.is_main_thread()})


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		printerr("FAIL " + label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var captured := _test_snapshot_and_layout()
	_test_invalid_span()
	_test_shadow_bounds()
	_test_parked_shadow()
	_test_parked_extent()
	if not captured.is_empty():
		await _test_broker(captured)
	print("home preview geometry: %d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _mesh(primitive: int, vertices: PackedVector3Array, indices := PackedInt32Array()) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	if not indices.is_empty():
		arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(primitive, arrays)
	return result


func _model() -> Dictionary:
	var model := Node3D.new()
	model.transform = Transform3D(Basis(Vector3.UP, 0.5), Vector3(30.0, 8.0, -20.0))
	var hinge := Node3D.new()
	hinge.transform = Transform3D(Basis(Vector3.RIGHT, 0.21), Vector3(0.0, 0.4, 0.2))
	model.add_child(hinge)
	# Thin tapered wing with known planar skins, tilted and scaled below.
	var verts := PackedVector3Array([
		Vector3(-2.0, -0.1, -0.5), Vector3(2.0, -0.1, -0.5), Vector3(0.0, -0.1, 0.7),
		Vector3(-2.0, 0.1, -0.5), Vector3(2.0, 0.1, -0.5), Vector3(0.0, 0.1, 0.7),
		Vector3(0.0, 0.0, 1.1),
	])
	var indices := PackedInt32Array([0, 2, 1, 3, 4, 5])
	var lines := PackedVector3Array([Vector3(-0.6, 0.0, -0.2), Vector3(0.6, 0.0, -0.2)])
	var wing_mesh := _mesh(Mesh.PRIMITIVE_TRIANGLES, verts, indices)
	var line_arrays := []
	line_arrays.resize(Mesh.ARRAY_MAX)
	line_arrays[Mesh.ARRAY_VERTEX] = lines
	wing_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, line_arrays)
	var wing := MeshInstance3D.new()
	wing.name = "Wing"
	wing.transform = Transform3D(Basis.from_scale(Vector3(1.2, 0.8, 0.75)), Vector3(0.0, 0.1, -0.1))
	wing.mesh = wing_mesh
	hinge.add_child(wing)
	var wing_transform := hinge.transform * wing.transform
	var propeller := Node3D.new()
	propeller.name = "propeller"
	propeller.position = Vector3(0.0, 0.1, -1.0)
	model.add_child(propeller)
	var prop_verts := PackedVector3Array([Vector3(-0.3, 0.0, 0.0), Vector3(0.3, 0.0, 0.0), Vector3(0.0, 0.4, 0.0)])
	var prop := MeshInstance3D.new()
	prop.mesh = _mesh(Mesh.PRIMITIVE_TRIANGLES, prop_verts)
	propeller.add_child(prop)
	var hidden := Node3D.new()
	hidden.visible = false
	hidden.position = Vector3(0.0, 0.8, 0.5)
	model.add_child(hidden)
	var hidden_verts := PackedVector3Array([Vector3(-0.4, 0.0, 0.0), Vector3(0.4, 0.0, 0.0), Vector3(0.0, 0.0, 0.5)])
	var hidden_mesh := MeshInstance3D.new()
	hidden_mesh.mesh = _mesh(Mesh.PRIMITIVE_TRIANGLES, hidden_verts)
	hidden.add_child(hidden_mesh)
	var cube := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.5, 0.6, 0.7)
	cube.mesh = box
	cube.position = Vector3(0.0, -0.1, 0.4)
	model.add_child(cube)
	var cube_arrays := box.surface_get_arrays(0)
	var cube_indices := PackedInt32Array()
	if cube_arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		cube_indices = cube_arrays[Mesh.ARRAY_INDEX]
	var empty := MeshInstance3D.new()
	model.add_child(empty)
	var meshes := [wing, prop, hidden_mesh, cube]
	var transforms := [wing_transform, propeller.transform, hidden.transform, cube.transform]
	# Fixture declarations are the mount oracle; do not derive expected eligibility
	# by calling the production predicate under test.
	var surfaces := [
		{vertices = verts, indices = indices, transform = wing_transform, faces = true, mount = true},
		{vertices = lines, indices = PackedInt32Array(), transform = wing_transform, faces = false, mount = true},
		{vertices = prop_verts, indices = PackedInt32Array(), transform = propeller.transform, faces = true, mount = true},
		{vertices = hidden_verts, indices = PackedInt32Array(), transform = hidden.transform, faces = true, mount = false},
		{vertices = cube_arrays[Mesh.ARRAY_VERTEX], indices = cube_indices, transform = cube.transform, faces = true, mount = true},
	]
	# These visible descendants must not pull the fitted span or bounds toward
	# crash-only geometry or a previously attached lighting kit.
	for kind: String in ["crash_reveal", "crash_no_bounds", "NightKit"]:
		var helper := Node3D.new()
		helper.name = kind
		helper.position = Vector3(20.0 + meshes.size(), 6.0, -4.0)
		if kind == "crash_reveal":
			helper.set_meta(kind, false) # Presence identifies a damage-only branch.
		elif kind == "crash_no_bounds":
			helper.set_meta(kind, true)
		model.add_child(helper)
		var helper_mesh := MeshInstance3D.new()
		helper_mesh.mesh = _mesh(Mesh.PRIMITIVE_TRIANGLES, hidden_verts)
		helper.add_child(helper_mesh)
		meshes.append(helper_mesh)
		transforms.append(helper.transform)
		surfaces.append({vertices = hidden_verts, indices = PackedInt32Array(), transform = helper.transform, faces = true, mount = false})
	return {model = model, wing = wing, wing_transform = wing_transform,
		meshes = meshes, transforms = transforms, surfaces = surfaces,
		mount_meshes = [wing, prop, cube], mount_transforms = [wing_transform, propeller.transform, cube.transform]}


func _manual_bounds(meshes: Array, transforms: Array) -> AABB:
	var all := AABB()
	for i in meshes.size():
		var transformed: AABB = (transforms[i] as Transform3D) * (meshes[i] as MeshInstance3D).get_aabb()
		all = transformed if i == 0 else all.merge(transformed)
	return all


func _manual_arrays(surfaces: Array) -> Dictionary:
	var points := PackedVector3Array()
	var triangles := PackedVector3Array()
	for surface: Dictionary in surfaces:
		var transformed := PackedVector3Array()
		for vertex: Vector3 in surface.vertices:
			transformed.append((surface.transform as Transform3D) * vertex)
		points.append_array(transformed)
		if surface.faces:
			var indices: PackedInt32Array = surface.indices
			if indices.is_empty():
				triangles.append_array(transformed)
			else:
				for index: int in indices:
					triangles.append(transformed[index])
	return {points = points, triangles = triangles}


func _snapshot_arrays(snapshot: Dictionary) -> Dictionary:
	var points := PackedVector3Array()
	var triangles := PackedVector3Array()
	for surface: Dictionary in snapshot.surfaces:
		var transformed := PackedVector3Array()
		for vertex: Vector3 in surface.vertices:
			transformed.append((surface.transform as Transform3D) * vertex)
		if surface.points:
			points.append_array(transformed)
		if surface.faces:
			if surface.indices.is_empty():
				triangles.append_array(transformed)
			else:
				for index: int in surface.indices:
					triangles.append(transformed[index])
	return {points = points, triangles = triangles}


func _near_points(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if not a[i].is_equal_approx(b[i]):
			return false
	return true


## Analytic oracle for the fixture's two planar triangular wing skins. It does
## not call the sectioning or surface fitting implementation to predict contact.
func _check_fitted_contact(label: String, layout: Dictionary, wing_transform: Transform3D) -> void:
	var inverse := wing_transform.affine_inverse()
	var up := (wing_transform.basis.inverse().transposed() * Vector3.UP).normalized()
	var skins: Dictionary = layout.get("skins", {})
	var skin_normals: Dictionary = layout.get("skin_normals", {})
	for layer: String in ["lower", "upper"]:
		var normal := -up if layer == "lower" else up
		var plane := wing_transform * Vector3(0.0, -0.1 if layer == "lower" else 0.1, 0.0)
		for side: String in ["left", "right"]:
			var path: PackedVector3Array = (skins.get(layer, {}) as Dictionary).get(side, PackedVector3Array())
			var normals: PackedVector3Array = (skin_normals.get(layer, {}) as Dictionary).get(side, PackedVector3Array())
			var paired := path.size() > 9 and path.size() <= 192 and normals.size() == path.size()
			var directions_ok := paired
			var contact_ok := paired
			for i in path.size():
				if i >= normals.size() or not path[i].is_finite() or not normals[i].is_finite():
					directions_ok = false
					contact_ok = false
					continue
				directions_ok = directions_ok and absf(normals[i].length() - 1.0) < 0.0001 and normals[i].dot(normal) > 0.9999
				var gap := (path[i] - plane).dot(normal)
				var contact := inverse * (path[i] - normal * gap)
				var half_width := 2.0 * (0.7 - contact.z) / 1.2
				contact_ok = contact_ok and absf(gap - 0.00015) < 0.00005 \
					and contact.z >= -0.5001 and contact.z <= 0.7001 and absf(contact.x) <= half_width + 0.0001 \
					and (path[i].x < 0.0 if side == "left" else path[i].x > 0.0)
				if i > 0:
					contact_ok = contact_ok and path[i - 1].distance_to(path[i]) <= 0.0251
			var context := "%s %s %s" % [label, layer, side]
			_check(context + " refines the path with one normal per bounded station", paired)
			_check(context + " has finite unit normals pointing out of the intended skin", directions_ok)
			_check(context + " stays just outside its actual triangle with continuous contact", contact_ok)


func _test_snapshot_and_layout() -> Dictionary:
	var fixture := _model()
	var model: Node3D = fixture.model
	var expected := _manual_arrays(fixture.surfaces)
	var synchronous: Dictionary = Lights._geometry_arrays(model)
	_check("raw points preserve transformed indexed, line, propeller, hidden, helper and primitive vertices",
		_near_points(synchronous.points, expected.points) and _near_points(Lights.vertices(model), expected.points))
	_check("raw triangles expand indices, include helpers and omit line primitives",
		_near_points(synchronous.triangles, expected.triangles) and _near_points(Lights.triangles(model), expected.triangles))
	var all := _manual_bounds(fixture.meshes, fixture.transforms)
	_check("raw root-local bounds retain hidden, helper and propeller meshes", (Lights.bounds(model).all as AABB).is_equal_approx(all))
	var mount_surfaces: Array = []
	for surface: Dictionary in fixture.surfaces:
		if surface.mount:
			mount_surfaces.append(surface)
	var expected_mounts := _manual_arrays(mount_surfaces)
	var mount_bounds := _manual_bounds(fixture.mount_meshes, fixture.mount_transforms)
	model.visible = false # Home may suspend the root; eligible descendants still define its skin.
	var mount_geometry: Dictionary = Lights._geometry_arrays(model, true, true, true)
	_check("mount points exclude hidden, damage-only and NightKit descendants of a suspended root",
		_near_points(mount_geometry.points, expected_mounts.points))
	_check("mount triangles retain eligible ordering and index expansion",
		_near_points(mount_geometry.triangles, expected_mounts.triangles))
	_check("mount bounds ignore excluded geometry without rejecting the hidden root",
		(Lights.bounds(model, true).all as AABB).is_equal_approx(mount_bounds) and not mount_bounds.is_equal_approx(all))
	var baseline: Dictionary = Lights.prepare_layout(model)
	_check("synchronous layout uses independently measured mount bounds", (baseline.bounds as AABB).is_equal_approx(mount_bounds))
	_check_fitted_contact("synchronous", baseline, fixture.wing_transform)
	var snapshot := Broker.Snapshot.new(model)
	var advances := 0
	while not snapshot.advance(0) and advances < 100:
		advances += 1
	_check("budgeted snapshot completes across multiple advances", snapshot.complete and not snapshot.failed and advances >= 4)
	if snapshot.failed or not snapshot.complete:
		model.free()
		return {}
	_check("snapshot retains each eligible surface independently", snapshot.data.surfaces.size() == mount_surfaces.size())
	var copied := _snapshot_arrays(snapshot.data)
	_check("snapshot reproduces independently selected mount points", _near_points(copied.points, expected_mounts.points))
	_check("snapshot reproduces independently selected mount triangles", _near_points(copied.triangles, expected_mounts.triangles))
	_check("snapshot preserves eligible bounds and landing requirement", (snapshot.data.bounds as AABB).is_equal_approx(mount_bounds) and snapshot.data.needs_landing)
	model.set_meta("light_anchors", {landing = {}})
	var authored := Broker.Snapshot.new(model)
	while not authored.advance(0):
		pass
	var authored_baseline: Dictionary = Lights.prepare_layout(model)
	_check("authored landing suppresses computed fallback", not authored.data.needs_landing and authored_baseline.landing == Vector3.ZERO
		and Broker.compute(authored.data).layout == authored_baseline)
	(fixture.wing as MeshInstance3D).transform = Transform3D(Basis.IDENTITY, Vector3(900.0, 800.0, 700.0))
	((fixture.wing as MeshInstance3D).mesh as ArrayMesh).clear_surfaces()
	(fixture.wing as MeshInstance3D).mesh = null
	model.free()
	var result: Dictionary = Broker.compute(snapshot.data)
	_check("detached snapshot survives model mutation and destruction", result.layout == baseline)
	_check_fitted_contact("detached worker", result.layout, fixture.wing_transform)
	_check("worker reports nonnegative elapsed work", int(result.worker_usec) >= 0)
	return {snapshot = snapshot.data, layout = baseline}


func _test_invalid_span() -> void:
	var model := Node3D.new()
	var node := MeshInstance3D.new()
	node.mesh = _mesh(Mesh.PRIMITIVE_TRIANGLES,
		PackedVector3Array([Vector3(0.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0)]))
	model.add_child(node)
	var snapshot := Broker.Snapshot.new(model)
	while not snapshot.advance(0):
		pass
	model.free()
	_check("zero-span captured model is invalid", not bool(Broker.compute(snapshot.data).layout.get("valid", true)))
	var empty := Node3D.new()
	var empty_snapshot := Broker.Snapshot.new(empty)
	empty_snapshot.advance(0)
	empty.free()
	_check("empty captured model is invalid", not bool(Broker.compute(empty_snapshot.data).layout.get("valid", true)))


func _old_bounds(points: PackedVector3Array) -> AABB:
	var box := AABB(points[0], Vector3.ZERO)
	for i in range(1, points.size()):
		box = box.expand(points[i])
	return box


func _check_shadow_oracle(label: String, shape: Dictionary) -> void:
	_check(label + " produces a shadow", not shape.is_empty())
	if shape.is_empty():
		return
	var stream: PackedVector3Array = shape.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var actual: AABB = shape.bounds
	var expected := _old_bounds(stream) if not stream.is_empty() else AABB()
	var matched := not stream.is_empty() and actual.is_equal_approx(expected)
	for axis in 3:
		if expected.size[axis] <= 0.00001:
			matched = matched and actual.position[axis] == expected.position[axis] and actual.size[axis] == expected.size[axis]
	_check(label + " uses the original scalar expanded bounds", matched)
	if not matched and not stream.is_empty():
		printerr("  actual=%s expected=%s" % [actual, expected])
	_check(label + " preserves triangle count", int(shape.triangles) == stream.size() / 3)


func _test_shadow_bounds() -> void:
	var model := Node3D.new()
	model.position = Vector3(100.0, 40.0, 30.0)
	var hinge := Node3D.new()
	hinge.transform = Transform3D(Basis(Vector3.UP, 0.37), Vector3(2.0, 0.5, -1.0))
	model.add_child(hinge)
	var vertices := PackedVector3Array([
		Vector3(-1.0, -1.0, 0.0), Vector3(1.0, -1.0, 0.0), Vector3(0.0, -1.0, 1.0),
		Vector3(-1.0, 1.0, 0.0), Vector3(1.0, 1.0, 0.0), Vector3(0.0, 1.0, 1.0),
	])
	var order := PackedInt32Array([0, 2, 1, 3, 5, 4])
	var wing := MeshInstance3D.new()
	wing.mesh = _mesh(Mesh.PRIMITIVE_TRIANGLES, vertices, order)
	hinge.add_child(wing)
	var hidden := Node3D.new()
	hidden.visible = false
	hidden.position.x = 1000.0
	model.add_child(hidden)
	var hidden_mesh := MeshInstance3D.new()
	hidden_mesh.mesh = _mesh(Mesh.PRIMITIVE_TRIANGLES, vertices, order)
	hidden.add_child(hidden_mesh)
	var prop := Node3D.new()
	prop.name = "propeller"
	prop.position.x = -1000.0
	model.add_child(prop)
	var prop_mesh := MeshInstance3D.new()
	prop_mesh.mesh = _mesh(Mesh.PRIMITIVE_TRIANGLES, vertices, order)
	prop.add_child(prop_mesh)
	var full: Dictionary = Projected.collect(model)
	_check_shadow_oracle("indexed transformed shadow", full)
	var expected := PackedVector3Array()
	for index: int in order:
		expected.append(hinge.transform * vertices[index])
	_check("shadow excludes hidden and propeller branches and expands indices",
		not full.is_empty() and _near_points(full.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], expected))
	var clipped: Dictionary = Projected.collect(model, 0.0)
	_check_shadow_oracle("height-cut shadow", clipped)
	_check("cutoff retains only the upper indexed triangle", not clipped.is_empty() and int(clipped.triangles) == 1
		and _near_points(clipped.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX], expected.slice(3, 6)))
	_check("cutoff can reject the complete model", Projected.collect(model, INF).is_empty())
	model.free()
	var empty := Node3D.new()
	_check("empty model has no projected shadow", Projected.collect(empty).is_empty())
	empty.free()
	for primitive: PrimitiveMesh in [BoxMesh.new(), SphereMesh.new()]:
		var root_mesh := MeshInstance3D.new()
		root_mesh.mesh = primitive
		_check_shadow_oracle("root primitive " + primitive.get_class(), Projected.collect(root_mesh))
		root_mesh.free()
	var narrow_triangles := [
		PackedVector3Array([Vector3(1.0, 0.0, 0.0), Vector3(1.000001, 1.0, 0.0), Vector3(1.0, 0.0, 1.0)]),
		PackedVector3Array([Vector3(0.0, 1.0, 0.0), Vector3(1.0, 1.000001, 0.0), Vector3(0.0, 1.0, 1.0)]),
		PackedVector3Array([Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 1.000001), Vector3(0.0, 1.0, 1.0)]),
	]
	for i in narrow_triangles.size():
		var narrow := MeshInstance3D.new()
		narrow.mesh = _mesh(Mesh.PRIMITIVE_TRIANGLES, narrow_triangles[i])
		_check_shadow_oracle("thin axis %d" % i, Projected.collect(narrow))
		narrow.free()


func _test_parked_shadow() -> void:
	var model := MeshInstance3D.new()
	model.mesh = BoxMesh.new()
	var outer := Projected.collect(model)
	var mesh := _mesh(Mesh.PRIMITIVE_TRIANGLES, PackedVector3Array([Vector3.ZERO, Vector3.UP * 0.2, Vector3.RIGHT * 0.2]))
	var inside := MeshInstance3D.new()
	inside.mesh = mesh
	model.add_child(inside)
	_check("generated buffers use full collection", not Broker.parked_shadow(model).has("representation"))
	mesh.take_over_path("res://tests/parked_shadow_fixture.glb::ArrayMesh_1")
	var hinge := MeshInstance3D.new()
	hinge.mesh = mesh
	hinge.name = "aileron_hinge"
	model.add_child(hinge)
	var shape := Broker.parked_shadow(model)
	var full := Projected.collect(model)
	_check("static interior shares its buffer, rotating copy keeps its own mesh",
		shape.get("representation") == "parked" and shape.parts.size() == 2 and shape.parts[0].mesh == mesh
		and shape.parts[0].path == model.get_path_to(inside) and shape.parts[1].mesh != mesh
		and shape.parts[1].path == model.get_path_to(hinge))
	_check("sharing preserves the complete frame and triangle count", shape.bounds == full.bounds
		and shape.bounds == outer.bounds and shape.triangles == full.triangles)
	inside.position.x = 1.0
	_check("outermost mesh is measured exactly", not Broker.parked_shadow(model).has("representation"))
	inside.position.x = 0.0
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inside.material_override = glass
	_check("a transparent override cannot share the opaque caster", Broker.parked_shadow(model).triangles == full.triangles - 1)
	inside.material_override = null
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(0))
	inside.set_surface_override_material(1, glass)
	var mixed := Broker.parked_shadow(model)
	_check("one transparent surface requires filtering even on a shared mesh",
		not mixed.has("representation") and mixed.triangles == outer.triangles + 3)
	model.free()


func _test_parked_extent() -> void:
	# The local box has a corner at (2, 2) that the triangle never reaches.
	# After rotation the inner instance extends past the actual triangle.
	var model := MeshInstance3D.new()
	model.mesh = BoxMesh.new()
	var corner := MeshInstance3D.new()
	corner.mesh = _mesh(Mesh.PRIMITIVE_TRIANGLES, PackedVector3Array([Vector3.ZERO, Vector3.UP * 2.0, Vector3.RIGHT * 2.0]))
	corner.rotation.z = -PI / 4
	model.add_child(corner)
	var tip := MeshInstance3D.new()
	tip.mesh = _mesh(Mesh.PRIMITIVE_TRIANGLES, PackedVector3Array([Vector3.ZERO, Vector3.UP * 0.2, Vector3.RIGHT * 0.2]))
	tip.mesh.take_over_path("res://tests/parked_shadow_fixture.glb::ArrayMesh_2")
	tip.position.x = 1.8
	model.add_child(tip)
	var shape := Broker.parked_shadow(model)
	_check("rotated envelope cannot hide a real extremum", not shape.has("representation")
		and shape.bounds == Projected.collect(model).bounds and is_equal_approx(shape.bounds.end.x, 2.0))
	model.free()


func _await_idle(broker: Node) -> bool:
	var until := Time.get_ticks_msec() + DEADLINE_MS
	while broker.busy() and Time.get_ticks_msec() < until:
		await process_frame
	return not broker.busy()


func _test_broker(captured: Dictionary) -> void:
	var broker := Broker.new()
	root.add_child(broker)
	var events: Array = []
	var target := CallbackTarget.new(events)
	root.add_child(target)
	_check("empty job is refused", not broker.request({}, Callable(target, "receive")))
	_check("first job accepted", broker.request(captured.snapshot, Callable(target, "receive")))
	_check("broker stays busy and refuses a second job", broker.busy() and not broker.request(captured.snapshot, Callable(target, "receive")))
	var idle: bool = await _await_idle(broker)
	_check("first job finishes", idle)
	_check("completion callback runs exactly once on main with expected layout", events.size() == 1
		and events[0].main and events[0].layout == captured.layout and broker.completed_jobs == 1)
	_check("cancelled job accepted", broker.request(captured.snapshot, Callable(target, "receive")))
	broker.cancel_for(target)
	idle = await _await_idle(broker)
	_check("cancelled job drains without a stale callback", idle and events.size() == 1 and broker.completed_jobs == 2)
	var freed_events: Array = []
	var doomed := CallbackTarget.new(freed_events)
	root.add_child(doomed)
	_check("owner-lifetime job accepted", broker.request(captured.snapshot, Callable(doomed, "receive")))
	doomed.free()
	idle = await _await_idle(broker)
	_check("freed owner receives no callback", idle and freed_events.is_empty() and broker.completed_jobs == 3)
	target.free()
	broker.free()
	var cleanup := Broker.new()
	root.add_child(cleanup)
	var after_free: Array = []
	var cleanup_target := CallbackTarget.new(after_free)
	root.add_child(cleanup_target)
	_check("cleanup job accepted", cleanup.request(captured.snapshot, Callable(cleanup_target, "receive")))
	cleanup.set_process(false)
	var thread: Thread = cleanup._thread
	_check("cleanup uses an owned worker", thread != null)
	if thread != null:
		var until := Time.get_ticks_msec() + DEADLINE_MS
		while thread.is_alive() and Time.get_ticks_msec() < until:
			await process_frame
		_check("worker terminates before cleanup deadline", not thread.is_alive())
		var started := Time.get_ticks_msec()
		cleanup.free()
		var elapsed := Time.get_ticks_msec() - started
		_check("free joins a finished worker within the deadline", not thread.is_started() and elapsed < DEADLINE_MS)
		_check("free clears pending callback", after_free.is_empty())
	else:
		cleanup.free()
	cleanup_target.free()
